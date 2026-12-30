#!/usr/bin/env python3
"""Verify the packaged ELF files, including any JNI libraries from AARs."""
import struct
import sys
import zipfile

abi, apk = sys.argv[1:]
machine = {"arm64-v8a": 183, "x86_64": 62}[abi]
required = {"libnode.so", "libdshengine.so", "libdshnode.so", "libc++_shared.so",
            "libdsh_pty.so", "libdsh_flock.so", "librg.so"}
with zipfile.ZipFile(apk) as z:
    for path in z.namelist():
        if not path.startswith("lib/") or not path.endswith(".so"):
            continue
        if not path.startswith(f"lib/{abi}/"):
            sys.exit(f"Unexpected ABI in {path}")
        with z.open(path) as f:
            header = f.read(20)
        if (header[:6] != b"\x7fELF\x02\x01" or len(header) < 20
                or struct.unpack_from("<HH", header, 16) != (3, machine)):
            sys.exit(f"Expected {abi} ELF shared object or PIE in {path}")
        required.discard(path.split("/", 2)[2])
if required:
    sys.exit(f"Missing {abi} libraries: {sorted(required)}")
print(f"Verified {abi} native payload in {apk}")
