# StatefulSet — stateful-сервисы PolyLake

**StatefulSet** (контроллер для stateful-приложений с стабильной идентичностью) — стабильные имена pod'ов, упорядоченное развёртывание/масштабирование и привязка томов к конкретному экземпляру.

Когда **Deployment** (контроллер для stateless-реплик) подходит для stateless (consumers **MarketPulse**, генераторы), StatefulSet — для MinIO (demo), Redpanda, ClickHouse, Keeper.

---

## Чем StatefulSet отличается от Deployment

| Свойство | Deployment | StatefulSet |
|----------|------------|-------------|
| Имя pod'а | случайный суффикс | `clickhouse-0`, `clickhouse-1` |
| PVC | обычно общий claim | `volumeClaimTemplates` → свой диск на pod |
| Порядок scale | параллельно | rolling / ordered |
| Сеть peers | через Service | **headless Service** (Service без VIP — DNS на каждый pod) + stable DNS |

Для **TransitPulse** аналитики в CH и hot-витрины критичен тот же том на `clickhouse-0` после рестарта.

---

## Headless Service

**Headless Service** (`clusterIP: None`) отдаёт DNS на IP каждого pod'а:

`clickhouse-0.clickhouse.polylake.svc.cluster.local`

Нужен для репликации CH/Keeper и Redpanda raft (в проде — operator).

```yaml
apiVersion: v1
kind: Service
metadata:
  name: clickhouse
  namespace: polylake
spec:
  clusterIP: None
  selector:
    app: clickhouse
  ports:
    - name: http
      port: 8123
```

На kind скелете используется NodePort для доступа с хоста — см. `k8s/manifests/statefulset-clickhouse.yaml` и `clickhouse.yaml`.

---

## volumeClaimTemplates

Каждая реплика получает свой **PVC** (PersistentVolumeClaim — заявка на том):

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

**SensorGrid** телеметрия съедает MinIO → отдельные PVC для брокера и object store; CH hot tier — отдельный диск под merges.

---

## PolyLake: что кладём в StatefulSet

| Компонент | Replicas (demo) | Заметка |
|-----------|-----------------|---------|
| ClickHouse | 1 | HA → Altinity Operator, см. [operators-pattern.md](./operators-pattern.md) |
| MinIO | 1 | distributed mode — иной chart |
| Redpanda | 1–3 | буфер GPS **TransitPulse**, clicks **MarketPulse** |
| Keeper | 3 (prod) | quorum для CH replication |

Consumers и Spark **не** StatefulSet — это Deployment/Job.

---

## Скелеты в репозитории

| Файл | Содержимое |
|------|------------|
| `k8s/manifests/clickhouse.yaml` | монолитный учебный манифест (ConfigMap + SS + Svc) |
| `k8s/manifests/configmap-clickhouse.yaml` | конфиг CH + доменные метки |
| `k8s/manifests/statefulset-clickhouse.yaml` | раздельный StatefulSet + PVC + Service |

Применение раздельных файлов:

```bash
kubectl apply -f k8s/manifests/configmap-clickhouse.yaml
kubectl apply -f k8s/manifests/statefulset-clickhouse.yaml
```

---

## Rolling update и storage

`PersistentVolume` привязан к зоне/ноде; при `ReadWriteOnce` второй pod на том же PVC не стартует (это feature).

Не удаляйте PVC при отладке **MarketPulse** витрин — потеряете локальные данные на kind.

---

## Interview Q&A

**Q: Почему CH не Deployment + PVC?**  
A: Можно на 1 реплике, но StatefulSet даёт правильную модель identity, ordered ops и `volumeClaimTemplates` для HA.

**Q: Масштабируем ли CH StatefulSet HPA?**  
A: Осторожно: реплики CH ≠ горизонтальное удвоение throughput без шардирования; HPA чаще на consumers ([hpa-resources.md](./hpa-resources.md)).

См. [volumes-pvs.md](./volumes-pvs.md), [probes.md](./probes.md).