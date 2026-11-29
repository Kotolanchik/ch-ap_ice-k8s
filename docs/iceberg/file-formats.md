# File format (файловый формат — Parquet/ORC/Avro) и сжатие в Iceberg

Iceberg отделяет **table format** (формат таблицы — версии и метаданные над файлами) от **file format**. Одна таблица обычно пишет один primary format (часто Parquet), но спецификация допускает Avro/ORC.

---

## Сравнение

| Format | Сильные стороны | Слабые | PolyLake default |
|--------|-----------------|--------|------------------|
| **Parquet** | Колоночный, отличный predicate pushdown, экосистема | Хуже для row-oriented частых update без deletes | **Да** |
| **ORC** | Силён в Hive/Tez мире, индексы/stripes | Чуть уже экосистема вне Hadoop | Опционально |
| **Avro** | Отличен для row, schema в файле, Kafka-friendly | Хуже analytical scans | Landing/staging, не silver OLAP |

Для analytical lake (все три домена) — **Parquet**.

```sql
CREATE TABLE ...
TBLPROPERTIES ('write.format.default' = 'parquet');
```

---

## Compression codecs

| Codec | Скорость | Сжатие | Когда |
|-------|----------|--------|-------|
| **Snappy** | Быстрый | Среднее | Интерактивные читатели, CPU bound |
| **ZSTD** | Средне | Лучше Snappy | **Рекомендуется** для SensorGrid cold |
| **Gzip** | Медленнее | Хорошее | Legacy |
| **LZ4** | Очень быстрый | Слабее | Low latency paths |

Пример свойства:

```
write.parquet.compression-codec=zstd
```

**SensorGrid:** телеметрия огромная → ZSTD экономит MinIO и сетевой scan.  
**MarketPulse clicks:** можно Snappy, если CPU дешевле диска на ноутбуке kind.  
**TransitPulse trips:** ZSTD; GPS raw тоже ZSTD.

---

## Размер файлов

Целевой размер data file часто **128–512 MB** после compaction.

| Слишком мелкие | Слишком крупные |
|----------------|-----------------|
| Медленный planning, много S3 GET | Долгий rewrite одной строки (CoW), плохой parallelism |

Связка: [compaction-and-maintenance.md](./compaction-and-maintenance.md).

---

## Row groups / stripe sizing

- Parquet row group слишком маленький → overhead.
- Слишком большой → хуже predicate skip, больше памяти у reader.
- Типичный ориентир: 64–256 MB row group в контексте target file size; точные флаги — в writer Spark.

Sort внутри файла по filter-колонкам (device_id, product_id) улучшает min/max stats.

---

## Когда Avro всё же нужен

1. Kafka value serialization до Spark.
2. Schema registry совместимость.
3. Промежуточный landing, затем `INSERT SELECT` в Parquet Iceberg.

Не храните silver `telemetry` в Avro «потому что стриминг».

---

## Interview Q&A

**Q: Iceberg = Parquet?**  
A: Нет. Iceberg может использовать Parquet/ORC/Avro; Parquet — самый частый выбор.

**Q: Можно ли смешать Parquet и ORC в одной таблице?**  
A: Спека допускает разные форматы в разных файлах, но operationally лучше один default format.

**Q: Влияет ли codec на schema evolution?**  
A: Нет напрямую. Codec — про bytes; schema — про field IDs в metadata + file footers.
