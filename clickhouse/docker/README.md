# ClickHouse Docker configs — PolyLake

Монтируются в контейнеры `clickhouse-01` / `clickhouse-02`:

| Host path | Container |
|-----------|-----------|
| `clickhouse/docker/config.d/` | `/etc/clickhouse-server/config.d/` |
| `clickhouse/docker/users.d/` | `/etc/clickhouse-server/users.d/` |

Keeper config живёт отдельно: `compose/keeper/keeper_config.xml`.

## Files

- **`config.d/keeper.xml`** — ZooKeeper/Keeper nodes + `remote_servers` cluster `polylake` + macros
- **`users.d/default-password.xml`** — empty password for `default` (local only)

## Tips

1. После правок XML: `docker compose … up -d --force-recreate clickhouse-01`
2. Проверка: `curl http://127.0.0.1:8123/ping` → `Ok.`
3. Query: `curl 'http://127.0.0.1:8123/?query=SELECT%201'`
4. Native port на хосте: **9002** (не 9000 — занят MinIO)

## Security

Пустой пароль и `ip::/0` — **только для локальной разработки**. Не публикуйте эти порты в интернет.
