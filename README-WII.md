# SM64 Wii — 60 FPS Port (Promo Mario / Vanilla Mario)

Clean, source-only release branch (`wii-release`) of the Wii/GameCube SM64 port with **60 FPS interpolation**, **PAL60 60Hz support**, **camera fixes**, **GX texture-cache fixes**, and a build-time toggle between:

- **Low Poly Promo Mario (`PROMO_MARIO=1`, default)** — 1528-vertex fan-modeled Promotional Render Mario with clean `32×32` textures.
- **Vanilla N64 Mario (`PROMO_MARIO=0`)** — classic N64 Mario model extracted from your own ROM, still keeping all 60 FPS, PAL60, and camera improvements.

> **Legal / Clean Repo Notice:** No copyrighted ROM files, ROM-extracted assets, Nintendo logos, or compiled `.dol` binaries are included in this repository or on GitHub Releases. You supply your own legally obtained ROM locally to build `boot.dol`.

---

## Quick Start ("Drop Your ROM & Click")

### Step 1: Put your ROM in the repo folder
Copy your own clean ROM (`.z64`, `.v64`, or `.n64` — **any byte-order works**, the builder converts `.v64`/`.n64` automatically and checks SHA-1) into the root of this folder (for example `baserom.us.z64`).

Supported clean SHA-1 hashes (`us` / `eu` / `jp`):
- `us`: `9bef1128717f958171a4afac3ed78ee2bb4e86ce`
- `eu`: `4ac5721683d0e0b6bbb561b58a71740845dceea9`
- `jp`: `8a20a5c83d6ceb0f0506cfc9fa20d8f438cafe51`

### Step 2: Run the builder

#### Option A — Windows (Double-Click via devkitPro MSYS2, Docker Desktop, or WSL)
Double-click **`build-wii.bat`**.
- **MSYS2 (canonical on Windows):** Automatically detects `C:\devkitPro\msys2` (from [devkitProUpdater](https://github.com/devkitPro/installer/releases)) or `C:\msys64`, and offers to install any missing MSYS2/Wii packages via `pacman`.
- **Docker Desktop / WSL fallback:** If MSYS2 is not installed, automatically falls back to **Docker Desktop** (if running) or **WSL** (offering one-click `devkitPPC` installation and staging to ext4 for ~10× faster builds).

#### Option B — WSL / Ubuntu / Debian (One-Time Setup + Build)
```bash
git clone -b wii-release https://github.com/clankershrink/sm64-port.git
cd sm64-port
# Put baserom.us.z64 here, then:
./build-wii.sh --install-deps
./build-wii.sh
```

#### Option C — Docker / Podman (Linux, macOS incl. Apple Silicon, Windows)
```bash
./build-wii.sh --backend docker --model promo   # or: vanilla / both
```

#### Manual `make` (for developers with `devkitPPC` installed)
```bash
make -j$(nproc) TARGET_WII=1 VERSION=us PROMO_MARIO=1 WII_VIDEO_MODE=auto   # Low Poly Promo Mario (auto 480p/PAL60) -> build/us_wii_promo/boot.dol
make -j$(nproc) TARGET_WII=1 VERSION=us PROMO_MARIO=0 WII_VIDEO_MODE=240p   # Smooth Vanilla Mario in true 240p CRT  -> build/us_wii_vanilla_240p/boot.dol
make -j$(nproc) TARGET_WII=1 VERSION=us PROMO_MARIO=1 WII_VIDEO_MODE=480p   # Force 480p Progressive (Component/HDMI)-> build/us_wii_promo_480p/boot.dol
make -j$(nproc) TARGET_WII=1 VERSION=us PROMO_MARIO=1 WII_VIDEO_MODE=pal60  # Force PAL60 480i (EU CRT RGB SCART)    -> build/us_wii_promo_pal60/boot.dol
```

---

## Installing on Your Wii / Dolphin
The builder outputs ready-to-copy Homebrew Channel folders under `dist/`:
- `dist/sm64-wii-promo60/apps/sm64/` (`boot.dol`, `meta.xml`, `icon.png`)
- `dist/sm64-wii-vanilla60/apps/sm64/` (`boot.dol`, `meta.xml`, `icon.png`)

1. Copy the **`apps`** folder from your chosen variant to the root of your Wii SD card (`SD:/apps/sm64/boot.dol`).
2. Launch from **The Homebrew Channel** (or open `boot.dol` directly in Dolphin).

---

## What Changed vs `origin/wii`
- **60 FPS Interpolation & VSync Unlock:** Removes the double-VSync 30 FPS lock in `gfx_gx_wm.c`, forces PAL60 (`TVEurgb60Hz480IntDf`) on PAL consoles, and adds 60 FPS frame interpolation (`rendering_graph_node.c`, `camera.c`, `envfx_*`, `screen_transition.c`, `paintings.c`, `ingame_menu.c`, `hud.c`, `intro_geo.c`).
- **Selectable Video Output Modes (`WII_VIDEO_MODE=auto|240p|480p|pal60`):** Interactive builder menu & CLI `--video` flag for **Auto**, **True 240p 60Hz** (`TVEurgb60Hz240Ds` / `TVNtsc240Ds` with proper 4:3 DAR aspect ratio in `gfx_pc.c` for authentic CRT scanlines), **480p Progressive**, and **PAL60 480i**.
- **In-Game Wii Options Menu (`R` in Pause Menu):** Press **`R`** while paused (in-course or in the castle) to live-switch **Video Mode** (`AUTO` / `240P` / `480P` / `PAL60`, with automatic `480P` cable guard for CRT safety), **VI Width** (`640` / `720` overscan), **60 FPS** (`ON` / `OFF`), and **Better Camera** (`FREE` / `CLASSIC` — smooth 360° analog C-Stick / Classic right-stick camera with `L` recenter & D-Pad zoom/C-Up) — saved automatically to `sm64config.txt`.
- **GX Texture Cache & Tile Bounds Fix (`gfx_pc.c`):** Expands texture cache pool (`512 -> 2048`), allocates dynamic RGBA16 conversion buffers, and uses tile bounds cleanly.
- **Selectable Mario Model (`PROMO_MARIO=1/0`):** Cleanly separates `actors/mario_promo/` (1528 vtx Low Poly Promo Mario + 13 custom `32×32` textures) from upstream `actors/mario/` via `#ifdef PROMO_MARIO` in `actors/group0.c` and `actors/group0_geo.c`.
- **Clean Repo & Custom Homebrew Icon:** Replaced Nintendo logo `wii/icon.png` with an original `128×48` pixel-art Homebrew icon, added CRLF/LF `.gitattributes` rules for Windows/WSL safety, and added `tools/prepare_rom.py` + `build-wii.sh` + `build-wii.bat`.

---

## Credits
- Base decompilation: **n64decomp/sm64**
- PC/Wii/GameCube port & Wii fixes: **mkst**, **PalindromicBreadLoaf**, and **sm64-port** contributors
- **60 FPS patch / interpolation:** SM64 60 FPS patch contributors + **CLANKERSHRINK** Wii adaptations
- **Low Poly Promo Mario (1528 vtx):** Promotional-render-inspired custom low-poly fan model & `32×32` textures (`actors/mario_promo/`)
- **Wii Release Packaging & Builder:** **CLANKERSHRINK** (`wii-release`)
