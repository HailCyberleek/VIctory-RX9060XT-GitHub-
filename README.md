# VIctory — Optimized for 32 GB RAM & Non-Unified PC Memory (RX 9060 XT / i7-13700K)

A modified version of `VIctory-Belobug-AMD-a-publier` (itself a fork of
[VIctory](https://github.com/Marvisak/VIctory)), a compatibility layer that runs an
Xbox Series title natively on Windows Direct3D 12 from files the user supplies.

## The goal

**Reach ~30 fps on mid-range/mainstream non-unified-memory PCs (32 GB DDR4 RAM +
16 GB VRAM)** without requiring 64 GB of system RAM or a 24 GB flagship GPU, while
keeping ray tracing optional and off by default.

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's developer
or publisher.

## Tested PC specs & measured FPS (2026-11-28)

### Test machine

| Component | Specification |
|---|---|
| **OS** | Windows 11 x64 |
| **CPU** | Intel Core i7-13700K (8 P-cores / 16 threads + 8 E-cores / 8 threads, 24 logical CPUs, AVX2/FMA/BMI2) |
| **GPU** | AMD Radeon RX 9060 XT (16 GB VRAM, RDNA 4, PCIe 5.0 x16, Resizable BAR) |
| **RAM** | 32 GB DDR4-3200 Dual-Channel (+ 32 GB pagefile; separate system RAM and VRAM) |

### Measured performance (`scripts\play-optimized.cmd`, ray tracing off)

Profile: Xbox Series X (`--console series-x`), `VICTORY_OUTPUT=1920x1080`, PC AMD
FidelityFX FSR 4.1.2 `VICTORY_FSR=ultra-performance` (`640x360 -> 1920x1080`), fat-LTO
native release build (`target\release\victory.exe`).

| Scene / load | Frame rate & frame time |
|---|---|
| Menus, UI & light scenes (`~650 draws/frame`) | **54–60 fps** (`16.7–18.3 ms/frame`) |
| Open-world driving & suburban/medium scenes (`2,300–4,900 draws/frame`) | **28.0–32.7 fps** (`30.5–35.7 ms/frame`; CPU `preparing` `19.4–25.6 ms`, `copying back` `8.7–13.1 ms`) |
| Dense city streaming (`5,000–9,600 draws/frame`) | **22.0–25.8 fps** (`38.8–45.6 ms/frame`) |
| Unmodified `VIctory-Belobug-AMD-a-publier` baseline (Series X profile) | ~13–19 fps (`53–75 ms/frame`, previously recommended 64 GB RAM + 24 GB RX 7900 XTX) |

## What is different from `VIctory-Belobug-AMD-a-publier`

Compared directly against `VIctory-Belobug-AMD-a-publier`, this version modifies 32
source files across `victory-gpu`, `victory-hle`, `victory-loader`, `victory-shader`,
`victory-core`, and `apps/victory`, and adds ready-to-run `-Optimized` launcher and
cache-warming scripts:

1. **Two-stage pipelined submission (`VICTORY_SUBMIT_PIPE=1`) with zero-wait Stage-1 `CARD_BUFFERS` isolation**
   - Splits GPU submission across two dedicated fast-core threads (`victory-submit` for CPU write-watch, buffer/texture refreshes, and UAV snapshots; `victory-send` for D3D12 preludes, GPU hash/compare command lists, and `ExecuteCommandLists`) with an 8-deep submission queue.
   - Isolates dirty `CARD_BUFFERS` CPU staging ranges in Stage 1 under a pending send stamp (committed under queue order in Stage 2) so `victory-submit` never blocks waiting on `victory-send`.
   - Moves landed command-allocator resets (`land()`) to `victory-late-wait`, and moves D3D12 COM retirement (`bury()`) plus 1 Hz idle resource sweeps (`sweep()`) off-thread onto `victory-sweep`.

2. **On-card execution for unaligned root CBV scratch fills (`VICTORY_CARD_STEPS=2`, `VICTORY_PLACED_ORDER=1`)**
   - Extends `card_steps` with `FillTo::Buffer` so scratch fills for unaligned root constant buffers execute on the GPU behind in-flight submissions instead of forcing CPU-side flight settles (`card_steps` refusals reduced to `0.00–0.08/frame`).

3. **Parallel `ClosedSummary` pre-folding on `VICTORY_THIN` workers & bulk dynamic descriptor release**
   - Pre-folds per-list refresh spans, declared UAV write ranges, and blocking flags on the 12 `VICTORY_THIN_THREADS` workers when each `HostList` closes, removing 5 redundant full-list scans per submission on `victory-submit`.
   - Replaces ~30,000 individual per-table `release_dynamic` lock acquisitions per frame (`SHADER_HEAPS` + `host.next`) with bulk `release_dynamic_many` (one lock per command list) and batches `make_waiting()`, cutting `victory-relay` landing time from `27–42 ms` down to `8–12 ms/frame` while keeping `COPIED_FRAMES = 8` and guard-backed page sync (`VICTORY_PORT_GUARD=1`, `VICTORY_VIEW_THREADS`) active so bindless foliage/tree instance views never drop or pop.

4. **AVX2 parallel unwatched-buffer diffing, largest-first span scheduling & 256 KiB VRAM buffer placement**
   - Adds SEH-guarded AVX2 `copy_unwatched` diffing across `VICTORY_WIDE_THREADS` workers with 9-thread `BIG_UNWATCHED` fan-out, 4 KiB dirty-run coalescing, 128-byte unrolled AVX2 `bytes_differ`, batched `wide_each` work-stealing, and largest-first `Batch::refresh_spans` ordering.
   - Sets `VICTORY_CARD_BUFFERS_MIN_KB=256` in `-Optimized`, moving `256 KiB–1 MiB` UAV buffers onto GPU hash/compare passes and cutting CPU UAV snapshotting from `~28–71 MB/frame` down to `~3–6 MB/frame`.

5. **32 GB RAM & 16 GB VRAM streaming, 64 MiB pooled D3D12 buffer heaps & bounded texture catch-up**
   - Adds 64 MiB `ID3D12Heap` placed-resource suballocators (`VICTORY_BUFFER_POOL=1`) for shared, upload, card, and UAV buffers, eliminating ~28,000 synchronous `MakeResident` waits.
   - Tunes RAM residency hysteresis for 32 GB hosts and sets `VICTORY_TEXTURE_ROOM_PERCENT=90` on 16 GB GPUs (preventing `<85%` VRAM eviction deadlocks and Shared-RAM spillover).
   - Bounds steady-state inline `heap_textures` passes (`VICTORY_TEXTURE_STAGE_MS=2` with `VICTORY_TEXTURE_CATCHUP=1` burst limited to initial scene load) while streaming fresh textures asynchronously across 8 `VICTORY_UPLOAD_AHEAD_WORKERS` (`VICTORY_UPLOAD_AHEAD=1`).

6. **All-resolution PC FidelityFX FSR 4.1.2 (`VICTORY_FSR`) & asynchronous `VICTORY_THIN` upscaler dispatch**
   - Generalizes the Series X/S PC FidelityFX bridge from 4K-only (`VICTORY_FSR_4K`) to all supported output modes (`VICTORY_OUTPUT=1920x1080`, `2560x1440`, `3840x2160`, etc.) and all presets (`native`, `quality`, `balanced`, `performance`, `ultra-performance`), clamping Series S safely to `<= 1920x1080`.
   - Defers `ffxDispatch` onto `VICTORY_THIN` worker threads so FSR 4 upscaling no longer flushes or stalls the title's command-recording thread.

7. **Constant-miss BVH ray-query fast-path when ray tracing is off (`VICTORY_NO_RT_TRACE=1`) & ambient probe filtering**
   - Lowers `image_bvh*_intersect_ray` directly to exact hardware miss constants when ray tracing is disabled (keyed only into BVH-using shader cache entries), moves the unused fault sink buffer to local VRAM, and filters NaN/Inf/magenta garbage values out of ambient light probes.

8. **Intel CPU live patcher for AMD Zen 2 SSE4a (`EXTRQ` / `INSERTQ`), SDL3 gamepad backend & native file telemetry**
   - Atomically patches `>= 5`-byte `extrq` and `insertq` instructions via `cmpxchg16b` (`VICTORY_PATCH_SSE4A`) to jump to SSE2 trampoline stubs instead of trapping through the Windows kernel `#UD` exception handler (~1,268 traps/sec -> 0/sec on Intel CPUs).
   - Adds dynamic `SDL3.dll` gamepad support in `gameinput` (supporting Steam Controller 2026 alongside XInput) plus `VICTORY_KEYBOARD_PAD`.
   - Adds zero-overhead file logging (`VICTORY_LOG_FILE`), zero-stall PSO wait budgets (`VICTORY_PIPELINE_WAIT_MS=0`, `VICTORY_SCREEN_WAIT_MS=12`), fat-LTO `codegen-units = 1` release builds, and helper scripts (`scripts/play-optimized.cmd`, `scripts/play-series-s.cmd`, `scripts/warm-pipelines.ps1`, `scripts/warm-shaders.ps1`).

## How to build and run it

You need Windows 10/11 x64, a CPU with AVX2, a Direct3D 12 GPU with Shader Model 6.6
and mesh shaders, Rust (pinned by `rust-toolchain.toml`), the MSVC x64 build tools,
and your own dump of the title.

```powershell
copy victory.example.toml victory.toml      # set game_dir and fidelityfx_dir outside this folder
$env:RUSTFLAGS = "-C target-cpu=native"
cargo build --locked --release --bin victory
```

For PC FSR 4.1.2, set `[paths].fidelityfx_dir` in `victory.toml` or
`VICTORY_FIDELITYFX_DIR` to the folder containing AMD's signed
`amd_fidelityfx_upscaler_dx12.dll` (`Kits/FidelityFX/signedbin` in the
[AMD FidelityFX SDK](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v2.4.0/Kits/FidelityFX/signedbin)).

Ahead of the first run, you can pre-translate shaders and pre-warm driver PSOs (both
can be interrupted and resumed):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\warm-shaders.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\warm-pipelines.ps1
```

Then launch from a normal (non-Administrator) window:

```powershell
.\scripts\play-optimized.cmd -CloseRecorders
```

Or invoke `scripts\play.ps1` directly with custom options:

```powershell
.\scripts\play.ps1 -Exe <path of your copy's executable> -Optimized
.\scripts\play.ps1 -Exe <path> -Optimized -Fsr4 quality -Output 1920x1080
.\scripts\play.ps1 -Exe <path> -Safe
.\scripts\play.ps1 -Exe <path> -RayTracing
```

### Key switches

| Switch | What it does |
|---|---|
| `VICTORY_SUBMIT_PIPE=1` | Two-stage submission pipeline (`victory-submit` + `victory-send`) with Stage-1 `CARD_BUFFERS` isolation |
| `VICTORY_FSR=<preset>` | PC FSR 4.1.2 preset (`native`, `quality`, `balanced`, `performance`, `ultra-performance`) |
| `VICTORY_OUTPUT=<WxH>` | Output resolution (`1920x1080`, `2560x1440`, `3840x2160`, `1664x936`, `1280x720`) |
| `VICTORY_NO_RT_TRACE=1` | Constant-miss BVH ray-query fast-path when ray tracing is off |
| `VICTORY_PORT_CONSTANTS=1` | Zero-copy `< 4 GiB` constants heap mapping (no uploads or fills) |
| `VICTORY_PORT_CBV=1` | Translated shaders read constant buffers in place as raw bytes |
| `VICTORY_PORT_GUARD=1` | Shared write-guard lock with per-64 KiB block claims |
| `VICTORY_PORT_JOURNAL=1` | Early heap-record sync at title submit + 64-shard journal locks |
| `VICTORY_FRAME_INTERVAL_MS=16.667` | Uncaps frame pacing above 30 fps while keeping game simulation clock accurate |
| `VICTORY_D3D12_ADAPTER=<name>` | Selects a specific DXGI adapter by index or substring (e.g. `Radeon` or `NVIDIA`) |
| `VICTORY_PANEL=1` | On-screen telemetry overlay (or press `F3` in game) |

### Known issues inherited from upstream

- Distant trees, signs, and far LOD objects can still exhibit minor distance flicker in some areas.
- Indoor-to-outdoor lighting adaptation takes a moment to settle (`VICTORY_AMBIENT_SETTLE`), and unlit interiors are darker without `-RayTracing`.
- Textures of newly streamed areas can appear briefly late under heavy streaming.
- Do not enable driver-level frame generation overlays (such as AFMF) or run elevated as Administrator (which uses a separate DX12 shader cache).

Further documentation from the base forks:
- [docs/findings.md](docs/findings.md)
- [docs/replay.md](docs/replay.md)
- [docs/README-fxceless.md](docs/README-fxceless.md)

## Credits

This project builds directly on `VIctory-Belobug-AMD-a-publier` and the upstream VIctory ecosystem:

- **[VIctory](https://github.com/Marvisak/VIctory)** by Marvisak and contributors: loader, HLE runtime services, D3D12 backend, and shader recompiler.
- **[fxceless/victory-fork](https://github.com/fxceless/victory-fork)**: foundational fork and community pull requests.
- **[DexNom/VIctory](https://github.com/DexNom/VIctory)**: PC FidelityFX bridge, ray-tracing dispatch fixes, cube gradients, and sparse textures.
- **[Belobug/VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD)** & **`VIctory-Belobug-AMD-a-publier`**: ambient light stand-in, pipeline workers, thin recording, relay copy-back, and renderer port patches.
- **[FQY55kai/ZJOU-VICTORY](https://github.com/FQY55kai/ZJOU-VICTORY)**, **[myokex/victory-amd](https://github.com/myokex/victory-amd)**, **Geckomacabre**, and **cxy0072019-sketch**.

## License

GPL-3.0-or-later, as VIctory. See [LICENSE](LICENSE); the one exempted constant table file is documented in [docs/asset-policy.md](docs/asset-policy.md).
