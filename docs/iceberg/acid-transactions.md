# ACID и транзакции в Apache Iceberg

**ACID** (Atomicity, Consistency, Isolation, Durability — атомарность, согласованность, изолированность, долговечность) в контексте озера означает: читатель видит **целостный снимок** таблицы, а писатель **не портит** конкурентные изменения. **Apache Iceberg** реализует это через **immutable snapshots**, **optimistic concurrency** (оптимистичная конкуренция — commit без долгих блокировок, с проверкой версии) и **catalog-level atomic swap** указателя metadata.

Связка с PolyLake: ночной Spark **ingest** (приём данных) **TransitPulse**, дневной **compaction** (компактация) **SensorGrid** и CDC **MERGE** в **MarketPulse** могут идти параллельно — важно понимать протокол commit и retry.

---

## Что гарантирует Iceberg (практически)

| Свойство | В Iceberg | Пример PolyLake |
|----------|-----------|-----------------|
| **Atomicity** | Commit snapshot + metadata целиком или откат | Append GPS batch: либо весь batch в snapshot, либо retry |
| **Consistency** | Schema/partition spec из metadata | Нельзя «прочитать» таблицу без согласованной schema |
| **Isolation** | **Snapshot isolation** для читателей | Trino-отчёт по `trips` не видит полу-записанный MERGE |
| **Durability** | Файлы в object storage + catalog pointer | MinIO + REST catalog после успешного commit |

Полный **serializable** для всех конфликтующих write-write сценариев достигается **повтором commit**, а не row-lock в RDBMS-смысле.

---

## Optimistic concurrency

Модель:

1. Writer читает **текущий** `metadata.json` (базовая версия *base*).
2. Планирует изменения в памяти / staging (новые файлы).
3. Пишет новые артефакты в storage.
4. Вызывает catalog: *commit, если текущая metadata всё ещё base*.

Если другой writer успел commit раньше → **CommitFailedException** → **retry** с перечитыванием metadata (Spark/Flink делают автоматически с backoff).

```
Writer A                          Writer B
   │                                  │
   read meta v5                       read meta v5
   │                                  │
   write files                        write files
   │                                  │
   commit v5→v6  OK                   commit v5→v6  FAIL
   │                                  retry read v6 → v7
```

**SensorGrid:** ingest и compaction трогают **разные** data files → конфликты реже, если compaction работает на **закрытых** партициях. **MarketPulse:** два job на одну таблицу `orders` в пик Black Friday → чаще retry.

---

## Протокол commit (логические шаги)

1. **Scan** (опционально): какие файлы затронуты (MERGE/overwrite).
2. **Write** data/delete files.
3. **Write manifests** (новые или переписанные).
4. **Write manifest list** для нового snapshot.
5. **Write table metadata** (новый файл `NNNNN-….metadata.json`) с:
   - новым `snapshot-id`;
   - ссылкой на manifest list;
   - обновлённой schema/properties при необходимости.
6. **Catalog commit:** atomic CAS `metadata-location` с `base` на `new`.

Шаги 1–5 могут оставить мусор при падении процесса — **не** видны читателям до шага 6. После шага 6 snapshot **видим** мгновенно для новых читателей.

Подробнее слои: [architecture.md](./architecture.md). Каталог: [catalog.md](./catalog.md).

---

## Isolation для читателей

- Запрос **привязывается** к одному `snapshot-id` (явно или «текущий» на момент планирования).
- Долгий SELECT не «ломается», если идут новые commits — он дочитывает старый snapshot.
- **Time travel** — тот же механизм с фиксированным snapshot/timestamp: [time-travel.md](./time-travel.md).

**TransitPulse:** расследование тарифа: `TIMESTAMP AS OF` до коррекции + текущая версия — два согласованных снимка, без фантомных строк.

---

## Операции и конфликты

| Операция | Типичный summary | Риск конфликта |
|----------|------------------|----------------|
| `append` | только новые файлы | Низкий (разные файлы) |
| `dynamic partition overwrite` | замена партиций | Средний (overlap partition) |
| `overwrite` всей таблицы | высокий | Высокий |
| `MERGE` / row-level | delete + data files | Средний–высокий |

Стратегии снижения:

- Разнести writers по **таблицам** (`trips` vs `gps_points`).
- **Partition scope** (overwrite только `days(trip_start_ts)=…`).
- **Branching** для экспериментов: [branching-tagging.md](./branching-tagging.md).
- Очередь на одну таблицу (single-writer) для критичных MERGE.

---

## CoW vs MoR и транзакции

**Copy-on-Write (CoW)** переписывает data files в рамках одной транзакции commit → читатель видит только новые файлы в snapshot.

**Merge-on-Read (MoR)** коммитит delete files + новые rows; читатель **в одном snapshot** merge'ит deletes — транзакция всё ещё атомарна на уровне snapshot, но read path тяжелее. См. [row-level-updates.md](./row-level-updates.md).

---

## Отличие от Hive «перезаписали папку»

Hive-style: два job пишут в одну партицию → риск **смешанных** файлов и несогласованного listing. Iceberg: оба планируют от **base snapshot**; один побеждает, второй **перепланирует** с учётом нового snapshot (или падает после исчерпания retries).

---

## Настройки и диагностика (Spark)

- Следить за логами `CommitFailedException` и retry.
- Для тяжёлых MERGE — уменьшить параллелизм writers на таблицу.
- Metadata-таблица `table.snapshots` — кто и когда коммитил (`summary`).

SQL-заметки: `lakehouse/sql/iceberg/12_acid_concurrency_notes.sql`.

---

## Interview Q&A

**Q: Есть ли блокировки строк?**  
A: Нет классических row locks; конфликт на уровне **table metadata version**.

**Q: Что если catalog упал после write в MinIO?**  
A: Pointer не обновлён — читатели на старом snapshot; новые файлы — orphans до expire/cleanup.

**Q: Serializable ли два append?**  
A: Оба обычно успешны последовательно; итоговый snapshot содержит оба набора файлов — ordering определяется порядком commits.

**Q: Связь с Kafka exactly-once?**  
A: Iceberg даёт **идемпотентность на уровне таблицы** при правильном MERGE/overwrite ключом; EOS Kafka — отдельный контур.

**См. также:** [concurrency-and-isolation.md](./concurrency-and-isolation.md) (краткий конспект).