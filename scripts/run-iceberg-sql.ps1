# Прогон lakehouse/sql/iceberg/*.sql через Spark SQL (Iceberg REST + MinIO).
# Usage (из корня репо):
#   .\scripts\run-iceberg-sql.ps1
#   .\scripts\run-iceberg-sql.ps1 -Only 01,02,03,00

param(
    [string]$Only = ""
)

$ErrorActionPreference = "Stop"
$files = @(
    "01_create_transitpulse.sql",
    "02_create_marketpulse.sql",
    "03_create_sensorgrid.sql",
    "00_seed_demo.sql",
    "04_schema_evolution_demo.sql",
    "05_time_travel_demo.sql",
    "06_partitioning_evolution.sql",
    "07_cow_mor_updates.sql",
    "08_branching_tagging.sql",
    "09_maintenance.sql",
    "10_clustering_zorder.sql",
    "11_metadata_tables.sql",
    "12_acid_concurrency_notes.sql"
)

if ($Only) {
    $want = $Only.Split(",") | ForEach-Object { $_.Trim() }
    $files = $files | Where-Object {
        $n = $_
        $want | Where-Object { $n.StartsWith($_) } | Select-Object -First 1
    }
}

Write-Host "Recreate spark/ch mounts if needed (compose up)..."
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d spark clickhouse-01 clickhouse-02 2>&1 | Out-Host

$fail = 0
foreach ($f in $files) {
    $path = "/opt/polylake/sql/iceberg/$f"
    Write-Host "`n=== $f ===" -ForegroundColor Cyan
    docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh $path
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL $f (exit $LASTEXITCODE)" -ForegroundColor Red
        $fail++
    } else {
        Write-Host "OK $f" -ForegroundColor Green
    }
}

Write-Host "`nDone. Failures: $fail / $($files.Count)"
if ($fail -gt 0) { exit 1 }
exit 0
