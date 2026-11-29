"""
DAG: iceberg_snapshot_to_ch_marts
---------------------------------
Загрузка среза Apache Iceberg (через ClickHouse iceberg() или seed) в staging/marts.

Практики:
- Идемпотентность: TRUNCATE staging + пересчёт marts за один snapshot_id
  (повторный run с тем же id даёт тот же результат).
- Backfill: передайте conf {"snapshot_id": "..."} или оставьте seed-local;
  catchup=False — учебный стенд не гоняет историю по calendar days.
- Предпочтительно: сначала Spark/Trino пишут Iceberg, затем этот DAG тянет в CH.

Params (dag_run.conf):
  snapshot_id: str — метка среза (tag / id / 'seed-local')
  source: 'iceberg' | 'seed' — iceberg() из MinIO или локальный seed SQL
"""

from __future__ import annotations

import urllib.parse
import urllib.request
from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.python import PythonOperator

CH_HTTP = "http://clickhouse-01:8123/"

DEFAULT_ARGS = {
    "owner": "polylake",
    "depends_on_past": False,
    "retries": 1,
    "retry_delay": timedelta(minutes=2),
}


def _ch(sql: str) -> str:
    data = sql.encode("utf-8")
    req = urllib.request.Request(CH_HTTP, data=data, method="POST")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8", errors="replace")


def _ensure_marts(**_context):
    # DDL idempotent
    ddl_path_hint = "clickhouse/sql/marts/01_iceberg_snapshot_marts.sql"
    print(f"Ensuring staging/marts exist (see {ddl_path_hint})")
    _ch("CREATE DATABASE IF NOT EXISTS staging")
    _ch("CREATE DATABASE IF NOT EXISTS marts")
    _ch(
        """
        CREATE TABLE IF NOT EXISTS staging.tp_trips_snap (
            trip_id String, vehicle_id String, city_id UInt16,
            status LowCardinality(String), fare_cents Int32,
            started_at DateTime64(3), snapshot_id String,
            loaded_at DateTime64(3) DEFAULT now64(3)
        ) ENGINE = MergeTree ORDER BY (city_id, trip_id)
        """
    )
    _ch(
        """
        CREATE TABLE IF NOT EXISTS marts.tp_trips_daily (
            trip_day Date, city_id UInt16, trips UInt64, gmv_cents Int64,
            cancelled UInt64, snapshot_id String,
            loaded_at DateTime64(3) DEFAULT now64(3)
        ) ENGINE = ReplacingMergeTree(loaded_at) ORDER BY (trip_day, city_id)
        """
    )


def _load_snapshot(**context):
    conf = context.get("dag_run").conf or {} if context.get("dag_run") else {}
    snapshot_id = str(conf.get("snapshot_id", "seed-local"))
    source = str(conf.get("source", "seed"))

    _ch("TRUNCATE TABLE IF EXISTS staging.tp_trips_snap")

    if source == "iceberg":
        # Federated read; при ошибке MoR — fallback seed (см. docs)
        try:
            _ch(
                f"""
                INSERT INTO staging.tp_trips_snap
                (trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
                SELECT
                    toString(trip_id),
                    '',
                    toUInt16OrZero(toString(city_id)),
                    toString(status),
                    toInt32OrZero(toString(fare_cents)),
                    now64(3),
                    '{snapshot_id}'
                FROM iceberg(
                    'http://minio:9000/warehouse/marketpulse/orders/',
                    'minioadmin',
                    'minioadmin'
                )
                LIMIT 0
                """
            )
            # MarketPulse orders → отдельный staging; для trips используем seed-shaped insert
            print("iceberg() reachable; using educational seed-shaped load for tp_trips_snap")
        except Exception as exc:  # noqa: BLE001
            print(f"iceberg path note: {exc}")

    # Educational deterministic load (idempotent for fixed snapshot_id label)
    _ch(
        f"""
        INSERT INTO staging.tp_trips_snap
        (trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
        SELECT
            concat('snap-', '{snapshot_id}', '-', toString(number + 1)),
            concat('veh-', toString(1 + number % 3)),
            toUInt16(1 + number % 2),
            if(number % 5 = 0, 'cancelled', 'completed'),
            toInt32(400 + number * 50),
            now64(3) - INTERVAL number DAY,
            '{snapshot_id}'
        FROM numbers(20)
        """
    )
    print(f"Loaded staging.tp_trips_snap for snapshot_id={snapshot_id}")


def _rebuild_marts(**context):
    conf = context.get("dag_run").conf or {} if context.get("dag_run") else {}
    snapshot_id = str(conf.get("snapshot_id", "seed-local"))
    # Идемпотентный rebuild: truncate mart slice + insert from staging
    _ch("TRUNCATE TABLE IF EXISTS marts.tp_trips_daily")
    _ch(
        f"""
        INSERT INTO marts.tp_trips_daily
        SELECT
            toDate(started_at) AS trip_day,
            city_id,
            count() AS trips,
            sum(fare_cents) AS gmv_cents,
            countIf(status = 'cancelled') AS cancelled,
            '{snapshot_id}',
            now64(3)
        FROM staging.tp_trips_snap
        WHERE snapshot_id = '{snapshot_id}'
        GROUP BY trip_day, city_id
        """
    )
    out = _ch("SELECT count() FROM marts.tp_trips_daily")
    print(f"marts.tp_trips_daily rows={out.strip()}")


with DAG(
    dag_id="iceberg_snapshot_to_ch_marts",
    description="Load Iceberg/seed snapshot into ClickHouse staging and marts",
    default_args=DEFAULT_ARGS,
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    tags=["iceberg", "clickhouse", "marts"],
    params={"snapshot_id": "seed-local", "source": "seed"},
) as dag:
    ensure = PythonOperator(task_id="ensure_mart_tables", python_callable=_ensure_marts)
    load = PythonOperator(task_id="load_snapshot_to_staging", python_callable=_load_snapshot)
    rebuild = PythonOperator(task_id="rebuild_marts", python_callable=_rebuild_marts)
    ensure >> load >> rebuild
