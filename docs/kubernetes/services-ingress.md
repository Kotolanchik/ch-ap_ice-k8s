# Service (сервис — стабильный DNS) и Ingress (входной HTTP(S)-трафик снаружи кластера) для query API PolyLake

## Типы Service (сервис — стабильный DNS и балансировка к pod'ам)

| Type | Cluster access | Внешний доступ | PolyLake |
|------|----------------|----------------|----------|
| **ClusterIP** (виртуальный VIP внутри кластера) | Да | Нет (по умолчанию) | Внутрикластерный DNS: `minio`, `clickhouse`, `redpanda` |
| **NodePort** (порт на узле кластера) | Да | Через IP ноды:порт | kind port-mapping на ноутбук |
| **LoadBalancer** (облачный балансировщик) | Да | Cloud LB | Позже в YC; на kind часто эмулируется |
| **Headless** (Service без VIP — DNS на каждый pod) | DNS на pod'ы | — | StatefulSet peers (Keeper, CH replicas) |

---

## Примеры ClusterIP

```yaml
apiVersion: v1
kind: Service
metadata:
  name: clickhouse
  namespace: polylake
spec:
  type: ClusterIP
  selector:
    app: clickhouse
  ports:
    - name: http
      port: 8123
      targetPort: 8123
    - name: native
      port: 9000
      targetPort: 9000
```

DNS внутри кластера: `clickhouse.polylake.svc.cluster.local:8123`.

Spark jobs и Trino ходят в MinIO:

```yaml
metadata:
  name: minio
spec:
  type: ClusterIP
  ports:
    - name: api
      port: 9000
    - name: console
      port: 9001
```

---

## NodePort для kind

Чтобы с хоста открыть ClickHouse HTTP:

```yaml
type: NodePort
ports:
  - port: 8123
    targetPort: 8123
    nodePort: 30123
```

И проброс в `k8s/kind/cluster.yaml` `hostPort: 8123 ← containerPort: 30123`.

Аналогично MinIO `30090`, Redpanda `30902`.

---

## Ingress (входной HTTP(S)-трафик снаружи кластера)

**Ingress** — L7 вход (HTTP/HTTPS) через **Ingress controller** (контроллер маршрутизации — nginx, traefik…).

Сценарии PolyLake:

- `trino.polylake.local` → Trino UI
- `minio.polylake.local` → MinIO console
- `api.polylake.local` → тонкий query API (если есть)

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: polylake-ui
  namespace: polylake
  annotations:
    nginx.ingress.kubernetes.io/proxy-body-size: "64m"
spec:
  rules:
    - host: trino.polylake.local
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: trino
                port: { number: 8080 }
```

На kind нужен установленный Ingress controller + `/etc/hosts` или kind hostname mapping.

**Kafka native protocol** обычно **не** через Ingress HTTP — NodePort/LB TCP.

---

## Product use-cases

- Аналитик MarketPulse бьёт в Trino через Ingress с ноутбука.
- CH HTTP 8123 — NodePort для `clickhouse-client`/DBeaver на host.
- Внутри кластера consumers **никогда** не ходят на NodePort — только ClusterIP DNS.

---

## Interview Q&A

**Q: Зачем Service, если есть Pod IP?**  
A: Pod IP эфемерны; Service даёт стабильный DNS + load balancing по endpoints.

**Q: ClusterIP vs headless?**  
A: ClusterIP — виртуальный VIP; headless (`clusterIP: None`) — DNS A-записи на каждый pod (нужно для sticky peer discovery).

**Q: Ingress заменяет Service?**  
A: Нет. Ingress маршрутизирует на Service, Service — на Pods.
