#Requires -Version 5.1
<#
.SYNOPSIS
  PolyLake bootstrap: dirs, compose up, wait health, create MinIO buckets & Redpanda topics.
#>
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

Write-Host "==> PolyLake bootstrap (root: $Root)" -ForegroundColor Cyan

# --- dirs ---
$dirs = @(
    "data/out",
    "data/seeds/transitpulse",
    "data/seeds/marketpulse",
    "data/seeds/sensorgrid",
    "compose"
)
foreach ($d in $dirs) {
    $p = Join-Path $Root $d
    if (-not (Test-Path $p)) {
        New-Item -ItemType Directory -Path $p -Force | Out-Null
        Write-Host "  mkdir $d"
    }
}

# --- .env ---
$envExample = Join-Path $Root "compose\.env.example"
$envFile = Join-Path $Root "compose\.env"
if (-not (Test-Path $envFile)) {
    Copy-Item $envExample $envFile
    Write-Host "  created compose/.env from .env.example"
}

# --- compose up ---
Write-Host "==> docker compose up -d" -ForegroundColor Cyan
docker compose -f compose/docker-compose.yml --env-file compose/.env up -d
if ($LASTEXITCODE -ne 0) { throw "docker compose up failed" }

# --- wait helpers ---
function Wait-HttpOk {
    param([string]$Url, [int]$TimeoutSec = 120)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        try {
            $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3
            if ($r.StatusCode -ge 200 -and $r.StatusCode -lt 500) { return $true }
        } catch {
            Start-Sleep -Seconds 3
        }
    }
    return $false
}

Write-Host "==> Waiting for MinIO..." -ForegroundColor Cyan
if (-not (Wait-HttpOk "http://127.0.0.1:9000/minio/health/live" 120)) {
    Write-Warning "MinIO health not confirmed (continuing)"
} else {
    Write-Host "  MinIO OK"
}

Write-Host "==> Waiting for ClickHouse..." -ForegroundColor Cyan
if (-not (Wait-HttpOk "http://127.0.0.1:8123/ping" 180)) {
    Write-Warning "ClickHouse ping not confirmed (continuing)"
} else {
    Write-Host "  ClickHouse OK"
}

# --- topics via rpk in redpanda container ---
Write-Host "==> Creating Redpanda topics" -ForegroundColor Cyan
$topics = @(
    "transitpulse.trips",
    "transitpulse.vehicles",
    "marketpulse.orders",
    "marketpulse.prices",
    "sensorgrid.telemetry",
    "sensorgrid.alerts"
)
foreach ($t in $topics) {
    docker exec polylake-redpanda rpk topic create $t --brokers redpanda:9092 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  topic $t"
    } else {
        Write-Host "  topic $t (may already exist)"
    }
}

# buckets are created by minio-init; re-run one-shot if needed (ignore native stderr noise)
Write-Host "==> MinIO buckets (via minio-init service)" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
docker compose -f compose/docker-compose.yml --env-file compose/.env up minio-init --no-deps | Out-Null
$ErrorActionPreference = $prevEap

Write-Host "==> Bootstrap complete." -ForegroundColor Green
Write-Host "    Next: .\scripts\smoke.ps1"
Exit 0
