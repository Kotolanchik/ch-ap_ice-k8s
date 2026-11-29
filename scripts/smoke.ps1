#Requires -Version 5.1
<#
.SYNOPSIS
  PolyLake smoke checks: MinIO, Redpanda, ClickHouse HTTP + SELECT 1.
#>
$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
$failed = 0

function Ok($msg) { Write-Host "  [OK] $msg" -ForegroundColor Green }
function Fail($msg) { Write-Host "  [FAIL] $msg" -ForegroundColor Red; $script:failed++ }

Write-Host "==> PolyLake smoke" -ForegroundColor Cyan

# MinIO
try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:9000/minio/health/live" -UseBasicParsing -TimeoutSec 5
    if ($r.StatusCode -eq 200) { Ok "MinIO health/live" } else { Fail "MinIO status $($r.StatusCode)" }
} catch {
    Fail "MinIO unreachable: $_"
}

# Redpanda admin / Kafka via rpk
try {
    docker exec polylake-redpanda rpk cluster health 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { Ok "Redpanda cluster health" } else { Fail "Redpanda rpk health" }
} catch {
    Fail "Redpanda: $_"
}

# ClickHouse: prefer HTTP from host; on Windows Docker Desktop the published :8123
# proxy sometimes returns empty replies — fall back to docker exec (native client).
$chHttpOk = $false
try {
    $ping = Invoke-WebRequest -Uri "http://127.0.0.1:8123/ping" -UseBasicParsing -TimeoutSec 5
    if ($ping.Content.Trim() -eq "Ok.") {
        Ok "ClickHouse /ping (HTTP)"
        $chHttpOk = $true
    } else {
        Write-Host "  [WARN] ClickHouse HTTP ping body: $($ping.Content)" -ForegroundColor Yellow
    }
} catch {
    Write-Host "  [WARN] ClickHouse HTTP ping failed: $_" -ForegroundColor Yellow
}

if (-not $chHttpOk) {
    try {
        $out = docker exec polylake-ch-01 clickhouse-client -q "SELECT 1" 2>$null
        if ($LASTEXITCODE -eq 0 -and $out.Trim() -eq "1") {
            Ok "ClickHouse SELECT 1 (docker exec fallback)"
        } else {
            Fail "ClickHouse SELECT via docker exec => $out"
        }
    } catch {
        Fail "ClickHouse docker exec: $_"
    }
} else {
    try {
        $q = Invoke-WebRequest -Uri "http://127.0.0.1:8123/?query=SELECT%201" -UseBasicParsing -TimeoutSec 5
        if ($q.Content.Trim() -eq "1") { Ok "ClickHouse SELECT 1 (HTTP)" } else { Fail "SELECT 1 => $($q.Content)" }
    } catch {
        Fail "ClickHouse SELECT HTTP: $_"
    }
}

if ($failed -eq 0) {
    Write-Host "==> Smoke PASSED" -ForegroundColor Green
    Exit 0
} else {
    Write-Host "==> Smoke FAILED ($failed checks)" -ForegroundColor Red
    Exit 1
}
