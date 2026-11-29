param([switch]$PrepareOnly)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'prepare-cloud-opera.ps1') -PrepareOnly:$PrepareOnly
& (Join-Path $PSScriptRoot 'designs\search_home\Install-DesktopShortcut.ps1') -Overwrite
