# Spark jobs — PolyLake (stubs)

**Apache Spark** — движок batch/stream; в **lakehouse** (озёрный склад — таблицы на object storage + каталог) PolyLake задуман как основной **writer** (писатель в озеро) и инструмент **maintenance** (обслуживание — регулярные работы по компактации и очистке) Iceberg (rewrite, expire).

Все три файла — **stub** (заглушка) / каркас для интервью. Контейнер Spark в Compose есть (`polylake-spark`), но эти Python-jobs **ещё не** wired к Iceberg runtime — `build_spark()` → `NotImplementedError`.

---

## Jobs

| Файл | Назначение | Домен |
|------|------------|-------|
| `ingest_transitpulse.py` | Batch с landing Parquet → `transitpulse.trips` (append / `overwritePartitions`); заготовка MERGE corrections | TransitPulse |
| `compact_sensorgrid.py` | `rewrite_data_files` (binpack) → `expire_snapshots` → `remove_orphan_files` | SensorGrid |
| `expire_transitpulse_snapshots.py` | Только expire с длинным retention (аудит тарифов) | TransitPulse |

---

## Поведение stub

```powershell
python lakehouse/spark/jobs/ingest_transitpulse.py
```

- Печатает назначение и docs-ссылки.
- `build_spark()` бросает `NotImplementedError`.
- `main` ловит исключение и возвращает **exit code 0** (`OK (stub exit)`), чтобы CI/`py_compile` не падали.

Реальный builder (в комментариях): `IcebergSparkSessionExtensions`, catalog type `rest`, S3A endpoint → MinIO, ключи из ENV (`CATALOG_URI`, `WAREHOUSE`, `S3_ENDPOINT`, …) — см. [`../../catalogs/rest-catalog.env.example`](../../catalogs/rest-catalog.env.example).

---

## Когда станет runnable

1. Установить PySpark + jar `iceberg-spark-runtime` нужной версии Scala/Spark.
2. Поднять REST catalog и заполнить ENV.
3. Раскомментировать / реализовать `build_spark()`.
4. Запуск:

```bash
spark-submit --master local[*] \
  --packages org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:<ver> \
  lakehouse/spark/jobs/compact_sensorgrid.py
```

В Kubernetes те же скрипты — кандидаты в CronJob ([`docs/kubernetes/jobs-cronjobs.md`](../../../docs/kubernetes/jobs-cronjobs.md)).

Теория: [`docs/iceberg/spark-integration.md`](../../../docs/iceberg/spark-integration.md), [`docs/iceberg/compaction-and-maintenance.md`](../../../docs/iceberg/compaction-and-maintenance.md).  
Родитель: [`../../README.md`](../../README.md).
