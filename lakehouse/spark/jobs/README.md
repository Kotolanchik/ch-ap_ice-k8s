# Spark jobs — PolyLake

**Apache Spark** — движок batch/stream; в **lakehouse** (озёрный склад — таблицы на object storage + каталог) PolyLake — основной **writer** (писатель в озеро) и инструмент **maintenance** (обслуживание — регулярные работы по компактации и очистке) Iceberg.

Jobs **реальные**: PySpark + Iceberg REST + MinIO через `bin/run-job.sh` (packages `iceberg-spark-runtime-3.5_2.12` + `iceberg-aws-bundle`).

---

## Jobs

| Файл | Назначение | Домен |
|------|------------|-------|
| `spark_session.py` | Shared builder: REST catalog `polylake`, S3A/MinIO | — |
| `ingest_transitpulse.py` | Demo rows / landing Parquet → `transitpulse.trips` | TransitPulse |
| `compact_sensorgrid.py` | `rewrite_data_files` (binpack) → `expire_snapshots` | SensorGrid |
| `expire_transitpulse_snapshots.py` | `expire_snapshots` с длинным retention | TransitPulse |

---

## Запуск (Compose)

```powershell
docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh `
  /opt/polylake/spark/jobs/ingest_transitpulse.py

docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh `
  /opt/polylake/spark/jobs/compact_sensorgrid.py

docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh `
  /opt/polylake/spark/jobs/expire_transitpulse_snapshots.py

# проверка
docker exec polylake-trino trino --execute "SELECT count(*) FROM iceberg.transitpulse.trips"
```

ENV внутри контейнера: `CATALOG_URI`, `WAREHOUSE=s3://warehouse/`, `S3_ENDPOINT=http://minio:9000`, MinIO keys.

С хоста без Docker jars `python …/ingest_transitpulse.py` **не** поднимет Iceberg runtime — используйте `run-job.sh`.

Теория: [`docs/iceberg/spark-integration.md`](../../../docs/iceberg/spark-integration.md).  
Родитель: [`../../README.md`](../../README.md).
