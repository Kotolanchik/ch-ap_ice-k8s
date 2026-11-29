# Troubleshooting (устранение неполадок) PolyLake на Kubernetes

## 1. CrashLoopBackOff (цикл падения и перезапуска контейнера)

**Симптом:** pod рестартует, `Restart Count` растёт.

```bash
kubectl -n polylake describe pod <pod>
kubectl -n polylake logs <pod> --previous
```

| Причина | Типично у кого | Фикс |
|---------|----------------|------|
| Неверный конфиг | CH, catalog | Починить ConfigMap, проверить mount path |
| Нет доступа к MinIO | Spark job, CH S3 disk | Secret, NetPol, endpoint URL |
| OOM | CH query, Spark driver | Поднять memory limit / уменьшить нагрузку |
| **Liveness** (проба живости) слишком злой | CH | **startupProbe** (проба старта), ослабить liveness |
| Неверный entrypoint | consumer image | Починить command/args |

**TransitPulse tip:** consumer без Kafka bootstrap → crash; проверьте ConfigMap `kafka-endpoints`.

---

## 2. Pending (под не назначен на ноду) + PVC (PersistentVolumeClaim — запрос постоянного тома)

**Симптом:** pod `Pending`, Events: `persistentvolumeclaim ... not bound` / `no persistent volumes available`.

```bash
kubectl -n polylake get pvc
kubectl -n polylake describe pvc clickhouse-data
kubectl get storageclass
```

Частые причины на kind:

1. Нет default StorageClass.
2. Запросили RWX, а local-path только RWO.
3. Недостаточно disk на Docker Desktop.
4. `volumeBindingMode: WaitForFirstConsumer` (том создаётся после scheduling pod) — PVC ждёт scheduling (нормально, смотрите pod events).

Фикс: уменьшить size, поменять accessMode, поставить local-path provisioner, почистить старые PVC.

**Потеря MinIO PVC = потеря Iceberg warehouse** — не `delete pvc` без бэкапа.

---

## 3. OOMKilled

```bash
kubectl -n polylake get pod <pod> -o yaml | findstr reason
# lastState.terminated.reason: OOMKilled
```

| Компонент | Почему | Что делать |
|-----------|--------|------------|
| ClickHouse | Тяжёлый JOIN / большой insert | limits↑, квоты, упростить query |
| Spark driver | Слишком большой collect | Не collect, увеличить driver memory |
| Consumer | Батч слишком большой | Уменьшить max.poll.records |

Связь с [hpa-resources.md](./hpa-resources.md): HPA не спасает от OOM одного pod — нужен vertical sizing.

---

## 4. ImagePullBackOff (не удалось скачать образ)

- Опечатка тега образа
- Нет pull secret для private registry
- На kind: образ только на host — нужен `kind load docker-image`

```bash
kind load docker-image polylake/spark-jobs:0.1.0 --name polylake
```

---

## 5. Service есть, снаружи не коннектится

1. Это **ClusterIP** (виртуальный VIP внутри кластера)? С host нужен **NodePort** (порт на узле)/Ingress/**port-forward** (проброс порта с pod на localhost).
2. kind `extraPortMappings` совпадает с nodePort?
3. **readiness** (проба готовности) fail → endpoints пустые:

```bash
kubectl -n polylake get endpoints clickhouse
```

```bash
kubectl -n polylake port-forward svc/clickhouse 8123:8123
```

---

## 6. Compaction Job Failed

1. Логи Job pod — Iceberg commit conflict?
2. Параллельный CronJob? → `concurrencyPolicy: Forbid`.
3. Catalog DNS? `iceberg-rest.polylake.svc`.
4. Права MinIO?

См. `docs/iceberg/compaction-and-maintenance.md`.

---

## 7. Быстрый runbook

```bash
kubectl get pods -A | findstr -i polylake
kubectl -n polylake get pods,pvc,svc,cronjobs
kubectl -n polylake describe pod <name>
kubectl -n polylake logs <name> --tail=200
kubectl top pods -n polylake
```

---

## Interview Q&A

**Q: Разница Pending vs CrashLoop?**  
A: Pending — не зашел на node (resources/PVC/affinity). CrashLoop — зашел, но контейнер падает.

**Q: Как понять OOM vs exit 1?**  
A: `describe`/`lastState.terminated.reason`; OOMKilled vs Error + логи приложения.

**Q: Почему endpoints пустые при Running pod?**  
A: Часто readinessProbe fail или selector labels не совпадают с Service.
