# Pre-warms host D3D12 driver PSOs for pipelines recorded during gameplay,
# matching the exact environment flags used by -Optimized (VICTORY_PORT_CBV=1 + Radeon).
param(
    [switch]$All,
    [switch]$Again,
    [ValidateSet('release', 'diag')][string]$Build = 'release'
)
$ErrorActionPreference = 'Stop'
$env:VICTORY_PORT_CBV = '1'
$env:VICTORY_NO_RT_TRACE = '1'
$env:VICTORY_D3D12_ADAPTER = 'Radeon'
$victory = Join-Path $PSScriptRoot "..\target\$Build\victory.exe"
$argsList = @('warm')
if (-not $All) { $argsList += '--used' }
if ($Again) { $argsList += '--again' }

Push-Location (Join-Path $PSScriptRoot '..')
try {
    & $victory @argsList
} finally {
    Pop-Location
}
