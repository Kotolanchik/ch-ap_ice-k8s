# Trino + Iceberg в PolyLake

**Trino** — **интерактивный SQL** по lake: **ad-hoc** (разовые запросы без тяжёлого job) аналитика, проверки качества, сравнение **snapshot** (снимков таблицы), без тяжёлого Spark-submit.

---

## Connector basics

Файл **Trino catalog** (конфиг connector в кластере, не путать с Iceberg catalog): `lakehouse/trino/catalog/iceberg.properties`.

Ключевые свойства:

```properties
connector.name=iceberg
iceberg.catalog.type=rest
iceberg.rest-catalog.uri=http://iceberg-rest:8181
iceberg.file-format=PARQUET
fs.native-s3.enabled=true
s3.endpoint=http://minio:9000
s3.path-style-access=true
s3.aws-access-key=minioadmin
s3.aws-secret-key=minioadmin
s3.region=us-east-1
```

(Имена ключей зависят от версии Trino — сверяйте с docs вашей версии.)

После деплоя:

```sql
SHOW CATALOGS;
SHOW SCHEMAS FROM iceberg;
SHOW TABLES FROM iceberg.sensorgrid;
DESCRIBE iceberg.sensorgrid.telemetry;
```

В PolyLake имя каталога в Trino может быть `iceberg` или `polylake` — главное согласовать с Spark.

---

## Что Trino делает хорошо

| Задача | Пример |
|--------|--------|
| Ad-hoc | Топ метрик SensorGrid за сутки |
| QA | `COUNT(*)` lake vs CH витрина |
| Time travel | Срез TransitPulse до коррекции |
| Explain | Проверка partition pruning |

```sql
SELECT device_id, avg(value) AS avg_temp
FROM iceberg.sensorgrid.telemetry
WHERE event_ts >= TIMESTAMP '2026-11-29'
  AND metric = 'temperature'
GROUP BY 1
ORDER BY 2 DESC
LIMIT 20;
```

```sql
SELECT *
FROM iceberg.transitpulse.trips
FOR TIMESTAMP AS OF TIMESTAMP '2026-11-20 12:00:00'
WHERE trip_id = 'tp-9f3a';
```

---

## DDL из Trino

Trino умеет CREATE/ALTER Iceberg таблиц (с оговорками по версии):

```sql
CREATE TABLE iceberg.marketpulse.clicks (
  click_id BIGINT,
  user_id BIGINT,
  product_id BIGINT,
  ts TIMESTAMP(6),
  campaign STRING
)
WITH (
  format = 'PARQUET',
  partitioning = ARRAY['day(ts)']
);
```

Тяжёлый MERGE/**compaction** всё же чаще оставляют Spark jobs.

---

## Ограничения (честный ответ на собесе)

1. Не замена Spark для massive ETL / compaction больших TB без настройки.
2. Поддержка MoR delete files зависит от версии — проверяйте.
3. Секреты MinIO не храните в git; монтируйте из K8s Secret.
4. Memory/worker sizing критичен на широких scans без partition filter.

---

## Product use-cases

- **MarketPulse:** продуктовый аналитик проверяет воронку клик→заказ прямо по lake, пока CH MV догоняет.
- **TransitPulse:** комплаенс time travel без доступа к Spark UI.
- **SensorGrid:** data engineer смотрит `"$path"` / system tables через Trino для диагностики tiny files.

---

## Interview Q&A

**Q: Trino пишет или только читает?**  
A: Connector поддерживает и writes; в PolyLake рекомендуем writes через Spark, Trino — query/QA.

**Q: Нужен ли отдельный metastore?**  
A: Нужен Iceberg catalog (REST/HMS/Nessie/Glue). Trino не заменяет catalog.

**Q: Как убедиться в pruning?**  
A: `EXPLAIN` / `EXPLAIN ANALYZE` — смотрите scanned splits/files vs filter.
