# Contributing to PolyLake (ch-ap_ice-k8s)

## Принципы

1. **ClickHouse >> Iceberg >> Kubernetes** — глубина документации и демо в этом порядке.
2. Каждый крупный концепт = страница в `docs/` + путь к runnable артефакту (`clickhouse/sql/`, `lakehouse/sql/`, `compose/`).
3. У каждой фичи — продуктовый use-case одного из доменов: TransitPulse, MarketPulse, SensorGrid.
4. Local-first: Docker Compose + kind. Без применения Yandex Cloud в v1.

## Как добавлять материал

### Документация

- Русский язык для всей доки (README, `docs/**`, `*.md` в компонентах). При **первом** упоминании английского жаргона: `englishTerm (русский перевод — краткое объяснение)` — см. [`docs/STYLE_RU.md`](docs/STYLE_RU.md) (действует на всю документацию репозитория; локальная копия для Cursor — `.cursor/rules/russian-docs-terminology.mdc`).
- Голос преподавателя (курс + доки): [`docs/TEACHER_VOICE.md`](docs/TEACHER_VOICE.md) — аналогия → модель → лаба → собес; tracked-копия для git (`.cursor/rules/teacher-voice.mdc` может быть gitignored). HTML-учебник: [`course/`](course/README.md).
- Структура страницы: концепт → когда использовать → доменный сценарий → SQL/YAML → вопросы на интервью → ссылка на артефакт.
- Обновите `docs/PROJECT_MAP.md` и `docs/INTERVIEW_CHECKLIST.md`.

### SQL-демо

- Файлы в `clickhouse/sql/` нумеруйте (`01_...sql`).
- Self-contained: `CREATE DATABASE`, `DROP IF EXISTS`, sample `INSERT`, демонстрационные `SELECT`.
- Комментарии на русском.

### Генераторы

- Общая логика в `data/generators/common.py`.
- CLI через `run_all.py --domain ... --count ... --out ...`.

## Локальная проверка

**bootstrap (первичная инициализация)** поднимает Compose и создаёт бакеты/топики; **smoke (дымовая проверка)** проверяет health-check сервисов.

```powershell
pwsh -File scripts/bootstrap.ps1
pwsh -File scripts/smoke.ps1
python data/generators/run_all.py --count 50 --out data/seeds
```

## PR

- Не коммитьте `.env`, секреты, дампы volumes.
- CI: `.github/workflows/smoke.yml` — дымовая проверка (синтаксис Python + `docker compose config`).
