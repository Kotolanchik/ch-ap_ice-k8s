# Catalogs — PolyLake

Каталог (**catalog** — реестр метаданных таблиц) Iceberg — реестр **namespaces** (логических «БД» в catalog) и таблиц: где лежит текущий metadata JSON в **object storage** (объектном хранилище MinIO/S3). Без него Spark/Trino/Flink не знают, что такое `transitpulse.trips`.

---

## Что в папке

| Файл | Назначение |
|------|------------|
| `rest-catalog.env.example` | Шаблон переменных: тип **REST catalog**, URI, **warehouse** на MinIO, ключи S3, имена namespaces |

Скопируйте в `rest-catalog.env` (файл в `.gitignore` / не коммитьте секреты):

```powershell
Copy-Item lakehouse\catalogs\rest-catalog.env.example lakehouse\catalogs\rest-catalog.env
```

---

## Ключевые переменные

| Переменная | Смысл |
|------------|--------|
| `CATALOG_TYPE=rest` | Каталог по HTTP (не Hive Metastore / не Glue) |
| `CATALOG_URI` | Например `http://localhost:8181/` или DNS `http://iceberg-rest:8181/` в Docker/K8s |
| `WAREHOUSE` | Канон: `s3://warehouse/` (создаёт `minio-init`; также есть alias-бакет `polylake-warehouse`) |
| `S3_ENDPOINT` | MinIO API: с хоста `http://localhost:9000`, из сети compose — `http://minio:9000` |
| `S3_PATH_STYLE_ACCESS=true` | Нужно для MinIO (path-style, не virtual-host) |
| `AWS_ACCESS_KEY_ID` / `SECRET` | В демо: `minioadmin` / `minioadmin` |
| `ICEBERG_NS_*` | Логические namespaces трёх доменов |

В example закомментированы подсказки для `spark.sql.catalog.polylake.*`.

---

## Почему REST

Один URI для нескольких движков; проще поднять sidecar в K8s, чем полный HMS. Альтернативы (HMS, Glue, Nessie): [`docs/iceberg/catalog.md`](../../docs/iceberg/catalog.md).

**Сейчас:** сервис REST catalog в Compose — `polylake-iceberg-rest` (`:8181`), warehouse `s3://warehouse/`. ENV / Trino / Spark подключаются к нему. Лог прогона: [`docs/operations/RUN_LOG.md`](../../docs/operations/RUN_LOG.md).

Родитель: [`../README.md`](../README.md). Первая таблица: [`docs/iceberg/first-table.md`](../../docs/iceberg/first-table.md).
