# TTL в ClickHouse — полный разбор

## Концепция

**TTL** (Time To Live — срок жизни данных) — правила, которые при **фоновых merges** (слияниях — в том числе **compaction** (компактация — уплотнение parts)) и принудительном `MATERIALIZE TTL` удаляют, агрегируют, перемещают или пересжимают данные по возрасту или условию.

Критично для интервью:

1. TTL **не** срабатывает «по таймеру на каждую строку» мгновенно — применяется при merge parts.
2. Выражение TTL обычно от колонки с датой/временем: `ts + INTERVAL 30 DAY`.
3. Смотреть состояние: `system.parts` (`delete_ttl_info_min/max`, `move_ttl_info_*`), `system.ttl_log`.
4. Принудительно: `ALTER TABLE ... MATERIALIZE TTL`.

**SensorGrid:** горячая телеметрия 7 дней → cold disk 90 дней → delete; детальные колонки обнуляются раньше агрегатов.

---

## 1. TTL DELETE

Удаляет строки, у которых выражение TTL «протухло» (текущее время ≥ вычисленного момента).

```sql
CREATE TABLE demo.sg_telemetry
(
    device_id UInt64,
    ts DateTime,
    temp Float32,
    humidity Float32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (device_id, ts)
TTL ts + INTERVAL 90 DAY DELETE;
```

Эквивалент по смыслу: `TTL ts + INTERVAL 90 DAY` (DELETE — действие по умолчанию).

Runnable: [`clickhouse/sql/04_ttl_delete.sql`](../../clickhouse/sql/04_ttl_delete.sql)

**Когда:** политика хранения сырья (GDPR, стоимость диска, SLA «храним 90 дней»).

---

## 2. TTL WHERE (условное удаление)

Удаляет только строки, удовлетворяющие дополнительному предикату.

```sql
TTL ts + INTERVAL 30 DAY DELETE WHERE severity = 'debug'
```

Пример SensorGrid: debug-логи живут 30 дней, алерты `critical` — дольше (отдельное правило или без WHERE).

```sql
CREATE TABLE demo.sg_alerts
(
    device_id UInt64,
    ts DateTime,
    severity LowCardinality(String),
    message String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (severity, ts, device_id)
TTL
    ts + INTERVAL 30 DAY DELETE WHERE severity = 'debug',
    ts + INTERVAL 180 DAY DELETE WHERE severity = 'info',
    ts + INTERVAL 730 DAY DELETE;
```

Runnable: [`clickhouse/sql/05_ttl_where.sql`](../../clickhouse/sql/05_ttl_where.sql)

Несколько правил TTL перечисляются через запятую; применяются в порядке, зависящем от типа действия и значений.

---

## 3. TTL GROUP BY … SET

Перед удалением детальных строк можно **свернуть** их в агрегаты внутри той же таблицы (rollup по ключу).

```sql
TTL
    ts + INTERVAL 7 DAY GROUP BY device_id, toStartOfDay(ts)
        SET
            temp = avg(temp),
            humidity = avg(humidity),
            ts = min(ts)
```

Смысл: через 7 дней поминутные точки SensorGrid превращаются в дневные средние, экономя место, сохраняя тренд.

Runnable: [`clickhouse/sql/06_ttl_group_by_set.sql`](../../clickhouse/sql/06_ttl_group_by_set.sql)

**Осторожно:** семантика и совместимость версий — проверяйте на своей версии CH; для сложных витрин часто надёжнее отдельная AMT + MV, а TTL DELETE на сырье.

---

## 4. TTL TO DISK / TO VOLUME

Перемещение parts на другой диск/том storage policy (hot SSD → cold HDD/object).

Нужна `storage_configuration` в `config.xml` / `config.d`:

```xml
<storage_configuration>
  <disks>
    <hot><path>/var/lib/clickhouse/hot/</path></hot>
    <cold><path>/var/lib/clickhouse/cold/</path></cold>
  </disks>
  <policies>
    <tiered>
      <volumes>
        <hot><disk>hot</disk></hot>
        <cold><disk>cold</disk></cold>
      </volumes>
    </tiered>
  </policies>
</storage_configuration>
```

```sql
CREATE TABLE demo.sg_telemetry_tiered
(
    device_id UInt64,
    ts DateTime,
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (device_id, ts)
TTL
    ts + INTERVAL 7 DAY TO VOLUME 'cold',
    ts + INTERVAL 180 DAY DELETE
SETTINGS storage_policy = 'tiered';
```

Также: `TO DISK 'cold'`.

Runnable: [`clickhouse/sql/07_ttl_to_disk_volume.sql`](../../clickhouse/sql/07_ttl_to_disk_volume.sql)  
Полный прогон с aged/fresh + сводка `disk_name`: [`clickhouse/sql/30_ttl_to_cold_volume.sql`](../../clickhouse/sql/30_ttl_to_cold_volume.sql)  
Конфиг и команды: [`ttl-cold-volume.md`](ttl-cold-volume.md) (`storage_policy` = `hot_cold` или alias `tiered`).

**MarketPulse:** клики 14 дней на hot, затем cold; заказы дольше на hot из‑за споров.

---

## 5. TTL RECOMPRESS

Меняет кодек сжатия для «остывших» данных (сильнее сжатие ↔ CPU при чтении).

```sql
TTL
    ts + INTERVAL 3 DAY RECOMPRESS CODEC(ZSTD(9)),
    ts + INTERVAL 90 DAY DELETE
```

Runnable: [`clickhouse/sql/08_ttl_recompress.sql`](../../clickhouse/sql/08_ttl_recompress.sql)

**Когда:** огромные SensorGrid payload / TransitPulse треки — после окна дашбордов имеет смысл ZSTD повыше.

---

## 6. Column-level TTL

TTL на отдельной колонке: значение заменяется на default (часто «очистка» тяжёлых полей), строка остаётся.

```sql
CREATE TABLE demo.tp_trips_ttl_col
(
    trip_id UUID,
    started_at DateTime,
    route_geojson String TTL started_at + INTERVAL 14 DAY,
    fare Decimal(10, 2),
    city_id UInt16
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id);
```

Через 14 дней `route_geojson` обнулится/станет default, `fare` и ключи останутся для аналитики.

Runnable: [`clickhouse/sql/09_ttl_column.sql`](../../clickhouse/sql/09_ttl_column.sql)

Комбинируется с table-level TTL DELETE.

---

## Тайминг merges и MATERIALIZE TTL

| Механизм | Поведение |
|----------|-----------|
| Фоновый merge | При объединении parts применяются TTL-правила |
| `merge_with_ttl_timeout` | Минимальный интервал между merge «ради TTL» |
| `ALTER … MATERIALIZE TTL` | Пересчитать/применить TTL без ожидания естественного merge |
| `OPTIMIZE TABLE … FINAL` | Форсирует merge (осторожно в проде) |

Настройки (уровень таблицы/сессии):

- `ttl_only_drop_parts` — если весь part протух, drop part целиком (дешевле)
- `merge_with_ttl_timeout`
- `max_replicated_merges_with_ttl_in_queue`

### Диагностика через system.parts

```sql
SELECT
    partition,
    name,
    rows,
    bytes_on_disk,
    delete_ttl_info_min,
    delete_ttl_info_max,
    move_ttl_info_min,
    move_ttl_info_max,
    disk_name
FROM system.parts
WHERE database = 'demo' AND table = 'sg_telemetry' AND active;
```

Также: `system.ttl_log`, `system.part_log`, `system.merges`.

Playbook: [`clickhouse/sql/13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql)

---

## Типичные политики PolyLake

### SensorGrid

| Возраст | Действие |
|---------|----------|
| 0–7 дн | hot volume, полное сжатие по умолчанию |
| 7–90 дн | TO VOLUME cold + RECOMPRESS ZSTD(9) |
| >90 дн | DELETE |
| debug events | DELETE WHERE раньше |

### TransitPulse

| Данные | TTL |
|--------|-----|
| GPS points | 30–60 дней DELETE |
| trip header | 2+ года |
| route_geojson (колонка) | 14 дней column TTL |

### MarketPulse

| Данные | TTL |
|--------|-----|
| clickstream | 30–90 дней |
| orders facts | годы (регуляторика) |
| session blobs | column TTL |

---

## Антипаттерны

- Ожидать, что DELETE TTL очистит таблицу «через минуту после полуночи»
- Тысячи крошечных партиций + агрессивный TTL → шторм merges
- RECOMPRESS + частые full scans старых данных без нужды
- GROUP BY SET вместо нормальной витрины, если логика сложная
- Забыть `storage_policy` при TO VOLUME

---

## Вопросы на собеседовании

- Когда реально удаляются строки с TTL DELETE?
- Чем column-level TTL отличается от DELETE?
- Зачем `MATERIALIZE TTL`?
- Как реализовать hot/cold на MinIO/дисках?
- Что смотреть в `system.parts` для TTL?
- Можно ли разные TTL для разных severity?
- TTL GROUP BY vs AggregatingMergeTree + MV — когда что?
- Как `ttl_only_drop_parts` ускоряет очистку?
- Влияет ли TTL на реплики (ReplicatedMergeTree)?
- Пример политики хранения для IoT (SensorGrid) на 90 дней.

## Связанные документы

- [mergetree-family.md](./mergetree-family.md)
- [system-tables.md](./system-tables.md)
- [monitoring.md](./monitoring.md)
