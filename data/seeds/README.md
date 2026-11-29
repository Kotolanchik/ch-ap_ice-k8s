# seed (начальное наполнение данными) — offline demo fixtures

Небольшие выборки (≈10–50 строк) для каждого домена. Лежат в git — демо работает **без** Docker и без генераторов.

| Domain | Files |
|--------|-------|
| `transitpulse/` | `trips.json`, `trip_events.json`, `stops.json`, `vehicles.csv`, `fares.json` |
| `marketpulse/` | `orders.json`, `order_items.csv`, `products.csv`, `sellers.json`, `price_history.json` |
| `sensorgrid/` | `devices.json`, `sites.json`, `telemetry.csv`, `telemetry.json`, `alerts.json` |

Пересоздать из генераторов:

```bash
python data/generators/run_all.py --domain all --count 25 --out data/seeds --seed 42
```

(Осторожно: перезапишет файлы в `data/seeds/`.)
