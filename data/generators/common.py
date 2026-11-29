# -*- coding: utf-8 -*-
"""Shared utilities for PolyLake data generators."""

from __future__ import annotations

import csv
import json
import os
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Iterable, Mapping, Optional, Sequence

from faker import Faker

# ---------------------------------------------------------------------------
# Seeding
# ---------------------------------------------------------------------------

_FAKER: Optional[Faker] = None


def get_faker(seed: Optional[int] = None, locale: str = "en_US") -> Faker:
    """Return a module-level Faker instance; re-seed when seed is provided."""
    global _FAKER
    if _FAKER is None or seed is not None:
        _FAKER = Faker(locale)
        if seed is not None:
            Faker.seed(seed)
            random.seed(seed)
            _FAKER.seed_instance(seed)
    return _FAKER


def seed_all(seed: int) -> Faker:
    """Seed Faker + random for reproducible runs."""
    return get_faker(seed=seed)


# ---------------------------------------------------------------------------
# Time helpers
# ---------------------------------------------------------------------------


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def random_past_ts(faker: Faker, days: int = 30) -> datetime:
    """Timezone-aware UTC timestamp within the last `days` days."""
    naive = faker.date_time_between(start_date=f"-{days}d", end_date="now")
    return naive.replace(tzinfo=timezone.utc)


def iso(ts: datetime) -> str:
    if ts.tzinfo is None:
        ts = ts.replace(tzinfo=timezone.utc)
    return ts.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def add_minutes(ts: datetime, minutes: int) -> datetime:
    return ts + timedelta(minutes=minutes)


# ---------------------------------------------------------------------------
# IO
# ---------------------------------------------------------------------------


def ensure_dir(path: Path | str) -> Path:
    p = Path(path)
    p.mkdir(parents=True, exist_ok=True)
    return p


def write_json(path: Path | str, rows: Sequence[Mapping[str, Any]], *, indent: int = 2) -> Path:
    path = Path(path)
    ensure_dir(path.parent)
    with path.open("w", encoding="utf-8") as f:
        json.dump(list(rows), f, ensure_ascii=False, indent=indent)
        f.write("\n")
    return path


def write_jsonl(path: Path | str, rows: Iterable[Mapping[str, Any]]) -> Path:
    path = Path(path)
    ensure_dir(path.parent)
    with path.open("w", encoding="utf-8") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
    return path


def write_csv(path: Path | str, rows: Sequence[Mapping[str, Any]], fieldnames: Optional[Sequence[str]] = None) -> Path:
    path = Path(path)
    ensure_dir(path.parent)
    if not rows:
        ensure_dir(path.parent)
        path.write_text("", encoding="utf-8")
        return path
    if fieldnames is None:
        fieldnames = list(rows[0].keys())
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames, extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            flat = {k: _csv_cell(row.get(k)) for k in fieldnames}
            writer.writerow(flat)
    return path


def _csv_cell(value: Any) -> Any:
    if value is None:
        return ""
    if isinstance(value, (dict, list)):
        return json.dumps(value, ensure_ascii=False)
    return value


# ---------------------------------------------------------------------------
# MinIO helpers (stubs — real boto3 when endpoint reachable)
# ---------------------------------------------------------------------------


def minio_client(
    endpoint_url: Optional[str] = None,
    access_key: Optional[str] = None,
    secret_key: Optional[str] = None,
    region_name: str = "us-east-1",
):
    """
    Build a boto3 S3 client for MinIO.
    Defaults: http://127.0.0.1:9000, minioadmin/minioadmin
    """
    try:
        import boto3
        from botocore.client import Config
    except ImportError as exc:  # pragma: no cover
        raise RuntimeError("boto3 is required for MinIO helpers") from exc

    endpoint_url = endpoint_url or os.environ.get("MINIO_ENDPOINT", "http://127.0.0.1:9000")
    access_key = access_key or os.environ.get("MINIO_ROOT_USER", "minioadmin")
    secret_key = secret_key or os.environ.get("MINIO_ROOT_PASSWORD", "minioadmin")

    return boto3.client(
        "s3",
        endpoint_url=endpoint_url,
        aws_access_key_id=access_key,
        aws_secret_access_key=secret_key,
        region_name=region_name,
        config=Config(signature_version="s3v4"),
    )


def upload_to_minio(
    local_path: Path | str,
    bucket: str,
    key: str,
    *,
    endpoint_url: Optional[str] = None,
) -> str:
    """Upload a file to MinIO. Returns s3 URI. Stub-safe: raises if unreachable."""
    client = minio_client(endpoint_url=endpoint_url)
    local_path = Path(local_path)
    client.upload_file(str(local_path), bucket, key)
    return f"s3://{bucket}/{key}"


def ensure_bucket(bucket: str, *, endpoint_url: Optional[str] = None) -> None:
    client = minio_client(endpoint_url=endpoint_url)
    existing = [b["Name"] for b in client.list_buckets().get("Buckets", [])]
    if bucket not in existing:
        client.create_bucket(Bucket=bucket)


# ---------------------------------------------------------------------------
# Kafka helpers (optional)
# ---------------------------------------------------------------------------


def produce_kafka(
    topic: str,
    messages: Sequence[Mapping[str, Any]],
    *,
    bootstrap_servers: Optional[str] = None,
) -> int:
    """
    Produce JSON messages to Redpanda/Kafka.
    Returns count sent. Requires kafka-python.
    """
    try:
        from kafka import KafkaProducer
    except ImportError as exc:  # pragma: no cover
        raise RuntimeError("kafka-python is required for produce_kafka") from exc

    bootstrap_servers = bootstrap_servers or os.environ.get("KAFKA_BOOTSTRAP", "127.0.0.1:9092")
    producer = KafkaProducer(
        bootstrap_servers=bootstrap_servers,
        value_serializer=lambda v: json.dumps(v, ensure_ascii=False).encode("utf-8"),
    )
    sent = 0
    for msg in messages:
        producer.send(topic, msg)
        sent += 1
    producer.flush()
    producer.close()
    return sent


# ---------------------------------------------------------------------------
# ClickHouse ping helper
# ---------------------------------------------------------------------------


def clickhouse_query(sql: str, *, host: str = "127.0.0.1", port: int = 8123) -> Any:
    """Run a simple query via clickhouse-connect (HTTP)."""
    import clickhouse_connect

    client = clickhouse_connect.get_client(host=host, port=port)
    return client.query(sql).result_rows
