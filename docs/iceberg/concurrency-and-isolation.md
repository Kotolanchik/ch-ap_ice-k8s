# Concurrency и isolation в Iceberg

## Snapshot isolation

Каждый commit создаёт новый **snapshot**. Читатели видят consistent snapshot; писатели конфликтуют optimistic concurrency на metadata.

При конфликте: retry commit (Spark/Flink делают это автоматически в большинстве API).

## Продуктовые сценарии

| Домен | Конфликт | Как жить |
|-------|----------|----------|
| TransitPulse | Два job правят trips за день | Partition-level commits, меньше overlap |
| MarketPulse | Price feed + catalog job | Разные таблицы / branches |
| SensorGrid | Ingest + compaction | Compaction на старых партициях |

## Вопросы

1. Что такое metadata.json и tip of table?
2. Чем Iceberg isolation отличается от Hive overwrite directory?
3. Когда нужен serializable vs snapshot?

См. [time-travel.md](./time-travel.md), [row-level-updates.md](./row-level-updates.md).
