# Airflow (ожидаемый контур оркестрации)

Каталог зарезервирован для DAG Apache Airflow учебного стенда PolyLake.

HTML-курс ссылается сюда из главы
[`course/parts/wiring/04-airflow.html`](../course/parts/wiring/04-airflow.html)
и сценария mart reload
[`course/parts/wiring/06-mart-reload.html`](../course/parts/wiring/06-mart-reload.html).

## Ожидаемая структура (sibling / follow-up)

```text
airflow/
  dags/
    polylake_mart_reload.py   # sensor → spark/etl → CH load → marts → notify BI
    polylake_iceberg_maintenance.py
  README.md
```

## Контракт для Platform DE

- Task **идемпотентны** (повтор безопасен).
- **XCom** — только метаданные (`snapshot_id`, paths), не датасеты.
- **Pools** ограничивают параллелизм к ClickHouse / Spark.
- Reload витрин: выбрать Iceberg tag/snapshot → load CH → rebuild marts → DQ → BI refresh.

Пока DAG нет, проходите runbook устно по главе курса.
