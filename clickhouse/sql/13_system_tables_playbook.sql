-- =============================================================================
-- 13_system_tables_playbook.sql — debugging playbook через system.*
-- Документация: docs/clickhouse/system-tables.md, monitoring.md
-- Требует, чтобы demo-таблицы из других скриптов уже существовали (опционально).
-- =============================================================================

CREATE DATABASE IF NOT EXISTS demo;

-- 0) Демо-таблица, если репо только что клонировали
CREATE TABLE IF NOT EXISTS demo.ops_probe
(
    ts DateTime,
    domain LowCardinality(String),
    value Float64
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (domain, ts);

INSERT INTO demo.ops_probe
SELECT now() - number, if(number % 2 = 0, 'TransitPulse', 'SensorGrid'), number
FROM numbers(1000);

-- 1) Too many parts / размер таблиц
SELECT
    database,
    table,
    count() AS parts,
    sum(rows) AS rows,
    formatReadableSize(sum(bytes_on_disk)) AS bytes
FROM system.parts
WHERE active AND database = 'demo'
GROUP BY database, table
ORDER BY sum(bytes_on_disk) DESC;

-- 2) Детали parts
SELECT
    table,
    partition,
    name,
    rows,
    bytes_on_disk,
    disk_name,
    delete_ttl_info_min,
    modification_time
FROM system.parts
WHERE active AND database = 'demo'
ORDER BY bytes_on_disk DESC
LIMIT 30;

-- 3) Текущие merges
SELECT database, table, elapsed, progress, num_parts, result_part_name
FROM system.merges;

-- 4) Активные процессы
SELECT
    query_id,
    user,
    elapsed,
    read_rows,
    memory_usage,
    substring(query, 1, 120) AS query_preview
FROM system.processes;

-- 5) Тяжёлые запросы (если query_log включён)
SELECT
    event_time,
    query_duration_ms,
    read_rows,
    memory_usage,
    exception,
    substring(query, 1, 100) AS query_preview
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_date >= today() - 1
ORDER BY query_duration_ms DESC
LIMIT 20;

-- 6) Метрики
SELECT metric, value
FROM system.metrics
WHERE metric IN ('Query', 'Merge', 'TCPConnection', 'HTTPConnection', 'PartMutation')
ORDER BY metric;

SELECT metric, value
FROM system.asynchronous_metrics
WHERE metric LIKE '%Disk%'
   OR metric LIKE '%Replica%'
   OR metric LIKE '%MemoryAvailable%'
ORDER BY metric
LIMIT 40;

-- 7) Кластер / реплики (пусто на single-node — это нормально)
SELECT cluster, shard_num, replica_num, host_name, is_local
FROM system.clusters
LIMIT 50;

SELECT database, table, is_leader, total_replicas, active_replicas, absolute_delay, queue_size
FROM system.replicas;

-- 8) Словари
SELECT name, status, element_count, last_exception
FROM system.dictionaries;

-- 9) Каталог demo-объектов (безопасно, без зависимости от других скриптов)
SELECT
    name,
    engine,
    total_rows,
    total_bytes
FROM system.tables
WHERE database = 'demo'
ORDER BY name;

-- 10) Events counters (с момента старта сервера)
SELECT event, value
FROM system.events
WHERE event IN (
    'InsertedRows',
    'InsertedBytes',
    'MergedRows',
    'QueryTimeMicroseconds',
    'FailedQuery',
    'RejectedInserts'
)
ORDER BY event;
