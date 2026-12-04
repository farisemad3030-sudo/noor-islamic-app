#!/usr/bin/env python3
"""
Batch-converts the official King Fahd Glorious Quran Printing Complex (KFGQPC)
1441H Madinah Mushaf vector files (`001..604___Hafs39__DM.ai`) into symmetric,
halo-free transparent 64-color indexed RGBA PNGs bundled in `assets/mushaf/`.

Why clean two-ink decomposition + indexed RGBA PNG?
1. Separates neutral black calligraphy `(24, 22, 20)` from KFGQPC sage green
   ornaments `(191, 232, 193)` using each ink's true contrast range against
   white paper (`223` for black, `64` for sage green), preserving opaque
   black-on-green ayah numbers untouched. This completely eliminates gray
   anti-aliased edge halos in Night Mode.
2. Uses standard indexed RGBA PNG (`mode='P'` + `tRNS`) which is ~70 KB/page
   and 100% immune to Android 15 / WebP `VP8L` decoder anomalies.

Usage:
  python3 tool/build_mushaf_pages.py
  python3 tool/build_mushaf_pages.py --dpi 180 --workers 14
"""

from __future__ import annotations

import argparse
import concurrent.futures
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from PIL import Image


def _crop_box_for_page(page: int, dpi: int) -> tuple[int, int, int, int]:
    """Returns symmetric (left, top, right, bottom) crop box at `dpi`."""
    scale = dpi / 150.0
    if page in (1, 2):
        l = round(155 * scale)
        t = round(236 * scale)
        w = round(486 * scale)
        h = round(667 * scale)
        return (l, t, l + w, t + h)

    # Standard 15-line pages 3..604: removes asymmetric 96px print-binding gutter
    # so odd and even pages share identical pixel geometry with zero swipe jump.
    l = round((35 if page % 2 == 1 else 131) * scale)
    t = round(48 * scale)
    w = round(630 * scale)
    h = round(1034 * scale)
    return (l, t, l + w, t + h)


def _rgb_to_clean_two_ink_rgba(rgb_img: Image.Image) -> Image.Image:
    w, h = rgb_img.size
    raw = rgb_img.tobytes()
    out = bytearray(w * h * 4)

    for i in range(w * h):
        idx = i * 3
        r = raw[idx]
        g = raw[idx + 1]
        b = raw[idx + 2]
        if r >= 250 and g >= 250 and b >= 250:
            continue

        greenness = g - (r + b) * 0.5
        oidx = i * 4
        if greenness <= 6.0:
            # Neutral black calligraphy anti-aliased against white paper.
            luma = (r + g + b) / 3.0
            a = int(round((255.0 - luma) * 255.0 / 223.0))
            if a <= 0:
                continue
            if a > 255:
                a = 255
            out[oidx] = 24
            out[oidx + 1] = 22
            out[oidx + 2] = 20
            out[oidx + 3] = a
        elif r < 188 or b < 190:
            # Opaque dark calligraphy over green rosette (e.g. ayah digits).
            out[oidx] = r
            out[oidx + 1] = g
            out[oidx + 2] = b
            out[oidx + 3] = 255
        else:
            # Pale KFGQPC sage green ornament anti-aliased against white paper.
            a = int(round((255.0 - r) * 255.0 / 64.0))
            if a <= 0:
                continue
            if a > 255:
                a = 255
            out[oidx] = 191
            out[oidx + 1] = 232
            out[oidx + 2] = 193
            out[oidx + 3] = a

    return Image.frombytes("RGBA", (w, h), bytes(out))


def _convert_single_page(task: tuple[int, str, str, int]) -> tuple[int, int, tuple[int, int]]:
    page, src_path, out_path, dpi = task
    with tempfile.TemporaryDirectory() as tmp:
        prefix = os.path.join(tmp, f"p{page:03d}")
        subprocess.run(
            ["pdftoppm", "-png", "-r", str(dpi), src_path, prefix],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        png_path = f"{prefix}-1.png"
        with Image.open(png_path) as raw:
            rgb = raw.convert("RGB")
        box = _crop_box_for_page(page, dpi)
        cropped = rgb.crop(box)
        rgba = _rgb_to_clean_two_ink_rgba(cropped)
        # 64-color indexed RGBA PNG with full alpha tRNS chunk (~70 KB, razor sharp)
        quantized = rgba.quantize(
            colors=64,
            method=Image.Quantize.FASTOCTREE,
            dither=Image.Dither.NONE,
        )
        quantized.save(out_path, "PNG", optimize=True)
        return page, os.path.getsize(out_path), rgba.size


def main() -> int:
    parser = argparse.ArgumentParser(description="Build 604 clean transparent PNG Mushaf pages.")
    parser.add_argument(
        "--src",
        default="quran _faris download/1441-mushaf-hafs-ai",
        help="Directory containing 001..604___Hafs39__DM.ai files",
    )
    parser.add_argument(
        "--out",
        default="assets/mushaf",
        help="Output directory for p001.png..p604.png",
    )
    parser.add_argument("--dpi", type=int, default=180, help="Raster DPI (default: 180)")
    parser.add_argument(
        "--workers",
        type=int,
        default=max(1, (os.cpu_count() or 4) - 2),
        help="Parallel worker processes",
    )
    args = parser.parse_args()

    root = Path.cwd()
    src_dir = root / args.src
    out_dir = root / args.out
    if not src_dir.is_dir():
        print(f"ERROR: Source directory not found: {src_dir}", file=sys.stderr)
        return 2
    out_dir.mkdir(parents=True, exist_ok=True)

    # Remove stale legacy .webp pages if present so APK never bundles duplicates.
    for old_webp in out_dir.glob("*.webp"):
        old_webp.unlink()

    tasks: list[tuple[int, str, str, int]] = []
    for p in range(1, 605):
        src_file = src_dir / f"{p:03d}___Hafs39__DM.ai"
        if not src_file.is_file():
            print(f"ERROR: Missing source page: {src_file}", file=sys.stderr)
            return 2
        out_file = out_dir / f"p{p:03d}.png"
        tasks.append((p, str(src_file), str(out_file), args.dpi))

    print(
        f"Converting 604 KFGQPC 1441H pages @ {args.dpi} DPI "
        f"(two-ink transparent indexed PNG, workers={args.workers})..."
    )
    t0 = time.time()
    total_bytes = 0
    done = 0
    sizes_seen: set[tuple[int, int]] = set()

    with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as pool:
        for page, nbytes, dims in pool.map(_convert_single_page, tasks, chunksize=4):
            total_bytes += nbytes
            sizes_seen.add(dims)
            done += 1
            if done % 100 == 0 or done == 604:
                elapsed = time.time() - t0
                print(
                    f"  [{done:3d}/604] elapsed={elapsed:.1f}s "
                    f"total={total_bytes / (1024 * 1024):.2f} MB"
                )

    elapsed = time.time() - t0
    print(
        f"DONE: 604 PNG pages built in {elapsed:.1f}s | "
        f"Total size: {total_bytes / (1024 * 1024):.2f} MB "
        f"(avg {total_bytes / 604 / 1024:.1f} KB/page) | Dimensions: {sorted(sizes_seen)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
