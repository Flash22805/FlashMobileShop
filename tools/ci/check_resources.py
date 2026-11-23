#!/usr/bin/env python3
"""Check root-project contracts and literal res:// paths without Godot dependencies."""
import argparse
import os
from pathlib import Path
import re
import struct
import sys
import zlib

SKIP = {".git", ".godot", ".tools", ".agents", ".github", "build", "tools"}


def check_png(path):
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("App icon is not PNG")
    offset = 8
    compressed = bytearray()
    header = None
    ended = False
    while offset + 12 <= len(data):
        size = struct.unpack_from(">I", data, offset)[0]
        tag = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + size]
        end = offset + 12 + size
        if end > len(data) or zlib.crc32(tag + payload) & 0xFFFFFFFF != struct.unpack_from(">I", data, end - 4)[0]:
            raise ValueError("App icon has an invalid PNG chunk")
        if tag == b"IHDR":
            header = struct.unpack(">IIBBBBB", payload)
        elif tag == b"IDAT":
            compressed.extend(payload)
        elif tag == b"IEND":
            ended = True
            break
        offset = end
    if header != (1024, 1024, 8, 2, 0, 0, 0) or not ended:
        raise ValueError("App icon must be an opaque 1024x1024 RGB PNG")
    if len(zlib.decompress(compressed)) != 1024 * (1 + 1024 * 3):
        raise ValueError("App icon pixels are truncated")


def check(root):
    root = root.resolve()
    errors = []
    for name in ("project.godot", "scenes/main.tscn", "tests/run_tests.gd", "export_presets.cfg", "assets/app_icon.png"):
        if not (root / name).is_file():
            errors.append(f"Required file missing: {name}")
    project = root / "project.godot"
    if project.is_file():
        text = project.read_text(encoding="utf-8-sig")
        if not re.search(r'^run/main_scene="res://scenes/main\.tscn"\s*$', text, re.M):
            errors.append("project.godot must set run/main_scene to res://scenes/main.tscn")
        if re.search(r'^config/features=.*"C#"', text, re.M):
            errors.append("CI requires standard GDScript, not a C# project")
    sources = []
    for directory, dirs, files in os.walk(root):
        dirs[:] = [name for name in dirs if name not in SKIP and not (Path(directory) / name).is_symlink()]
        sources.extend(Path(directory) / name for name in files)
    for source in sources:
        relative = source.relative_to(root)
        if any(part in SKIP for part in relative.parts) or source.suffix not in {".gd", ".tscn", ".tres", ".godot", ".cfg"}:
            continue
        # Only complete quoted resource literals; dynamically built paths are tested by Godot.
        for match in re.finditer(r'["\'](res://[^"\'\r\n]*)["\']', source.read_text(encoding="utf-8-sig")):
            resource = match.group(1)[6:].split("::", 1)[0]
            if not resource or any(token in resource for token in ("%", "{", "*")):
                continue
            target = root / resource
            if not target.resolve().is_relative_to(root):
                errors.append(f"{relative}: path escapes project: {resource}")
                continue
            if not target.exists():
                errors.append(f"{relative}: missing resource: {resource}")
                continue
            # Enforce exact case even on Windows/macOS development hosts.
            current = root
            for part in Path(resource).parts:
                if part not in {entry.name for entry in current.iterdir()}:
                    errors.append(f"{relative}: resource path case mismatch: {resource}")
                    break
                current /= part
    icon = root / "assets/app_icon.png"
    if icon.is_file():
        try:
            check_png(icon)
        except (ValueError, struct.error, zlib.error) as error:
            errors.append(str(error))
    if errors:
        raise ValueError("\n".join(errors))
    print("Resource checks passed: root scene, test runner, literal references, and 1024px RGB icon")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path, nargs="?", default=Path("."))
    try:
        check(parser.parse_args().project)
    except (ValueError, OSError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
