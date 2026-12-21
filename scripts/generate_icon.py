#!/usr/bin/env python3
"""Generate the Quick Walkie Talkie watch app icon and resized asset slots."""

from __future__ import annotations

import math
import struct
import subprocess
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "QuickWalkieTalkie" / "Assets.xcassets" / "AppIcon.appiconset"
IOS_OUT = ROOT / "iOS" / "Assets.xcassets" / "AppIcon.appiconset"
MASTER = OUT / "icon-1024.png"

SIZES = [48, 55, 58, 80, 87, 88, 92, 100, 102, 108, 172, 196, 216, 234, 258, 1024]
IOS_SIZES = [20, 29, 40, 58, 60, 76, 80, 87, 120, 152, 167, 180, 1024]


def write_png(path: Path, width: int, height: int, pixel) -> None:
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            raw.extend(pixel(x, y))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    )


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def master_pixel(x: int, y: int) -> bytes:
    cx = cy = 511.5
    dx = x - cx
    dy = y - cy
    r = math.hypot(dx, dy)
    # Dark navy field with a mint radio burst.
    bg = (8, 12, 18, 255)
    ring = (61, 255, 176, 255)
    glow = (18, 48, 40, 255)

    color = bg
    if r < 430:
        t = r / 430
        color = (
            int(lerp(16, 8, t)),
            int(lerp(28, 12, t)),
            int(lerp(26, 18, t)),
            255,
        )
    for radius, width in ((168, 18), (248, 16), (328, 14)):
        if abs(r - radius) < width:
            fade = 1 - abs(r - radius) / width
            color = (
                int(lerp(color[0], ring[0], fade)),
                int(lerp(color[1], ring[1], fade)),
                int(lerp(color[2], ring[2], fade)),
                255,
            )
    if r < 78:
        color = ring
    # Simple mic capsule in the center.
    if abs(dx) < 22 and -46 < dy < 28:
        color = (6, 18, 14, 255)
    if abs(dx) < 34 and 28 <= dy < 40:
        color = (6, 18, 14, 255)
    if abs(dx) < 8 and 40 <= dy < 62:
        color = (6, 18, 14, 255)
    if r > 500:
        color = bg
    _ = glow
    return bytes(color)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    write_png(MASTER, 1024, 1024, master_pixel)
    for size in SIZES:
        dest = OUT / f"icon-{size}.png"
        if size == 1024:
            continue
        subprocess.check_call(
            ["ffmpeg", "-y", "-i", str(MASTER), "-vf", f"scale={size}:{size}", str(dest)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    IOS_OUT.mkdir(parents=True, exist_ok=True)
    for size in IOS_SIZES:
        dest = IOS_OUT / f"icon-{size}.png"
        if size == 1024:
            dest.write_bytes(MASTER.read_bytes())
            continue
        subprocess.check_call(
            ["ffmpeg", "-y", "-i", str(MASTER), "-vf", f"scale={size}:{size}", str(dest)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    print(f"Wrote icons to {OUT} and {IOS_OUT}")


if __name__ == "__main__":
    main()
