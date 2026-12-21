#!/usr/bin/env python3
"""Detect, validate, and byte-swap (if needed) an SM64 ROM into baserom.<ver>.z64."""

from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import sys

MAGIC_Z64 = b"\x80\x37\x12\x40"  # Big-endian (.z64)
MAGIC_V64 = b"\x37\x80\x40\x12"  # Byte-swapped (.v64)
MAGIC_N64 = b"\x40\x12\x37\x80"  # Little-endian 32-bit (.n64)

MAX_ROM_BYTES = 64 * 1024 * 1024


def load_expected_sha1s(repo_root: Path) -> dict[str, str]:
    sha1s: dict[str, str] = {}
    for ver in ("us", "eu", "jp", "sh"):
        p = repo_root / f"sm64.{ver}.sha1"
        if p.is_file():
            token = p.read_text(encoding="utf-8").strip().split()[0].lower()
            if len(token) == 40:
                sha1s[ver] = token
    return sha1s


def normalize_rom_bytes(raw: bytes) -> tuple[bytes, str]:
    if len(raw) < 4:
        raise ValueError("File is smaller than 4 bytes.")
    magic = raw[:4]
    if magic == MAGIC_Z64:
        return raw, "z64 (big-endian)"
    if magic == MAGIC_V64:
        if len(raw) % 2 != 0:
            raise ValueError(".v64 file size is not a multiple of 2.")
        buf = bytearray(raw)
        buf[0::2], buf[1::2] = buf[1::2], buf[0::2]
        return bytes(buf), "v64 (byte-swapped -> z64)"
    if magic == MAGIC_N64:
        if len(raw) % 4 != 0:
            raise ValueError(".n64 file size is not a multiple of 4.")
        buf = bytearray(raw)
        buf[0::4], buf[1::4], buf[2::4], buf[3::4] = (
            buf[3::4],
            buf[2::4],
            buf[1::4],
            buf[0::4],
        )
        return bytes(buf), "n64 (little-endian -> z64)"
    raise ValueError(f"Unrecognized N64 ROM header magic: {magic.hex()}")


def gather_candidates(repo_root: Path, out_dir: Path, explicit: str | None) -> list[Path]:
    if explicit:
        p = Path(explicit).expanduser().resolve()
        if not p.is_file():
            raise FileNotFoundError(f"Specified ROM file does not exist: {p}")
        return [p]

    seen: set[Path] = set()
    candidates: list[Path] = []

    def add(p: Path) -> None:
        try:
            rp = p.resolve()
        except OSError:
            return
        if rp not in seen and rp.is_file():
            seen.add(rp)
            candidates.append(rp)

    for base_dir in (out_dir, repo_root):
        for ver in ("us", "eu", "jp", "sh"):
            add(base_dir / f"baserom.{ver}.z64")
        for ext in ("*.z64", "*.v64", "*.n64", "*.Z64", "*.V64", "*.N64"):
            for match in sorted(base_dir.glob(ext)):
                add(match)

    return candidates


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rom", help="Path to user's .z64/.v64/.n64 SM64 ROM")
    ap.add_argument("--repo-root", default=".", help="Path to sm64-port repo root")
    ap.add_argument("--out-dir", default=".", help="Directory where baserom.<ver>.z64 should be placed")
    ap.add_argument("--version", choices=["us", "eu", "jp", "sh"], help="Force/expect a specific ROM region")
    ap.add_argument("--quiet", action="store_true", help="Only print VERSION= and ROM= output lines")
    args = ap.parse_args()

    repo_root = Path(args.repo_root).resolve()
    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    expected = load_expected_sha1s(repo_root)
    if not expected:
        print(f"ERROR: Could not find sm64.*.sha1 files in {repo_root}", file=sys.stderr)
        return 1

    sha1_to_ver = {h: v for v, h in expected.items()}

    try:
        candidates = gather_candidates(repo_root, out_dir, args.rom)
    except FileNotFoundError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    if not candidates:
        print("", file=sys.stderr)
        print("=== MISSING ROM FILE ===", file=sys.stderr)
        print(f"No .z64 / .v64 / .n64 ROM file was found in: {repo_root}", file=sys.stderr)
        print("", file=sys.stderr)
        print("How to fix this:", file=sys.stderr)
        print("  1. Take your own legal copy of the game ROM (.z64, .v64, or .n64).", file=sys.stderr)
        print("  2. Drop it directly into this folder (or pass --rom /path/to/rom.z64).", file=sys.stderr)
        print("     Recommended filename: baserom.us.z64", file=sys.stderr)
        print("  3. Supported clean ROM SHA-1 checksums:", file=sys.stderr)
        for v, h in expected.items():
            print(f"     - {v.upper()}: {h}", file=sys.stderr)
        print("", file=sys.stderr)
        return 2

    errors: list[str] = []
    for cand in candidates:
        size = cand.stat().st_size
        if size > MAX_ROM_BYTES:
            errors.append(f"{cand.name}: skipped (too large: {size} bytes)")
            continue
        raw = cand.read_bytes()
        try:
            z64_bytes, fmt_desc = normalize_rom_bytes(raw)
        except ValueError as exc:
            errors.append(f"{cand.name}: {exc}")
            continue

        digest = hashlib.sha1(z64_bytes).hexdigest().lower()
        matched_ver = sha1_to_ver.get(digest)
        if not matched_ver:
            errors.append(f"{cand.name} ({fmt_desc}): SHA-1 {digest} does not match clean SM64 US/EU/JP ROMs")
            continue
        if args.version and matched_ver != args.version:
            errors.append(
                f"{cand.name}: matched '{matched_ver}', but --version {args.version} was requested"
            )
            continue

        dest = out_dir / f"baserom.{matched_ver}.z64"
        dest_ok = False
        if dest.is_file():
            existing_hash = hashlib.sha1(dest.read_bytes()).hexdigest().lower()
            dest_ok = existing_hash == digest

        if not dest_ok:
            tmp = dest.with_suffix(".z64.tmp")
            tmp.write_bytes(z64_bytes)
            os.replace(tmp, dest)
            if not args.quiet:
                print(
                    f"[ROM] Prepared {dest} from {cand.name} ({fmt_desc}, SHA-1 {digest[:12]}...)",
                    file=sys.stderr,
                )
        else:
            if not args.quiet:
                print(
                    f"[ROM] Verified {dest} ({matched_ver.upper()}, SHA-1 {digest[:12]}...)",
                    file=sys.stderr,
                )

        print(f"VERSION={matched_ver}")
        print(f"ROM={dest}")
        return 0

    print("", file=sys.stderr)
    print("=== NO VALID CLEAN ROM FOUND ===", file=sys.stderr)
    for err in errors:
        print(f"  - {err}", file=sys.stderr)
    print("Expected clean big-endian (.z64) or auto-convertible (.v64/.n64) ROM SHA-1:", file=sys.stderr)
    for v, h in expected.items():
        print(f"  - {v.upper()}: {h}", file=sys.stderr)
    print("", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
