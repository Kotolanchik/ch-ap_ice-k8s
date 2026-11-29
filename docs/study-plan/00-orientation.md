# Фаза 00 — Ориентация и bootstrap (первичный запуск стенда)

## Цель фазы

Понять **что где лежит** в репозитории PolyLake, поднять локальный стенд через **Docker Compose** (описание мультиконтейнерного приложения), прогнать **smoke** (дымовая проверка — быстрый health-check стека) и увидеть, как три домена связаны потоком данных. После фазы ты запускаешь лаборатории ClickHouse без «куда кликать дальше».

## Почему эта фаза сейчас

Без работающего Compose нельзя выполнить SQL из `clickhouse/sql/`. Без карты репо легко утонуть в 70+ статьях `docs/`. Kubernetes и глубокий Iceberg **не нужны** на старте — политика проекта **local-first** (сначала ноутбук, облако отложено): см. [`docs/architecture/local-vs-cloud.md`](../architecture/local-vs-cloud.md).

---

## Чеклист тем

- [ ] Структура репозитория и роль каждой верхней папки
- [ ] Три домена: TransitPulse, MarketPulse, SensorGrid
- [ ] Стек: MinIO, Redpanda, ClickHouse (+ Keeper), зачем каждый слой
- [ ] **bootstrap** (первичный запуск) → smoke → **seed** (фикстуры — маленькие датасеты в git) / generators
- [ ] Data-flow: **hot path** (горячий путь — CH) vs **cold path** (холодный путь — Iceberg)
- [ ] Где искать теорию vs runnable артефакты

---

## Точные файлы

### Карта и архитектура

| Путь | Зачем открыть |
|------|---------------|
| [`README.md`](../../README.md) | Обзор, быстрый старт, статус фаз |
| [`docs/PROJECT_MAP.md`](../PROJECT_MAP.md) | Что / где / зачем / как по всем путям |
| [`docs/architecture/overview.md`](../architecture/overview.md) | E2E-картина платформы |
| [`docs/architecture/data-flow.md`](../architecture/data-flow.md) | Потоки событий и слои хранения |
| [`docs/architecture/local-vs-cloud.md`](../architecture/local-vs-cloud.md) | Почему local-first, без Yandex Cloud в v1 |
| [`docs/domains/README.md`](../domains/README.md) | Конвенции доменов |
| [`docs/domains/transitpulse.md`](../domains/transitpulse.md) | Мобильность |
| [`docs/domains/marketpulse.md`](../domains/marketpulse.md) | Маркетплейс |
| [`docs/domains/sensorgrid.md`](../domains/sensorgrid.md) | IoT |

### Compose и скрипты

| Путь | Зачем |
|------|-------|
| [`compose/README.md`](../../compose/README.md) | Порты, тома, чеклист запуска |
| [`compose/docker-compose.yml`](../../compose/docker-compose.yml) | MinIO + Redpanda + ClickHouse (+ Keeper) |
| [`compose/.env.example`](../../compose/.env.example) | Шаблон переменных |
| [`scripts/bootstrap.ps1`](../../scripts/bootstrap.ps1) / `.sh` | Каталоги + up + бакеты/топики |
| [`scripts/smoke.ps1`](../../scripts/smoke.ps1) / `.sh` | Health-check стека |
| [`scripts/generate-data.ps1`](../../scripts/generate-data.ps1) / `.sh` | Обёртка генераторов |

### Данные

| Путь | Зачем |
|------|-------|
| [`data/seeds/README.md`](../../data/seeds/README.md) | Офлайн-выборки без генератора |
| [`data/generators/README.md`](../../data/generators/README.md) | Как устроены генераторы |
| [`data/generators/run_all.py`](../../data/generators/run_all.py) | Точка входа |
| `data/generators/transitpulse_gen.py` | События TransitPulse |
| `data/generators/marketpulse_gen.py` | События MarketPulse |
| `data/generators/sensorgrid_gen.py` | Телеметрия SensorGrid |
| `data/generators/common.py` | Общие хелперы |
| [`requirements.txt`](../../requirements.txt) | Python-зависимости |

### Индексы теории (пока только знать, куда ходить)

| Путь | Когда углубляться |
|------|-------------------|
| [`docs/clickhouse/README.md`](../clickhouse/README.md) | Фазы 01–04 |
| [`docs/iceberg/README.md`](../iceberg/README.md) | Фазы 05–07 |
| [`docs/kubernetes/README.md`](../kubernetes/README.md) | Фаза 08 |
| [`lakehouse/README.md`](../../lakehouse/README.md) | Фазы 05–07 |
| [`k8s/README.md`](../../k8s/README.md) | Фаза 08 |
| [`clickhouse/README.md`](../../clickhouse/README.md) | Конфиги + SQL |

---

## Hands-on (практика)

### Упражнение A — bootstrap (первичный запуск) стенда

1. Из корня репо:
   ```powershell
   python -m pip install -r requirements.txt
   .\scripts\bootstrap.ps1
   .\scripts\smoke.ps1
   ```
2. Открой `compose/README.md` и запиши порты: MinIO API/консоль, Redpanda Kafka, ClickHouse HTTP/native.
3. **Наблюдай:** контейнеры `up`, smoke проходит (MinIO, Redpanda, `SELECT` в CH).
4. **Ответь:** какие бакеты MinIO создаёт bootstrap и зачем `warehouse` vs `raw` vs `clickhouse-backups`? (подсказка: PROJECT_MAP + compose README)

### Упражнение B — seed-фикстуры без генератора

1. Прочитай `data/seeds/README.md`.
2. Найди JSON/CSV для каждого домена под `data/seeds/`.
3. **Ответь:** чем seeds отличаются от `data/out/` (выход генераторов, в `.gitignore`)?

### Упражнение C — Генерация (опционально)

```powershell
.\scripts\generate-data.ps1 -Count 100
# или один домен:
.\scripts\generate-data.ps1 -Count 50 -Domain transitpulse
```

**Наблюдай:** куда пишутся файлы; какие топики/имена доменов фигурируют в `run_all.py` и `*_gen.py`.

### Упражнение D — Нарисовать data-flow

На одном листе (или Mermaid) свяжи:

`generators/seeds → Redpanda → ClickHouse` и `writers → Iceberg на MinIO → readers (Trino/CH)`.

Сверь с [`docs/architecture/data-flow.md`](../architecture/data-flow.md).

### Упражнение E — Первый SQL в ClickHouse

```powershell
docker exec -i polylake-clickhouse clickhouse-client --query "SELECT version()"
```

Убедись, что клиент отвечает. Полный MergeTree — в фазе 01.

---

## Продуктовые сценарии

| Домен | Что понять на ориентации |
|-------|--------------------------|
| **TransitPulse** | Топики `transitpulse.*`, поездки как поток событий |
| **MarketPulse** | Заказы/SKU; позже словари в CH |
| **SensorGrid** | Высокий кардинал телеметрии; позже TTL и cold Iceberg |

Прочитай по одной странице домена — достаточно «о чём продукт», DDL разберёшь в фазах 01/05.

---

## Self-check / вопросы к интервью

1. Чем **lakehouse** (озеро данных — Iceberg на object storage плюс SQL-слой) в PolyLake отличается от «просто ClickHouse»?
2. Зачем MinIO, если есть ClickHouse?
3. Зачем Redpanda, если можно INSERT напрямую в CH?
4. Что такое **ClickHouse Keeper** (координатор реплик, аналог ZooKeeper для CH) и зачем он в Compose?
5. Почему Phase 5 (облако) отложена — что говорит local-vs-cloud?
6. Где runnable SQL ClickHouse и где SQL Iceberg?

---

## Exit criteria (можно идти в фазу 01)

- [ ] `bootstrap` и `smoke` успешно проходят на твоей машине
- [ ] Можешь назвать 5 верхнеуровневых папок и их роль
- [ ] Можешь в двух предложениях описать каждый домен
- [ ] Знаешь порты CH HTTP и MinIO
- [ ] Открывал PROJECT_MAP и architecture/overview
- [ ] Выполнил `SELECT version()` против локального ClickHouse

**Следующая фаза:** [`01-clickhouse-foundations.md`](01-clickhouse-foundations.md)
