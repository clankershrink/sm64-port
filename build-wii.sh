#!/usr/bin/env bash
# Idiot-proof Wii builder for SM64 60FPS (Low Poly Promo Mario and/or Vanilla N64 Mario).
# Supports native devkitPPC, WSL (auto fast ext4 staging + --install-deps), Docker, and Podman.
set -euo pipefail

ORIG_PWD="$(pwd)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MODEL=""
VIDEO_MODE=""
ROM_ARG=""
VERSION_ARG=""
BACKEND="auto"
JOBS=""
CLEAN_BUILD=0
INSTALL_DEPS=0
NON_INTERACTIVE=0

usage() {
  cat <<'EOF'
Usage: ./build-wii.sh [options]

Options:
  --model promo|vanilla|both   Which Mario build(s) to compile (all include 60 FPS & camera/PAL60 fixes)
  --video auto|240p|480p|pal60 Wii video output mode (default: auto; 240p = true CRT scanlines, 480p = progressive, pal60 = EURGB60 480i)
  --rom PATH                   Path to your .z64 / .v64 / .n64 ROM (optional; auto-detected if in repo)
  --version us|eu|jp           Expected ROM region (optional; auto-detected by SHA-1)
  --backend auto|native|docker|podman
                               Build backend (default: auto)
  --install-deps               Install Ubuntu/Debian/WSL build deps + devkitPPC (wii-dev, gamecube-tools)
  --jobs N                     Parallel make jobs (default: CPU core count)
  --clean                      Run 'make clean' before compiling
  --non-interactive            Never prompt for user input
  -h, --help                   Show this help
EOF
}

resolve_abs() {
  local p="$1"
  if [[ "$p" = /* ]]; then
    printf '%s\n' "$p"
  else
    printf '%s\n' "$(cd "$ORIG_PWD" && realpath -m "$p" 2>/dev/null || python3 -c 'import os,sys; print(os.path.abspath(sys.argv[1]))' "$p")"
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --model)
      MODEL="${2:-}"
      shift 2
      ;;
    --video)
      VIDEO_MODE="${2:-}"
      shift 2
      ;;
    --rom)
      ROM_ARG="$(resolve_abs "${2:-}")"
      shift 2
      ;;
    --version)
      VERSION_ARG="${2:-}"
      shift 2
      ;;
    --backend)
      BACKEND="${2:-auto}"
      shift 2
      ;;
    --jobs)
      JOBS="${2:-}"
      shift 2
      ;;
    --clean)
      CLEAN_BUILD=1
      shift
      ;;
    --install-deps)
      INSTALL_DEPS=1
      shift
      ;;
    --non-interactive)
      NON_INTERACTIVE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

cd "$SCRIPT_DIR"

load_devkit_env() {
  if [[ -f /etc/profile.d/devkit-env.sh ]]; then
    set +u
    # shellcheck disable=SC1091
    source /etc/profile.d/devkit-env.sh
    set -u
  fi
  export DEVKITPRO="${DEVKITPRO:-/opt/devkitpro}"
  export DEVKITPPC="${DEVKITPPC:-$DEVKITPRO/devkitPPC}"
  local extra_paths=("$DEVKITPRO/tools/bin" "$DEVKITPPC/bin")
  if is_msys && [[ -d /mingw64/bin ]]; then
    extra_paths=("/mingw64/bin" "${extra_paths[@]}")
  fi
  for d in "${extra_paths[@]}"; do
    if [[ -d "$d" && ":$PATH:" != *":$d:"* ]]; then
      export PATH="$d:$PATH"
    fi
  done
}

is_msys() {
  case "$(uname -s 2>/dev/null || true)" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

install_msys2_deps() {
  if ! command -v pacman >/dev/null 2>&1; then
    echo "ERROR: pacman not found in this MSYS2 shell." >&2
    exit 1
  fi
  echo "[SETUP] Installing MSYS2 host build tools (make, python, util-linux/hexdump, mingw64 gcc/zlib)..."
  pacman -Sy --needed --noconfirm make python util-linux mingw-w64-x86_64-gcc mingw-w64-x86_64-zlib || \
    pacman -Sy --needed --noconfirm make python util-linux gcc zlib-devel
  if grep -qE '^\[dkp-(libs|windows)\]' /etc/pacman.conf 2>/dev/null; then
    echo "[SETUP] Installing devkitPPC & Wii SDK packages (wii-dev, gamecube-tools)..."
    pacman -S --needed --noconfirm wii-dev gamecube-tools
  else
    echo "WARN: devkitPro pacman repos not found in /etc/pacman.conf." >&2
    echo "      Please install devkitPPC + Wii development via official devkitProUpdater." >&2
  fi
  load_devkit_env
  echo "[SETUP] MSYS2 setup complete."
}

install_ubuntu_wsl_deps() {
  if is_msys; then
    install_msys2_deps
    return 0
  fi
  if ! command -v apt-get >/dev/null 2>&1; then
    echo "ERROR: --install-deps currently supports MSYS2 (pacman) and Debian/Ubuntu/WSL (apt-get)." >&2
    echo "On other systems, install Docker and run: ./build-wii.sh --backend docker" >&2
    exit 1
  fi

  echo "[SETUP] Installing host build dependencies (gcc, g++, python3, zlib1g-dev, hexdump)..."
  sudo apt-get update
  sudo apt-get install -y build-essential pkg-config python3 zlib1g-dev curl ca-certificates
  sudo apt-get install -y bsdextrautils || sudo apt-get install -y bsdmainutils

  if ! command -v dkp-pacman >/dev/null 2>&1; then
    echo "[SETUP] Installing devkitPro pacman..."
    local arch deb_url tmpdeb
    arch="$(dpkg --print-architecture)"
    if [[ "$arch" == "amd64" ]]; then
      deb_url="https://apt.devkitpro.org/devkitpro-pacman.amd64.deb"
    else
      echo "ERROR: Automatic devkitPro pacman install only supports amd64; use --backend docker on $arch." >&2
      exit 1
    fi
    tmpdeb="$(mktemp --suffix=.deb)"
    curl -fsSL "$deb_url" -o "$tmpdeb"
    chmod 644 "$tmpdeb"
    sudo apt-get install -y "$tmpdeb"
    rm -f "$tmpdeb"
  fi

  echo "[SETUP] Installing devkitPPC & Wii SDK packages (wii-dev, gamecube-tools)..."
  sudo dkp-pacman -Syu --needed --noconfirm wii-dev gamecube-tools
  load_devkit_env
  echo "[SETUP] devkitPPC installation complete."
}

have_native_tools() {
  load_devkit_env
  command -v python3 >/dev/null 2>&1 || return 1
  command -v make >/dev/null 2>&1 || return 1
  command -v gcc >/dev/null 2>&1 || return 1
  command -v g++ >/dev/null 2>&1 || return 1
  command -v hexdump >/dev/null 2>&1 || return 1
  command -v powerpc-eabi-gcc >/dev/null 2>&1 || return 1
  command -v elf2dol >/dev/null 2>&1 || return 1
  [[ -f /usr/include/zlib.h || -f /mingw64/include/zlib.h ]] || return 1
  return 0
}

is_wsl() {
  [[ -n "${WSL_DISTRO_NAME:-}" ]] && return 0
  [[ -r /proc/version ]] && grep -qi microsoft /proc/version && return 0
  return 1
}

if [[ "$INSTALL_DEPS" -eq 1 ]]; then
  install_ubuntu_wsl_deps
  if [[ -z "$MODEL" && "$NON_INTERACTIVE" -eq 1 ]]; then
    exit 0
  fi
fi

# Interactive model selector if not specified
if [[ -z "$MODEL" ]]; then
  if [[ "$NON_INTERACTIVE" -eq 0 && -t 0 ]]; then
    echo ""
    echo "=== SM64 Wii 60FPS Builder ==="
    echo "All variants include 60 FPS interpolation, PAL60 60Hz support, camera fixes, and GX cache fixes."
    echo ""
    echo "Select Mario model to build:"
    echo "  1) Low Poly Promo Mario (1528 vtx) + 60 FPS  [recommended]"
    echo "  2) Vanilla N64 Mario + 60 FPS"
    echo "  3) Build BOTH variants"
    echo ""
    read -r -p "Choice [1/2/3, default=1]: " choice
    case "${choice:-1}" in
      1|promo|P|p) MODEL="promo" ;;
      2|vanilla|V|v) MODEL="vanilla" ;;
      3|both|B|b) MODEL="both" ;;
      *)
        echo "Invalid selection: $choice" >&2
        exit 1
        ;;
    esac
  else
    MODEL="promo"
  fi
fi

case "$MODEL" in
  promo|vanilla|both) ;;
  *)
    echo "Invalid --model '$MODEL' (expected promo, vanilla, or both)." >&2
    exit 1
    ;;
esac

# Interactive video mode selector if not specified
if [[ -z "$VIDEO_MODE" ]]; then
  if [[ "$NON_INTERACTIVE" -eq 0 && -t 0 ]]; then
    echo ""
    echo "Select Wii video output mode:"
    echo "  1) Auto  (480p on Component/Dolphin, PAL60 480i on PAL CRT)  [default]"
    echo "  2) 240p  (True 240p 60Hz CRT scanlines - authentic N64 look)"
    echo "  3) 480p  (Force 480p Progressive 60Hz - Component / HDMI / Dolphin)"
    echo "  4) PAL60 (Force EURGB60 480i 60Hz - European CRT / RGB SCART)"
    echo ""
    read -r -p "Video mode [1/2/3/4, default=1]: " vchoice
    case "${vchoice:-1}" in
      1|auto|A|a) VIDEO_MODE="auto" ;;
      2|240p|240) VIDEO_MODE="240p" ;;
      3|480p|480) VIDEO_MODE="480p" ;;
      4|pal60|PAL60) VIDEO_MODE="pal60" ;;
      *)
        echo "Invalid video mode selection: $vchoice" >&2
        exit 1
        ;;
    esac
  else
    VIDEO_MODE="auto"
  fi
fi

case "$VIDEO_MODE" in
  auto|240p|480p|pal60) ;;
  *)
    echo "Invalid --video '$VIDEO_MODE' (expected auto, 240p, 480p, or pal60)." >&2
    exit 1
    ;;
esac

if [[ -z "$JOBS" ]]; then
  JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
fi

# Resolve backend
if [[ "$BACKEND" == "auto" ]]; then
  if have_native_tools; then
    BACKEND="native"
  elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    BACKEND="docker"
  elif command -v podman >/dev/null 2>&1; then
    BACKEND="podman"
  elif [[ "$NON_INTERACTIVE" -eq 0 && -t 0 ]] && { is_msys || command -v apt-get >/dev/null 2>&1; }; then
    echo ""
    echo "[INFO] devkitPPC or host build tools (gcc / python3 / hexdump / zlib / wii-dev) are not installed yet."
    if is_msys; then
      read -r -p "Install them automatically now using MSYS2 pacman? [Y/n]: " yn
    else
      read -r -p "Install them automatically now using sudo apt-get + dkp-pacman? [Y/n]: " yn
    fi
    if [[ "${yn:-Y}" =~ ^[Yy]$ ]]; then
      install_ubuntu_wsl_deps
      BACKEND="native"
    else
      echo "Aborted. You can also install Docker or run: ./build-wii.sh --install-deps" >&2
      exit 1
    fi
  else
    echo "" >&2
    echo "ERROR: Neither devkitPPC (+ host build tools) nor a running Docker/Podman daemon was found." >&2
    echo "Fix via ONE of these:" >&2
    echo "  1) Ubuntu / Debian / WSL:  ./build-wii.sh --install-deps" >&2
    echo "  2) Any OS with Docker:     Start Docker Desktop, then run ./build-wii.sh --backend docker" >&2
    exit 1
  fi
fi

# Prepare and verify ROM on host BEFORE staging or container run (so user gets immediate friendly error)
prepare_rom_into() {
  local target_dir="$1"
  local args=(--repo-root "$SCRIPT_DIR" --out-dir "$target_dir")
  if [[ -n "$ROM_ARG" ]]; then
    args+=(--rom "$ROM_ARG")
  fi
  if [[ -n "$VERSION_ARG" ]]; then
    args+=(--version "$VERSION_ARG")
  fi
  python3 "$SCRIPT_DIR/tools/prepare_rom.py" "${args[@]}"
}

# Container backend (Docker / Podman)
if [[ "$BACKEND" == "docker" || "$BACKEND" == "podman" ]]; then
  CTOOL="$BACKEND"
  if ! command -v python3 >/dev/null 2>&1; then
    echo "WARN: python3 not found on host; ROM prep will run inside $CTOOL container." >&2
  else
    ROM_INFO="$(prepare_rom_into "$SCRIPT_DIR")"
    ROM_PATH_IN_REPO="$(printf '%s\n' "$ROM_INFO" | awk -F= '/^ROM=/{print $2}')"
    ROM_VER_DETECTED="$(printf '%s\n' "$ROM_INFO" | awk -F= '/^VERSION=/{print $2}')"
    VERSION_ARG="${VERSION_ARG:-$ROM_VER_DETECTED}"
  fi

  ARCH="$(uname -m)"
  PLAT_ARGS=()
  if [[ "$ARCH" == "arm64" || "$ARCH" == "aarch64" ]]; then
    PLAT_ARGS+=(--platform linux/amd64)
  fi

  echo "[CONTAINER] Building image sm64-wii-builder with $CTOOL..."
  "$CTOOL" build "${PLAT_ARGS[@]}" -t sm64-wii-builder "$SCRIPT_DIR"

  INNER_ARGS=(--backend native --non-interactive --model "$MODEL" --video "$VIDEO_MODE" --jobs "$JOBS")
  [[ -n "$VERSION_ARG" ]] && INNER_ARGS+=(--version "$VERSION_ARG")
  [[ "$CLEAN_BUILD" -eq 1 ]] && INNER_ARGS+=(--clean)

  RUN_MOUNTS=(-v "$SCRIPT_DIR:/sm64")
  if [[ -n "$ROM_ARG" && "$ROM_ARG" != "$SCRIPT_DIR/"* && -f "$ROM_ARG" ]]; then
    RUN_MOUNTS+=(-v "$ROM_ARG:/tmp/input_rom:ro")
    INNER_ARGS+=(--rom /tmp/input_rom)
  fi

  echo "[CONTAINER] Running build inside sm64-wii-builder..."
  "$CTOOL" run --rm "${PLAT_ARGS[@]}" -u "$(id -u):$(id -g)" "${RUN_MOUNTS[@]}" sm64-wii-builder \
    ./build-wii.sh "${INNER_ARGS[@]}"
  exit 0
fi

if [[ "$BACKEND" != "native" ]]; then
  echo "Unknown backend: $BACKEND" >&2
  exit 1
fi

if ! have_native_tools; then
  echo "ERROR: Native tools incomplete (need powerpc-eabi-gcc, elf2dol, gcc, g++, make, python3, hexdump, /usr/include/zlib.h)." >&2
  echo "Run: ./build-wii.sh --install-deps" >&2
  exit 1
fi

# WSL speed boost: if running directly on /mnt/c/... (slow 9p NTFS mount), build on native ext4 cache and copy dist/ back
if is_wsl && [[ ! -f /.dockerenv && "$SCRIPT_DIR" == /mnt/[a-zA-Z]/* ]]; then
  STAGE_DIR="${HOME}/.cache/sm64-wii-build"
  echo ""
  echo "[WSL] Repo is on a Windows mount ($SCRIPT_DIR)."
  echo "[WSL] Staging to native Linux ext4 ($STAGE_DIR) for ~10x faster builds..."
  mkdir -p "$STAGE_DIR"

  ROM_INFO="$(prepare_rom_into "$STAGE_DIR")"
  ROM_PATH_STAGED="$(printf '%s\n' "$ROM_INFO" | awk -F= '/^ROM=/{print $2}')"
  ROM_VER_DETECTED="$(printf '%s\n' "$ROM_INFO" | awk -F= '/^VERSION=/{print $2}')"

  # Sync source tree cleanly without wiping already-extracted build cache unless --clean was requested
  if [[ "$CLEAN_BUILD" -eq 1 ]]; then
    rm -rf "$STAGE_DIR/build"
  fi
  rm -rf "$STAGE_DIR/dist"
  tar --exclude=.git --exclude=build --exclude=dist --exclude=releases \
      --exclude='baserom.*' --exclude='*.dol' --exclude='.assets-local.txt' \
      -cf - . | (cd "$STAGE_DIR" && tar -xf -)

  STAGE_ARGS=(--backend native --non-interactive --model "$MODEL" --video "$VIDEO_MODE" --jobs "$JOBS" --rom "$ROM_PATH_STAGED" --version "$ROM_VER_DETECTED")
  [[ "$CLEAN_BUILD" -eq 1 ]] && STAGE_ARGS+=(--clean)

  bash "$STAGE_DIR/build-wii.sh" "${STAGE_ARGS[@]}"

  mkdir -p "$SCRIPT_DIR/dist"
  cp -rf "$STAGE_DIR"/dist/* "$SCRIPT_DIR/dist/"
  echo ""
  echo "[WSL] Copied ready SD card bundles into: $SCRIPT_DIR/dist/"
  exit 0
fi

# Native build flow (Linux / native WSL ext4 / inside Docker)
ROM_INFO="$(prepare_rom_into "$SCRIPT_DIR")"
ROM_VER="$(printf '%s\n' "$ROM_INFO" | awk -F= '/^VERSION=/{print $2}')"
VERSION_ARG="${VERSION_ARG:-$ROM_VER}"

if [[ "$CLEAN_BUILD" -eq 1 ]]; then
  echo "[MAKE] Cleaning build directory..."
  make TARGET_WII=1 clean
fi

build_and_package() {
  local variant="$1"
  local promo_flag="$2"
  local pretty_name="$3"
  local short_desc="$4"
  local video_suffix=""
  local video_label=""
  if [[ "$VIDEO_MODE" != "auto" ]]; then
    video_suffix="-${VIDEO_MODE}"
    video_label=" [${VIDEO_MODE}]"
  fi
  local bundle_name="sm64-wii-${variant}60${video_suffix}"
  local bundle_dir="$SCRIPT_DIR/dist/$bundle_name"
  local app_dir="$bundle_dir/apps/sm64"
  local build_dol="$SCRIPT_DIR/build/${VERSION_ARG}_wii_${variant}/boot.dol"
  if [[ "$VIDEO_MODE" != "auto" ]]; then
    build_dol="$SCRIPT_DIR/build/${VERSION_ARG}_wii_${variant}_${VIDEO_MODE}/boot.dol"
  fi

  echo ""
  echo "================================================================"
  echo " Building: ${pretty_name}${video_label} (VERSION=${VERSION_ARG}, PROMO_MARIO=${promo_flag}, WII_VIDEO_MODE=${VIDEO_MODE}, -j${JOBS})"
  echo "================================================================"

  make -j"$JOBS" TARGET_WII=1 VERSION="$VERSION_ARG" PROMO_MARIO="$promo_flag" WII_VIDEO_MODE="$VIDEO_MODE"

  if [[ ! -f "$build_dol" ]]; then
    echo "ERROR: Expected DOL output not found: $build_dol" >&2
    exit 1
  fi

  rm -rf "$bundle_dir"
  mkdir -p "$app_dir"
  cp -f "$build_dol" "$app_dir/boot.dol"
  cp -f "$SCRIPT_DIR/wii/icon.png" "$app_dir/icon.png"

  sed -e "s|<name>.*</name>|<name>${pretty_name}${video_label}</name>|" \
      -e "s|<short_description>.*</short_description>|<short_description>${short_desc}${video_label}</short_description>|" \
      "$SCRIPT_DIR/wii/meta.xml" > "$app_dir/meta.xml"

  cat > "$bundle_dir/COPY_TO_SD_CARD.txt" <<EOF
1. Copy the "apps" folder from this directory to the root of your Wii SD card (or USB drive):
     SD:/apps/sm64/boot.dol
     SD:/apps/sm64/meta.xml
     SD:/apps/sm64/icon.png
2. Launch "Homebrew Channel" on your Wii (or open apps/sm64/boot.dol in Dolphin).
EOF

  (
    cd "$bundle_dir"
    if command -v sha256sum >/dev/null 2>&1; then
      sha256sum apps/sm64/boot.dol apps/sm64/meta.xml apps/sm64/icon.png > SHA256SUMS
    else
      python3 -c '
import hashlib, pathlib
with open("SHA256SUMS", "w") as out:
    for p in ["apps/sm64/boot.dol", "apps/sm64/meta.xml", "apps/sm64/icon.png"]:
        h = hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
        out.write(f"{h}  {p}\n")
'
    fi
  )

  echo "[OK] Packaged: $bundle_dir/apps/sm64/boot.dol"
}

if [[ "$MODEL" == "promo" || "$MODEL" == "both" ]]; then
  build_and_package "promo" "1" "SM64 Wii 60FPS (Promo Mario)" "60 FPS Wii port - Low Poly Promo Mario (1528 vtx)"
fi

if [[ "$MODEL" == "vanilla" || "$MODEL" == "both" ]]; then
  build_and_package "vanilla" "0" "SM64 Wii 60FPS (Vanilla Mario)" "60 FPS Wii port - Classic N64 Mario"
fi

echo ""
echo "=== DONE! Ready SD card folder(s) under: $SCRIPT_DIR/dist/ ==="
ls -lh "$SCRIPT_DIR"/dist/*/apps/sm64/boot.dol
