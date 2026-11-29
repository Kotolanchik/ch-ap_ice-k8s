# Helm basics: chart `polylake`

**Helm** (пакетный менеджер K8s) — шаблоны **manifest** (манифест — YAML-описание ресурса) + **values** (параметры чарта) + **release** (установленный экземпляр chart в кластере).

Каркас: `k8s/helm/polylake/`.

```
k8s/helm/polylake/
  Chart.yaml
  values.yaml
  templates/
    namespace.yaml
    _helpers.tpl
    # далее: minio.yaml, clickhouse.yaml, ...
```

---

## Chart (Helm-чарт — пакет шаблонов): Chart.yaml

```yaml
apiVersion: v2
name: polylake
description: PolyLake local-first lakehouse platform
type: application
version: 0.1.0
appVersion: "0.1.0"
```

`version` — версия чарта; `appVersion` — версия приложения.

---

## values (параметры чарта): values.yaml

Централизует доменные флаги:

```yaml
namespace: polylake
minio:
  enabled: true
  persistence:
    size: 20Gi
clickhouse:
  enabled: true
  replicas: 1
redpanda:
  enabled: true
domains:
  transitpulse: true
  marketpulse: true
  sensorgrid: true
compaction:
  sensorgrid:
    schedule: "0 * * * *"
```

Включение/выключение доменов без правки десятка YAML.

---

## templates/_helpers.tpl

Общие именованные шаблоны:

```yaml
{{- define "polylake.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 -}}
{{- end -}}

{{- define "polylake.labels" -}}
app.kubernetes.io/name: {{ include "polylake.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/part-of: polylake
{{- end -}}
```

---

## Команды

```bash
helm lint k8s/helm/polylake
helm template polylake k8s/helm/polylake -f k8s/helm/polylake/values.yaml
helm upgrade --install polylake k8s/helm/polylake -n polylake --create-namespace
helm rollback polylake 1 -n polylake
```

---

## Зачем Helm PolyLake на собесе

1. Один релиз поднимает MinIO+CH+Redpanda+ **CronJob** (задание по расписанию).
2. **values** (параметры чарта) отличают laptop profile vs CI profile (меньше **PVC** (PersistentVolumeClaim — запрос постоянного тома)).
3. Checksum annotations на ConfigMap → авто-rollout.
4. Позже subcharts: bitnami/minio, altinity clickhouse operator **chart** (Helm-чарт — пакет шаблонов).

---

## Interview Q&A

**Q: helm install vs kubectl apply?**  
A: Helm трекает релиз, values, rollback; kubectl — разовые манифесты.

**Q: Что такое release (установленный экземпляр chart в кластере)?**  
A: Экземпляр чарта с именем в кластере (+ secret/configmap истории релизов).

**Q: Go templates в Helm — опасно?**  
A: Сложные шаблоны трудно ревьюить; держите логику в values, шаблоны тонкими.
