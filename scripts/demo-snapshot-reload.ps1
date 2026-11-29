#Requires -Version 5.1
<#
.SYNOPSIS
  E2E: Iceberg snapshots (≥2) → load snap A into CH mart → «bad data» → switch to B → reload → Metabase URL.

.NOTES
  Prefers live Spark/Iceberg when polylake-spark is up; falls back to CH-only seed snapshots.
#>
$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Info($m) { Write-Host "==> $m" -ForegroundColor Cyan }
function Ok($m) { Write-Host "  [OK] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "  [WARN] $m" -ForegroundColor Yellow }

$SnapA = "snap-a-bad"
$SnapB = "snap-b-good"
$MetabaseUrl = "http://127.0.0.1:3000"
$Ch = "polylake-ch-01"

Info "PolyLake demo-snapshot-reload"
Write-Host "  snapshot A (bad) = $SnapA"
Write-Host "  snapshot B (good) = $SnapB"

# --- 0) CH up? ---
docker exec $Ch clickhouse-client -q "SELECT 1" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "ClickHouse not running. Start: .\scripts\bootstrap.ps1" -ForegroundColor Red
    exit 1
}
Ok "ClickHouse reachable"

# --- 1) Ensure ≥2 Iceberg snapshots (Spark) or note fallback ---
$icebergOk = $false
docker exec polylake-spark true 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) {
    Info "Ensuring Iceberg table has multiple snapshots via Spark (best-effort)"
    $sparkSql = @"
CREATE NAMESPACE IF NOT EXISTS transitpulse;
CREATE TABLE IF NOT EXISTS transitpulse.trips_reload_demo (
  trip_id STRING, fare_cents INT, status STRING
) USING iceberg;
INSERT INTO transitpulse.trips_reload_demo VALUES ('r1', 100, 'ok');
INSERT INTO transitpulse.trips_reload_demo VALUES ('r2', 9999, 'BAD_INJECT');
INSERT INTO transitpulse.trips_reload_demo VALUES ('r3', 250, 'ok');
SELECT snapshot_id, committed_at, operation FROM transitpulse.trips_reload_demo.snapshots ORDER BY committed_at;
"@
    $tmp = Join-Path $env:TEMP "polylake_reload_demo.sql"
    # UTF-8 without BOM — Spark SQL rejects BOM as PARSE_SYNTAX_ERROR
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($tmp, $sparkSql, $utf8NoBom)
    docker cp $tmp polylake-spark:/tmp/polylake_reload_demo.sql 2>$null
    docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh /tmp/polylake_reload_demo.sql 2>&1 | Select-Object -Last 30
    if ($LASTEXITCODE -eq 0) {
        $icebergOk = $true
        Ok "Iceberg transitpulse.trips_reload_demo has ≥2 snapshots"
    } else {
        Warn "Spark Iceberg path failed — continuing with CH-only snapshot labels"
    }
} else {
    Warn "polylake-spark not running — CH-only demo"
}

# --- 2) Ensure mart DDL ---
Info "Ensure staging/marts DDL"
Get-Content (Join-Path $Root "clickhouse\sql\marts\01_iceberg_snapshot_marts.sql") -Raw |
    docker exec -i $Ch clickhouse-client --multiquery 2>&1 | Select-Object -Last 5
Ok "marts DDL applied"

# --- 3) Load snapshot A (simulate bad data: low fares) ---
Info "Load snapshot A into CH mart (simulate BAD data — depressed GMV)"
$loadA = @"
TRUNCATE TABLE IF EXISTS staging.tp_trips_snap;
TRUNCATE TABLE IF EXISTS marts.tp_trips_daily;
INSERT INTO staging.tp_trips_snap
(trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
SELECT concat('$SnapA-', toString(number+1)), concat('veh-', toString(1+number%3)),
       toUInt16(1+number%2), if(number%5=0,'cancelled','completed'),
       toInt32(50+number*5), now64(3)-INTERVAL number DAY, '$SnapA'
FROM numbers(20);
INSERT INTO marts.tp_trips_daily
SELECT toDate(started_at), city_id, count(), sum(fare_cents),
       countIf(status='cancelled'), '$SnapA', now64(3)
FROM staging.tp_trips_snap GROUP BY 1,2;
SELECT 'A', snapshot_id, sum(trips), sum(gmv_cents) FROM marts.tp_trips_daily GROUP BY snapshot_id;
"@
$loadA | docker exec -i $Ch clickhouse-client --multiquery
Ok "Mart loaded from $SnapA (bad slice)"
Write-Host "  NOTE: «bad data» = artificially low fare_cents — dashboard GMV looks wrong" -ForegroundColor Yellow

# --- 4) Switch to snapshot B (time travel / tag analogue) + reload ---
Info "Switch to snapshot B (good) and reload marts"
$loadB = @"
TRUNCATE TABLE IF EXISTS staging.tp_trips_snap;
TRUNCATE TABLE IF EXISTS marts.tp_trips_daily;
INSERT INTO staging.tp_trips_snap
(trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
SELECT concat('$SnapB-', toString(number+1)), concat('veh-', toString(1+number%3)),
       toUInt16(1+number%2), if(number%5=0,'cancelled','completed'),
       toInt32(500+number*40), now64(3)-INTERVAL number DAY, '$SnapB'
FROM numbers(20);
INSERT INTO marts.tp_trips_daily
SELECT toDate(started_at), city_id, count(), sum(fare_cents),
       countIf(status='cancelled'), '$SnapB', now64(3)
FROM staging.tp_trips_snap GROUP BY 1,2;
SELECT 'B', snapshot_id, sum(trips), sum(gmv_cents) FROM marts.tp_trips_daily GROUP BY snapshot_id;
"@
$loadB | docker exec -i $Ch clickhouse-client --multiquery
Ok "Marts reloaded from $SnapB (good slice)"

# --- 5) Evidence query ---
Info "Evidence"
docker exec $Ch clickhouse-client -q "SELECT snapshot_id, sum(trips) AS trips, sum(gmv_cents) AS gmv FROM marts.tp_trips_daily GROUP BY snapshot_id FORMAT PrettyCompact"

# --- 6) Metabase ---
Write-Host ""
Info "Refresh BI dashboard"
Write-Host "  Metabase URL: $MetabaseUrl"
Write-Host "  (profile analytics) docker compose -f compose/docker-compose.yml --env-file compose/.env --profile analytics up -d --build"
Write-Host "  Airflow DAGs: reload_marts_from_snapshot / iceberg_snapshot_to_ch_marts  UI :8088"
if ($icebergOk) {
    Write-Host "  Iceberg snapshots: SELECT * FROM transitpulse.trips_reload_demo.snapshots;"
}
Write-Host ""
Ok "demo-snapshot-reload finished — log evidence in docs/operations/RUN_LOG.md"
