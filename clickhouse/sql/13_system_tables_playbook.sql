-- 13 System tables playbook (отладка на интервью)
SELECT 'parts' AS section;
SELECT database, table, partition, rows, bytes_on_disk, active
FROM system.parts
WHERE active AND database IN ('demo', 'bench')
ORDER BY bytes_on_disk DESC
LIMIT 20;

SELECT 'merges' AS section;
SELECT database, table, elapsed, progress, num_parts, total_size_bytes_compressed
FROM system.merges
LIMIT 20;

SELECT 'query_log recent' AS section;
SELECT
    type,
    event_time,
    query_duration_ms,
    read_rows,
    read_bytes,
    result_rows,
    substring(query, 1, 120) AS query_preview
FROM system.query_log
WHERE type = 'QueryFinish'
ORDER BY event_time DESC
LIMIT 15;

SELECT 'processes' AS section;
SELECT query_id, user, elapsed, read_rows, memory_usage, substring(query, 1, 80)
FROM system.processes;

SELECT 'metrics snapshot' AS section;
SELECT metric, value
FROM system.metrics
WHERE metric IN ('Query', 'Merge', 'TCPConnection', 'HTTPConnection', 'ReplicatedParts')
ORDER BY metric;
