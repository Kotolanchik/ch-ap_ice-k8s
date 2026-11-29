# Compaction (компактация — объединение мелких файлов) и maintenance (обслуживание — регулярные работы по компактации и очистке) Iceberg

Мелкие файлы — главный враг **lakehouse** (озеро данных — слой таблиц поверх object storage) на **object storage** (объектное хранилище — S3/MinIO без иерархии каталогов). **Streaming** (потоковая доставка) / **ingest** (приём данных) — SensorGrid-телеметрия, клики MarketPulse, GPS TransitPulse — плодит тысячи мелких Parquet → медленный **listing** (перечисление объектов) / **planning** (планирование scan), дорогой S3 API, слабый scan.

**Maintenance** в Iceberg — **три разных операции** (не путать):

1. **Rewrite data files** (перепись data files — компактация)
2. **Expire snapshots** (удаление старых snapshot)
3. **Remove orphan files** (файлы-сироты — объекты без ссылок в метаданных)

---

## 1. Rewrite data files (compaction)

**Compaction** объединяет мелкие data files в более крупные, обновляет manifests новым snapshot.

```sql
CALL polylake.system.rewrite_data_files(
  table => 'sensorgrid.telemetry',
  strategy => 'binpack',
  options => map(
    'target-file-size-bytes', '134217728',  -- 128MB
    'min-input-files', '5'
  )
);
```

Стратегии (концептуально):

| Strategy | Суть | Когда |
|----------|------|-------|
| `binpack` | Упаковать файлы до target size | Default для SensorGrid |
| `sort` | Переписать с сортировкой | Улучшить filter locality |
| Z-order (где доступно) | Многомерная кластеризация | Ad-hoc фильтры по нескольким колонкам |

**SensorGrid:** **CronJob** (задание по расписанию) каждый час/сутки компактит вчерашний день:

- **Stub** (заглушка): `lakehouse/spark/jobs/compact_sensorgrid.py`
- K8s: см. `docs/kubernetes/jobs-cronjobs.md`

После rewrite старые файлы ещё держатся предыдущими snapshots → нужен expire.

---

## 2. Expire snapshots

Удаляет **метаданные** старых snapshot (с политикой **retention** — срок хранения истории), чтобы можно было освободить файлы.

```sql
CALL polylake.system.expire_snapshots(
  table => 'sensorgrid.telemetry',
  older_than => TIMESTAMP '2026-11-01 00:00:00',
  retain_last => 10
);
```

Правила PolyLake (пример):

| Таблица | retain_last | older_than |
|--------|-------------|------------|
| `sensorgrid.telemetry` | 20 | 7 дней |
| `transitpulse.trips` | 50 | 90 дней (аудит) |
| `marketpulse.orders` | 30 | 30 дней + теги close |

Не expire'ьте snapshot'ы, на которые ссылаются **tags/branches**, пока тег нужен.

---

## 3. Remove orphan files

**Orphan files** — файлы в warehouse, на которые **нет ссылок** из живых metadata (сбой job'а, aborted commit, ручной мусор).

```sql
CALL polylake.system.remove_orphan_files(
  table => 'sensorgrid.telemetry',
  older_than => TIMESTAMP '2026-11-28 00:00:00'
);
```

**Осторожно:** слишком агрессивный `older_than` может удалить файлы ещё коммитящегося job'а. Берите запас (например 2–3 дня).

Orphan cleanup ≠ expire snapshots. Порядок обычно:

```
rewrite_data_files  →  expire_snapshots  →  remove_orphan_files
```

---

## Rewrite manifests / position deletes

Дополнительно:

- **rewrite_manifests** — уплотнить metadata, если манифестов слишком много.
- **rewrite_position_delete_files** / apply deletes — материализовать **MoR** (Merge-on-Read — слияние при чтении) deletes в data files (ускорить чтение).

Для MarketPulse returns (MoR) периодически «прожимайте» deletes, иначе readers читают data + delete files.

---

## Метрики здоровья таблицы

Смотрите:

```sql
SELECT * FROM polylake.sensorgrid.telemetry.files;
SELECT * FROM polylake.sensorgrid.telemetry.snapshots;
SELECT * FROM polylake.sensorgrid.telemetry.manifests;
```

Красные флаги:

- медианный file size << 16MB при TB-таблице;
- тысячи files на один day-partition;
- snapshots копятся без expire;
- рост delete files без rewrite.

---

## Product playbooks

### SensorGrid
Частый tiny-file ingest → **обязательный** compaction. Без него Trino/CH lake-read деградируют первыми.

### TransitPulse
GPS raw: компактить агрессивно. `trips` silver: реже, но expire осторожнее из-за аудита.

### MarketPulse
Клики — как SensorGrid. `orders` — умеренный rewrite; важнее корректный MoR/**CoW** (Copy-on-Write — копия при записи) после returns.

---

## Interview Q&A

**Q: Compaction меняет данные?**  
A: Логическое содержимое таблицы то же (modulo apply deletes); физический layout другой; новый snapshot.

**Q: Почему после compaction размер bucket не сразу падает?**  
A: Старые файлы держатся старыми snapshots до expire + orphan remove.

**Q: Можно ли compaction параллельно с ingest?**  
A: Да, через optimistic commits; возможны retries при конфликте snapshot.

**Q: Кто запускает в проде?**  
A: Spark/Flink maintenance jobs, часто Kubernetes CronJob / Airflow / operator (оператор — контроллер, управляющий ресурсами).