# Local vs Cloud — PolyLake Policy

## Principle: local-first

v1 целиком работает **на ноутбуке**:

- Docker Compose: MinIO, Redpanda, ClickHouse (+ Keeper)
- Python generators + seed (начальное наполнение данными) в `data/seeds/`
- Документация и interview checklist

Kubernetes (kind) — phase 4, всё ещё local.

## Why local-first?

1. **Предсказуемость** — нет биллинга, VPN, квот.
2. **Собеседования** — можно показать live demo offline.
3. **Скорость итераций** — recreate stack за минуты.
4. **Портативность** — один репозиторий = полный стенд.

## No Yandex Cloud in v1

Явно **не** входит в v1:

- Yandex Managed ClickHouse / Managed Kafka
- Yandex Object Storage как primary warehouse
- Yandex Managed Kubernetes

Причины: фокус на переносимых open-source компонентах (MinIO ≈ S3 API, Redpanda ≈ Kafka, CH self-hosted). Облако — optional phase 5 с **generic S3 + any K8s**, без привязки к одному вендору в docs v1.

## What maps to cloud later

| Local (v1) | Cloud analogue (phase 5, generic) |
|------------|-------------------------------------|
| MinIO | S3-compatible object storage |
| Redpanda | Kafka / MSK / Redpanda Cloud |
| ClickHouse + Keeper | CH cluster / ClickHouse Cloud |
| kind | EKS / GKE / AKS / … |
| Local generators | Jobs / Functions producing events |

## Rules for contributors

1. Не добавлять в README/compose обязательные шаги с Yandex Cloud.
2. Секреты облака — только в `.env` (gitignore), примеры — `.env.example` без реальных ключей.
3. Любой cloud path документировать отдельно (`docs/architecture/cloud.md` — когда появится), не смешивать с bootstrap (первичная инициализация локального стенда).

## Summary

```
v1:  laptop → Compose → MinIO + Redpanda + CH
v4:  laptop → kind → same components
v5:  cloud-optional, vendor-neutral S3/Kafka/K8s
     ❌ Yandex Cloud not required / not in v1 scope
```
