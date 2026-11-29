# Metabase seed note

1. Поднимите `--profile analytics` и дождитесь `http://127.0.0.1:3000`.
2. Прогоните `clickhouse/sql/marts/01_iceberg_snapshot_marts.sql`.
3. Добавьте database ClickHouse → schema/table `marts.tp_trips_daily`.
4. Создайте Question → Bar: `trip_day` × `sum(gmv_cents)`; сохраните в Dashboard «TransitPulse marts».
5. После snapshot-reload обновите дашборд вручную (Metabase не auto-poll в community setup).
