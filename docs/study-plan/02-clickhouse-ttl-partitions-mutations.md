# Фаза 02 — ClickHouse: TTL, партиции, мутации

## Цель фазы

Управлять жизненным циклом данных: **TTL** (Time To Live — срок жизни строк/колонок/тиров хранения), операции над **партициями** (логические срезы таблицы: ATTACH/DETACH/DROP/MOVE), и способы удаления/обновления (**mutations** — фоновые ALTER UPDATE/DELETE; lightweight DELETE; soft-delete).

## Почему эта фаза сейчас

TTL и мутации работают **поверх MergeTree**: срабатывают на merge / как фоновые задачи. Без фазы 01 непонятно, почему «DELETE не мгновенный». Партиции — главный рычаг дешёвого DROP старых данных SensorGrid. Iceberg **time travel** (путешествие во времени — запрос к снимку таблицы) — другая модель; её учим позже, чтобы не смешивать.

---

## Чеклист тем

- [ ] TTL DELETE, WHERE, GROUP BY … SET, TO DISK / TO VOLUME, RECOMPRESS, column TTL
- [ ] Когда TTL применяется (merge / merge_with_ttl_timeout)
- [ ] **mutation** (мутация — фоновый ALTER UPDATE/DELETE) vs lightweight DELETE vs Replacing tombstone vs TTL
- [ ] DETACH / ATTACH / DROP / MOVE PARTITION
- [ ] Тиры hot → warm → delete для IoT

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/clickhouse/ttl-complete.md`](../clickhouse/ttl-complete.md) | Все варианты TTL |
| [`docs/clickhouse/mutations-and-deletes.md`](../clickhouse/mutations-and-deletes.md) | Mutations, lightweight delete, soft delete |
| [`docs/clickhouse/partitioning-and-keys.md`](../clickhouse/partitioning-and-keys.md) | Партиции (повтор с акцентом на ops) |
| [`docs/clickhouse/architecture.md`](../clickhouse/architecture.md) | Связь merge ↔ TTL |
| [`docs/domains/sensorgrid.md`](../domains/sensorgrid.md) | Продуктовый мотив TTL |

### SQL-демо

| Путь | Тема |
|------|------|
| [`clickhouse/sql/04_ttl_delete.sql`](../../clickhouse/sql/04_ttl_delete.sql) | TTL DELETE |
| [`clickhouse/sql/05_ttl_where.sql`](../../clickhouse/sql/05_ttl_where.sql) | TTL WHERE |
| [`clickhouse/sql/06_ttl_group_by_set.sql`](../../clickhouse/sql/06_ttl_group_by_set.sql) | TTL GROUP BY … SET |
| [`clickhouse/sql/07_ttl_to_disk_volume.sql`](../../clickhouse/sql/07_ttl_to_disk_volume.sql) | TTL TO DISK / TO VOLUME |
| [`clickhouse/sql/08_ttl_recompress.sql`](../../clickhouse/sql/08_ttl_recompress.sql) | TTL RECOMPRESS |
| [`clickhouse/sql/09_ttl_column.sql`](../../clickhouse/sql/09_ttl_column.sql) | Column-level TTL |
| [`clickhouse/sql/20_mutations_lightweight_delete.sql`](../../clickhouse/sql/20_mutations_lightweight_delete.sql) | Mutations / LWD / soft delete |
| [`clickhouse/sql/26_partitions_attach_detach.sql`](../../clickhouse/sql/26_partitions_attach_detach.sql) | ATTACH/DETACH PARTITION |
| [`clickhouse/sql/02_replacing_mergetree.sql`](../../clickhouse/sql/02_replacing_mergetree.sql) | Soft-delete паттерн через RMT (задел к фазе 03) |

---

## Hands-on (практика)

### Упражнение A — Полный проход TTL 04–09

Запускай по очереди (после каждого — краткая заметка «когда использовать»):

```powershell
foreach ($f in 4..9) {
  $path = "clickhouse\sql\{0:D2}_*.sql" -f $f
  # удобнее явно:
}
docker exec -i polylake-clickhouse clickhouse-client --multiquery < clickhouse\sql\04_ttl_delete.sql
# … 05 … 09
```

Для каждого файла **ответь:**

| # | Вопрос |
|---|--------|
| 04 | Чем DELETE через TTL лучше ручного ALTER DELETE на огромной таблице? |
| 05 | Зачем TTL WHERE, если есть DELETE? |
| 06 | Какой продуктовый кейс для GROUP BY SET (агрегат вместо сырых строк)? |
| 07 | Чем TO DISK отличается от DELETE? нужен ли storage policy в docker? |
| 08 | Когда RECOMPRESS окупается? |
| 09 | Пример колонки PII, которую нужно «забыть» раньше строки |

### Упражнение B — Мутации и lightweight DELETE

1. Прочитай `mutations-and-deletes.md`.
2. Запусти `20_mutations_lightweight_delete.sql`.
3. Посмотри `system.mutations` (фрагменты есть в `13` и в статье).
4. **Ответь:** mutation vs lightweight DELETE vs `is_deleted` в ReplacingMergeTree — таблица сравнения на 4 строки.

### Упражнение C — Партиции как ops-инструмент

1. Запусти `26_partitions_attach_detach.sql`.
2. **Наблюдай:** что происходит с данными после DETACH; как вернуть ATTACH.
3. **Ответь:** почему `DROP PARTITION` предпочтительнее массового DELETE для месячного среза SensorGrid?

### Упражнение D — Политика хранения SensorGrid (дизайн)

Спроектируй на бумаге:

- 7 дней — hot в CH (полный detail)
- 30 дней — агрегат / recompress
- старше — delete из CH (**cold path** (холодный путь) остаётся в Iceberg — фазы 05–07)

Привяжи к конкретным директивам TTL из `04`–`09`.

---

## Продуктовые сценарии

| Домен | Сценарий |
|-------|----------|
| **SensorGrid** | Главный герой фазы: TTL DELETE + TO DISK + column TTL для сырых измерений |
| **TransitPulse** | GDPR-like: обнулить PII колонки через column TTL / mutation; DROP PARTITION старых месяцев |
| **MarketPulse** | Исправление ошибочного статуса заказа: lightweight DELETE vs Replacing версия |

---

## Self-check / вопросы к интервью

1. TTL гарантированно сработает ровно в момент истечения срока? Почему нет?
2. Чем mutation опасна на высоконагруженной таблице?
3. Lightweight DELETE — это сразу физическое удаление?
4. DETACH PARTITION удаляет данные с диска?
5. Как сочетать TTL и партиционирование по месяцу?
6. Когда выбрать soft-delete (`is_deleted`) вместо ALTER DELETE?

---

## Exit criteria

- [ ] Прогнал SQL `04`–`09`, `20`, `26`
- [ ] Можешь перечислить все типы TTL из `ttl-complete.md` с примером «зачем»
- [ ] Есть таблица сравнения 4 способов «убрать строку»
- [ ] Объясняешь DROP PARTITION vs DELETE на примере IoT
- [ ] Набросана политика хранения SensorGrid (hot CH / cold озеро)

**Следующая фаза:** [`03-clickhouse-engines-mv-projections-dicts.md`](03-clickhouse-engines-mv-projections-dicts.md) — спецдвижки и ускорение запросов поверх уже понятного хранения.
