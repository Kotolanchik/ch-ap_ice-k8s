# Networking (сеть pod'ов) и NetworkPolicy (сетевые правила firewall на уровне pod)

## Модель сети K8s (кратко)

- Каждый **Pod** (под — минимальная единица запуска) имеет IP.
- **Service** (сервис — стабильный DNS и балансировка) даёт стабильный DNS/VIP.
- **CNI** (Container Network Interface — плагин сети кластера) реализует маршрутизацию (kind: обычно kindnet).
- По умолчанию **pod ↔ pod разрешено** (если нет NetPol и политика CNI это поддерживает).

---

## Зачем NetworkPolicy в lakehouse

Минимизировать blast radius:

- Генераторы **не** должны писать напрямую в **PVC** (PersistentVolumeClaim — запрос постоянного тома) ClickHouse API admin.
- Внешний мир **не** должен читать MinIO bucket без **Ingress** (входной HTTP(S)-трафик снаружи кластера)/ключей.
- TransitPulse PII-контур ограничить.

Требование: CNI с поддержкой NetworkPolicy (Calico/Cilium; на kindnet — проверьте/поставьте Calico для демо NetPol).

---

## Пример: MinIO только для lake writers/readers

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: minio-ingress
  namespace: polylake
spec:
  podSelector:
    matchLabels:
      app: minio
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - podSelector: { matchLabels: { tier: lake-writer } }
        - podSelector: { matchLabels: { tier: lake-reader } }
        - podSelector: { matchLabels: { app: iceberg-rest } }
        - podSelector: { matchLabels: { app: clickhouse } }
        - podSelector: { matchLabels: { app: trino } }
      ports:
        - protocol: TCP
          port: 9000
```

Пометьте Spark jobs `tier: lake-writer`, Trino `tier: lake-reader`.

---

## Разделение доменов (мягкое)

Не обязательно разные **namespace** (пространство имён K8s), но можно:

- `polylake` — платформа
- `polylake-gen` — генераторы; NetPol: только egress на Redpanda

```yaml
egress:
  - to:
      - namespaceSelector:
          matchLabels: { kubernetes.io/metadata.name: polylake }
        podSelector: { matchLabels: { app: redpanda } }
    ports:
      - protocol: TCP
        port: 9092
  - to: # DNS
      - namespaceSelector: {}
        podSelector: { matchLabels: { k8s-app: kube-dns } }
    ports:
      - protocol: UDP
        port: 53
```

Помните: при `policyTypes: Egress` нужно явно разрешить DNS.

---

## DNS имена компонентов

```
minio.polylake.svc.cluster.local
clickhouse.polylake.svc.cluster.local
redpanda.polylake.svc.cluster.local
iceberg-rest.polylake.svc.cluster.local
```

В приложениях используйте short-name `minio:9000` внутри namespace.

---

## Interview Q&A

**Q: NetworkPolicy — firewall на ноде?**  
A: L3/L4 правила на уровне pod/namespace через CNI, не замена service mesh mTLS.

**Q: Что если CNI игнорирует NetPol?**  
A: Политики не действуют — ложное чувство безопасности. Проверяйте CNI.

**Q: Ingress vs NetPol?**  
A: Ingress — вход HTTP в кластер; NetPol — кто с кем внутри (и иногда egress).
