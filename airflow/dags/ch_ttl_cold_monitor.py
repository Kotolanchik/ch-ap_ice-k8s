"""
DAG: ch_ttl_cold_monitor
------------------------
Учебный DAG: документирует и (опционально) проверяет TTL → cold volume path.

Практики:
- Идемпотентность (повторный прогон без дублей бизнес-эффекта): SELECT-only +
  опциональный MATERIALIZE TTL на демо-таблице — повтор безопасен.
- Backfill: не применим (нет партиций по ds); логический «as-of» — возраст ts в parts.
- Не двигает прод-данные: только demo.sg_ttl_cold_volume при наличии.

Запуск стека: docker compose --profile analytics up -d
UI: http://127.0.0.1:8088
"""

from __future__ import annotations

from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.operators.python import PythonOperator

DEFAULT_ARGS = {
    "owner": "polylake",
    "depends_on_past": False,
    "retries": 1,
    "retry_delay": timedelta(minutes=2),
}


def _explain_ttl_cold(**_context):
    print(
        """
        TTL cold path (PolyLake):
        1) storage.xml → disks default + cold, policy hot_cold|tiered
        2) CREATE TABLE ... TTL ts + INTERVAL 7 DAY TO VOLUME 'cold'
           SETTINGS storage_policy = 'hot_cold'
        3) INSERT aged + fresh rows (разные PARTITION BY toYYYYMMDD)
        4) ALTER MATERIALIZE TTL; смотреть system.parts.disk_name
        SQL: clickhouse/sql/30_ttl_to_cold_volume.sql
        Docs: docs/clickhouse/ttl-cold-volume.md
        """
    )


with DAG(
    dag_id="ch_ttl_cold_monitor",
    description="Educational monitor for ClickHouse TTL TO VOLUME cold path",
    default_args=DEFAULT_ARGS,
    start_date=datetime(2026, 1, 1),
    schedule=None,  # manual / curriculum trigger
    catchup=False,  # backfill note: catchup off — нет исторических dag runs
    tags=["clickhouse", "ttl", "education"],
) as dag:
    explain = PythonOperator(
        task_id="explain_ttl_cold_path",
        python_callable=_explain_ttl_cold,
    )

    # Идемпотентная проверка: только чтение system.parts / disks
    check_disks = BashOperator(
        task_id="check_ch_disks_and_parts",
        bash_command=(
            "curl -sf 'http://clickhouse-01:8123/?query="
            "SELECT%20name%2Cpath%20FROM%20system.disks%20FORMAT%20PrettyCompact' "
            "|| echo 'ClickHouse unreachable from Airflow network'"
        ),
    )

    optional_materialize = BashOperator(
        task_id="optional_materialize_ttl_demo",
        bash_command=(
            "curl -sf 'http://clickhouse-01:8123/?query="
            "EXISTS%20TABLE%20demo.sg_ttl_cold_volume' | grep -q 1 && "
            "curl -sf 'http://clickhouse-01:8123/?' "
            "--data-binary \"ALTER TABLE demo.sg_ttl_cold_volume MATERIALIZE TTL\" "
            "|| echo 'demo table missing — run sql/30_ttl_to_cold_volume.sql first'"
        ),
    )

    explain >> check_disks >> optional_materialize
