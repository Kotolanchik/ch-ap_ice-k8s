# Volumes, PV, PVC в PolyLake

**PVC** (PersistentVolumeClaim — запрос постоянного тома) — заявка приложения на постоянный диск; **PV** (PersistentVolume — том в кластере) — фактический том; **volume** (том — смонтированное хранилище в pod) связывается через `volumeMount`.

## Краткая модель

```
Pod → volumeMount
        → PVC (PersistentVolumeClaim — запрос постоянного тома)
              → PV (PersistentVolume — реальный том в кластере)
                    → StorageClass (класс хранения — политика provisioner)
```

На kind обычно **dynamic provisioning** (динамическое создание PV по запросу PVC) через `standard` / `local-path`.

---

## Что на PVC

| Данные | Зачем PVC | Если emptyDir |
|--------|-----------|---------------|
| ClickHouse data | Пережить рестарт, не потерять MergeTree | Потеря витрин TransitPulse/MarketPulse |
| ClickHouse Keeper | Стабильный Raft/логи | Потеря кворума/метаданных репликации |
| MinIO data disks | Warehouse Iceberg | **Потеря всего lake** |
| Redpanda data | Топики | Потеря буфера событий |

emptyDir допустим только для:

- эфемерного scratch Spark executor;
- временных тестов «поднять и выкинуть»;
- кешей, которые можно прогреть заново.

---

## Пример PVC для ClickHouse

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: clickhouse-data
  namespace: polylake
spec:
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 20Gi
  storageClassName: standard
```

**StatefulSet** (контроллер для stateful-приложений с стабильной идентичностью) `volumeClaimTemplates` предпочтительнее ручных PVC на реплику:

```yaml
volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 20Gi
```

---

## Access modes

| Mode | Смысл | Когда |
|------|-------|-------|
| RWO | Один node writer | CH, MinIO single, Redpanda broker |
| ROX | Много reader | Редко для наших компонентов |
| RWX | Много writer | Нужен NFS/CephFS; на kind часто нет |

Ошибка новичка: ждать RWX для ClickHouse на local-path — Pending.

---

## emptyDir (том в памяти/на диске ноды — только на время жизни pod)

**Плюсы:** просто, быстро, нет квоты storage.  
**Минусы:** данные умирают с pod; на node reboot — всё чисто.

Демо-фраза: «Для SensorGrid lake на emptyDir MinIO я потеряю телеметрию при любом рестарте — поэтому warehouse только на PVC.»

---

## Размеры для ноутбука

Ориентиры kind:

- MinIO: 10–50Gi
- ClickHouse: 10–20Gi
- Redpanda: 5–10Gi
- Keeper: 1–5Gi

Не раздувайте — node disk Docker Desktop ограничен.

---

## Interview Q&A

**Q: PV vs PVC?**  
A: PVC — claim со стороны приложения; PV — ресурс кластера. Dynamic provisioning создаёт PV автоматически.

**Q: Что такое StorageClass (класс хранения — политика provisioner)?**  
A: Класс политики (provisioner, reclaimPolicy, volumeBindingMode).

**Q: reclaimPolicy Retain vs Delete?**  
A: Delete — удалит volume с PVC (осторожно в проде); Retain — диск останется для ручного спасения.
