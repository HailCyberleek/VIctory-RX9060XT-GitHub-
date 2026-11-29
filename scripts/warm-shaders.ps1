# Pre-compiles all title shaders into the cache with the exact settings used by -Optimized
# (VICTORY_PORT_CBV=1 and Radeon host capabilities) so gameplay starts without translation stutter.
param(
    [string]$GameDir = '',
    [ValidateSet('release', 'diag')][string]$Build = 'release'
)
$ErrorActionPreference = 'Stop'
if (-not $GameDir) {
    $GameDir = $env:VICTORY_GAME_DIR
    $toml = Join-Path $PSScriptRoot '..\victory.toml'
    if (-not $GameDir -and (Test-Path $toml)) {
        $match = Select-String -Path $toml -Pattern "^\s*game_dir\s*=\s*['`"]([^'`"]+)['`"]" | Select-Object -First 1
        if ($match) { $GameDir = $match.Matches[0].Groups[1].Value }
    }
}
if (-not $GameDir -or -not (Test-Path $GameDir)) {
    Write-Host "Pass -GameDir <path of your own copy's folder> or set game_dir in victory.toml."
    exit 1
}
$env:VICTORY_PORT_CBV = '1'
$env:VICTORY_D3D12_ADAPTER = 'Radeon'
$victory = Join-Path $PSScriptRoot "..\target\$Build\victory.exe"

Push-Location (Join-Path $PSScriptRoot '..')
try {
    & $victory shaders $GameDir
} finally {
    Pop-Location
}
