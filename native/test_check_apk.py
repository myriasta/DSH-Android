"""Run with python3 native/test_check_apk.py."""
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path


class CheckApkTest(unittest.TestCase):
    def test_executable_exception_is_specific_to_ripgrep(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk = Path(tmp) / "test.apk"
            for abi, machine in [("arm64-v8a", 183), ("x86_64", 62)]:
                for rg_type, rg_arch, node_type, valid in [
                    (2, machine, 3, True), (3, machine, 3, True),
                    (2, 3, 3, False), (1, machine, 3, False), (2, machine, 2, False),
                ]:
                    with self.subTest(abi=abi, rg=(rg_type, rg_arch), node=node_type):
                        with zipfile.ZipFile(apk, "w") as z:
                            for lib in ("node", "dshengine", "dshnode", "c++_shared",
                                        "dsh_pty", "dsh_flock", "rg"):
                                kind = node_type if lib == "node" else 3
                                header = (rg_type, rg_arch) if lib == "rg" else (kind, machine)
                                z.writestr(f"lib/{abi}/lib{lib}.so",
                                           b"\x7fELF\x02\x01" + bytes(10) + struct.pack("<HH", *header))
                        result = subprocess.run(
                            [sys.executable, Path(__file__).with_name("check-apk.py"), abi, apk],
                            capture_output=True, text=True)
                        self.assertEqual(result.returncode == 0, valid, result.stderr)


if __name__ == "__main__":
    unittest.main()
