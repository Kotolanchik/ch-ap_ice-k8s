"""
DAG: reload_marts_from_snapshot
-------------------------------
Параметризованный truncate/reload витрин из snapshot-id или tag.

Практики:
- Идемпотентность: полный TRUNCATE marts + reload из staging/seed с меткой snapshot.
- Backfill / time travel: conf {"snapshot_id": "<id|tag>", "simulate_bad": true|false}
  — «плохой» срез A → переключение на B и reload (см. demo-snapshot-reload).
- Не мутирует Iceberg; только CH marts (serving — отдача данных потребителям).

Trigger example (Airflow UI → Trigger DAG w/ config):
  {"snapshot_id": "snap-b-good", "simulate_bad": false}
"""

from __future__ import annotations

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
    req = urllib.request.Request(CH_HTTP, data=sql.encode("utf-8"), method="POST")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8", errors="replace")


def _reload(**context):
    conf = context.get("dag_run").conf or {} if context.get("dag_run") else {}
    snapshot_id = str(conf.get("snapshot_id", "snap-b-good"))
    simulate_bad = bool(conf.get("simulate_bad", False))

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

    fare_base = 50 if simulate_bad else 500  # «bad data»: заниженный GMV
    note = "BAD_SLICE" if simulate_bad else "GOOD_SLICE"
    print(f"Reloading marts from snapshot_id={snapshot_id} ({note})")

    _ch("TRUNCATE TABLE IF EXISTS staging.tp_trips_snap")
    _ch("TRUNCATE TABLE IF EXISTS marts.tp_trips_daily")

    _ch(
        f"""
        INSERT INTO staging.tp_trips_snap
        (trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
        SELECT
            concat('{snapshot_id}-', toString(number + 1)),
            concat('veh-', toString(1 + number % 3)),
            toUInt16(1 + number % 2),
            if(number % 5 = 0, 'cancelled', 'completed'),
            toInt32({fare_base} + number * 10),
            now64(3) - INTERVAL number DAY,
            '{snapshot_id}'
        FROM numbers(20)
        """
    )

    _ch(
        f"""
        INSERT INTO marts.tp_trips_daily
        SELECT
            toDate(started_at),
            city_id,
            count(),
            sum(fare_cents),
            countIf(status = 'cancelled'),
            '{snapshot_id}',
            now64(3)
        FROM staging.tp_trips_snap
        GROUP BY 1, 2
        """
    )

    summary = _ch(
        "SELECT snapshot_id, sum(trips), sum(gmv_cents) "
        "FROM marts.tp_trips_daily GROUP BY snapshot_id FORMAT PrettyCompact"
    )
    print(summary)
    print("Refresh Metabase dashboard: http://127.0.0.1:3000")


with DAG(
    dag_id="reload_marts_from_snapshot",
    description="Truncate/reload CH marts from snapshot-id or tag",
    default_args=DEFAULT_ARGS,
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    tags=["clickhouse", "marts", "time-travel"],
    params={"snapshot_id": "snap-b-good", "simulate_bad": False},
) as dag:
    PythonOperator(task_id="truncate_and_reload_marts", python_callable=_reload)
