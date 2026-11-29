# Чтение Apache Iceberg из ClickHouse

## Концепция

**Apache Iceberg** — table format (табличный формат озера — Parquet/ORC плюс слой метаданных) поверх **object storage** (объектное хранилище — файлы по ключам в S3/MinIO). В PolyLake озеро лежит на **MinIO (S3 API)**; ClickHouse используется как OLAP-движок, который умеет **читать** Iceberg для ad-hoc, сверки и запросов по **cold path** (холодному пути).

Два основных способа:

1. **Table function** `iceberg()` / `icebergS3()` (в CH 24.8 `iceberg` — alias `icebergS3`)
2. **Engine Iceberg** / `IcebergS3` — таблица-обёртка над путём

Запись в Iceberg из CH в архитектуре PolyLake не цель: writers — Spark/Trino, CH — reader (+ MergeTree на **hot path**).

---

## Зачем в PolyLake

| Путь | Технология | SLA |
|------|------------|-----|
| Hot | Kafka → CH MergeTree | секунды |
| Lake | Spark → Iceberg @ MinIO | минуты–часы |
| Federated read | CH `iceberg()` | ad-hoc / backfill check |

**MarketPulse:** сверка дневной выручки CH-витрины vs Iceberg silver.  
**SensorGrid:** редкие forensic-запросы по сырой телеметрии в озере.  
**TransitPulse:** **time travel** (путешествие во времени — чтение снимка таблицы по snapshot id) лучше делать в Spark/Trino; в CH — сверка текущего среза.

---

## MinIO / S3: wiring (обвязка) на стенде

**Канон URI для ClickHouse:** HTTP **path-style**, не «голый» `s3://…`.

| Параметр | Значение Compose |
|----------|------------------|
| endpoint | `http://minio:9000` (DNS сети `polylake`) |
| bucket | `warehouse` (alias `polylake-warehouse` тоже есть) |
| keys | `minioadmin` / `minioadmin` (демо) |
| path-style | обязательно для MinIO |

Конфиг: [`clickhouse/docker/config.d/minio_iceberg.xml`](../../clickhouse/docker/config.d/minio_iceberg.xml) — `<s3>` + **named collections** (`minio_warehouse`, `minio_iceberg_trips`).

```xml
<named_collections>
  <minio_warehouse>
    <url>http://minio:9000/warehouse/</url>
    <access_key_id>minioadmin</access_key_id>
    <secret_access_key>minioadmin</secret_access_key>
  </minio_warehouse>
</named_collections>
```

### Типичная ошибка BAD_ARGUMENTS

```text
Code: 36. Bucket or key name are invalid in S3 URI
```

Причина: URI вида `s3://warehouse/...` **без** настроенного S3 endpoint / path-style.  
Лечение: `http://minio:9000/warehouse/<namespace>/<table>/` + credentials.

Путь таблицы после Spark/Trino CREATE (REST catalog, warehouse `s3://warehouse/`):

```text
http://minio:9000/warehouse/marketpulse/orders/
http://minio:9000/warehouse/transitpulse/trips/
```

---

## Рабочий demo (проверено на CH 24.8)

После `lakehouse/sql/iceberg/01`–`03` + `00_seed` (или Spark jobs):

```powershell
Get-Content clickhouse\sql\28_iceberg_read.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

Ожидание: `orders_cnt >= 1`, `clicks_cnt >= 1`.

```sql
SELECT count() AS orders_cnt
FROM iceberg(
    'http://minio:9000/warehouse/marketpulse/orders/',
    'minioadmin',
    'minioadmin'
);
```

Через named collection:

```sql
SELECT count() FROM iceberg(minio_iceberg_trips);
-- может упасть, если на trips есть MoR delete-файлы (см. ниже)
```

---

## Ограничения reader-а на CH 24.8 (честно)

1. **MoR deletes** (`positional` / `equality` delete files) — `UNSUPPORTED_METHOD`.  
   Таблицы после `MERGE`/`DELETE` в режиме **MoR (Merge-on-Read — слияние при чтении)** ClickHouse 24.8 не читает.  
   Для CH-demo используйте append-only таблицы (`marketpulse.orders`, `clicks`) **или** путь rewrite ниже.
2. **Schema evolution** — при ADD COLUMN может потребоваться  
   `SET iceberg_engine_ignore_schema_evolution = 1` (с оговоркой на корректность).
3. Производительность ниже локального MergeTree (сеть + Parquet + cold).
4. Запись в Iceberg из CH — не опирайтесь в system design PolyLake.

### Workaround: MoR → rewrite / CTAS → CH `iceberg()`

Это **ограничение движка CH 24.8**, не баг стенда.

| Путь | Суть | Файл |
|------|------|------|
| **A. Rewrite** | `CALL system.rewrite_data_files` с **`delete-file-threshold => '1'`** (дефолт Iceberg = MAX_INT → deletes *не* триггерят rewrite!) | [`13_mor_rewrite_for_ch.sql`](../../lakehouse/sql/iceberg/13_mor_rewrite_for_ch.sql) |
| **B. CTAS** | `CREATE TABLE … AS SELECT *` в CoW-таблицу `trips_ch_readable` без delete side-cars | тот же `13_*` (блок B) |
| **C. Не CH** | Читать MoR через Spark/Trino; CH — только append-only (`orders`/`clicks`) | — |

```powershell
docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh `
  /opt/polylake/sql/iceberg/13_mor_rewrite_for_ch.sql

docker exec polylake-ch-01 clickhouse-client --multiquery -q @"
SET iceberg_engine_ignore_schema_evolution = 1;
SELECT count() FROM iceberg('http://minio:9000/warehouse/transitpulse/trips/', 'minioadmin', 'minioadmin');
SELECT count() FROM iceberg('http://minio:9000/warehouse/transitpulse/trips_ch_readable/', 'minioadmin', 'minioadmin');
"@
```

После schema evolution (`04`) почти всегда нужен `iceberg_engine_ignore_schema_evolution = 1` (с оговоркой на корректность).  
На собесе: «CH reader ≠ полный Iceberg engine; MoR deletes → rewrite/CTAS или другой движок».

---

## ENGINE = Iceberg / IcebergS3

```sql
CREATE TABLE demo.mp_orders_iceberg
ENGINE = Iceberg(
  'http://minio:9000/warehouse/marketpulse/orders/',
  'minioadmin',
  'minioadmin'
);

SELECT count() FROM demo.mp_orders_iceberg;
```

---

## Catalogs: REST / Hive / Nessie (обзор)

В «взрослом» **lakehouse** путь таблицы резолвится через **catalog** (каталог — сервис имён и метаданных таблиц). ClickHouse постепенно добавляет `DataLakeCatalog`; на учебном стенде проще читать **по пути таблицы** в MinIO (metadata уже лежит рядом с data).

```
Catalog (REST)  →  metadata location  →  manifest lists  →  data files (Parquet on MinIO)
                       ▲
                       └── ClickHouse iceberg() по HTTP path к корню таблицы
```

---

## Паттерн сверки CH vs Iceberg

```sql
-- Витрина CH
SELECT day, sum(revenue) FROM demo.mp_revenue_daily GROUP BY day;

-- Озеро
SELECT toDate(order_ts) AS day, sum(gmv_cents)
FROM iceberg('http://minio:9000/warehouse/marketpulse/orders/', 'minioadmin', 'minioadmin')
GROUP BY day;
```

---

## Вопросы на собеседовании

- Чем Iceberg отличается от «просто Parquet в S3»?
- Почему для MinIO нужен path-style HTTP URL, а не `s3://`?
- Почему hot path всё равно MergeTree, а не `iceberg()`?
- Что такое snapshot и manifest?
- Почему MoR deletes ломают CH 24.8 reader?
- Кто пишет в озеро в архитектуре PolyLake?

## Связанные документы

- SQL-демо: [`clickhouse/sql/28_iceberg_read.sql`](../../clickhouse/sql/28_iceberg_read.sql)
- Конфиг: [`clickhouse/docker/config.d/minio_iceberg.xml`](../../clickhouse/docker/config.d/minio_iceberg.xml)
- [kafka-engine.md](./kafka-engine.md) — hot path
- [backups.md](./backups.md) — S3 также для бэкапов CH (это не Iceberg)
- docs Iceberg: [`docs/iceberg/`](../iceberg/README.md)
