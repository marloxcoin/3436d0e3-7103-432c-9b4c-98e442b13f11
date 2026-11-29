param([switch]$PrepareOnly)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'prepare-cloud-opera.ps1') -PrepareOnly:$PrepareOnly
