#!/usr/bin/env python3
"""Install official, SHA512-verified Godot 4.5.2 standard binaries for CI."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time
import urllib.request
import zipfile

VERSION = "4.5.2"
BASE = f"https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable/"


def download(name, destination):
    for attempt in range(3):
        try:
            with urllib.request.urlopen(BASE + name, timeout=120) as source, destination.open("wb") as target:
                shutil.copyfileobj(source, target)
            return
        except OSError:
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)


def verified_download(name, destination, checksums):
    download(name, destination)
    expected = None
    for line in checksums.splitlines():
        fields = line.split()
        if len(fields) == 2 and fields[1].lstrip("*") == name:
            expected = fields[0].lower()
    if expected is None:
        raise ValueError(f"Official SHA512 checksum missing for {name}")
    with destination.open("rb") as source:
        actual = hashlib.file_digest(source, "sha512").hexdigest()
    if actual != expected:
        raise ValueError(f"SHA512 mismatch for {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=("linux", "macos", "windows"), required=True)
    parser.add_argument("--destination", type=Path, required=True)
    parser.add_argument("--ios-templates", action="store_true")
    args = parser.parse_args()
    if args.ios_templates and args.platform != "macos":
        parser.error("iOS export requires macOS")
    destination = args.destination.resolve()
    destination.mkdir(parents=True, exist_ok=True)
    checksum_file = destination / "SHA512-SUMS.txt"
    download(checksum_file.name, checksum_file)
    checksums = checksum_file.read_text()
    suffix = {"macos": "macos.universal", "linux": "linux.x86_64", "windows": "win64.exe"}[args.platform]
    archive_name = f"Godot_v{VERSION}-stable_{suffix}.zip"
    archive = destination / archive_name
    verified_download(archive.name, archive, checksums)
    if args.platform == "windows":
        with zipfile.ZipFile(archive) as bundle:
            bundle.extractall(destination)
    else:
        # Use native unzip on macOS to retain app-bundle symlinks and modes.
        subprocess.run(["unzip", "-q", "-o", str(archive), "-d", str(destination)], check=True)
    binary = (destination / "Godot.app/Contents/MacOS/Godot" if args.platform == "macos"
              else destination / f"Godot_v{VERSION}-stable_linux.x86_64" if args.platform == "linux"
              else destination / f"Godot_v{VERSION}-stable_win64.exe")
    if args.platform != "windows":
        binary.chmod(binary.stat().st_mode | 0o111)
    version = subprocess.check_output([str(binary), "--headless", "--version"], text=True).strip()
    if not version.startswith(f"{VERSION}.stable.") or ".mono." in version:
        raise ValueError(f"Unexpected Godot version: {version}")
    print(f"Installed {version}")
    if args.ios_templates:
        template = destination / f"Godot_v{VERSION}-stable_export_templates.tpz"
        verified_download(template.name, template, checksums)
        template_dir = Path.home() / f"Library/Application Support/Godot/export_templates/{VERSION}.stable"
        template_dir.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(template) as bundle:
            for name in ("ios.zip", "version.txt"):
                with bundle.open(f"templates/{name}") as source, (template_dir / name).open("wb") as target:
                    shutil.copyfileobj(source, target)
        if (template_dir / "version.txt").read_text().strip() != f"{VERSION}.stable":
            raise ValueError("Unexpected export template version")
        template.unlink()
    if "GITHUB_ENV" in os.environ:
        with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8") as env:
            env.write(f"GODOT_BIN={binary}\n")
    else:
        print(f"GODOT_BIN={binary}")


if __name__ == "__main__":
    main()
