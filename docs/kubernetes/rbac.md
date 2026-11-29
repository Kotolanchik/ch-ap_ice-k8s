# RBAC

## Минимальный набор

- ServiceAccount для Spark/compaction Job
- Role: get/list pods, create jobs в namespace `polylake`
- RoleBinding

Не давайте cluster-admin генераторам.

## Вопросы

1. Role vs ClusterRole?
2. Как проверить права: `kubectl auth can-i`?
3. Impersonation — когда встречается?
