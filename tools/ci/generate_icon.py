#!/usr/bin/env python3
"""Draw the original FlashMobileShop phone-and-lightning icon using only stdlib."""
from pathlib import Path
import struct
import zlib


def inside(x, y, polygon):
    result = False
    previous = polygon[-1]
    for current in polygon:
        x1, y1 = previous
        x2, y2 = current
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            result = not result
        previous = current
    return result


def rounded(x, y, left, top, right, bottom, radius):
    dx = max(left + radius - x, 0, x - (right - radius))
    dy = max(top + radius - y, 0, y - (bottom - radius))
    return left <= x <= right and top <= y <= bottom and dx * dx + dy * dy <= radius * radius


def generate(path):
    size = 1024
    bolt = [(566, 280), (390, 542), (494, 542), (454, 733), (655, 460), (544, 460)]
    rows = bytearray()
    for y in range(size):
        rows.append(0)
        for x in range(size):
            # Opaque navy-to-teal background, a bright phone shell and amber bolt.
            glow = max(0, 1 - ((x - 770) ** 2 + (y - 180) ** 2) / 850000)
            color = (int(13 + glow * 9), int(24 + glow * 54), int(49 + glow * 46))
            if rounded(x, y, 278, 140, 746, 884, 86):
                color = (90, 226, 218)
            if rounded(x, y, 304, 166, 720, 858, 63):
                color = (16, 35, 57)
            if rounded(x, y, 430, 184, 594, 207, 11):
                color = (90, 226, 218)
            if rounded(x, y, 450, 813, 574, 824, 5):
                color = (90, 226, 218)
            if inside(x, y, bolt):
                color = (255, 199 + int(30 * (1 - y / size)), 63)
            rows.extend(color)
    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


if __name__ == "__main__":
    generate(Path(__file__).resolve().parents[2] / "assets/app_icon.png")
