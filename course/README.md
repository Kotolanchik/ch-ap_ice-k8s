# PolyLake Expert Textbook

Офлайн HTML-учебник для **Data Engineer** и **Platform Data Engineer**: ClickHouse, Apache Iceberg (открытый табличный формат озера данных), Apache Spark, Trino, Kubernetes (K8s — оркестратор контейнеров), Data Vault 2.0, Airflow и BI — на живом стенде PolyLake.

Стиль терминов — [`docs/STYLE_RU.md`](../docs/STYLE_RU.md). Голос — [`VOICE.md`](VOICE.md) / [`docs/TEACHER_VOICE.md`](../docs/TEACHER_VOICE.md).

## Как открыть (обязательно из корня репозитория)

Кнопки **«Открыть файл»** и эталонные ответы подгружают SQL/YAML через `fetch`. Сервер должен отдавать и `course/`, и `clickhouse/`, и `lakehouse/`.

1. Останови старый сервер, если он был запущен с `--directory course` (иначе `http://127.0.0.1:8765/course/` даст 404).
2. Из **корня репозитория** (не из `course/`):

```bash
cd /path/to/ch-ap_ice-k8s
python -m http.server 8765
```

3. Открой в браузере: **http://127.0.0.1:8765/course/**

**Не** используй `python -m http.server 8765 --directory course` и **не** открывай `http://127.0.0.1:8765/` как «корень курса» при сервере из корня репо — корень сайта тогда это репозиторий, курс лежит по пути `/course/`. С `--directory course` путь `/course/` и `/clickhouse/sql/…` будут 404.

## Карта курса (Parts)

| Part | Тема | Путь |
|------|------|------|
| **0** | Ориентация: обложка, [самое главное](essentials.html), [глоссарий](glossary.html) | `index.html`, … |
| **I** | ClickHouse (исчерпывающе), в т.ч. **TTL → cold volume** | `parts/ch/` |
| **II** | Apache Iceberg | `parts/iceberg/` |
| **III** | Apache Spark | `parts/spark/` |
| **IV** | Trino | `parts/trino/` |
| **V** | Kubernetes | `parts/k8s/` |
| **VI** | Wiring, **Data Vault 2.0**, **Airflow**, **BI**, **mart reload / snapshot switch** | `parts/wiring/` |
| **VII** | [Best practices](best-practices.html), лабы, [interview](parts/practice/02-interview-matrix.html) | `best-practices.html`, `parts/practice/` |

Legacy-файлы в `chapters/01–12` сохранены как архив; канон — `parts/` + Part 0.

## Навигация и UX

- Постоянный левый sidebar: PARTS → главы, collapse, фильтр, подсветка текущей.
- Top bar: Prev / Next, breadcrumb, «Наверх»; на мобиле — collapse.
- Мини-TOC на длинных главах.
- Модалки: просмотр файла из репо + эталонный ответ на собесе.
- В каждой главе: **Итоги главы**, **Сделай руками (необязательно)**, **Что произойдёт, если сделать руками**.
- У таблиц — **легенда** колонок; у кода — панели с `hl-add` и сносками.

## Assets

| Путь | Назначение |
|------|------------|
| `assets/css/course.css` | Стили + sidebar/modals/legends |
| `assets/js/curriculum.js` | Карта Parts → главы |
| `assets/js/nav.js` | Shell: sidebar, topbar, mini-TOC |
| `assets/js/modals.js` | File viewer + interview popup |
| `assets/js/interview-answers.js` | Банк эталонных ответов |
| `assets/js/mermaid.min.js` | Mermaid 10.x |
| `assets/img/*.svg` | Схемы |
| `_gen_shell.py` / `_gen_pages.py` | Генераторы HTML (пересборка контента) |

## Координация с sibling-артефактами

Ожидаемые пути (могут появиться в Compose/репо параллельно):

| Путь | Назначение |
|------|------------|
| `airflow/dags/` | DAG оркестрации, в т.ч. mart reload |
| `bi/` (metabase или superset) | Дашборды над CH marts |
| `clickhouse/sql/07_ttl_to_disk_volume.sql` | TTL TO VOLUME / cold tier |
| `clickhouse/sql/28_iceberg_read.sql` | Чтение Iceberg → задел под reload |

Главы Part VI ссылаются на эти пути кнопками «Открыть файл».

## Quality bar

- Русский поясняющий текст; жаргон при первом упоминании с расшифровкой.
- Не оставлять тонкие stub-главы в `parts/`.
- Голос преподавателя: аналогия → модель → пример → собес.
