# -*- coding: utf-8 -*-
"""CLI: run PolyLake domain generators."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

# Allow running as `python data/generators/run_all.py` from repo root
_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

import marketpulse_gen  # noqa: E402
import sensorgrid_gen  # noqa: E402
import transitpulse_gen  # noqa: E402
from common import seed_all  # noqa: E402

DOMAINS = ("transitpulse", "marketpulse", "sensorgrid")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="PolyLake data generators — TransitPulse / MarketPulse / SensorGrid",
    )
    parser.add_argument(
        "--domain",
        choices=[*DOMAINS, "all"],
        default="all",
        help="Which domain to generate (default: all)",
    )
    parser.add_argument(
        "--count",
        type=int,
        default=50,
        help="Approximate number of primary rows per domain (default: 50)",
    )
    parser.add_argument(
        "--out",
        type=str,
        default="data/out",
        help="Output root directory (default: data/out)",
    )
    parser.add_argument(
        "--seed",
        type=int,
        default=None,
        help="Optional RNG seed for reproducibility",
    )
    return parser.parse_args(argv)


def run(domain: str, count: int, out_root: Path, seed: int | None) -> None:
    if seed is not None:
        seed_all(seed)

    targets = DOMAINS if domain == "all" else (domain,)
    for name in targets:
        out_dir = out_root / name
        print(f"==> Generating {name} (count={count}) → {out_dir}")
        if name == "transitpulse":
            paths = transitpulse_gen.generate(count=count, out_dir=out_dir, seed=seed)
        elif name == "marketpulse":
            paths = marketpulse_gen.generate(count=count, out_dir=out_dir, seed=seed)
        else:
            # sensorgrid: use count as telemetry volume
            paths = sensorgrid_gen.generate(count=max(count, count), out_dir=out_dir, seed=seed)
        for label, path in paths.items():
            print(f"    {label}: {path}")


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    out_root = Path(args.out)
    run(domain=args.domain, count=args.count, out_root=out_root, seed=args.seed)
    print("Done.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
