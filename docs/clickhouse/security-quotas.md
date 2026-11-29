# Безопасность: roles, profiles, quotas, limits, row policies

## Концепция

Модель доступа ClickHouse наследует идеи **RBAC** (Role-Based Access Control, ролевой контроль доступа): **пользователи** получают **роли**, роли — **гранты** на объекты; **профили** (profiles) задают **settings** по умолчанию; **квоты** (quotas) ограничивают потребление ресурсов; **политики строк** (row policies) фильтруют строки независимо от запроса.

На PolyLake три продукта делят кластер — изоляция через БД/роли обязательна.

Runnable: [`25_roles_quotas.sql`](../../clickhouse/sql/25_roles_quotas.sql)  
Базовые settings: [settings-and-profiles.md](./settings-and-profiles.md)

**Примечание:** часть DDL на SQL-пользователей требует `ACCESS MANAGEMENT`; на локальном стенде используйте `default` или включите настройку в `users.xml`.

---

## Иерархия объектов

```
User
 ├── Roles (GRANT role TO user)
 ├── Profile (settings defaults)
 └── Quota (limits, intervals)

Role
 ├── GRANT SELECT/INSERT/… ON db.table
 ├── GRANT CREATE …
 └── Row policies (via table)
```

Пользователь **SQL** (`CREATE USER`) в отличие от legacy записи только в XML.

---

## Roles (роли)

Примеры ролей PolyLake:

| Роль | Назначение |
|------|------------|
| `transitpulse_ro` | SELECT витрин TransitPulse |
| `marketpulse_analyst` | SELECT + dictionary |
| `sensorgrid_ingest` | INSERT в staging |
| `ops_admin` | system tables, BACKUP |

```sql
CREATE ROLE IF NOT EXISTS transitpulse_ro;
GRANT SELECT ON polylake.tp_* TO transitpulse_ro;
```

Проверка: `SHOW GRANTS FOR transitpulse_ro`.

**TransitPulse BI** не должен видеть таблицы MarketPulse PII (personally identifiable information, персональные данные) — разные роли и row policies.

---

## Profiles (профили)

**Profile** (профиль — набор query settings по умолчанию для пользователя):

```sql
CREATE SETTINGS PROFILE marketpulse_safe
SETTINGS
    max_memory_usage = '8G',
    max_execution_time = 120,
    readonly = 1;
```

Назначение:

```sql
CREATE USER analyst IDENTIFIED BY '…' SETTINGS PROFILE marketpulse_safe;
```

Или `ALTER USER … SETTINGS PROFILE …`.

См. список важных settings в [settings-and-profiles.md](./settings-and-profiles.md): `max_rows_to_read`, `join_algorithm`, `async_insert`.

---

## Quotas (квоты)

**quota** (квота — лимиты потребления за интервал времени) ограничивает: queries, errors, result rows/bytes, read/write rows/bytes.

```sql
CREATE QUOTA IF NOT EXISTS sensorgrid_burst
KEYED BY user_name
FOR INTERVAL 1 hour MAX queries = 10000, result_rows = 0, written_bytes = '10G'
TO sensorgrid_ingest;
```

| Метрика | Смысл |
|---------|--------|
| `queries` | число запросов |
| `query_selects` / `query_inserts` | раздельно |
| `result_rows` / `result_bytes` | объём отданных клиенту |
| `read_rows` / `read_bytes` | scan |
| `written_bytes` | INSERT |
| `failed_sequential_authentications` | brute-force |

Квота может быть **keyed** по `user_name`, `client_key`, `ip_address`.

**SensorGrid ingest:** лимит written_bytes за час на сервисный аккаунт — защита от зацикленного агента.

---

## Limits (ограничения доступа)

Помимо квот:

- `GRANT … WITH GRANT OPTION` — делегирование
- `DENY` — явный запрет
- `REVOKE` — отзыв
- Настройка `readonly` в профиле — блок INSERT/DDL
- `allow_ddl`, `allow_introspection` — тонкая настройка

Для приложений: отдельные пользователи, минимальные grants, без `default` на проде.

---

## Row policies (политики строк)

**Row policy** (политика строк — предикат фильтрации, навешиваемый на SELECT для роли):

```sql
CREATE ROW POLICY IF NOT EXISTS mp_seller_isolation
ON polylake.mp_orders
FOR SELECT
USING seller_id = getSetting('custom_seller_id')
TO marketpulse_seller_role;
```

Клиент передаёт `custom_seller_id` через session setting (или фиксированная роль на seller).

**MarketPulse:** мультитенант — каждый продавец видит только свои `order_id`. Без row policy ошибка модели — BI видит весь маркетплейс.

Ограничения:

- не замена шифрования
- сложные policy на join — следить за performance

---

## Секреты и сеть

- TLS для `clickhouse-client` / HTTP
- Пароли: `sha256_password`, LDAP, cert (зависит от деплоя)
- `networks` в XML — CIDR whitelist
- Не хранить ключи MinIO в публичных MV

---

## Аудит

`system.query_log` с `user`, `roles`, `read_rows`, `ProfileEvents`. Для compliance MarketPulse экспортируют логи в SIEM.

---

## Матрица для собеседования

| Механизм | Что ограничивает |
|----------|------------------|
| GRANT | объекты и операции |
| Profile | settings запросов |
| Quota | ресурсы во времени |
| Row policy | видимые строки |
| readonly profile | запись/DDL |

---

## Вопросы на собеседовании

1. Разница profile и quota?
2. Как изолировать seller_id в MarketPulse?
3. Может ли row policy заменить WHERE в приложении — частично, defense in depth?
4. keyed quota — пример ключа?
5. Зачем отдельный ingest user для SensorGrid?
6. readonly=2 — что даёт?
7. Кто может `CREATE ROW POLICY`?
8. Как проверить текущие grants?
9. Риск общего пользователя BI?
10. Связь quotas и `max_memory_usage`?

## Связанные документы

- [settings-and-profiles.md](./settings-and-profiles.md)
- [monitoring.md](./monitoring.md)
- [backups.md](./backups.md)