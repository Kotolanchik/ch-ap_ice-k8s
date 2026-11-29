# Spark + Iceberg в PolyLake

**Apache Spark** — основной **writer** (писатель таблиц) **lakehouse** (озёрный склад): **ingest** (приём данных) из Redpanda/Kafka, ETL bronze→silver, **compaction** (компактация — объединение мелких файлов), MERGE.

---

## Подключение каталога

Минимальные конфиги (REST + MinIO):

```scala
spark.sql.extensions=org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions
spark.sql.catalog.polylake=org.apache.iceberg.spark.SparkCatalog
spark.sql.catalog.polylake.type=rest
spark.sql.catalog.polylake.uri=http://iceberg-rest:8181/
spark.sql.catalog.polylake.warehouse=s3://polylake-warehouse/
spark.sql.defaultCatalog=polylake
```

S3A endpoint на MinIO — path-style access, ключи из Secret (см. K8s docs).

---

## DDL

```sql
CREATE NAMESPACE IF NOT EXISTS transitpulse;

CREATE TABLE transitpulse.trips (
  trip_id STRING,
  driver_id STRING,
  rider_id STRING,
  city_id INT,
  trip_start_ts TIMESTAMP,
  trip_end_ts TIMESTAMP,
  fare_cents BIGINT,
  status STRING,
  updated_at TIMESTAMP
) USING iceberg
PARTITIONED BY (days(trip_start_ts), bucket(16, city_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.target-file-size-bytes' = '134217728'
);
```

Полные скрипты: `lakehouse/sql/iceberg/01_create_transitpulse.sql` и соседние файлы.

---

## DML

```sql
-- append
INSERT INTO transitpulse.trips VALUES (...);

-- batch insert from staging
INSERT INTO transitpulse.trips
SELECT * FROM parquet.`s3a://polylake-landing/transit/trips/dt=2026-11-29/`;

-- merge corrections
MERGE INTO transitpulse.trips t
USING transitpulse.trip_corrections_stage c
ON t.trip_id = c.trip_id
WHEN MATCHED THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *;

-- delete
DELETE FROM transitpulse.trips WHERE status = 'TEST_ONLY';
```

---

## DataFrame API

```python
df.writeTo("polylake.sensorgrid.telemetry").append()
# или overwritePartitions для идемпотентного дневного backfill
df.writeTo("polylake.sensorgrid.telemetry").overwritePartitions()
```

Idempotent daily job SensorGrid: всегда `overwritePartitions` для `days(event_ts) = yesterday`.

---

## Maintenance (обслуживание — регулярные работы по компактации и очистке) из Spark

```sql
CALL polylake.system.rewrite_data_files(table => 'sensorgrid.telemetry');
CALL polylake.system.expire_snapshots(table => 'sensorgrid.telemetry', retain_last => 20);
CALL polylake.system.remove_orphan_files(table => 'sensorgrid.telemetry');
```

**Stub** (заглушка) jobs:

- `lakehouse/spark/jobs/ingest_transitpulse.py`
- `lakehouse/spark/jobs/compact_sensorgrid.py`

На K8s — Spark Application CR / Job с тем же кодом.

---

## Чтение метаданных

```sql
SELECT * FROM polylake.transitpulse.trips.snapshots;
SELECT * FROM polylake.transitpulse.trips.files;
SELECT * FROM polylake.transitpulse.trips.partitions;
SELECT * FROM polylake.transitpulse.trips.history;
SELECT * FROM polylake.transitpulse.trips.manifests;
```

---

## Практические советы для собеса

1. Включайте **IcebergSparkSessionExtensions** иначе часть CALL/DDL недоступна.
2. `format-version=2` нужен для row-level deletes.
3. Контролируйте parallelism ingest'а: слишком много tasks → tiny files.
4. Для Kafka source используйте micro-batch с **trigger и maxOffsets**, затем периодический **compaction**.
5. Не смешивайте path-based writes мимо catalog.

---

## Interview Q&A

**Q: SparkCatalog vs SparkSessionCatalog?**  
A: `SparkCatalog` — чистый Iceberg catalog; `SparkSessionCatalog` — позволяет Hive + Iceberg в одном session (миграция).

**Q: Чем overwritePartitions безопаснее полного overwrite?**  
A: Переписывает только затронутые партиции — меньше blast radius для TransitPulse/SensorGrid daily jobs.

**Q: Нужен ли Hive Metastore, если есть REST?**  
A: Нет. REST достаточен; HMS — опция совместимости.
