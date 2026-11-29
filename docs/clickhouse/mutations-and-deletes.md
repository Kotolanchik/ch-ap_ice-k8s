# Мутации и удаление данных

## Концепция

ClickHouse — append-friendly OLAP: «править строку» физически означает переписать часть данных. На собеседовании сравнивают четыре подхода:

1. **ALTER TABLE … UPDATE/DELETE** (тяжёлая **mutation** (мутация — асинхронная перезапись parts))
2. **Lightweight DELETE** (лёгкое удаление, маркировка без немедленной перезаписи)
3. **Логическое удаление** через движок (`ReplacingMergeTree`, `CollapsingMergeTree`, `is_deleted`)
4. **TTL DELETE** — фоновое удаление по возрасту/условию

Выбор зависит от **частоты**, **согласованности чтения** и **допустимой задержки**.

Runnable: [`20_mutations_lightweight_delete.sql`](../../clickhouse/sql/20_mutations_lightweight_delete.sql), TTL: `04`–`09`, Replacing: `02`

---

## ALTER UPDATE / DELETE (мутации)

**Mutation** (мутация — асинхронная перезапись parts с трансформацией строк). Очередь: `system.mutations`.

```sql
ALTER TABLE polylake.mp_orders
UPDATE status = 'refunded'
WHERE order_id = 12345;

ALTER TABLE polylake.mp_orders
DELETE WHERE created_at < '2024-01-01';
```

| Плюс | Минус |
|------|--------|
| Семантика «как в SQL» | Долго на больших таблицах |
| Не нужен протокол Sign | Конкурирует с merges, рост нагрузки |
| | До завершения строки видны в старых parts |

**MarketPulse:** разовая GDPR-очистка старого месяца — ок. Массовые обновления статусов каждую секунду — нет.

Мониторинг:

```sql
SELECT * FROM system.mutations
WHERE database = 'polylake' AND is_done = 0;
```

`KILL MUTATION` — остановить (осторожно на проде).

---

## Lightweight DELETE

**Lightweight DELETE** (лёгкое удаление — пометка строк без немедленной полной перезаписи) — `DELETE FROM table WHERE …` помечает строки как удалённые (версии ClickHouse 23+), без полной мутации-перезаписи сразу; физическое выталкивание происходит на последующих merges/оптимизациях.

```sql
DELETE FROM polylake.sg_debug WHERE device_id = 0;
```

| Плюс | Минус |
|------|--------|
| Быстрее стартовать, чем ALTER DELETE | Удалённые могут участвовать в агрегатах без `apply_deleted` |
| Удобно для ops | Поведение тонкое; версия сервера важна |

Настройки чтения: `apply_deleted` (учитывать ли помеченные строки в SELECT).

**SensorGrid:** удаление тестовых устройств на staging. На проде — редкие события, не основной путь.

---

## ReplacingMergeTree и is_deleted

Паттерн **soft delete** без мутаций: колонка `is_deleted UInt8` + `ReplacingMergeTree(version)` или `ReplacingMergeTree(is_deleted)`.

```sql
CREATE TABLE polylake.mp_catalog
(
    sku_id UInt64,
    title String,
    is_deleted UInt8,
    version DateTime
)
ENGINE = ReplacingMergeTree(version)
ORDER BY sku_id;
```

Вставка «удаления» — новая строка с тем же `sku_id`, `is_deleted=1`, большим `version`. При merge остаётся последняя версия.

| Плюс | Минус |
|------|--------|
| Только INSERT, любимый CH путь | Дубли до merge; нужен FINAL/argMax |
| Eventual consistency | Чтение «текущего каталога» сложнее |

**MarketPulse:** SKU снят с продажи — insert tombstone, не ALTER DELETE.

Сравнение с **CollapsingMergeTree**: там пары `Sign ±1`, не версия Replacing.

---

## TTL DELETE (время жизни строк)

**TTL** (Time To Live, время жизни) удаляет/перемещает строки на merge по выражению времени или условию.

```sql
TTL started_at + INTERVAL 90 DAY DELETE
```

Срабатывает **во время merge**, не мгновенно после timestamp. См. [ttl-complete.md](./ttl-complete.md).

**TransitPulse:** retention сырых GPS 90 дней.  
**SensorGrid:** удаление debug-меток `WHERE alert_code = 'test'`.

---

## Матрица выбора

| Сценарий | Подход |
|----------|--------|
| Редкая массовая чистка по условию | ALTER DELETE или DROP PARTITION |
| Корректировка одной строки раз в день | Replacing / VersionedCollapsing |
| Поток CDC upsert/delete | Replacing + version или Collapsing |
| Retention по времени | TTL DELETE |
| Срочно убрать строки из UI staging | Lightweight DELETE |
| Частые мелкие правки | **не** mutations → пересмотреть модель |

---

## Взаимодействие с бэкапами

Мутации и lightweight delete меняют parts асинхронно. **BACKUP** снимает consistent **snapshot** (снимок — согласованное состояние parts на момент бэкапа); restore может вернуть состояние «до» завершения mutation. См. [backups.md](./backups.md).

---

## Вопросы на собеседовании

1. Почему ALTER UPDATE — не instant update как в PostgreSQL?
2. Где смотреть прогресс mutation?
3. Lightweight delete vs ALTER DELETE?
4. Как ReplacingMergeTree моделирует delete?
5. Когда TTL DELETE предпочтительнее partition DROP?
6. Видны ли удалённые строки до завершения mutation?
7. Конфликт mutations и merges?
8. GDPR: удалить пользователя в MarketPulse — какой план?
9. `FINAL` после Replacing для «живого» каталога — trade-off?
10. Можно ли совместить TTL и lightweight delete?

## Связанные документы

- [mergetree-family.md](./mergetree-family.md)
- [ttl-complete.md](./ttl-complete.md)
- [architecture.md](./architecture.md)