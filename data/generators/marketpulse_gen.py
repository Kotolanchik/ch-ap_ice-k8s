# -*- coding: utf-8 -*-
"""MarketPulse — orders / products / sellers generators."""

from __future__ import annotations

import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional

from common import get_faker, iso, random_past_ts, write_csv, write_json

ORDER_STATUSES = ["pending", "paid", "shipped", "delivered", "cancelled"]
CATEGORIES = ["electronics", "home", "fashion", "grocery", "sports", "books"]
CURRENCIES = ["USD", "EUR", "RUB", "GBP"]


def gen_sellers(count: int = 10, seed: Optional[int] = None) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    sellers = []
    for i in range(count):
        sellers.append(
            {
                "seller_id": f"SLR-{i:04d}",
                "name": fake.company(),
                "country": fake.country_code(),
                "rating": round(fake.pyfloat(min_value=3.0, max_value=5.0), 2),
            }
        )
    return sellers


def gen_products(
    count: int = 30,
    *,
    sellers: Optional[List[Dict[str, Any]]] = None,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    if sellers is None:
        sellers = gen_sellers(max(5, count // 5), seed)
    products = []
    for i in range(count):
        seller = fake.random_element(elements=sellers)
        products.append(
            {
                "sku_id": f"SKU-{i:05d}",
                "title": fake.catch_phrase(),
                "category": fake.random_element(elements=CATEGORIES),
                "seller_id": seller["seller_id"],
                "list_price_cents": fake.random_int(min=199, max=99999),
            }
        )
    return products


def gen_price_history(
    products: List[Dict[str, Any]],
    points_per_sku: int = 3,
    seed: Optional[int] = None,
) -> List[Dict[str, Any]]:
    fake = get_faker(seed)
    rows: List[Dict[str, Any]] = []
    for p in products:
        base = p["list_price_cents"]
        for _ in range(points_per_sku):
            promo = fake.boolean(chance_of_getting_true=25)
            price = int(base * fake.pyfloat(min_value=0.7, max_value=1.1)) if promo else base
            rows.append(
                {
                    "sku_id": p["sku_id"],
                    "ts": iso(random_past_ts(fake, days=60)),
                    "price_cents": max(50, price),
                    "promo": promo,
                }
            )
    return rows


def gen_orders(
    count: int = 50,
    *,
    products: Optional[List[Dict[str, Any]]] = None,
    sellers: Optional[List[Dict[str, Any]]] = None,
    seed: Optional[int] = None,
) -> tuple[List[Dict[str, Any]], List[Dict[str, Any]]]:
    fake = get_faker(seed)
    if sellers is None:
        sellers = gen_sellers(max(5, count // 5), seed)
    if products is None:
        products = gen_products(max(20, count), sellers=sellers, seed=seed)

    orders: List[Dict[str, Any]] = []
    items: List[Dict[str, Any]] = []

    for _ in range(count):
        order_id = str(uuid.uuid4())
        n_items = fake.random_int(min=1, max=4)
        chosen = [fake.random_element(elements=products) for _ in range(n_items)]
        currency = fake.random_element(elements=CURRENCIES)
        total = 0
        seller_id = chosen[0]["seller_id"]
        for p in chosen:
            qty = fake.random_int(min=1, max=5)
            unit = p["list_price_cents"]
            total += qty * unit
            items.append(
                {
                    "order_id": order_id,
                    "sku_id": p["sku_id"],
                    "qty": qty,
                    "unit_price_cents": unit,
                }
            )
        orders.append(
            {
                "order_id": order_id,
                "buyer_id": f"BUY-{fake.random_int(min=1, max=9999):04d}",
                "seller_id": seller_id,
                "status": fake.random_element(elements=ORDER_STATUSES),
                "ordered_at": iso(random_past_ts(fake, days=30)),
                "total_cents": total,
                "currency": currency,
            }
        )
    return orders, items


def generate(count: int = 50, out_dir: Path | str = "data/out/marketpulse", seed: Optional[int] = None) -> Dict[str, Path]:
    out = Path(out_dir)
    sellers = gen_sellers(max(8, count // 6), seed)
    products = gen_products(max(20, count), sellers=sellers, seed=seed)
    prices = gen_price_history(products, points_per_sku=3, seed=seed)
    orders, items = gen_orders(count, products=products, sellers=sellers, seed=seed)

    paths = {
        "sellers": write_json(out / "sellers.json", sellers),
        "products": write_csv(out / "products.csv", products),
        "price_history": write_json(out / "price_history.json", prices),
        "orders": write_json(out / "orders.json", orders),
        "order_items": write_csv(out / "order_items.csv", items),
    }
    return paths


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="Generate MarketPulse sample data")
    parser.add_argument("--count", type=int, default=50)
    parser.add_argument("--out", type=str, default="data/out/marketpulse")
    parser.add_argument("--seed", type=int, default=None)
    args = parser.parse_args()
    written = generate(count=args.count, out_dir=args.out, seed=args.seed)
    for name, path in written.items():
        print(f"{name}: {path}")
