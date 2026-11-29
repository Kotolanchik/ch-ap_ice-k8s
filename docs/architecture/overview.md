# Обзор архитектуры (architecture overview) — PolyLake

**End-to-end** (сквозной путь) локальная архитектура (v1): генераторы → **streaming** (потоковая доставка) / **object storage** (объектное хранилище) → **lakehouse** (озёрный склад — таблицы на object storage + catalog) + **OLAP** (аналитика).

## Что такое PolyLake (кратко)

**PolyLake** — зонтичное имя учебной платформы этого репозитория (не отдельный продукт). Идентификаторы: контейнеры `polylake-…`, namespace `polylake`, chart `k8s/helm/polylake/`. Развёрнуто: [`START_HERE.md`](../../START_HERE.md#что-такое-polylake).

## Сначала прочитай архитектуру (mental models)

Перед детальными статьями в `docs/clickhouse/`, `docs/iceberg/`, `docs/kubernetes/` — три праймера «как устроено в голове»:

| Технология | Праймер | О чём |
|------------|---------|--------|
| **ClickHouse** | [`clickhouse-internals.md`](./clickhouse-internals.md) | колоночность, parts / merges, ORDER BY, батч INSERT, что ускоряет запросы |
| **Apache Iceberg** | [`iceberg-internals.md`](./iceberg-internals.md) | immutable files, snapshots / manifests, ACID, CoW/MoR, maintenance |
| **Kubernetes** | [`kubernetes-internals.md`](./kubernetes-internals.md) | с нуля: Pod / Deployment / Service / Ingress / StatefulSet / PVC, reconciliation |

Глубже по физике: [`docs/clickhouse/architecture.md`](../clickhouse/architecture.md), [`docs/iceberg/architecture.md`](../iceberg/architecture.md). Темы K8s: [`docs/kubernetes/README.md`](../kubernetes/README.md).

## Diagram

```mermaid
flowchart TB
  subgraph Producers
    GEN["Python generators\nTransitPulse / MarketPulse / SensorGrid"]
    SEEDS["data/seeds\n(offline samples)"]
  end

  subgraph Streaming["Streaming — Redpanda"]
    RP["Redpanda :9092\nKafka API"]
    T1["transitpulse.*"]
    T2["marketpulse.*"]
    T3["sensorgrid.*"]
    RP --> T1 & T2 & T3
  end

  subgraph Object["Object Storage — MinIO"]
    RAW["bucket: raw"]
    WH["bucket: warehouse\n(Iceberg)"]
    BAK["bucket: clickhouse-backups"]
  end

  subgraph Lake["Lakehouse — Iceberg"]
    ICE["Iceberg tables\n(phase 2 writers)"]
  end

  subgraph OLAP["OLAP — ClickHouse"]
    KEEPER["clickhouse-keeper-01"]
    CH1["clickhouse-01 :8123"]
    CH2["clickhouse-02 :8124"]
    KEEPER --- CH1
    KEEPER --- CH2
  end

  GEN --> RP
  GEN --> RAW
  SEEDS -.-> CH1
  T1 & T2 & T3 --> CH1
  T1 & T2 & T3 --> RAW
  RAW --> ICE
  WH --> ICE
  ICE -.->|"table function / external"| CH1
  CH1 --> BAK
  CH2 --> BAK
```

## Layers

| Layer | Role in PolyLake |
|-------|------------------|
| **Producers** | Синтетика + seed (начальное наполнение данными) для демо |
| **Streaming** | Развязка продюсеров; replay; несколько потребителей |
| **Object storage** | Сырьё, Iceberg **warehouse** (склад данных — бакет/префикс), бэкапы |
| **Lakehouse** | Открытый табличный формат, **time travel** (чтение на момент в прошлом), пакетная аналитика |
| **OLAP** | **serving** (отдача данных потребителям) с низкой задержкой, MV, TTL, словари |

## Network (Compose)

Все сервисы в одной Docker-сети `polylake`. Клиенты с хоста ходят на published ports (см. `compose/README.md`).

## Phase progression

1. Compose healthy (MinIO, Redpanda, CH)
2. Iceberg writers → `warehouse`
3. Domain DDL + MV/TTL in CH
4. kind / K8s port of the same topology
5. Optional cloud (not Yandex Cloud in v1)

See also: [clickhouse-internals.md](clickhouse-internals.md) · [iceberg-internals.md](iceberg-internals.md) · [kubernetes-internals.md](kubernetes-internals.md) · [data-flow.md](data-flow.md) · [local-vs-cloud.md](local-vs-cloud.md)
