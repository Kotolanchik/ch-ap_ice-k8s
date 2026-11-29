#Requires -Version 5.1
<#
.SYNOPSIS
  Run PolyLake Python generators.
.PARAMETER Domain
  transitpulse | marketpulse | sensorgrid | all
.PARAMETER Count
  Primary row count
.PARAMETER Out
  Output directory
.PARAMETER Seed
  Optional RNG seed
#>
param(
    [ValidateSet("all", "transitpulse", "marketpulse", "sensorgrid")]
    [string]$Domain = "all",
    [int]$Count = 50,
    [string]$Out = "data/out",
    [int]$Seed = -1
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$py = Get-Command python -ErrorAction SilentlyContinue
if (-not $py) { $py = Get-Command python3 -ErrorAction SilentlyContinue }
if (-not $py) { throw "Python not found on PATH" }

$argsList = @(
    "data/generators/run_all.py",
    "--domain", $Domain,
    "--count", "$Count",
    "--out", $Out
)
if ($Seed -ge 0) {
    $argsList += @("--seed", "$Seed")
}

Write-Host "==> python $($argsList -join ' ')" -ForegroundColor Cyan
& $py.Source @argsList
if ($LASTEXITCODE -ne 0) { throw "generate-data failed" }
Write-Host "==> Done" -ForegroundColor Green
