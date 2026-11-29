# BACKUP / RESTORE в ClickHouse

## Концепция

Нативный `BACKUP` / `RESTORE` умеет полный и инкрементальный бэкап на Disk/S3.

```sql
BACKUP DATABASE demo TO S3('http://minio:9000/clickhouse-backups/demo/', 'minioadmin', 'minioadmin');

RESTORE DATABASE demo FROM S3('http://minio:9000/clickhouse-backups/demo/', 'minioadmin', 'minioadmin');
```

Инкремент:

```sql
BACKUP DATABASE demo TO S3(...) SETTINGS base_backup = S3('.../full/');
```

## Продуктовый сценарий

**MarketPulse:** ежедневный incremental backup витрин заказов в bucket `clickhouse-backups` (создаётся minio-init).

## Ограничения

- Consistency на уровне snapshot parts; долгие мутации усложняют картину.
- Для Replicated* бэкапьте осторожно с учётом ZooKeeper/Keeper state (обычно данные + отдельные процедуры).

## Вопросы

1. Full vs incremental — когда что?
2. Чем BACKUP лучше `clickhouse-backup` community tool?
3. Как проверить restore на staging?
