# Troubleshooting playbook

| Симптом | Куда смотреть | Типичная причина |
|---------|---------------|------------------|
| CrashLoopBackOff | `kubectl logs`, `describe` | bad config, OOM |
| Pending | Events, PVC | нет StorageClass/node |
| ImagePullBackOff | describe | typo/tag, private registry |
| OOMKilled | `lastState.reason` | limits слишком низкие |
| CH не Ready | /ping, mounts | volume permissions |

```bash
kubectl -n polylake get pods
kubectl -n polylake describe pod <name>
kubectl -n polylake logs <name> --previous
```

## Вопросы

1. Разница Pending vs ContainerCreating?
2. Как понять, что PVC не bound?
3. Evicted pods — disk pressure?
