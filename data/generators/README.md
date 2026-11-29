# Генераторы данных (data generators) — PolyLake

Синтетические события для трёх доменов. UTF-8 JSON/CSV. Работают **offline** (офлайн — без Docker и брокера).

## Setup

Из корня репозитория:

```bash
python -m pip install -r requirements.txt
```

## CLI

```bash
# Все домены, 100 записей каждый → data/out
python data/generators/run_all.py --domain all --count 100 --out data/out

# Один домен
python data/generators/run_all.py --domain transitpulse --count 50 --out data/out

# Фиксированный seed (начальное наполнение) для воспроизводимости
python data/generators/run_all.py --domain marketpulse --count 20 --seed 42
```

Обёртки:

```powershell
.\scripts\generate-data.ps1 -Domain all -Count 100
./scripts/generate-data.sh --domain sensorgrid --count 200
```

## Modules

| File | Role |
|------|------|
| `common.py` | Faker, seed (начальное наполнение), write helpers, MinIO stub (заглушка) |
| `transitpulse_gen.py` | trips, vehicles, stops |
| `marketpulse_gen.py` | orders, products, sellers |
| `sensorgrid_gen.py` | devices, telemetry |
| `run_all.py` | argparse CLI |

## Output layout

```
data/out/
  transitpulse/trips.json …
  marketpulse/orders.json …
  sensorgrid/telemetry.json …
```

Небольшие seed-фикстуры в git: `data/seeds/`.

## Optional Kafka / MinIO

`common.py` содержит stub (заглушка) `produce_kafka` и `upload_to_minio`. По умолчанию генераторы пишут только на диск. Включите флаги в CLI позже или вызывайте helpers из своих скриптов, когда Compose поднят.
