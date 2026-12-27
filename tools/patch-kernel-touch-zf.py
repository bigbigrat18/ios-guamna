#!/usr/bin/env python3
"""Binary-patch the 0094 GUAMNA kernel from xnu run 42389205430 with the
zero-flash touch sense-on change (source version: xnu/patches/0094, hx_sense_on_zf),
for testing while the macOS runners are queued.

  - end of the Himax upload: write 0x10007F00 = 0x9AA9 (flash reload disabled)
    instead of set-frame + 0x10007F00 = 0
  - hx_sense_on: skip the TP reset pulse (branch over it)

Usage: patch-kernel-touch-zf.py KERNEL   (patched in place; refuses any other input)
"""
import hashlib
import struct
import sys

ORIG = '5011bb2c0f88e427c16611bb78627714737cfa921c06563cb56448dc11dae247'
TEXT_EXEC_VM, TEXT_EXEC_FILE = 0xfffffff00725c000, 0x258000
PATCHES = [  # vmaddr, expected old word, new word
    (0xfffffff0074886a8, 0x0f000420, 0x52935528),  # movi v0,#1        -> mov w8,#0x9aa9
    (0xfffffff0074886ac, 0x5135a2c0, 0x5103f2c0),  # sub w0,w22,#0xd68 -> sub w0,w22,#0xfc (0x10007f00)
    (0xfffffff0074886b0, 0xd10163a1, 0xd10163a1),  # sub x1,x29,#0x58
    (0xfffffff0074886b4, 0x52800082, 0x52800082),  # mov w2,#4
    (0xfffffff0074886b8, 0xbc1a83a0, 0xb81a83a8),  # stur s0 -> stur w8,[x29,#-0x58]
    (0xfffffff0074886c0, 0x5103f2c0, 0xd503201f),  # nop (old 0x10007f00 = 0 write)
    (0xfffffff0074886c4, 0xd10163a1, 0xd503201f),
    (0xfffffff0074886c8, 0x52800082, 0xd503201f),
    (0xfffffff0074886cc, 0xb81a83bf, 0xd503201f),
    (0xfffffff0074886d0, 0x9400079c, 0xd503201f),
    (0xfffffff007488f50, 0x52840098, 0x14000026),  # hx_sense_on: b over the TP reset pulse
]

path = sys.argv[1]
data = bytearray(open(path, 'rb').read())
if hashlib.sha256(data).hexdigest() != ORIG:
    sys.exit(f'{path}: not the kernel from xnu run 42389205430, refusing to patch')
for va, old, new in PATCHES:
    off = va - TEXT_EXEC_VM + TEXT_EXEC_FILE
    got = struct.unpack_from('<I', data, off)[0]
    if got != old:
        sys.exit(f'{va:#x}: expected {old:#010x}, found {got:#010x}')
    struct.pack_into('<I', data, off, new)
open(path, 'wb').write(data)
print(f'patched {len(PATCHES)} words: {hashlib.sha256(data).hexdigest()}')
