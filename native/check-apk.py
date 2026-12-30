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
        if len(header) < 20 or header[:6] != b"\x7fELF\x02\x01":
            sys.exit(f"Expected a 64-bit little-endian ELF in {path}")
        name = path.split("/", 2)[2]
        elf_type, arch = struct.unpack_from("<HH", header, 16)
        if arch != machine:
            sys.exit(f"Expected {abi} (e_machine={machine}), got {arch} in {path}")
        # ripgrep is an executable packaged as a .so, either ET_EXEC or PIE.
        if elf_type != 3 and not (name == "librg.so" and elf_type == 2):
            sys.exit(f"Unexpected ELF type {elf_type} in {path}")
        required.discard(name)
if required:
    sys.exit(f"Missing {abi} libraries: {sorted(required)}")
print(f"Verified {abi} native payload in {apk}")
