# Каталог Trino (trino catalog — конфиг connector в кластере)

**Trino** — распределённый SQL-движок для интерактивных запросов к разным источникам. В PolyLake — типичный **reader** (читатель lake без тяжёлого ETL-job) поверх тех же таблиц Iceberg, что пишет Spark.

---

## Что в папке

| Путь | Назначение |
|------|------------|
| `catalog/iceberg.properties` | Пример файла каталога для Trino 435+: connector Iceberg, **REST catalog**, native S3 → MinIO, Parquet + ZSTD |

Поместите (или смонтируйте) в `etc/catalog/iceberg.properties` контейнера/пода Trino. Имена ключей сверяйте с docs вашей версии Trino.

---

## Важные свойства (смысл)

| Ключ | Смысл |
|------|--------|
| `connector.name=iceberg` | Включить Iceberg connector |
| `iceberg.catalog.type=rest` | Тот же REST, что у Spark |
| `iceberg.rest-catalog.uri` | В примере Docker DNS `http://iceberg-rest:8181` |
| `fs.native-s3.enabled` + `s3.endpoint` | Доступ к MinIO (`path-style-access=true`) |
| `iceberg.file-format=PARQUET` | Согласовано с DDL `01`–`03` |

Учётки MinIO в файле — **демо** (`minioadmin`); для shared env вынесите в Secret.

---

## Статус

Сервис Trino в Compose: `polylake-trino` (`trinodb/trino:435`, host `:8080`). Каталог монтируется из этой папки (`etc/trino/catalog`).  
Проверка: `docker exec polylake-trino trino --execute "SHOW CATALOGS"`.

Когда Spark vs когда Trino: [`../README.md`](../README.md). Теория: [`docs/iceberg/trino-integration.md`](../../docs/iceberg/trino-integration.md).
