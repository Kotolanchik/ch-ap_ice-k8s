# Apache Iceberg изнутри — ментальная модель

Этот файл — **mental model** (мысленная модель) для собеседования: «файлы не правят на месте», слои метаданных, ACID, **CoW/MoR** (Copy-on-Write / Merge-on-Read), зачем **maintenance** (обслуживание — регулярные работы по компактации и очистке). Детальная иерархия JSON — в [`docs/iceberg/architecture.md`](../iceberg/architecture.md).

**Apache Iceberg** — открытый **table format** (табличный формат озера данных: схема + снимки + список файлов отдельно от байтов Parquet). В PolyLake таблицы лежат в **MinIO** (S3-совместимое object storage — объектное хранилище), указатель на актуальный снимок — в **catalog** (каталог метаданных таблиц). Это **cold path** (холодный путь — дешёвое долгое хранение) / lakehouse рядом с ClickHouse.

---

## 1. Главная идея: data files неизменяемы

Данные пишутся в файлы (**обычно Parquet** — колоночный формат файлов). **Никогда не редактируют Parquet «на месте».**

Нужно обновить / удалить строку?

- записать *новые* файлы (данные и/или delete-файлы);
- закоммитить *новый* **snapshot** (снимок состояния таблицы);
- catalog атомарно переключает указатель «текущая версия».

Старые файлы остаются, пока их не уберёт **maintenance** (обслуживание — регулярные работы по компактации и очистке). Отсюда же **time travel** (чтение данных на момент в прошлом).

```mermaid
flowchart TB
  Old["snapshot N\nmanifest → file A, B"]
  Write["writer пишет file C\n(и опционально delete files)"]
  New["snapshot N+1\nmanifest → A, B, C"]
  Cat["catalog: current → N+1"]
  Old --> Write --> New --> Cat
```

---

## 2. Слои метаданных (сверху вниз)

Читатель не сканирует весь bucket «наугад». Путь:

```text
Catalog  →  table metadata.json  →  Snapshot  →  Manifest list  →  Manifests  →  Data / delete files
```

| Слой | Что хранит | Зачем |
|------|------------|--------|
| **Catalog** | имя таблицы → URI актуального `metadata.json` | единая точка «где таблица» + CAS commit |
| **Table metadata** | schema, partition spec, список snapshots, refs (ветки/теги) | история и текущий указатель |
| **Snapshot** | одна согласованная версия всей таблицы | ACID-чтение «как было на commit» |
| **Manifest list** | список manifest-файлов + грубая статистика партиций | быстрый отсев манифестов |
| **Manifest** | перечень data/delete files + min/max колонок | **pruning** (отсечение лишних файлов) |
| **Data files** | строки домена (Parquet/ORC/Avro) | полезные байты |

Полная схема: [`docs/iceberg/architecture.md`](../iceberg/architecture.md).

```mermaid
flowchart TD
  C[Catalog] --> M[metadata.json]
  M --> S[Snapshot]
  S --> ML[Manifest list]
  ML --> MF1[Manifest]
  ML --> MF2[Manifest]
  MF1 --> D1[Parquet files]
  MF2 --> D2[Parquet / delete files]
```

---

## 3. ACID через atomic metadata swap

**ACID** (Atomicity, Consistency, Isolation, Durability — свойства надёжной транзакции) в озере достигается не блокировкой всех Parquet, а:

1. Writer готовит новые data/metadata файлы (append-only).
2. Делает **commit** в catalog: «переключи `metadata.json` с версии N на N+1», часто через **CAS** (compare-and-swap — сменить только если указатель ещё старый).
3. Читатели, начавшие на snapshot N, продолжают видеть согласованный N; новые — N+1.

Конфликт двух writers → один commit fails → retry. Подробнее: [`acid-transactions.md`](../iceberg/acid-transactions.md).

**Фраза на интервью:** *«Изоляция и атомарность — на уровне метаданных; data files только добавляются.»*

---

## 4. CoW vs MoR (высокий уровень)

| | **CoW** (Copy-on-Write — копия при записи) | **MoR** (Merge-on-Read — слияние при чтении) |
|--|--------------------------------------------|-----------------------------------------------|
| UPDATE/DELETE | переписать затронутые data files целиком | дописать **delete files** (position/equality), данные трогать меньше |
| Цена записи | выше (больше IO на rewrite) | ниже |
| Цена чтения | ниже (чистые data files) | выше (нужно применить delete-файлы) |
| Когда думать | редкие правки, читающий workload | частые мелкие правки, потом compaction |

В PolyLake SQL-демо: [`lakehouse/sql/iceberg/07_cow_mor_updates.sql`](../../lakehouse/sql/iceberg/07_cow_mor_updates.sql), теория — [`row-level-updates.md`](../iceberg/row-level-updates.md).

---

## 5. Time travel и branches — указатели на metadata

- **Time travel** — прочитать таблицу *как в snapshot X* или *на timestamp T*. Файлы старых снимков ещё в object storage, пока не expire.
- **Branch** (ветка таблицы) / **tag** (именованная метка снимка) — именованные refs в metadata: `main`, `audit-2026-01`, эксперимент ingest без смены «продакшен»-указателя.

Это дешёвые **pointers** (указатели), а не полная копия озера. См. [`time-travel.md`](../iceberg/time-travel.md), [`branching-tagging.md`](../iceberg/branching-tagging.md), SQL `05`, `08`.

---

## 6. Зачем compaction (компактация) / maintenance (small files)

Каждый мелкий commit → много маленьких Parquet. Читатели открывают тысячи файлов → деградация (та же болезнь, что «too many parts» в ClickHouse).

**Compaction** (компактация — объединение мелких файлов) переписывает мелкие файлы в крупные и коммитит новый snapshot. Рядом:

- **expire snapshots** — убрать старые снимки по политике retention;
- удаление **orphan files** (файлы-сироты без ссылок в метаданных).

Без maintenance озеро «пухнет» и тормозит. В PolyLake: SQL [`09_maintenance.sql`](../../lakehouse/sql/iceberg/09_maintenance.sql), stub jobs в `lakehouse/spark/jobs/`, док [`compaction-and-maintenance.md`](../iceberg/compaction-and-maintenance.md).

---

## 7. Роль catalog

Catalog отвечает на вопрос: *какой `metadata.json` сейчас актуален для `transitpulse.trips`?*

| Без catalog | С catalog |
|-------------|-----------|
| «Магия» путей в bucket, хрупкие скрипты | имена таблиц, namespaces, атомарный commit |
| Сложно нескольким движкам | Spark / Trino / CH смотрят в одну точку истины |

В v1 PolyLake: бакет MinIO `warehouse` готов; **REST catalog** (HTTP-каталог таблиц) в Compose — stub/ENV, живого сервиса нет. См. [`catalog.md`](../iceberg/catalog.md), [`lakehouse/catalogs/`](../../lakehouse/catalogs/).

---

## 8. Связь с SQL-демо lakehouse

| Файл | Тема mental model |
|------|-------------------|
| `01`–`03` | CREATE таблиц доменов TransitPulse / MarketPulse / SensorGrid |
| `05` | time travel |
| `07` | CoW / MoR updates |
| `08` | branches / tags |
| `09` | maintenance / compaction |
| `11` | metadata tables (заглянуть «под капот») |
| `12` | ACID / concurrency notes |

Путь: [`lakehouse/sql/iceberg/`](../../lakehouse/sql/iceberg/). Честно: без живого catalog/compute e2e SQL «из коробки» не крутится — читать как учебный диалект + stubs.

Индекс курса: [`docs/iceberg/README.md`](../iceberg/README.md).

---

## Шпаргалка на интервью (5 тезисов)

1. **Data files immutable** — правки = новые файлы + новый snapshot.
2. Чтение идёт по цепочке **catalog → metadata → snapshot → manifests → files**.
3. **ACID** = атомарная смена указателя в catalog (CAS), не in-place edit Parquet.
4. **CoW** дороже писать / дешевле читать; **MoR** наоборот; compaction выравнивает.
5. **Time travel / branches** — metadata pointers; **maintenance** обязателен из‑за small files.

## Куда дальше

- Слои metadata: [`../iceberg/architecture.md`](../iceberg/architecture.md)
- Обзор «зачем Iceberg»: [`../iceberg/overview.md`](../iceberg/overview.md)
- Платформа: [`overview.md`](./overview.md)
