#!/usr/bin/env python3
"""Verify a device arm64 Godot IPA is structurally valid and unsigned."""
import argparse
from pathlib import Path, PurePosixPath
import plistlib
import stat
import struct
import sys
import zipfile


def check_macho(data):
    if len(data) < 32 or data[:4] != b"\xcf\xfa\xed\xfe":
        raise ValueError("Main executable must be a thin 64-bit little-endian Mach-O")
    _, cpu, _, filetype, count, size, _, _ = struct.unpack_from("<8I", data)
    if cpu != 0x0100000C or filetype != 2:
        raise ValueError("Main Mach-O must be an arm64 MH_EXECUTE device binary")
    if 32 + size > len(data):
        raise ValueError("Truncated Mach-O load commands")
    offset = 32
    device = False
    for _ in range(count):
        if offset + 8 > 32 + size:
            raise ValueError("Truncated Mach-O load command")
        command, length = struct.unpack_from("<II", data, offset)
        if length < 8 or offset + length > 32 + size:
            raise ValueError("Invalid Mach-O load command length")
        if command == 0x1D:  # LC_CODE_SIGNATURE, including ad hoc signatures.
            raise ValueError("Main executable contains a code signature")
        if command == 0x32 and length >= 24:  # LC_BUILD_VERSION
            device = struct.unpack_from("<I", data, offset + 8)[0] == 2 or device
        elif command == 0x25:  # LC_VERSION_MIN_IPHONEOS
            device = True
        offset += length
    if offset != 32 + size or not device:
        raise ValueError("Mach-O must contain iOS device platform metadata")


def check(path):
    with zipfile.ZipFile(path) as ipa:
        names = ipa.namelist()
        if len(names) != len(set(names)):
            raise ValueError("Duplicate IPA archive entries")
        for name in names:
            parts = PurePosixPath(name).parts
            if name.startswith("/") or ".." in parts or "\\" in name:
                raise ValueError("Unsafe IPA archive path")
        apps = {name.split("/")[1] for name in names if name.startswith("Payload/") and len(name.split("/")) > 2}
        if apps != {"FlashMobileShop.app"}:
            raise ValueError("IPA must contain exactly Payload/FlashMobileShop.app")
        prefix = "Payload/FlashMobileShop.app/"
        if any(name.endswith("embedded.mobileprovision") or "_CodeSignature" in PurePosixPath(name).parts for name in names):
            raise ValueError("Unsigned IPA must not include provisioning profiles or signature bundles")
        info = plistlib.loads(ipa.read(prefix + "Info.plist"))
        executable = info.get("CFBundleExecutable")
        if not isinstance(executable, str) or not executable or "/" in executable or "\\" in executable or executable in {".", ".."}:
            raise ValueError("Invalid CFBundleExecutable")
        if info.get("CFBundleIdentifier") != "com.flash22805.flashmobileshop" or info.get("CFBundlePackageType") != "APPL":
            raise ValueError("Unexpected app bundle identity or package type")
        if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
            raise ValueError("IPA is not an iPhoneOS device bundle")
        if any(key in info for key in ("application-identifier", "com.apple.developer.team-identifier", "ProvisionedDevices")):
            raise ValueError("Unsigned IPA must not claim provisioning")
        binary = ipa.getinfo(prefix + executable)
        if not (binary.external_attr >> 16) & stat.S_IXUSR:
            raise ValueError("Main binary has no executable permission")
        check_macho(ipa.read(binary))
        packs = [name for name in names if name.startswith(prefix) and name.endswith(".pck")]
        if len(packs) != 1:
            raise ValueError("Expected exactly one Godot resource pack")
        with ipa.open(packs[0]) as pack:
            header = pack.read(100)
        if len(header) < 100 or header[:4] != b"GDPC" or struct.unpack_from("<I", header, 8)[0] != 4:
            raise ValueError("Resource pack is missing or is not a Godot 4 PCK")
        bad = ipa.testzip()
        if bad:
            raise ValueError(f"Corrupt IPA member: {bad}")
    print(f"Verified {path.name}: unsigned iPhoneOS arm64 executable and Godot resource pack; external signing required")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    try:
        check(parser.parse_args().ipa)
    except (ValueError, KeyError, OSError, zipfile.BadZipFile, plistlib.InvalidFileException) as error:
        print(f"IPA verification failed: {error}", file=sys.stderr)
        sys.exit(1)
