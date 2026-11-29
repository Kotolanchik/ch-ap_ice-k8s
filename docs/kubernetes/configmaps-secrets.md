# ConfigMaps и Secrets

## ConfigMap — несекретная конфигурация

Примеры PolyLake:

- `clickhouse-config` — `config.xml` / `users.xml` фрагменты, remote_servers
- `kafka-endpoints` — bootstrap servers `redpanda:9092`
- `iceberg-catalog` — URI REST `http://iceberg-rest:8181`
- Генераторы: topic names, rates, domain flags

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: iceberg-catalog
  namespace: polylake
data:
  CATALOG_URI: "http://iceberg-rest:8181/"
  WAREHOUSE: "s3://polylake-warehouse/"
  S3_ENDPOINT: "http://minio:9000"
```

Монтирование:

- `envFrom.configMapRef` — простые key/value
- `volumeMount` — файлы конфигов CH (`/etc/clickhouse-server/config.d/`)

---

## Secret — чувствительные данные

| Secret | Содержимое |
|--------|------------|
| `minio-credentials` | `access-key`, `secret-key` |
| `clickhouse-users` | пароли default/analyst |
| `registry-pull` | pull credentials (если private) |

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: minio-credentials
  namespace: polylake
type: Opaque
stringData:
  access-key: minioadmin
  secret-key: minioadmin
```

В git репозитории — **только example** (`*.env.example`), не боевые значения. Для kind demo допустимы дефолты MinIO, но в рассказе на собесе подчеркните: External Secrets / sealed-secrets / SOPS.

---

## ClickHouse configs

Паттерн:

1. ConfigMap с `config.d/minio.xml` — disk S3 для Iceberg/cold.
2. Secret с паролями пользователей.
3. StatefulSet монтирует оба.

Смена ConfigMap **не всегда** автоматически рестартит pod — нужен rollouts/trigger (checksum annotation в Helm — частый приём).

---

## MinIO keys в Spark/Trino

Одинаковый Secret монтируется в:

- Spark CronJob compaction
- Trino catalog properties (через env substitution / template)
- ClickHouse S3 disk

Ротация ключа = обновить Secret + rollout всех consumers.

---

## Interview Q&A

**Q: Чем Secret отличается от ConfigMap технически?**  
A: По сути оба etcd-объекты; Secret — отдельный тип, base64 в API, RBAC/encryption at rest политики строже. Не считайте Secret «криптосейфом» без encryption at rest.

**Q: Можно ли ConfigMap на 10MB XML?**  
A: Лимит объекта ~1MiB. Большие конфиги — образ, PVC или разбиение.

**Q: Как не засветить секреты в CI logs?**  
A: Не `echo`, использовать masked vars, не коммитить `stringData` прод-ключей.
