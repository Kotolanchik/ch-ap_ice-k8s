# ClickHouse Docker configs — PolyLake

XML-конфигурация **ClickHouse Server**, которую Docker Compose монтирует в контейнеры `polylake-ch-01` / `polylake-ch-02`. Это не «второй ClickHouse», а **настройки** к образу `clickhouse/clickhouse-server:24.8`. В `storage.xml` задаётся **hot path** (горячий путь — быстрый локальный том) / **cold path** (холодный путь — tier на отдельном диске/volume); **quota** (квота — лимиты ресурсов за интервал) — в `users.d/`.

---

## Глоссарий

| Термин | Что это |
|--------|---------|
| **config.d/** | Каталог **drop-in** (подключаемые фрагменты — XML подмешиваются к основному `config.xml`). |
| **users.d/** | Drop-in для пользователей, **profiles** (профили — наборы settings по умолчанию), **quotas** (квоты — лимиты ресурсов). |
| **ClickHouse Keeper** | Сервис координации для репликации (замена ZooKeeper в стеке ClickHouse). |
| **macros** | Подстановки `{cluster}`, `{shard}`, `{replica}` в DDL Replicated-таблиц. |
| **remote_servers** | Описание топологии кластера для движка **Distributed**. |
| **storage policy** | Политика дисков/томов (**hot** / **cold path** — горячий и холодный tier данных) для TTL TO VOLUME / TO DISK. |

---

## Что куда монтируется

Из [`compose/docker-compose.yml`](../../compose/docker-compose.yml):

| Путь на хосте | В контейнере | Сервисы |
|---------------|--------------|---------|
| `config.d/keeper.xml`, `remote_servers.xml`, `storage.xml` | `/etc/clickhouse-server/config.d/…` (per-file mounts) | `clickhouse-01`, `clickhouse-02` |
| `macros/ch-01.xml` / `macros/ch-02.xml` | `/etc/clickhouse-server/config.d/macros.xml` | CH-01 / CH-02 соответственно |
| `clickhouse/docker/users.d/` | `/etc/clickhouse-server/users.d/` | то же |

**Keeper** в Compose берёт конфиг из **`compose/keeper/keeper_config.xml`** → контейнер `clickhouse-keeper-01`.  
Файл `clickhouse/docker/keeper/keeper_config.xml` — **образец / запасная копия** для разбора; в текущем compose **не смонтирован**. Имена хостов в образце могут отличаться от `clickhouse-keeper-01` в compose — ориентируйтесь на `compose/keeper/`.

---

## Файлы `config.d/`

| Файл | Назначение | Зачем в PolyLake |
|------|------------|------------------|
| `keeper.xml` | Секция `<zookeeper>`: хост `clickhouse-keeper-01:9181` | Чтобы ReplicatedMergeTree и DDL ON CLUSTER могли говорить с Keeper |
| `macros.xml` | `cluster=polylake`, `shard=01`, `replica=clickhouse-01` | Шаблон для `ReplicatedMergeTree('/clickhouse/tables/{shard}/…', '{replica}')` |
| `remote_servers.xml` | Кластер `polylake`: реплики `clickhouse-01` и `clickhouse-02` на native **9000** (внутри Docker-сети) | Демо Distributed; вторая нода — `--profile ha` |
| `../macros/ch-01.xml` / `ch-02.xml` | Per-node macros (`cluster`/`shard`/`replica`) | Монтируются как `config.d/macros.xml` (не общий каталог — overlay :ro на Desktop ломается) |
| `storage.xml` | Диски `default` + `cold`, policy **`hot_cold`** | Учебный tiered storage под TTL TO VOLUME (SensorGrid); см. `sql/07_ttl_to_disk_volume.sql` |

Замечание по macros: оба контейнера сейчас монтируют **один и тот же** `macros.xml` с `replica=clickhouse-01`. Для настоящей пары реплик на CH-02 нужен отдельный macros (или overlay) с `replica=clickhouse-02` — в v1 это учебный каркас, не production HA.

---

## Файлы `users.d/`

| Файл | Назначение |
|------|------------|
| `default-password.xml` | Пользователь `default`, **пустой пароль**, сеть `::/0`, `access_management=1` (можно CREATE USER/ROLE в SQL `25_*`) |
| `default-user.xml` | Дублирует те же настройки (исторический/запасной drop-in) |

**Security:** пустой пароль и открытая сеть — **только локальная разработка**. Не публикуйте 8123/9002 в интернет.

---

## Типичный workflow

```powershell
# 1. Правка, например storage.xml или keeper.xml
# 2. Recreate, чтобы XML перечитались
docker compose -f compose/docker-compose.yml up -d --force-recreate clickhouse-01

# 3. Health
curl.exe http://127.0.0.1:8123/ping

# 4. Проверка, что drop-in на месте
docker exec polylake-ch-01 ls /etc/clickhouse-server/config.d
docker exec polylake-ch-01 clickhouse-client -q "SELECT * FROM system.macros"
docker exec polylake-ch-01 clickhouse-client -q "SELECT cluster, shard_num, host_name FROM system.clusters WHERE cluster='polylake'"
```

Native порт **на хосте**: **9002** (не 9000 — занят MinIO). Внутри контейнера native по-прежнему 9000.

Вторая нода:

```powershell
docker compose -f compose/docker-compose.yml --profile ha up -d
curl.exe http://127.0.0.1:8124/ping
```

---

## Связь с SQL и docs

- Кластер / репликация: [`../sql/24_distributed_and_replicated.sql`](../sql/24_distributed_and_replicated.sql), [`docs/clickhouse/keeper-and-replication.md`](../../docs/clickhouse/keeper-and-replication.md)
- TTL на volume: [`../sql/07_ttl_to_disk_volume.sql`](../sql/07_ttl_to_disk_volume.sql), [`docs/clickhouse/ttl-complete.md`](../../docs/clickhouse/ttl-complete.md)
- Роли (нужен `access_management`): [`../sql/25_roles_quotas.sql`](../sql/25_roles_quotas.sql)
- Обзор папки: [`../README.md`](../README.md)
