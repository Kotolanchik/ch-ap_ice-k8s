# TTL → cold volume (tiered storage)

Как в PolyLake устроен **TTL** (Time To Live — срок жизни данных) с переносом parts на **cold volume** (холодный том — отдельный диск/путь дешевле hot).

## Конфиг

Файл [`clickhouse/docker/config.d/storage.xml`](../../clickhouse/docker/config.d/storage.xml):

| Элемент | Значение |
|---------|----------|
| Диск `default` | hot path (горячий путь — основной `/var/lib/clickhouse/`) |
| Диск `cold` | `/var/lib/clickhouse/cold/` |
| Policy `hot_cold` | volumes `hot` → `cold`; `move_factor_max_part_size=0` (только TTL) |
| Policy `tiered` | тот же layout (alias для SQL/доков) |

Compose монтирует XML в `polylake-ch-01` / `ch-02`. После правки:

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env up -d --force-recreate clickhouse-01
docker exec polylake-ch-01 clickhouse-client -q "SELECT name, path FROM system.disks"
docker exec polylake-ch-01 clickhouse-client -q "SELECT policy_name, volume_name, disks FROM system.storage_policies"
```

## Runnable SQL

| Файл | Что делает |
|------|------------|
| [`clickhouse/sql/07_ttl_to_disk_volume.sql`](../../clickhouse/sql/07_ttl_to_disk_volume.sql) | Короткая таблица + `TTL … TO VOLUME 'cold'` + `system.parts` |
| [`clickhouse/sql/30_ttl_to_cold_volume.sql`](../../clickhouse/sql/30_ttl_to_cold_volume.sql) | Вставка aged/fresh, `MATERIALIZE TTL`, сводка hot vs cold |

```powershell
Get-Content clickhouse\sql\30_ttl_to_cold_volume.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

Ожидание: у aged parts в `system.parts` колонка `disk_name = 'cold'`, у свежих — `default`.

## Практика для интервью

1. TTL move срабатывает на **part**, не на отдельную строку «мгновенно» — поэтому `PARTITION BY toYYYYMMDD(ts)` в демо отделяет hot/cold.
2. Форсирование: `ALTER … MATERIALIZE TTL` (+ на лабе `OPTIMIZE … FINAL`).
3. Смотреть: `system.parts` (`disk_name`), `system.ttl_log`, `system.part_log`.
4. Policy без auto-move по размеру (`move_factor_max_part_size=0`) — перенос только по TTL.

См. также: [`ttl-complete.md`](ttl-complete.md), ops cheat sheet в [`docs/operations/day-to-day.md`](../operations/day-to-day.md).
