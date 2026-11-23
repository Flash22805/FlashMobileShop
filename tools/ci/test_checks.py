"""Synthetic contract tests; no engine, Xcode, or network required."""
from contextlib import redirect_stdout
import io
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile

from check_ipa import check as check_ipa
from check_resources import check as check_resources, check_png


class Checks(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.addCleanup(self.temp.cleanup)

    def ipa(self, *, cpu=0x0100000C, signed=False, provisioned=False, pack=True, executable=True):
        command = struct.pack("<6I", 0x32, 24, 2, 0xE0000, 0x120000, 0)
        if signed:
            command += struct.pack("<4I", 0x1D, 16, 0, 0)
        binary = struct.pack("<8I", 0xFEEDFACF, cpu, 0, 2, 2 if signed else 1, len(command), 0, 0) + command
        prefix = "Payload/FlashMobileShop.app/"
        path = self.root / "test.ipa"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr(prefix + "Info.plist", plistlib.dumps({
                "CFBundleExecutable": "FlashMobileShop", "CFBundleIdentifier": "com.flash22805.flashmobileshop",
                "CFBundlePackageType": "APPL", "CFBundleSupportedPlatforms": ["iPhoneOS"],
            }))
            entry = zipfile.ZipInfo(prefix + "FlashMobileShop")
            entry.external_attr = (0o100755 if executable else 0o100644) << 16
            archive.writestr(entry, binary)
            if pack:
                archive.writestr(prefix + "FlashMobileShop.pck", b"GDPC" + struct.pack("<II", 2, 4) + bytes(100))
            if provisioned:
                archive.writestr(prefix + "embedded.mobileprovision", b"profile")
        return path

    def test_unsigned_device_ipa(self):
        with redirect_stdout(io.StringIO()):
            check_ipa(self.ipa())

    def test_reject_invalid_ipa_variants(self):
        for options in ({"cpu": 0x01000007}, {"signed": True}, {"provisioned": True}, {"pack": False}, {"executable": False}):
            with self.subTest(options=options), self.assertRaises(ValueError):
                check_ipa(self.ipa(**options))

    def project(self):
        for name in ("scenes", "tests", "assets"):
            (self.root / name).mkdir(exist_ok=True)
        (self.root / "project.godot").write_text('[application]\nrun/main_scene="res://scenes/main.tscn"\n')
        (self.root / "scenes/main.tscn").write_text('[gd_scene format=3]\n[node name="Main" type="Node"]\n')
        (self.root / "tests/run_tests.gd").write_text('extends SceneTree\n')
        (self.root / "export_presets.cfg").write_text('')
        shutil.copyfile(Path(__file__).resolve().parents[2] / "assets/app_icon.png", self.root / "assets/app_icon.png")

    def test_resource_contract_and_missing_reference(self):
        self.project()
        with redirect_stdout(io.StringIO()):
            check_resources(self.root)
        (self.root / "tests/run_tests.gd").write_text('extends SceneTree\nvar broken = preload("res://missing.tres")\n')
        with self.assertRaisesRegex(ValueError, "missing resource"):
            check_resources(self.root)

    def test_case_sensitive_resource_paths(self):
        self.project()
        (self.root / "tests/run_tests.gd").write_text('var scene = preload("res://Scenes/main.tscn")\n')
        with self.assertRaises(ValueError):
            check_resources(self.root)

    def test_icon_crc_detects_damage(self):
        self.project()
        icon = self.root / "assets/app_icon.png"
        check_png(icon)
        data = bytearray(icon.read_bytes())
        data[45] ^= 1
        icon.write_bytes(data)
        with self.assertRaises(ValueError):
            check_png(icon)

    def test_zero_exit_script_error_fails_and_preserves_log(self):
        log = self.root / "output.log"
        result = subprocess.run([sys.executable, str(Path(__file__).with_name("run_logged.py")),
                                 "--log", str(log), "--timeout", "10", "--", sys.executable,
                                 "-c", "print('SCRIPT ERROR: synthetic failure')"], capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SCRIPT ERROR:", log.read_text())


if __name__ == "__main__":
    unittest.main()
