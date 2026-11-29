# Operators pattern: зачем для ClickHouse и Kafka

## Что такое Operator (оператор — контроллер с reconcile-циклом)

**Controller** (контроллер — цикл observe→act в API) + **CRD** (Custom Resource Definition — пользовательский тип ресурса в API): вы пишете желаемое состояние (`ClickHouseInstallation`, `Kafka`), оператор создаёт **StatefulSet** (контроллер для stateful-приложений с стабильной идентичностью)/Service/**PVC** (PersistentVolumeClaim — запрос постоянного тома)/config и чинит отклонения.

```
User → kubectl apply CHI/CR
         ↓
   Operator reconcile loop
         ↓
   Native K8s objects (STS, SVC, PDB, Secrets)
```

---

## Зачем не «голый» StatefulSet для CH

ClickHouse в кластере требует:

- репликацию + Keeper/ZooKeeper;
- корректные `remote_servers` / macros;
- осторожные rolling upgrades;
- шардирование, **probe** (проверка живости/готовности пода), **PDB** (PodDisruptionBudget — лимит одновременных эвакуаций);
- иногда автоматическое добавление реплик.

Ручной **manifest** (манифест — YAML-описание ресурса) быстро разъезжается. **Altinity ClickHouse Operator** (или managed) кодирует best practices.

Для PolyLake v1 допустим skeleton StatefulSet (`k8s/manifests/clickhouse.yaml`) — на собесе объясните путь: *сначала skeleton → потом operator*.

---

## Kafka / Redpanda

| Подход | Плюсы | Минусы |
|--------|-------|--------|
| Redpanda single Deployment/STS | Просто для kind | Не prod HA |
| Strimzi Operator (Kafka) | Настоящий Kafka HA | Тяжелее для ноутбука |
| Redpanda Operator / Helm | Ближе к self-driving | Ещё один CRD |

Consumers (Deployments) **не** требуют operator; брокеры — да, когда HA.

---

## Spark Operator

CR `SparkApplication` → driver/executor pods, **RBAC** (Role-Based Access Control — ролевой доступ), volumes. Удобно для `ingest_transitpulse` / `compact_sensorgrid` без ручного Job YAML каждого разу.

Связь: [rbac.md](./rbac.md), [jobs-cronjobs.md](./jobs-cronjobs.md).

---

## Когда Operator избыточен

- Локальный demo одного контейнера MinIO.
- Одноразовый Job.
- Учебный кластер kind с 8GB RAM — не ставьте 5 операторов сразу.

Фраза: «Operator — для сложного stateful lifecycle; не для каждого **Deployment** (контроллер для stateless-реплик).»

---

## Product mapping

- **ClickHouse operator** → стабильные витрины всех доменов.
- **Kafka/Redpanda operator** → буфер TransitPulse GPS + MarketPulse clicks + SensorGrid telemetry.
- **Spark operator** → Iceberg writers/compaction.

---

## Interview Q&A

**Q: Operator vs Helm?**  
A: Helm — пакетный install/upgrade шаблонов в момент релиза. Operator — непрерывный reconcile. Часто вместе: Helm ставит operator + CR.

**Q: Что такое reconcile (согласование желаемого и фактического)?**  
A: Цикл: observe → diff → act до совпадения status с spec.

**Q: CRD остаётся после удаления оператора?**  
A: Да, пока не удалите CRD; зависшие CR могут мешать — планируйте uninstall.
