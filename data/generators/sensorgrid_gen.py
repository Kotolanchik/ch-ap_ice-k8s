# -*- coding: utf-8 -*-
"""SensorGrid — device / telemetry generators."""

from __future__ import annotations

import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional

from common import get_faker, iso, random_past_ts, write_csv, write_json

DEVICE_TYPES = ["temp_humidity", "air_quality", "vibration", "power_meter", "gateway"]
SEVERITIES = ["info", "warning", "critical"]
REGIONS = ["north", "south", "east", "west", "central"]


def gen_sites(count: int = 5, seed: Optional[int] = None) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    sites = []
    for i in range(count):
        sites.append(
            {
                "site_id": f"SITE-{i:03d}",
                "name": fake.city() + " Plant",
                "region": fake.random_element(elements=REGIONS),
            }
        )
    return sites


def gen_devices(
    count: int = 20,
    *,
    sites: Optional[List[Dict[str, Any]]] = None,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    if sites is None:
        sites = gen_sites(max(3, count // 5), seed)
    devices = []
    for i in range(count):
        site = fake.random_element(elements=sites)
        devices.append(
            {
                "device_id": f"DEV-{i:05d}",
                "site_id": site["site_id"],
                "type": fake.random_element(elements=DEVICE_TYPES),
                "firmware": f"{fake.random_int(1, 3)}.{fake.random_int(0, 9)}.{fake.random_int(0, 20)}",
                "registered_at": iso(random_past_ts(fake, days=365)),
            }
        )
    return devices


def gen_telemetry(
    count: int = 100,
    *,
    devices: Optional[List[Dict[str, Any]]] = None,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    if devices is None:
        devices = gen_devices(max(10, count // 10), seed=seed)

    rows: List[Dict[str, Any]] = []
    for _ in range(count):
        device = fake.random_element(elements=devices)
        temp = round(fake.pyfloat(min_value=-10.0, max_value=45.0), 2)
        humidity = round(fake.pyfloat(min_value=10.0, max_value=95.0), 2)
        pm25 = round(fake.pyfloat(min_value=0.0, max_value=150.0), 2)
        rows.append(
            {
                "device_id": device["device_id"],
                "ts": iso(random_past_ts(fake, days=7)),
                "temp_c": temp,
                "humidity": humidity,
                "pm25": pm25,
                "battery_pct": fake.random_int(min=5, max=100),
                "rssi": fake.random_int(min=-110, max=-40),
                "metrics": {
                    "temp_c": temp,
                    "humidity": humidity,
                    "pm25": pm25,
                },
            }
        )
    return rows


def gen_alerts(
    count: int = 15,
    *,
    devices: Optional[List[Dict[str, Any]]] = None,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    if devices is None:
        devices = gen_devices(10, seed=seed)
    codes = ["TEMP_HIGH", "HUMIDITY_HIGH", "PM25_SPIKE", "BATTERY_LOW", "OFFLINE"]
    alerts = []
    for _ in range(count):
        device = fake.random_element(elements=devices)
        alerts.append(
            {
                "alert_id": str(uuid.uuid4()),
                "device_id": device["device_id"],
                "ts": iso(random_past_ts(fake, days=7)),
                "severity": fake.random_element(elements=SEVERITIES),
                "code": fake.random_element(elements=codes),
            }
        )
    return alerts


def generate(count: int = 100, out_dir: Path | str = "data/out/sensorgrid", seed: Optional[int] = None) -> Dict[str, Path]:
    out = Path(out_dir)
    sites = gen_sites(max(3, count // 30), seed)
    devices = gen_devices(max(10, count // 10), sites=sites, seed=seed)
    telemetry = gen_telemetry(count, devices=devices, seed=seed)
    alerts = gen_alerts(max(5, count // 10), devices=devices, seed=seed)

    paths = {
        "sites": write_json(out / "sites.json", sites),
        "devices": write_json(out / "devices.json", devices),
        "telemetry": write_csv(
            out / "telemetry.csv",
            telemetry,
            fieldnames=[
                "device_id",
                "ts",
                "temp_c",
                "humidity",
                "pm25",
                "battery_pct",
                "rssi",
                "metrics",
            ],
        ),
        "telemetry_json": write_json(out / "telemetry.json", telemetry),
        "alerts": write_json(out / "alerts.json", alerts),
    }
    return paths


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="Generate SensorGrid sample data")
    parser.add_argument("--count", type=int, default=100)
    parser.add_argument("--out", type=str, default="data/out/sensorgrid")
    parser.add_argument("--seed", type=int, default=None)
    args = parser.parse_args()
    written = generate(count=args.count, out_dir=args.out, seed=args.seed)
    for name, path in written.items():
        print(f"{name}: {path}")
