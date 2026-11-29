# PolyLake Expert Textbook

Офлайн HTML-учебник по стеку **PolyLake**: ClickHouse, Apache Iceberg (открытый табличный формат озера данных), Kubernetes (K8s — оркестратор контейнеров), Apache Spark и Trino — на живом стенде репозитория.

Стиль терминов — как в [`docs/STYLE_RU.md`](../docs/STYLE_RU.md): при первом упоминании `englishTerm (русский перевод — краткое пояснение)`.

## Как открыть локально

**Вариант A — простой HTTP-сервер (рекомендуется):**

```bash
cd course
python -m http.server 8765
```

Открой в браузере: `http://127.0.0.1:8765/`

Из корня репозитория:

```bash
python -m http.server 8765 --directory course
```

**Вариант B — файл напрямую:** открой `course/index.html` двойным щелчком. Большинство страниц работает; для Mermaid-диаграмм и части шрифтов надёжнее вариант A.

## Структура

| Путь | Назначение |
|------|------------|
| `index.html` | Обложка, как пользоваться, оглавление |
| `chapters/NN-slug.html` | Главы 01–12 (slug-имена, см. список ниже) |
| `assets/css/course.css` | Учебный dark-slate / teal / amber дизайн |
| `assets/js/nav.js` | Подсветка главы, mobile nav, smooth scroll |
| `assets/js/mermaid.min.js` | Mermaid 10.x локально |
| `assets/img/*.svg` | Опорные образовательные схемы |
| `assets/chapter-shell.html` | Шаблон header/footer/nav/includes |
| `VOICE.md` | Голос преподавателя (tracked) |
| `../docs/TEACHER_VOICE.md` | Та же копия для доки репозитория |

## Список глав

| # | Файл | Тема |
|---|------|------|
| 01 | `01-polylake-map.html` | Карта PolyLake, домены, hot/cold |
| 02 | `02-clickhouse-architecture.html` | Архитектура CH, parts, sparse index |
| 03 | `03-engines-ttl-mv.html` | Движки, TTL (Time To Live — срок жизни данных), MV |
| 04 | `04-cluster-ha.html` | Кластер, shard × replica, HA |
| 05 | `05-iceberg-architecture.html` | Catalog, metadata stack |
| 06 | `06-iceberg-ops.html` | CoW/MoR, time travel, maintenance (обслуживание) |
| 07 | `07-spark-deep-dive.html` | Spark ETL / compaction |
| 08 | `08-trino-deep-dive.html` | Trino ad-hoc / federation |
| 09 | `09-decision-matrix.html` | Spark vs Trino vs ClickHouse |
| 10 | `10-kubernetes-polylake.html` | K8s reconcile, Helm, kind |
| 11 | `11-labs-map.html` | End-to-end labs |
| 12 | `12-interview-matrix.html` | Mock interview |

Шаблон новой главы: копируй `assets/chapter-shell.html` → `chapters/NN-slug.html`, поправь заголовок и пейджер.

## Quality bar (планка качества)

- Язык пояснений — **русский**; жаргон — в каноническом стиле STYLE_RU.
- В главе есть: **цели обучения**, ядро с примерами, блок **«Сделай руками»** (`callout--lab`), блок **«Спросят на собесе»** (`callout--interview`).
- Диаграммы: либо SVG из `assets/img/`, либо Mermaid; подпись объясняет, *что* показать на интервью.
- Код и пути файлов — как в репозитории, без «ломания» ссылок.
- Голос — [`VOICE.md`](VOICE.md) / [`docs/TEACHER_VOICE.md`](../docs/TEACHER_VOICE.md): ясно, структурно, interview-ready.
- Не оставляй пустые TODO-страницы: либо полноценная глава, либо краткий stub «глава готовится» в том же shell.

## Опорные SVG

Минимум в `assets/img/`: `merge-lifecycle`, `sparse-index`, `iceberg-metadata-stack`, `cow-vs-mor`, `shard-x-replica`, `spark-vs-trino-vs-ch`, `k8s-reconcile`, `polylake-dataflow`, `ttl-hot-cold`, `catalog-pointer-swap`.

## Связь со study-plan

Линейный трек в Markdown: [`docs/study-plan/TRACK.md`](../docs/study-plan/TRACK.md). HTML-курс — параллельная «книжная» подача тех же тем с визуалами и голосовым каркасом.
