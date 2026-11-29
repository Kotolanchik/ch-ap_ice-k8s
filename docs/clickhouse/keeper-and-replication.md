# ClickHouse Keeper, репликация и шардирование

## Концепция

Распределённый ClickHouse разделяет две оси:

| Ось | Вопрос | Ответ |
|-----|--------|-------|
| **Replication** (репликация — копии одного шарда для отказоустойчивости) | Как не потерять данные узла и читать при падении? | Копии одного шарда (`ReplicatedMergeTree`) |
| **Sharding** (шардирование — горизонтальное деление данных по узлам) | Как масштабировать объём/запись горизонтально? | Несколько шардов + `Distributed` |

Координация реплик (очереди задач, выборы, путь реплики) — **ClickHouse Keeper** (координатор — сервис метаданных репликации, аналог ZooKeeper). Keeper — C++ реализация протокола **Raft** (консенсус — выбор лидера и согласованная запись), рекомендуемая альтернатива ZK.

---

## ClickHouse Keeper

Роли:

- Хранит метаданные репликации (`/clickhouse/tables/...`)
- Координирует merges/mutations между репликами
- Leader election для DDL (в кластерных сценариях)

Кластер Keeper: обычно **3 или 5** узлов (кворум). Для локального PolyLake часто 1 Keeper — только для демо (нет отказоустойчивости кворума).

Конфиг (`keeper_config.xml` / `config.d`):

```xml
<keeper_server>
  <tcp_port>9181</tcp_port>
  <server_id>1</server_id>
  <raft_configuration>
    <server>
      <id>1</id>
      <hostname>clickhouse-keeper</hostname>
      <port>9234</port>
    </server>
  </raft_configuration>
</keeper_server>
```

На сервере CH:

```xml
<zookeeper>
  <node>
    <host>clickhouse-keeper</host>
    <port>9181</port>
  </node>
</zookeeper>
```

Диагностика: `system.zookeeper`, `echo ruok | nc keeper 9181` (4-letter words — по настройке), метрики Keeper.

---

## ReplicatedMergeTree

```sql
CREATE TABLE demo.tp_trips_local ON CLUSTER '{cluster}'
(
    trip_id UUID,
    city_id UInt16,
    ts DateTime,
    fare Decimal(10, 2)
)
ENGINE = ReplicatedMergeTree(
    '/clickhouse/tables/{shard}/demo/tp_trips_local',
    '{replica}'
)
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, trip_id);
```

Макросы `{shard}`, `{replica}`, `{cluster}` задаются в `config.xml` каждого узла.

Поведение:

- INSERT на одну реплику → асинхронная репликация parts на другие
- Mutations (`ALTER UPDATE/DELETE`) тоже через очередь ZK/Keeper
- `SYSTEM SYNC REPLICA` — дождаться догона

**TransitPulse:** `tp_trips_local` реплицируется 2× в каждом шарде для HA дашбордов ETA.

---

## Shard vs Replica (рисунок словами)

```
          Distributed (tp_trips)
                 │
     ┌───────────┼───────────┐
     ▼           ▼           ▼
  Shard1      Shard2      Shard3
  ├ replicaA  ├ …         ├ …
  └ replicaB  └ …         └ …
```

- Запрос к `Distributed` может пойти на все шарды (scatter-gather)
- Внутри шарда читают одну из реплик (load balancing settings)
- Реплика ≠ ускорение скана «в N раз автоматически»; это HA + read capacity

---

## Distributed таблицы

```sql
CREATE TABLE demo.tp_trips AS demo.tp_trips_local
ENGINE = Distributed(
    '{cluster}',
    'demo',
    'tp_trips_local',
    city_id          -- sharding key
);
```

Sharding key:

- хороший: относительно равномерный (`city_id`, `user_id % N` осторожно)
- плохой: константа / всегда один город → hotspot
- `rand()` — равномерно, но нет locality для JOIN/lookup

**MarketPulse:** шардирование по `seller_id` удобно для кабинетных запросов продавца (данные локальны), плохо для глобального top-SKU без шардовых агрегатов.

---

## Кластер в system.clusters

```sql
SELECT cluster, shard_num, replica_num, host_name, errors_count
FROM system.clusters
WHERE cluster = 'polylake';
```

DDL: `ON CLUSTER 'polylake'` распространяет CREATE/ALTER (через DDL worker + Keeper).

---

## Консистентность и лаги

| Тема | Практика |
|------|----------|
| Read-your-writes | INSERT → читать с той же реплики / SYNC |
| Лаг реплики | `system.replicas` (`absolute_delay`, `queue_size`) |
| Soft link parts | не чинить руками ZK без runbook |
| Split brain | кворум Keeper обязателен в проде |

```sql
SELECT
    database, table,
    is_leader,
    total_replicas,
    active_replicas,
    absolute_delay,
    queue_size,
    last_exception
FROM system.replicas;
```

---

## Когда не нужна репликация

Локальный ноутбук / CI: обычный `MergeTree` без Keeper проще.  
PolyLake Compose: часто поднимают Keeper сразу, чтобы SQL-скрипты `Replicated*` тоже гонялись.

---

## Антипаттерны

- 2 узла Keeper (нет стабильного кворума)
- Шард-ключ с перекосом (один `city_id` = 80% поездок)
- Distributed поверх Distributed
- Игнорировать `system.replicas` last_exception неделями
- Ручное копирование parts между нодами «как rsync базы»

---

## Вопросы на собеседовании

- Чем Keeper отличается от ZooKeeper с точки зрения CH?
- Shard vs Replica — в чём разница?
- Зачем путь `/clickhouse/tables/{shard}/...` и `{replica}`?
- Как работает Distributed и sharding key?
- Что показывает `system.replicas`?
- Почему 3 Keeper, а не 2?
- Как выбрать sharding key для MarketPulse заказов?
- Что такое `ON CLUSTER`?
- At-least-once Kafka + две реплики — где ещё возможны дубли?
- Как диагностировать replication lag?

## Связанные документы

- [engines-overview.md](./engines-overview.md) — Distributed
- [system-tables.md](./system-tables.md)
- [monitoring.md](./monitoring.md)
