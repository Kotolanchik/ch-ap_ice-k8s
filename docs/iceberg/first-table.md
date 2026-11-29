# Первая Iceberg-таблица: REST catalog + MinIO

Пошаговый **hands-on** (практикум пошагово) для PolyLake: поднять окружение, настроить **REST catalog** (Iceberg REST Catalog — HTTP-сервис имён таблиц и атомарных commit), **MinIO** как **warehouse** (корневой S3-префикс для таблиц Iceberg) и создать таблицу домена **TransitPulse**, **MarketPulse** или **SensorGrid**.

> Репозиторий в фазе **stubs**: полный Compose/K8s для REST catalog может быть не поднят у вас локально. Команды ниже — **реальные** для Spark/Trino при наличии catalog; если catalog нет — используйте SQL как учебный эталон и `python …/jobs/*.py` для проверки каркаса.

---

## Предусловия

1. **MinIO** с bucket `polylake-warehouse` (или `warehouse` из вашего Compose) — см. `scripts/bootstrap.*`.
2. **Iceberg REST catalog** на `http://localhost:8181/` (или `iceberg-rest:8181` в кластере).
3. Клиент с Iceberg: **Spark 3.4+** с `iceberg-spark-runtime` **или** **Trino** с Iceberg connector.

ENV-шаблон: `lakehouse/catalogs/rest-catalog.env.example`.

```bash
# из корня репо (адаптируйте пути)
cp lakehouse/catalogs/rest-catalog.env.example lakehouse/catalogs/rest-catalog.env
# задайте CATALOG_URI, WAREHOUSE, AWS_* для MinIO
```

---

## Шаг 1: Spark — каталог `polylake`

`spark-submit` / `spark-sql` с конфигом (подставьте endpoint MinIO):

```properties
spark.sql.extensions=org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions
spark.sql.catalog.polylake=org.apache.iceberg.spark.SparkCatalog
spark.sql.catalog.polylake.type=rest
spark.sql.catalog.polylake.uri=http://localhost:8181/
spark.sql.catalog.polylake.warehouse=s3://polylake-warehouse/
spark.sql.defaultCatalog=polylake
spark.sql.catalog.polylake.io-impl=org.apache.iceberg.aws.s3.S3FileIO

spark.hadoop.fs.s3a.endpoint=http://localhost:9000
spark.hadoop.fs.s3a.path.style.access=true
spark.hadoop.fs.s3a.access.key=minioadmin
spark.hadoop.fs.s3a.secret.key=minioadmin
```

Trino: смонтируйте `lakehouse/trino/catalog/iceberg.properties` и перезапустите coordinator.

---

## Шаг 2: Namespace

```sql
CREATE NAMESPACE IF NOT EXISTS polylake.transitpulse;
CREATE NAMESPACE IF NOT EXISTS polylake.marketpulse;
CREATE NAMESPACE IF NOT EXISTS polylake.sensorgrid;
```

(В Spark с `defaultCatalog=polylake` можно `CREATE NAMESPACE transitpulse` — согласуйте с вашими SQL в `lakehouse/sql/iceberg/`.)

---

## Шаг 3: CREATE TABLE (минимум)

**TransitPulse** — поездки:

```sql
CREATE TABLE IF NOT EXISTS polylake.transitpulse.trips (
  trip_id       STRING,
  city_id       INT,
  trip_start_ts TIMESTAMP,
  fare_cents    BIGINT,
  status        STRING
) USING iceberg
PARTITIONED BY (days(trip_start_ts), bucket(16, city_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);
```

Полный DDL: `lakehouse/sql/iceberg/01_create_transitpulse.sql`.

---

## Шаг 4: Первая запись

```sql
INSERT INTO polylake.transitpulse.trips VALUES
  ('tp-demo-001', 77, TIMESTAMP '2026-11-29 10:00:00', 45000, 'COMPLETED');
```

Или batch из landing:

```sql
INSERT INTO polylake.transitpulse.trips
SELECT trip_id, city_id, trip_start_ts, fare_cents, status
FROM parquet.`s3a://polylake-landing/transitpulse/trips/dt=2026-11-29/`;
```

---

## Шаг 5: Проверка в MinIO

В консоли MinIO появятся префиксы:

- `transitpulse/trips/metadata/*.metadata.json`
- `transitpulse/trips/data/…/*.parquet`

Первый успешный `INSERT` создаёт **snapshot** — проверка:

```sql
SELECT snapshot_id, committed_at, operation
FROM polylake.transitpulse.trips.snapshots;
```

---

## Шаг 6: Чтение из Trino / ClickHouse

- Trino: `SELECT * FROM polylake.transitpulse.trips LIMIT 10;`
- ClickHouse: engine `Iceberg` / table function — см. [clickhouse-iceberg.md](./clickhouse-iceberg.md).

---

## Stub Spark без кластера

Проверить каркас ingest (без PySpark):

```bash
python lakehouse/spark/jobs/ingest_transitpulse.py
# ожидаемо: NotImplementedError → exit 0, подсказки по docs
```

После установки PySpark + jars — раскомментируйте `build_spark()` в job.

---

## Типичные ошибки

| Симптом | Причина |
|---------|---------|
| `Access Denied` на S3 | Неверные ключи или path-style для MinIO |
| Catalog 404 | REST не запущен / неверный `uri` |
| `No such namespace` | Не создан namespace или другой catalog name |
| Класс `S3FileIO` | Нужен bundle `iceberg-aws` / Hadoop `s3a` |

---

## Дальше по курсу

1. [architecture.md](./architecture.md) — слои metadata.
2. [schema-evolution.md](./schema-evolution.md) + `04_schema_evolution_demo.sql`.
3. [time-travel.md](./time-travel.md) + `05_time_travel_demo.sql`.
4. [acid-transactions.md](./acid-transactions.md) — параллельные writers.

**Interview:** «Первая таблица» = показать цепочку **REST → metadata.json → snapshot → MinIO path**.