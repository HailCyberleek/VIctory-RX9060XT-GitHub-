# Starts the title with the settings this fork is played with (README.md, "How to run it").
#   scripts\play.ps1 -Exe <path of your own copy's executable>
# -Safe         without the newer, faster ways (the first thing to try when something is wrong)
# -RayTracing   the title's own ray-traced indirect light: lit interiors, about a third slower
# -Fsr4         PC FidelityFX FSR 4 upscaling (native, quality, balanced, performance, ultra-performance)
# -Fsr4K        PC FidelityFX FSR 4 at 3840x2160 (quality, balanced or performance)
# -Output       Output display resolution (2560x1440, 1920x1080, 3840x2160, 1664x936, 1280x720)
# -SeriesS      Xbox Series S profile (~5.7 GB less RAM, smaller/faster textures, ~20% higher FPS)
# -Console      series-x or series-s
# -Optimized    Enables all 5 renderer port patches + 32GB RAM & hybrid P/E-core + RDNA 4 tuning
# -Build        target\release or target\diag (auto-selects available build if not specified)
# -More         other settings: -More @{VICTORY_PANEL='1'}
# Run it from a normal window, not as administrator: the driver then keeps its shader cache elsewhere.
param(
    [string]$Exe = '',
    [switch]$Safe,
    [switch]$RayTracing,
    [switch]$SeriesS,
    [ValidateSet('series-x', 'series-s')][string]$Console = 'series-x',
    [ValidateSet('native', 'quality', 'balanced', 'performance', 'ultra-performance')][string]$Fsr4,
    [ValidateSet('quality', 'balanced', 'performance')][string]$Fsr4K,
    [ValidateSet('1280x720', '1664x936', '1920x1080', '2560x1440', '3840x2160')][string]$Output,
    [switch]$Optimized,
    [switch]$CloseRecorders,
    [ValidateSet('diag', 'release')][string]$Build = 'release',
    [hashtable]$More = @{}
)
if ($SeriesS) { $Console = 'series-s' }
$recorders = @(Get-Process -Name 'Medal', 'MedalEncoder' -ErrorAction SilentlyContinue)
if ($recorders) {
    if ($CloseRecorders) {
        Write-Host "Closing background DXGI capture processes ($($recorders.ProcessName | Select-Object -Unique | Join-String -Separator ', '))..."
        $recorders | Stop-Process -Force -ErrorAction SilentlyContinue
    } else {
        Write-Host "Tip: Medal ($($recorders.Count) processes) is running and hooks D3D12 Present. Pass -CloseRecorders or quit Medal from the tray for smoother frame pacing."
    }
}
$settings = @{
    VICTORY_TEXTURE_NO_WAIT = '1'; VICTORY_RELAY = '2'; VICTORY_WIDE_BACK = '1'; VICTORY_CARD_REHASH_RUNS = '1'
    VICTORY_JOIN_COPIES = '1'; VICTORY_INDIRECT_WINDOW = '1'; VICTORY_RELAY_COPY = '1'; VICTORY_CARD_STEPS = '2'
    VICTORY_INDIRECT_BATCH = '2'; VICTORY_MAP_THREADS = '1'; VICTORY_TITLE_PRIORITIES = '0'; VICTORY_CARD_AWAKE = '1'
    VICTORY_SHOW_AFTER = '1'; VICTORY_AMBIENT = '0.85'; VICTORY_AMBIENT_SHADE = '1,0.6'; VICTORY_AMBIENT_AIR = '1.5'; VICTORY_D3D12_DRED = 'light'
    VICTORY_KEYBOARD_PAD = '0'
}
if ($Safe) {
    $settings.VICTORY_UNDER_WIDE = '0'; $settings.VICTORY_LAND_ECHO = '0'
} else {
    $settings.VICTORY_THIN = '1'; $settings.VICTORY_JOIN_PARTS = '8'; $settings.VICTORY_UPLOAD_AHEAD = '1'
}
if ($Optimized) {
    # Renderer ports 1, 5, 6, 7 + 2-stage pipelined submit (victory-send)
    # (Port 2 VICTORY_PORT_DESCRIPTORS is intentionally left off: 5 unpatched title writers miss ~1M bindless views, causing foliage/trees to pop in and out)
    $settings.VICTORY_PORT_CONSTANTS = '1'
    $settings.VICTORY_SUBMIT_PIPE = '1'
    $settings.VICTORY_SYNC_FINE = '1'
    $settings.VICTORY_HEAP_SYNC_EARLY = '4'
    $settings.VICTORY_VIEW_THREADS = '8'
    $settings.VICTORY_PORT_CBV = '1'
    $settings.VICTORY_PORT_GUARD = '1'
    $settings.VICTORY_PORT_JOURNAL = '1'
    # Bypass VirtualProtect faults on title memcpy/memmove/memset & sparse stores + parallel non-reset write-watch + pooled D3D12 buffer heaps
    $settings.VICTORY_COPY_BESIDE = '1'
    $settings.VICTORY_STORE_BESIDE = '1'
    $settings.VICTORY_ASK_SPREAD = '1'
    $settings.VICTORY_ASK_NORESET = '1'
    $settings.VICTORY_BUFFER_POOL = '1'
    # 32 GB RAM residency + i7-13700K P/E-core thread scaling + >=1 MiB VRAM buffer placement (eliminates 176 MB/frame CPU UAV snapshots)
    $settings.VICTORY_RESIDENCY = '1'
    $settings.VICTORY_LANE_CORE = '1'
    $settings.VICTORY_FAST_CORES = '2'
    $settings.VICTORY_WIDE_THREADS = '8'
    $settings.VICTORY_THIN_THREADS = '12'
    $settings.VICTORY_WIDE_SPIN = '80'
    $settings.VICTORY_CARD_BUFFERS_MIN_KB = '256'
    $settings.VICTORY_CARD_BUFFERS_MB = '1280'
    $settings.VICTORY_CARD_ROOM_FOR_BUFFERS = '1'
    $settings.VICTORY_PLACED_ORDER = '1'
    $settings.VICTORY_WINDOW_BUDGET_MB = '1024'
    $settings.VICTORY_UP_QUEUE = '1'
    # Fast NVMe DirectStorage & async texture streaming (90% avoids <85% eviction deadlock; 4 ms + CATCHUP=1 = 4 ms steady / 12 ms burst so textures stream fast without 31 ms stalls)
    $settings.VICTORY_DSTORAGE_STAGING_MB = '256'
    $settings.VICTORY_TEXTURE_STAGE_MB = '256'
    $settings.VICTORY_TEXTURE_STAGE_MS = '2'
    $settings.VICTORY_TEXTURE_CATCHUP = '1'
    $settings.VICTORY_UPLOAD_AHEAD_MB = '256'
    $settings.VICTORY_UPLOAD_AHEAD_WORKERS = '8'
    $settings.VICTORY_TEXTURE_LOOK_MS = '250'
    $settings.VICTORY_TEXTURE_ROOM_PERCENT = '90'
    # Frame pacing, zero-stall PSO budgets (caps 10s screen-pass wait to 12 ms), & off-thread file telemetry
    $settings.VICTORY_FRAME_INTERVAL_MS = '16.667'
    $settings.VICTORY_D3D12_BACKGROUND = '0'
    $settings.VICTORY_PIPELINE_BOOK = '1'
    $settings.VICTORY_PIPELINE_WORKERS = '4'
    $settings.VICTORY_PIPELINE_WAIT_MS = '0'
    $settings.VICTORY_SCREEN_WAIT_MS = '12'
    $settings.VICTORY_D3D12_DRED = '0'
    $settings.VICTORY_LOG = 'info'
    $settings.VICTORY_LOG_FILE = Join-Path $env:LOCALAPPDATA 'victory\last-run.log'
    $settings.VICTORY_D3D12_ADAPTER = 'Radeon'
    if (-not $Output -and -not $Fsr4K) {
        # 1920x1080 output on Series X cuts post-FX/UI/FSR4 pixel load by 44% (~16 ms less GPU time per README.md)
        $Output = '1920x1080'
    }
    if (-not $Fsr4 -and -not $Fsr4K) {
        if ($Console -eq 'series-x') {
            # Series X profile: PC FSR 4.1.2 Ultra-Performance (640x360 -> 1920x1080; 4x fewer internal pixels than 720p)
            $Fsr4 = 'ultra-performance'
        } else {
            $Fsr4 = if ($Output -eq '2560x1440') { 'performance' } else { 'quality' }
        }
    }
}
if ($RayTracing) { $settings.VICTORY_BVH_BUILDER = '1' } elseif (-not $Safe) { $settings.VICTORY_NO_RT_TRACE = '1' }
if ($Output) { $settings.VICTORY_OUTPUT = $Output }
if ($Fsr4) { $settings.VICTORY_FSR = $Fsr4.ToLowerInvariant() }
if ($Fsr4K) { $settings.VICTORY_FSR_4K = $Fsr4K.ToLowerInvariant() }
foreach ($k in $More.Keys) { $settings[$k] = $More[$k] }

$victory = Join-Path $PSScriptRoot "..\target\$Build\victory.exe"
if (-not (Test-Path $victory)) {
    $alt = if ($Build -eq 'diag') { 'release' } else { 'diag' }
    $altPath = Join-Path $PSScriptRoot "..\target\$alt\victory.exe"
    if (Test-Path $altPath) { $victory = $altPath }
}
if (-not (Test-Path $victory)) { Write-Host "No $victory. Build it first (README.md)."; exit 1 }
if (-not $Exe) {
    $gameDir = $env:VICTORY_GAME_DIR
    $toml = Join-Path $PSScriptRoot '..\victory.toml'
    if (-not $gameDir -and (Test-Path $toml)) {
        $match = Select-String -Path $toml -Pattern "^\s*game_dir\s*=\s*['`"]([^'`"]+)['`"]" | Select-Object -First 1
        if ($match) { $gameDir = $match.Matches[0].Groups[1].Value }
    }
    if ($gameDir -and (Test-Path $gameDir)) {
        $found = Get-ChildItem -LiteralPath $gameDir -Filter '*.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object Length -Descending | Select-Object -First 1
        if ($found) { $Exe = $found.FullName }
    }
}
if (-not $Exe -or -not (Test-Path $Exe)) {
    Write-Host "Pass -Exe <path of your own copy's executable> or set game_dir in victory.toml (see victory.example.toml)."
    exit 1
}
# (Other settings left over in this window go; where your files are stays.)
$paths = 'VICTORY_CONFIG', 'VICTORY_GAME_DIR', 'VICTORY_CACHE_DIR', 'VICTORY_DATA_DIR', 'VICTORY_FIDELITYFX_DIR'
$inherited = @(Get-ChildItem Env:VICTORY_* | Where-Object { $_.Name -notin $paths })
foreach ($entry in $inherited) { Remove-Item "Env:$($entry.Name)" }
foreach ($k in $settings.Keys) { Set-Item "Env:$k" $settings[$k] }
$discarded = $inherited | Where-Object {
    $_.Name -notin $More.Keys -and -not $_.Value.Equals([Environment]::GetEnvironmentVariable($_.Name))
} | Sort-Object Name
if ($discarded) {
    Write-Host "Discarded inherited values for $($discarded.Name -join ', '). Use -More to pass them explicitly."
}
$Exe = (Resolve-Path $Exe).Path
Push-Location (Join-Path $PSScriptRoot '..')   # victory.toml is looked for here
try { & $victory run $Exe --execute --console $Console } finally { Pop-Location }
