# ClickHouse — PolyLake

OLAP-слой PolyLake: конфиги Docker, runnable SQL-демо и бенчмарки для подготовки к собеседованиям.

Приоритет проекта: **ClickHouse ≫ Iceberg ≫ Kubernetes**. Здесь — основной «экзаменационный» материал по движкам, TTL, MV, словарям и Kafka-пайплайну.

---

## Структура

```
clickhouse/
├── docker/          # XML-конфиги серверов (монтируются в Compose)
│   ├── config.d/    # Keeper, macros, remote_servers, storage
│   ├── users.d/     # default user / пустой пароль (только local)
│   ├── keeper/      # keeper_config.xml
│   └── README.md
├── sql/             # 01–15: DDL/DML-демо по темам
└── benchmarks/      # B01–B03: сравнение движков / MV / TTL
```

| Путь | Зачем |
|------|--------|
| `docker/` | Configs для `clickhouse-01` / `clickhouse-02` в Compose |
| `sql/` | Пошаговые демо: MergeTree-семейство, TTL, projections, dicts, Kafka |
| `benchmarks/` | Сравнение паттернов с привязкой к доменам |

---

## SQL (`sql/`)

| Файл | Тема | Домен |
|------|------|-------|
| `01_mergetree_basics.sql` | MergeTree, PARTITION/ORDER BY | TransitPulse |
| `02_replacing_mergetree.sql` | ReplacingMergeTree + FINAL | MarketPulse |
| `03_aggregating_mergetree_mv.sql` | AMT + State/Merge + MV | — |
| `04`–`09_ttl_*.sql` | DELETE / WHERE / GROUP BY / DISK / RECOMPRESS / column | SensorGrid |
| `10_projections.sql` | Projections | TransitPulse |
| `11_dictionaries.sql` | Dictionaries (SKU) | MarketPulse |
| `12_kafka_pipeline.sql` | Kafka Engine + MV | TransitPulse |
| `13_system_tables_playbook.sql` | parts / merges / query_log | ops |
| `14_collapsing_mergetree.sql` | CollapsingMergeTree | TransitPulse |
| `15_summing_mergetree.sql` | SummingMergeTree | MarketPulse |

---

## Как запускать

Compose должен быть поднят (`scripts/bootstrap.*`). HTTP `:8123`, native на хосте **`:9002`** (не 9000 — MinIO).

```powershell
# SQL-демо
docker exec -i polylake-clickhouse clickhouse-client --multiquery < clickhouse\sql\01_mergetree_basics.sql

# Или через HTTP
curl 'http://localhost:8123/' --data-binary @clickhouse/sql/01_mergetree_basics.sql

# Бенчмарк
curl 'http://localhost:8123/' --data-binary @clickhouse/benchmarks/b01_mergetree_vs_replacing.sql
```

Конфиги Docker: после правок XML — recreate контейнера. Детали: [`docker/README.md`](docker/README.md).

---

## Домены

| Домен | Типичные паттерны в CH |
|-------|------------------------|
| **TransitPulse** | Kafka → MV → MergeTree; Collapsing статусов; projections |
| **MarketPulse** | Dictionaries (SKU); ReplacingMergeTree; SummingMergeTree |
| **SensorGrid** | TTL hot/cold; AggregatingMergeTree; arrays |

---

## Документация

- Индекс тем: [`docs/clickhouse/README.md`](../docs/clickhouse/README.md)
- Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md)
- Чеклист: [`docs/INTERVIEW_CHECKLIST.md`](../docs/INTERVIEW_CHECKLIST.md)
- Iceberg-чтение из CH: [`docs/clickhouse/iceberg-read.md`](../docs/clickhouse/iceberg-read.md)
- Compose: [`compose/README.md`](../compose/README.md)
