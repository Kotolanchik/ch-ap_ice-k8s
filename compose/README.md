# Compose — локальный стек PolyLake

Сервисы: **MinIO** (через образ `pgsty/silo` — S3-совместимый fork после снятия `minio/minio` с Docker Hub), **Redpanda** (брокер Kafka API), **ClickHouse Keeper** (координация реплик), **ClickHouse-01** (+ опционально CH-02).

## Ports

| Service | Host port | Inside | Notes |
|---------|-----------|--------|-------|
| MinIO S3 API | **9000** | 9000 | `MINIO_ENDPOINT` |
| MinIO Console | **9001** | 9001 | Web UI |
| Redpanda Kafka | **9092** | 19092→ext | `KAFKA_BOOTSTRAP` |
| Redpanda Admin | **9644** | 9644 | |
| Pandaproxy | **8082** | 18082 | |
| Schema Registry | **8081** | 18081 | |
| Keeper | **9181** | 9181 | |
| ClickHouse-01 HTTP | **8123** | 8123 | |
| ClickHouse-01 Native | **9002** | 9000 | сдвинут — конфликт с MinIO :9000 |
| ClickHouse-02 HTTP | **8124** | 8123 | profile `ha` |
| ClickHouse-02 Native | **9003** | 9000 | profile `ha` |

## Up / Down

```bash
# из корня репо
cp compose/.env.example compose/.env   # один раз

docker compose -f compose/docker-compose.yml --env-file compose/.env up -d

# со вторым CH-узлом
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d

docker compose -f compose/docker-compose.yml --env-file compose/.env ps
docker compose -f compose/docker-compose.yml --env-file compose/.env down
# + volumes: down -v
```

Или **bootstrap** (первичная инициализация стенда): `.\scripts\bootstrap.ps1` / `./scripts/bootstrap.sh`

## Buckets (minio-init)

- `warehouse` — корневой бакет **Apache Iceberg** (table format — метаданные и snapshot поверх Parquet)
- `clickhouse-backups` — бэкапы CH
- `raw` — сырые выгрузки

## Topics

Создаются скриптом bootstrap (первичная инициализация) — `rpk topic create …` в `scripts/bootstrap.*`.

## Volumes

Named volumes: `minio_data`, `redpanda_data`, `keeper_data`, `ch01_data`, `ch02_data`, logs.

## Credentials (local)

- MinIO: `minioadmin` / `minioadmin`
- ClickHouse `default`: пустой пароль (см. `clickhouse/docker/users.d`)

**Не для продакшена.**
