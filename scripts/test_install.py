import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

INSTALL = Path(__file__).resolve().parent / "install.sh"


class InstallCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.calls = self.root / "calls.log"
        self.fake("pkill", 'echo "pkill $*" >> "$CALLS"')
        self.dir = self.root / "Input Methods"
        self.dir.mkdir()
        self.installed = self.dir / "Sime.app"

    def fake(self, name, body):
        path = self.bin / name
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def bundle(self, path, version):
        macos = path / "Contents" / "MacOS"
        macos.mkdir(parents=True)
        shutil.copy("/usr/bin/true", macos / "Sime")
        with open(path / "Contents" / "Info.plist", "wb") as f:
            plistlib.dump({"CFBundleExecutable": "Sime", "CFBundleIdentifier": "test.sime",
                           "CFBundlePackageType": "APPL", "CFBundleVersion": version}, f)
        return path

    def version(self, path):
        with open(path / "Contents" / "Info.plist", "rb") as f:
            return plistlib.load(f)["CFBundleVersion"]

    def install(self, app):
        env = {"PATH": f"{self.bin}:/usr/bin:/bin", "HOME": str(self.root), "CALLS": str(self.calls),
               "SIME_SIGN_IDENTITY": "-", "SIME_INSTALL_DIR": str(self.dir)}
        return subprocess.run(["/bin/sh", str(INSTALL), str(app)], env=env, capture_output=True, text=True)

    def test_signs_with_hardened_runtime(self):
        result = self.install(self.bundle(self.root / "build" / "Sime.app", "2"))
        self.assertEqual(result.returncode, 0, result.stderr)
        flags = subprocess.run(["codesign", "-dv", str(self.installed)], capture_output=True, text=True).stderr
        self.assertRegex(flags, r"flags=\S*runtime")

    def test_stops_before_install_when_signature_lacks_runtime(self):
        self.fake("codesign", 'skip=\nfor a; do\n  shift\n  [ "$a" = --options ] && { skip=1; continue; }\n'
                              '  [ -n "$skip" ] && { skip=; continue; }\n  set -- "$@" "$a"\ndone\nexec /usr/bin/codesign "$@"')
        self.bundle(self.installed, "1")
        result = self.install(self.bundle(self.root / "build" / "Sime.app", "2"))
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.version(self.installed), "1")
        self.assertFalse(self.calls.exists())


if __name__ == "__main__":
    unittest.main()
