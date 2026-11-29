# Job (задание — одноразовый batch) и CronJob (задание по расписанию)

## Job (задание — одноразовый batch)

Одноразовый batch до `completions` успешных pod'ов. Используется для:

- backfill TransitPulse за день;
- разового `expire_snapshots`;
- генерации тестового набора MarketPulse.

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: ingest-transitpulse-2026-11-28
  namespace: polylake
spec:
  backoffLimit: 3
  template:
    spec:
      restartPolicy: OnFailure
      containers:
        - name: spark-ingest
          image: polylake/spark-jobs:0.1.0
          command: ["python", "/jobs/ingest_transitpulse.py"]
          envFrom:
            - secretRef: { name: minio-credentials }
            - configMapRef: { name: iceberg-catalog }
```

Код: `lakehouse/spark/jobs/ingest_transitpulse.py`.

---

## CronJob (задание по расписанию — периодический Job в K8s)

Расписание в cron-синтаксисе.

**Критично для SensorGrid compaction** (компактация Iceberg — `rewrite_data_files`):

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: compact-sensorgrid
  namespace: polylake
spec:
  schedule: "0 * * * *"   # каждый час
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 3
  jobTemplate:
    spec:
      template:
        spec:
          restartPolicy: OnFailure
          containers:
            - name: compact
              image: polylake/spark-jobs:0.1.0
              command: ["python", "/jobs/compact_sensorgrid.py"]
```

`concurrencyPolicy: Forbid` (запрет параллельного запуска) — не запускать второй compact, пока первый жив (снижает Iceberg commit conflicts). См. `docs/iceberg/concurrency-and-isolation.md`.

Другие CronJobs PolyLake:

| CronJob | Schedule | Домен |
|---------|----------|-------|
| `compact-sensorgrid` | hourly | SensorGrid |
| `expire-transitpulse-trips` | daily | TransitPulse audit window |
| `compact-marketpulse-clicks` | hourly | MarketPulse |
| `finance-tag-reminder` | monthly (ops) | MarketPulse close |

---

## restartPolicy

Для Job: `OnFailure` или `Never` (не `Always`).

---

## Связь с Iceberg maintenance (обслуживание — компактация и очистка)

Порядок в одном скрипте/последовательных CronJob:

1. `rewrite_data_files`
2. `expire_snapshots`
3. `remove_orphan_files` (реже, с безопасным older_than)

См. `docs/iceberg/compaction-and-maintenance.md`.

---

## Interview Q&A

**Q: CronJob vs Deployment с sleep loop?**  
A: CronJob — идиоматичный schedule, история job'ов, Forbid concurrency. Sleep loop хуже для ops.

**Q: Job завис — что делать?**  
A: `activeDeadlineSeconds`, следить за Spark UI/логами, `kubectl delete job`.

**Q: Почему Forbid для compaction?**  
A: Параллельные rewrite одной таблицы → частые optimistic conflicts и лишняя нагрузка на MinIO.
