# Settings и профили пользователей

## Концепция

Поведение ClickHouse сильно зависит от **settings** (настройки запроса и сервера) уровня сессии/запроса/профиля пользователя. На проде их разносят через `users.xml` / `users.d` и **profiles** (профили — defaults settings), **roles** (роли RBAC), **quota** (квота — лимиты запросов/ресурсов за интервал), **projection** (проекция — альтернативная раскладка внутри MergeTree) через settings вроде `optimize_use_projections`, а не крутят руками в BI.

Два кластера настроек в голове:

1. **Server settings** (`config.xml`) — кэши, фоновые пулы, listen, paths  
2. **Query settings** — `max_memory_usage`, `max_threads`, `join_algorithm`, insert-поведение

---

## Важные settings для SELECT

| Setting | Смысл |
|---------|-------|
| `max_memory_usage` | лимит RAM на запрос |
| `max_bytes_before_external_group_by` | spill GROUP BY на диск |
| `max_bytes_before_external_sort` | spill сортировки |
| `max_threads` | параллелизм |
| `max_execution_time` | таймаут |
| `readonly` | 0/1/2 |
| `join_algorithm` | см. joins-and-arrays |
| `use_uncompressed_cache` | кэш разжатых блоков |
| `max_rows_to_read` / `max_bytes_to_read` | предохранитель |
| `force_primary_key` / `force_index_by_date` | учебные/жёсткие политики |
| `optimize_use_projections` | использование проекций |
| `final` | глобально FINAL (обычно не надо) |

```sql
SELECT …
FROM demo.tp_trips
SETTINGS
    max_memory_usage = '4G',
    max_execution_time = 60,
    max_threads = 8;
```

**TransitPulse BI-роль:** жёсткие `max_memory_usage` и `max_execution_time`, чтобы ad-hoc не уронил узел.

---

## Важные settings для INSERT

| Setting | Смысл |
|---------|-------|
| `async_insert` | сервер батчит мелкие вставки |
| `wait_for_async_insert` | ждать flush или нет |
| `async_insert_max_data_size` | порог батча |
| `max_insert_block_size` | размер блока |
| `min_insert_block_size_rows/bytes` | слияние мелких |
| `insert_deduplicate` | дедуп блоков (Replicated*) |
| `insert_quorum` | ждать N реплик |
| `input_format_skip_unknown_fields` | JSON лишние поля |
| `max_partitions_per_insert_block` | защита от partition storm |

**SensorGrid агенты:** много мелких HTTP insert → `async_insert=1` + разумный wait.  
**MarketPulse batch ETL:** большие блоки, async не обязателен.

```sql
INSERT INTO demo.sg_telemetry VALUES (…)
SETTINGS async_insert = 1, wait_for_async_insert = 0;
```

Риск `wait_for_async_insert=0`: клиент получил OK, данные ещё в буфере — при краше возможна потеря (аналогично идее Buffer engine).

---

## Профили в users.xml

Пример `users.d/polylake.xml`:

```xml
<clickhouse>
  <profiles>
    <readonly_analyst>
      <readonly>1</readonly>
      <max_memory_usage>3000000000</max_memory_usage>
      <max_execution_time>120</max_execution_time>
      <max_rows_to_read>1000000000</max_rows_to_read>
    </readonly_analyst>
    <ingest>
      <async_insert>1</async_insert>
      <max_insert_block_size>1048576</max_insert_block_size>
      <max_partitions_per_insert_block>100</max_partitions_per_insert_block>
    </ingest>
    <default>
      <max_memory_usage>10000000000</max_memory_usage>
    </default>
  </profiles>

  <users>
    <tp_reader>
      <password_sha256_hex>...</password_sha256_hex>
      <profile>readonly_analyst</profile>
      <quota>default</quota>
      <networks><ip>::/0</ip></networks>
    </tp_reader>
    <sg_ingest>
      <password>...</password>
      <profile>ingest</profile>
      <quota>default</quota>
    </sg_ingest>
  </users>

  <quotas>
    <default>
      <interval>
        <duration>3600</duration>
        <queries>10000</queries>
        <read_rows>10000000000</read_rows>
        <errors>100</errors>
      </interval>
    </default>
  </quotas>
</clickhouse>
```

Роли (**RBAC** (ролевой контроль доступа)) в современных CH: `CREATE ROLE`, `GRANT SELECT ON demo.* TO role_analyst`.

---

## Settings для merges / TTL (таблица)

Часто как `SETTINGS` у `CREATE TABLE`:

- `index_granularity`
- `merge_with_ttl_timeout`
- `ttl_only_drop_parts`
- `storage_policy`
- `min_bytes_for_wide_part`

Серверные пулы: `background_pool_size`, `background_merges_mutations_concurrency_ratio`.

---

## Как смотреть текущие значения

```sql
SELECT name, value, changed
FROM system.settings
WHERE name LIKE '%async_insert%'
   OR name LIKE '%memory%'
ORDER BY name;

SELECT * FROM system.settings_profile_elements LIMIT 50;
SELECT * FROM system.users;
SELECT * FROM system.roles;
```

Изменить на сессию: `SET max_threads = 4;`  
На запрос: `SETTINGS …` в конце SQL.  
Постоянно для пользователя — профиль.

---

## Практические профили PolyLake

| Кто | Профиль | Акцент |
|-----|---------|--------|
| Grafana TransitPulse | readonly_analyst | лимиты CPU/RAM/time |
| Kafka MV / default | default/ingest | стабильный insert |
| Data scientist ad-hoc | sandbox | low quotas, отдельный user |
| ETL MarketPulse | etl | высокий memory, длинный timeout |

---

## Антипаттерны

- Один `default` без лимитов для всех BI-пользователей
- `async_insert` + ожидание строгой durability без понимания семантики
- `max_rows_to_read` слишком низкий → ломает легитимные дашборды
- Секреты паролей plaintext в git (hash / secret mount в K8s)

---

## Вопросы на собеседовании

- Где задать лимит памяти на пользователя?
- Чем settings запроса отличаются от server config?
- Как работают async inserts?
- Зачем quotas?
- Какие settings критичны для INSERT мелких батчей IoT?
- Как запретить DDL аналитику?
- Что такое readonly=2?
- Как отладить «какой setting сейчас активен»?
- insert_quorum — когда включать?
- Как защититься от partition storm при insert?

## Связанные документы

- [joins-and-arrays.md](./joins-and-arrays.md)
- [monitoring.md](./monitoring.md)
- [kafka-engine.md](./kafka-engine.md)
