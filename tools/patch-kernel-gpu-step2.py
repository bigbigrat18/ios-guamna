#!/usr/bin/env python3
"""Binary-patch the 0095 GUAMNA kernel from xnu run 52190147339 so that GPU step 2 never stops
the sequence: gcc_gpu_snoc_dvm_gfx (and the other GPU bus clocks) only report "on" once the GPU's
CX power domain is up (step 3), so step 2's "still off" was not a failure.
Source fix: xnu/patches/0095 (step 2 no longer fails on them).

  0xfffffff00748b71c  and w23, w23, w19  ->  mov w23, #1   (ok stays true after step 2)

Usage: patch-kernel-gpu-step2.py KERNEL   (in place; refuses any other input)
"""
import hashlib
import struct
import sys

ORIG = 'f7e852c3c918dbbbf1d21bdb092b0ec77a59fbcb6beec55ec6bc4e09b6166c70'
TEXT_EXEC_VM, TEXT_EXEC_FILE = 0xfffffff00725c000, 0x258000
PATCHES = [(0xfffffff00748b71c, 0x0a1302f7, 0x52800037)]

path = sys.argv[1]
data = bytearray(open(path, 'rb').read())
if hashlib.sha256(data).hexdigest() != ORIG:
    sys.exit(f'{path}: not the kernel from xnu run 52190147339, refusing to patch')
for va, old, new in PATCHES:
    off = va - TEXT_EXEC_VM + TEXT_EXEC_FILE
    got = struct.unpack_from('<I', data, off)[0]
    if got != old:
        sys.exit(f'{va:#x}: expected {old:#010x}, found {got:#010x}')
    struct.pack_into('<I', data, off, new)
open(path, 'wb').write(data)
print(f'patched {len(PATCHES)} words: {hashlib.sha256(data).hexdigest()}')
