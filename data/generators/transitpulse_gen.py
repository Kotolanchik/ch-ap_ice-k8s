# -*- coding: utf-8 -*-
"""TransitPulse — trip / vehicle / stop event generators."""

from __future__ import annotations

import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional

from common import (
    add_minutes,
    get_faker,
    iso,
    random_past_ts,
    write_csv,
    write_json,
)

VEHICLE_TYPES = ["bus", "tram", "metro", "scooter", "bike"]
TRIP_STATUSES = ["completed", "active", "cancelled"]
EVENT_TYPES = ["start", "checkpoint", "end", "cancel"]


def gen_stops(count: int = 20, seed: Optional[int] = None) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    stops = []
    for i in range(count):
        stops.append(
            {
                "stop_id": f"STOP-{i:04d}",
                "name": fake.street_name() + " Hub",
                "lat": float(fake.latitude()),
                "lon": float(fake.longitude()),
                "zone": fake.random_element(elements=("A", "B", "C", "D")),
            }
        )
    return stops


def gen_vehicles(count: int = 15, seed: Optional[int] = None) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    vehicles = []
    for i in range(count):
        vtype = fake.random_element(elements=VEHICLE_TYPES)
        vehicles.append(
            {
                "vehicle_id": f"VEH-{i:04d}",
                "type": vtype,
                "plate": fake.license_plate(),
                "capacity": fake.random_int(min=1, max=80) if vtype in ("bus", "tram", "metro") else 1,
                "status": fake.random_element(elements=("available", "in_service", "maintenance")),
            }
        )
    return vehicles


def gen_fares(seed: Optional[int] = None) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    zones = ["A", "B", "C", "D"]
    fares = []
    fid = 0
    for z_from in zones:
        for z_to in zones:
            fares.append(
                {
                    "fare_id": f"FARE-{fid:03d}",
                    "zone_from": z_from,
                    "zone_to": z_to,
                    "base_cents": fake.random_int(min=50, max=300),
                    "per_km_cents": fake.random_int(min=10, max=80),
                }
            )
            fid += 1
    return fares


def gen_trips(
    count: int = 50,
    *,
    vehicles: Optional[List[Dict[str, Any]]] = None,
    stops: Optional[List[Dict[str, Any]]] = None,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    if vehicles is None:
        vehicles = gen_vehicles(max(5, count // 5), seed)
    if stops is None:
        stops = gen_stops(max(10, count // 3), seed)

    trips: List[Dict[str, Any]] = []
    for _ in range(count):
        vehicle = fake.random_element(elements=vehicles)
        start_stop = fake.random_element(elements=stops)
        end_stop = fake.random_element(elements=stops)
        start_ts = random_past_ts(fake, days=14)
        status = fake.random_element(elements=TRIP_STATUSES)
        duration = fake.random_int(min=5, max=90)
        end_ts = add_minutes(start_ts, duration) if status == "completed" else None
        distance_m = fake.random_int(min=200, max=25000)
        fare_cents = fake.random_int(min=50, max=2500)

        trips.append(
            {
                "trip_id": str(uuid.uuid4()),
                "vehicle_id": vehicle["vehicle_id"],
                "user_id": f"USR-{fake.random_int(min=1, max=9999):04d}",
                "start_ts": iso(start_ts),
                "end_ts": iso(end_ts) if end_ts else None,
                "distance_m": distance_m,
                "fare_cents": fare_cents,
                "status": status,
                "start_lat": start_stop["lat"],
                "start_lon": start_stop["lon"],
                "end_lat": end_stop["lat"] if end_ts else None,
                "end_lon": end_stop["lon"] if end_ts else None,
                "start_stop_id": start_stop["stop_id"],
                "end_stop_id": end_stop["stop_id"] if end_ts else None,
            }
        )
    return trips


def gen_trip_events(
    trips: List[Dict[str, Any]],
    *,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    events: List[Dict[str, Any]] = []
    for trip in trips:
        events.append(
            {
                "event_id": str(uuid.uuid4()),
                "trip_id": trip["trip_id"],
                "event_type": "start",
                "ts": trip["start_ts"],
                "lat": trip["start_lat"],
                "lon": trip["start_lon"],
            }
        )
        if trip["status"] == "completed" and trip.get("end_ts"):
            if fake.boolean(chance_of_getting_true=40):
                events.append(
                    {
                        "event_id": str(uuid.uuid4()),
                        "trip_id": trip["trip_id"],
                        "event_type": "checkpoint",
                        "ts": trip["start_ts"],
                        "lat": trip["start_lat"],
                        "lon": trip["start_lon"],
                    }
                )
            events.append(
                {
                    "event_id": str(uuid.uuid4()),
                    "trip_id": trip["trip_id"],
                    "event_type": "end",
                    "ts": trip["end_ts"],
                    "lat": trip["end_lat"],
                    "lon": trip["end_lon"],
                }
            )
        elif trip["status"] == "cancelled":
            events.append(
                {
                    "event_id": str(uuid.uuid4()),
                    "trip_id": trip["trip_id"],
                    "event_type": "cancel",
                    "ts": trip["start_ts"],
                    "lat": trip["start_lat"],
                    "lon": trip["start_lon"],
                }
            )
    return events


def generate(count: int = 50, out_dir: Path | str = "data/out/transitpulse", seed: Optional[int] = None) -> Dict[str, Path]:
    """Generate TransitPulse datasets and write JSON/CSV. Returns written paths."""
    out = Path(out_dir)
    stops = gen_stops(max(10, count // 3), seed)
    vehicles = gen_vehicles(max(5, count // 5), seed)
    fares = gen_fares(seed)
    trips = gen_trips(count, vehicles=vehicles, stops=stops, seed=seed)
    events = gen_trip_events(trips, seed=seed)

    paths = {
        "stops": write_json(out / "stops.json", stops),
        "vehicles": write_csv(out / "vehicles.csv", vehicles),
        "fares": write_json(out / "fares.json", fares),
        "trips": write_json(out / "trips.json", trips),
        "trip_events": write_json(out / "trip_events.json", events),
    }
    return paths


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="Generate TransitPulse sample data")
    parser.add_argument("--count", type=int, default=50)
    parser.add_argument("--out", type=str, default="data/out/transitpulse")
    parser.add_argument("--seed", type=int, default=None)
    args = parser.parse_args()
    written = generate(count=args.count, out_dir=args.out, seed=args.seed)
    for name, path in written.items():
        print(f"{name}: {path}")
