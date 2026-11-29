# Чтение Apache Iceberg из ClickHouse

## Концепция

**Apache Iceberg** — table format (табличный формат озера — Parquet/ORC плюс слой метаданных) поверх **object storage** (объектное хранилище — файлы по ключам в S3/MinIO). В PolyLake озеро лежит на **MinIO (S3 API)**; ClickHouse используется как OLAP-движок, который умеет **читать** Iceberg для ad-hoc, сверки и запросов по **cold path** (холодному пути).

Два основных способа:

1. **Table function** `iceberg()` / `icebergS3()` (имя зависит от версии)
2. **Engine Iceberg** — таблица-обёртка над путём/каталогом

Запись в Iceberg из CH исторически ограничена/эволюционирует; в архитектуре PolyLake writers — Spark/Flink, CH — reader (+ свой MergeTree на **hot path** (горячем пути)).

---

## Зачем в PolyLake

| Путь | Технология | SLA |
|------|------------|-----|
| Hot | Kafka → CH MergeTree | секунды |
| Lake | Spark → Iceberg @ MinIO | минуты–часы |
| Federated read | CH `iceberg()` | ad-hoc / backfill check |

**MarketPulse:** сверка дневной выручки CH-витрины vs Iceberg silver.  
**SensorGrid:** редкие forensic-запросы по сырой телеметрии в озере.  
**TransitPulse:** **time travel** (путешествие во времени — чтение снимка таблицы по snapshot id) по маршрутам в Iceberg.

---

## MinIO / S3: доступ

Типичные параметры:

- endpoint: `http://minio:9000`
- keys: MinIO access/secret
- bucket: `polylake` / `iceberg`
- path-style access для MinIO

В `config.d` или именованном collection:

```xml
<named_collections>
  <minio_iceberg>
    <url>http://minio:9000/polylake/warehouse/</url>
    <access_key_id>minioadmin</access_key_id>
    <secret_access_key>minioadmin</secret_access_key>
  </minio_iceberg>
</named_collections>
```

Либо явно в функции (не коммитьте секреты — в демо стенда ok):

```sql
SELECT *
FROM iceberg(
    'http://minio:9000/polylake/warehouse/marketpulse/orders_silver',
    'minioadmin',
    'minioadmin'
)
LIMIT 100;
```

Точный сигнатурный вид (`iceberg` vs `icebergS3`, named collections) сверяйте с версией ClickHouse на стенде.

---

## Table function iceberg()

Идея: указать корень таблицы Iceberg (где `metadata/`).

```sql
-- MarketPulse: чтение silver-заказов
SELECT
    toDate(order_ts) AS day,
    count() AS orders,
    sum(amount) AS revenue
FROM icebergS3(
    'http://minio:9000/polylake/warehouse/marketpulse.db/orders_silver',
    'CSV',  -- формат параметра зависит от overload; часто отдельно credentials
    -- предпочтительно named collection / settings
)
GROUP BY day
ORDER BY day DESC
LIMIT 30;
```

Практически на современном CH чаще:

```sql
SELECT *
FROM s3('https://…/file.parquet')  -- одиночные файлы
-- vs
SELECT * FROM iceberg('s3://bucket/path/to/table');
```

**Важно для интервью:** Iceberg table function читает актуальный **snapshot** (снимок — консистентная версия таблицы в метаданных Iceberg) или указанный id, понимает partition pruning на уровне метаданных Iceberg → меньше list/get объектов.

---

## ENGINE = Iceberg

```sql
CREATE TABLE demo.mp_orders_iceberg
ENGINE = Iceberg('http://minio:9000/polylake/warehouse/marketpulse/orders_silver', 'minioadmin', 'minioadmin');

SELECT count() FROM demo.mp_orders_iceberg;
```

Удобно, когда путь стабилен и права выданы сервисному пользователю. Для локального демо иногда используют обёртки через `S3` + явные parquet paths, но это уже не полная семантика зарегистрированной таблицы Iceberg (без каталога — см. ниже).

---

## Catalogs: REST / Hive / Nessie (обзор)

В «взрослом» **lakehouse** (озеро данных — hot и cold пути в одной платформе) путь таблицы резолвится через **catalog** (каталог — сервис имён и метаданных таблиц):

- Hive Metastore
- REST catalog (каталог по HTTP API)
- Nessie (git-like)
- Glue / Tabular / …

ClickHouse постепенно расширяет поддержку catalog-интеграций. На собеседовании достаточно схемы:

```
Catalog  →  metadata location  →  manifest (манифест — список файлов снимка) lists  →  data files (Parquet on MinIO)
                ▲
                └── ClickHouse iceberg reader
```

PolyLake local: часто filesystem/REST catalog + MinIO без облачного Glue.

---

## Практические ограничения reader-а

1. **Производительность** ниже, чем у локального MergeTree (сеть + parquet + cold)
2. **Предикаты** — чем лучше pruning, тем меньше файлов; всё равно не замена ORDER BY MergeTree
3. **Схема** — evolution в Iceberg; CH должен маппить типы (timestamp, decimal, list…)
4. **Запись** — не строить архитектуру «CH единственный writer в Iceberg» без проверки текущих capabilities
5. **Auth** — IAM/MinIO policies, не world-open buckets

---

## Паттерн сверки CH vs Iceberg

```sql
-- Витрина CH
SELECT day, sum(revenue) FROM demo.mp_revenue_daily GROUP BY day;

-- Озеро
SELECT toDate(order_ts) AS day, sum(amount)
FROM demo.mp_orders_iceberg
GROUP BY day;

-- Diff
SELECT
    coalesce(c.day, i.day) AS day,
    c.rev AS ch_rev,
    i.rev AS ice_rev,
    c.rev - i.rev AS delta
FROM ch_agg AS c
FULL OUTER JOIN ice_agg AS i USING (day)
WHERE delta != 0;
```

Это любимый кейс MarketPulse на system design: dual-write paths + reconciliation.

---

## Time travel (концепт)

Iceberg snapshots позволяют читать «как было». Если версия CH/функции поддерживает snapshot_id / timestamp — используйте для аудита TransitPulse споров. Иначе time travel делают Spark/Trino, а в CH забирают уже подготовленный срез.

---

## Вопросы на собеседовании

- Чем Iceberg отличается от «просто Parquet в S3»?
- Как ClickHouse читает Iceberg с MinIO?
- Почему hot path всё равно MergeTree, а не iceberg()?
- Что такое snapshot и manifest?
- Как сделать сверку витрины и озера (MarketPulse)?
- Ограничения federated read?
- Path-style access — зачем для MinIO?
- Кто пишет в озеро в архитектуре PolyLake?
- Schema evolution: кто consumer должен адаптироваться?
- Когда Trino/Spark предпочтительнее CH для lake query?

## Связанные документы

- [kafka-engine.md](./kafka-engine.md) — hot path
- [backups.md](./backups.md) — S3 также для бэкапов CH (это не Iceberg)
- docs Iceberg в корне `docs/` репозитория
