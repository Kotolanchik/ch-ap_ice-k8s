# BACKUP / RESTORE в ClickHouse

## Концепция

Нативные команды **`BACKUP`** и **`RESTORE`** выгружают таблицы, базы или наборы объектов ClickHouse в файловую систему либо в **S3-совместимое хранилище** (в PolyLake — **MinIO**) и восстанавливают их обратно. Поддерживаются:

- полный бэкап (*full*);
- **инкрементальный** бэкап относительно `base_backup`;
- выборочный restore одной таблицы или всей БД;
- мониторинг через `system.backups`.

Важно не путать с озером Iceberg: один и тот же MinIO может держать bucket `polylake/warehouse` (**warehouse** — корневой префикс таблиц озера: Parquet + metadata Iceberg) и отдельно `ch-backups` (нативные parts/метаданные CH). Это разные жизненные циклы.

---

## Когда использовать

| Сценарий | Подход |
|----------|--------|
| Disaster recovery OLAP-витрин | periodic BACKUP → MinIO/S3 |
| Клон стенда / обучение | RESTORE AS … в другую БД |
| Защита от ошибочного DROP/мутации | бэкап (репликация **не** спасает от логического удаления) |
| Долгое сырьё IoT | чаще Iceberg + TTL в CH, а не вечный backup raw |

**Не заменяет:** бэкап `config.d` / `users.xml`, секретов, топиков Kafka, Iceberg warehouse (см. выше).

---

## Продуктовые кейсы PolyLake

### MarketPulse (marketplace)

Ежедневный incremental backup витрин заказов и финансов в bucket `ch-backups` / `clickhouse-backups`:

- weekly **full** `demo` или точечно `mp_orders`, `mp_revenue_daily`;
- daily **incr** с `base_backup`;
- retention 30 дней на MinIO lifecycle.

Зачем: ошибочный `ALTER DELETE` по заказам уедет на все реплики — только backup откатит.

### TransitPulse (mobility)

- trip facts / споры — daily incr;
- сырые GPS — короткий TTL, backup опционален (дороже хранить в CH, чем в озере).

### SensorGrid (IoT)

- hour/day AggregatingMergeTree витрины — daily backup;
- raw telemetry — обычно **не** бэкапят в CH: TTL + Iceberg silver/bronze.

---

## Полный BACKUP

```sql
-- Одна таблица MarketPulse
BACKUP TABLE demo.mp_orders TO S3(
    'http://minio:9000/ch-backups/marketpulse/mp_orders/full_2026-01-15/',
    'minioadmin',
    'minioadmin'
);

-- Несколько объектов
BACKUP TABLE demo.mp_orders, TABLE demo.mp_clicks
TO S3(
    'http://minio:9000/ch-backups/mp_bundle/full_2026-01-15/',
    'minioadmin',
    'minioadmin'
);

-- Вся база demo
BACKUP DATABASE demo TO S3(
    'http://minio:9000/ch-backups/demo/full_2026-01-15/',
    'minioadmin',
    'minioadmin'
);
```

Локальный диск (если настроен Disk `backups`):

```sql
BACKUP DATABASE demo TO Disk('backups', 'demo/full_2026-01-15');
```

На кластере уточняйте `ON CLUSTER` и согласованность версий CH — семантика эволюционирует.

---

## Инкрементальный BACKUP

```sql
-- Base (full)
BACKUP DATABASE demo TO S3(
    'http://minio:9000/ch-backups/demo/full_2026-01-15/',
    'minioadmin', 'minioadmin'
);

-- Incremental относительно base
BACKUP DATABASE demo TO S3(
    'http://minio:9000/ch-backups/demo/incr_2026-01-16/',
    'minioadmin', 'minioadmin'
)
SETTINGS base_backup = S3(
    'http://minio:9000/ch-backups/demo/full_2026-01-15/',
    'minioadmin', 'minioadmin'
);
```

Цепочка: weekly full + daily incremental. При `RESTORE` с инкремента ClickHouse подтягивает необходимые base-данные.

Антипаттерн: бесконечная цепочка incr без периодического full (сложнее ops и дольше restore).

---

## RESTORE

```sql
RESTORE TABLE demo.mp_orders
FROM S3(
    'http://minio:9000/ch-backups/marketpulse/mp_orders/full_2026-01-15/',
    'minioadmin', 'minioadmin'
);

-- В другое имя / staging
RESTORE TABLE demo.mp_orders AS demo.mp_orders_restored
FROM S3(
    'http://minio:9000/ch-backups/marketpulse/mp_orders/full_2026-01-15/',
    'minioadmin', 'minioadmin'
);
```

Перед restore на непустую таблицу изучите settings вроде `allow_non_empty_tables` и политику «restore только в чистый **namespace** (пространство имён — изолированная логическая зона в кластере K8s)». Fire drill на staging обязателен.

---

## Секреты и named collections

Не коммитьте access keys в git. На стенде PolyLake допустимы демо-ключи MinIO; в проде:

```xml
<!-- config.d/named_collections.xml -->
<named_collections>
  <ch_backups_s3>
    <access_key_id from_env="MINIO_ROOT_USER"/>
    <secret_access_key from_env="MINIO_ROOT_PASSWORD"/>
  </ch_backups_s3>
</named_collections>
```

Либо Kubernetes Secret → env → ClickHouse.

---

## Мониторинг

```sql
SELECT
    id,
    name,
    status,
    start_time,
    end_time,
    num_files,
    total_size,
    error
FROM system.backups
ORDER BY start_time DESC
LIMIT 20;
```

Статусы вроде `CREATING_BACKUP`, `BACKUP_CREATED`, `BACKUP_FAILED` (и аналоги для restore).

Алерты:

- `BACKUP_FAILED` / timeout S3;
- длительность full выше SLO;
- отсутствие успешного backup N часов.

См. [monitoring.md](./monitoring.md).

---

## Репликация ≠ бэкап

| Механизм | Защищает от |
|----------|-------------|
| ReplicatedMergeTree | падение диска/узла |
| BACKUP | DROP, плохая мутация, ransomware логики, human error |
| Iceberg snapshots (снимки) | история озера / **time travel** (путешествие во времени по snapshot id) |
| Kafka retention | краткоживущий буфер событий |

На собеседовании фраза «у нас 3 реплики, бэкапы не нужны» — красный флаг.

---

## Связь с Keeper / кластером

- Бэкап **данных** parts не заменяет дамп состояния Keeper для сложных DR-сценариев.
- Обычно восстанавливают таблицы на новый/чистый кластер и заново настраивают репликацию.
- Не чините DR вручную rsync-ом parts + копированием ZK без runbook.

См. [keeper-and-replication.md](./keeper-and-replication.md).

---

## Альтернативы

| Инструмент | Комментарий |
|------------|-------------|
| Native BACKUP/RESTORE | предпочтительно в современных версиях |
| `clickhouse-backup` (community) | удобные обёртки, расписания |
| Volume snapshots **PVC** (PersistentVolumeClaim — заявка на постоянный том в K8s) | быстро, но осторожно с consistency (согласованностью снимка) |
| Только Iceberg | не восстанавливает MergeTree витрины как есть |

---

## Практический runbook (кратко)

1. Создать bucket `ch-backups` в MinIO (init job).
2. Weekly: `BACKUP DATABASE demo TO S3(.../full_DATE/)`.
3. Daily: incremental с `base_backup`.
4. Раз в месяц: `RESTORE … AS demo_dr_test` на staging и сравнить `count()`/checksum витрин MarketPulse.
5. Алерт по `system.backups` + Grafana.

Runnable SQL под backup в этом треке не обязателен (нужен живой MinIO); для локальной проверки используйте Compose-профиль с MinIO и named collection.

---

## Вопросы на собеседовании

- Чем BACKUP отличается от репликации?
- Как сделать incremental backup и от чего он зависит?
- Как восстановить одну таблицу MarketPulse под другим именем?
- Почему репликация не защищает от `DROP TABLE`?
- Что смотреть в `system.backups`?
- Как разделить ответственность Iceberg warehouse vs CH backups на одном MinIO?
- Когда бэкапить SensorGrid raw, а когда только агрегаты?
- Какие объекты кроме данных нужно сохранять (конфиги, users)?
- Риски длинной цепочки incremental без full?
- Как организовать fire drill restore?

## Связанные документы

- [iceberg-read.md](./iceberg-read.md) — озеро на MinIO (другой bucket/путь)
- [keeper-and-replication.md](./keeper-and-replication.md)
- [monitoring.md](./monitoring.md)
- [ttl-complete.md](./ttl-complete.md) — сырьё часто дешевле «протушить», чем бэкапить
