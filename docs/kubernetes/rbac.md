# RBAC (Role-Based Access Control — ролевой доступ) для PolyLake (Spark operator style)

## Объекты

| Объект | Назначение |
|--------|------------|
| **ServiceAccount** (учётная запись для pod в API) | Идентичность pod'а в API |
| **Role / ClusterRole** (роль / кластерная роль — набор permissions) | Набор permissions (verbs на resources) |
| **RoleBinding / ClusterRoleBinding** (привязка роли к SA) | Связка SA ↔ Role |

Принцип least privilege: compaction job не должен удалять namespaces.

---

## ServiceAccount (учётная запись для pod в API)

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: polylake-spark
  namespace: polylake
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: polylake-consumer
  namespace: polylake
```

Pods:

```yaml
spec:
  serviceAccountName: polylake-spark
```

---

## Пример Role для Spark jobs (упрощённо)

Если используете Spark-on-K8s / operator, controller создаёт executor pods:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: spark-job-runner
  namespace: polylake
rules:
  - apiGroups: [""]
    resources: ["pods", "services", "configmaps", "persistentvolumeclaims"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: ["batch"]
    resources: ["jobs"]
    verbs: ["get", "list", "watch", "create", "delete"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: spark-job-runner
  namespace: polylake
subjects:
  - kind: ServiceAccount
    name: polylake-spark
    namespace: polylake
roleRef:
  kind: Role
  name: spark-job-runner
  apiGroup: rbac.authorization.k8s.io
```

Для **Spark Operator** (CRD `SparkApplication`) нужны права на CRD + часто ClusterRole — смотрите чарт оператора; на собесе скажите: «оператор требует widen RBAC, jobs — узкий SA».

---

## Что не давать ingest-consumer

- `*` на `secrets` кластера
- delete nodes / namespaces
- create ClusterRoleBinding

Consumer читает Secret через mount (kubelet), ему не нужно `get secrets` API, если не использует client-go для этого.

---

## Product narrative

- TransitPulse correction job — SA `polylake-spark` в namespace `polylake`.
- Генераторы в `polylake-gen` — отдельный SA без доступа к **PVC** (PersistentVolumeClaim — запрос постоянного тома) ClickHouse.
- Audit: кто создал Job compaction — по SA + Event history.

---

## Interview Q&A

**Q: Role vs ClusterRole?**  
A: Role — namespaced; ClusterRole — cluster-wide (nodes, CRDs, все ns).

**Q: Почему не default SA?**  
A: default часто over-privileged в старых кластерах; явный SA проще аудитить.

**Q: RBAC защищает MinIO данные?**  
A: Нет. RBAC — Kubernetes API. MinIO защищают ключи + NetPol + bucket policy.
