# Interview Checklist — PolyLake / ClickHouse / Iceberg / K8s

Чеклист для подготовки к собеседованиям. Отмечай по мере уверенности.  
Ссылки — официальная документация + материалы проекта.

---

## ClickHouse — TTL

- [ ] **TTL DELETE** — удаление строк (`clickhouse/sql/04_ttl_delete.sql`)
- [ ] **TTL WHERE** — условный delete (`05_ttl_where.sql`)
- [ ] **TTL GROUP BY … SET** — rollup старых данных (`06_ttl_group_by_set.sql`)
- [ ] **TTL TO DISK / TO VOLUME** — hot → cold (`07_ttl_to_disk_volume.sql`)
- [ ] **TTL RECOMPRESS** — сильнее codec на старых parts (`08_ttl_recompress.sql`)
- [ ] **Column TTL** — PII/тяжёлые поля раньше строк (`09_ttl_column.sql`)
- [ ] **MATERIALIZE TTL** / merges — когда реально применяется
- [ ] Связь с **SensorGrid**: hot telemetry vs cold archive

Docs: [`clickhouse/ttl-complete.md`](clickhouse/ttl-complete.md) · Domain: [`domains/sensorgrid.md`](domains/sensorgrid.md)

---

## MergeTree family

- [ ] **MergeTree** — базовый движок, ORDER BY, PARTITION BY
- [ ] **ReplacingMergeTree** — дедуп по версии / `ver`
- [ ] **AggregatingMergeTree** — `-State` комбинаторы
- [ ] **SummingMergeTree** — автосуммы по ORDER BY keys
- [ ] **CollapsingMergeTree** / **VersionedCollapsingMergeTree** — sign-колонка
- [ ] **Replicated*** варианты + ZooKeeper/Keeper
- [ ] **SharedMergeTree** (Cloud) vs self-hosted Replicated

Docs: [MergeTree family](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family) · [Keeper](https://clickhouse.com/docs/en/guides/sre/keeper/clickhouse-keeper)

PolyLake local: `clickhouse-01` + `clickhouse-02` + `clickhouse-keeper-01` — см. `compose/`.

---

## Materialized Views (MV)

- [ ] **REFRESH** vs **triggered (TO table)** MV
- [ ] MV как insert trigger (populating target)
- [ ] Идемпотентность / exactly-once ограничения
- [ ] Cascading MV и стоимость
- [ ] MV + AggregatingMergeTree паттерн

Docs: [Materialized Views](https://clickhouse.com/docs/en/materialized-view) · Domains: TransitPulse aggregations, MarketPulse daily GMV

---

## Projections

- [ ] Что такое **projection** vs отдельная таблица
- [ ] `PROJECTION` + `MATERIALIZE PROJECTION`
- [ ] Когда projection лучше, чем MV
- [ ] Ограничения (ALTER, mutations)

Docs: [Projections](https://clickhouse.com/docs/en/sql-reference/statements/alter/projection)

---

## Dictionaries

- [ ] Источники: CH table, HTTP, file, **external**
- [ ] LAYOUT: HASHED, COMPLEX_KEY_HASHED, RANGE_HASHED, CACHE
- [ ] `dictGet` / `dictGetOrDefault`
- [ ] MarketPulse: sellers, SKUs, currencies

Docs: [Dictionaries](https://clickhouse.com/docs/en/sql-reference/dictionaries) · [`domains/marketpulse.md`](domains/marketpulse.md)

---

## Iceberg

- [ ] Table format: metadata.json, manifests, data files
- [ ] Snapshot isolation / time travel
- [ ] Partition evolution, schema evolution
- [ ] Catalogs: REST, Hive, Glue, Nessie (локально — REST/file на MinIO)
- [ ] Writers: Spark, Flink, pyiceberg
- [ ] CH ↔ Iceberg: `Iceberg` table function / engine (версия CH)
- [ ] Compaction & orphan file cleanup

Docs: [Apache Iceberg](https://iceberg.apache.org/docs/latest/) · Architecture: [`architecture/data-flow.md`](architecture/data-flow.md)

---

## Streaming (Redpanda / Kafka)

- [ ] Topics, partitions, consumer groups
- [ ] Kafka protocol vs Redpanda (без ZK)
- [ ] CH Kafka engine / ClickPipes / external consumers
- [ ] At-least-once → идемпотентные inserts

Docs: [Redpanda](https://docs.redpanda.com/) · [CH Kafka](https://clickhouse.com/docs/en/engines/table-engines/integrations/kafka)

---

## Kubernetes topics (Phase 4)

- [ ] Pod / Deployment / StatefulSet
- [ ] Service, Ingress, ConfigMap, Secret
- [ ] PVC / StorageClass для CH и MinIO
- [ ] kind vs k3s vs managed
- [ ] Probes: liveness / readiness
- [ ] Resource requests/limits; QoS
- [ ] Operators (ClickHouse Operator, MinIO Operator) — обзорно

Docs: [Kubernetes Concepts](https://kubernetes.io/docs/concepts/) · Project: phase 4 in root `README.md`

---

## Architecture talking points

- [ ] Почему **local-first**, без Yandex Cloud в v1 — [`architecture/local-vs-cloud.md`](architecture/local-vs-cloud.md)
- [ ] E2E диаграмма — [`architecture/overview.md`](architecture/overview.md)
- [ ] Три домена и разные паттерны хранения — [`domains/README.md`](domains/README.md)
- [ ] Hot/cold path SensorGrid vs transactional MarketPulse

---

## Mini practice (сделай руками)

- [ ] Поднять `compose` и пройти `scripts/smoke.*`
- [ ] Сгенерировать данные и показать JSON schema события
- [ ] Объяснить PARTITION BY + ORDER BY на примере trips
- [ ] Нарисовать TTL hot→cold для telemetry
- [ ] Сравнить Iceberg snapshot vs CH mutation

---

## Quick links

| Topic | Link |
|-------|------|
| Project map | [PROJECT_MAP.md](PROJECT_MAP.md) |
| Architecture | [architecture/overview.md](architecture/overview.md) |
| TransitPulse | [domains/transitpulse.md](domains/transitpulse.md) |
| MarketPulse | [domains/marketpulse.md](domains/marketpulse.md) |
| SensorGrid | [domains/sensorgrid.md](domains/sensorgrid.md) |
| CH docs | https://clickhouse.com/docs |
| Iceberg docs | https://iceberg.apache.org/ |
