# Clustering (кластеризация данных в файлах), Z-ordering (многомерная упорядоченность) и sort order

**Партиционирование** (partitioning) в **Apache Iceberg** отвечает за *грубую* отсечку по transforms (`days`, `bucket`, …). **Sort order** (порядок сортировки в файлах) и **clustering** отвечают за *тонкий* **file pruning** (отсечение файлов по min/max статистикам) и за сжатие Parquet.

В PolyLake без продуманного sort IoT **SensorGrid** и клики **MarketPulse** дают «случайный» порядок строк в файлах — фильтр по `device_id` или `sku` читает лишние Parquet.

---

## Sort order в Iceberg

При **write** движок может сортировать строки перед записью файла согласно **table sort order**:

```sql
ALTER TABLE sensorgrid.telemetry
WRITE ORDERED BY event_ts, device_id;
```

В metadata фиксируется список колонок и направление (asc/desc). Эффект:

- Лучше **column stats** (узкие min/max на `device_id` внутри файла).
- Выше коэффициент сжатия (похожие значения рядом).

**TransitPulse `gps_points`:** sort по `trip_id, event_ts` — трек одной поездки локален в файле.

---

## Clustering (rewrite с сортировкой)

**Clustering** в практике означает **процедуру переписывания** data files с новым физическим порядком, не меняя логический snapshot до commit:

```sql
CALL system.rewrite_data_files(
  table => 'sensorgrid.telemetry',
  strategy => 'sort',
  sort_order => 'event_ts, device_id',
  options => map(
    'target-file-size-bytes', '134217728',
    'max-concurrent-file-group-rewrites', '3'
  )
);
```

Синтаксис `CALL` зависит от версии Spark/Iceberg extensions — ориентир: `docs/iceberg/compaction-and-maintenance.md`.

Отличие от **binpack**: binpack только склеивает мелкие файлы; **sort** ещё упорядочивает.

---

## Z-ordering (многомерная локальность)

**Z-order** (кривая З-ordering — пространственное заполнение, сохраняющее близость в нескольких измерениях) упорядочивает строки по **нескольким** колонкам так, что диапазонный фильтр по любой из них часто отсекает целые **группы** файлов.

Типичный кейс:

- **MarketPulse `clicks`:** фильтры по `user_id`, `sku`, `event_ts` — Z-order на `(user_id, sku)` или тройке с time.
- **SensorGrid:** `(device_id, metric)` + время в отдельной партиции.

В Spark 3.x доступ через **rewrite** со стратегией `zorder` (имя strategy может быть `Zorder` в вашей версии):

```sql
CALL system.rewrite_data_files(
  table => 'marketpulse.clicks',
  strategy => 'zorder',
  options => map('zorder.columns', 'user_id,sku', 'target-file-size-bytes', '134217728')
);
```

Перед Z-order обычно стабилизируют **партиции** (time bucket), иначе rewrite дорогой на всю таблицу.

---

## Когда что выбирать

| Паттерн запросов | Рекомендация | Домен |
|------------------|--------------|-------|
| Почти всегда time range | `days(event_ts)` partition + sort по time | SensorGrid, TransitPulse |
| Equality по ключу (`order_id`) | sort / clustering по ключу | MarketPulse orders |
| Несколько равнозначных фильтров | Z-order на 2–3 low-card / ключевые колонки | clicks, telemetry |
| Только compaction tiny files | `binpack`, не sort | сырой ingest |

**Правило:** sort/Z-order **не заменяют** партиции; они уменьшают байты *внутри* партиции.

---

## Write distribution mode (Spark)

Для append:

```sql
ALTER TABLE transitpulse.gps_points
SET TBLPROPERTIES (
  'write.distribution-mode' = 'hash',
  'write.spark.fanout-enabled' = 'true'
);
```

`hash` по partition ключу снижает мелкие файлы; `fanout` помогает при sorted writes. Согласуйте с [partition-evolution.md](./partition-evolution.md).

---

## Стоимость

- Sort/Z-order rewrite — **CPU + IO**; планируйте CronJob на K8s для **холодных** партиций.
- Новый ingest может «размыть» clustering — периодический maintenance.

**SensorGrid:** hourly ingest → nightly sort на вчерашний `days(event_ts)`.

---

## Interview Q&A

**Q: Partition vs sort order?**  
A: Partition = manifest-level pruning; sort = stats внутри файла.

**Q: Z-order vs multi-column sort?**  
A: Sort оптимизирует префикс колонок; Z-order компромисс для **равноправных** фильтров.

**Q: Нужен ли Z-order сразу?**  
A: Нет — сначала партиции + target file size + binpack; Z-order когда profiling показал лишнее IO.

**Артефакты:** `lakehouse/sql/iceberg/10_clustering_zorder.sql`, `lakehouse/spark/jobs/compact_sensorgrid.py`.