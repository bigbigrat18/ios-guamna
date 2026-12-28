#!/usr/bin/env python3
"""Binary-patch the 0096 GUAMNA kernel from xnu run 52301082118 so that the three TrustZone PAS
calls of the zap loader resume when TrustZone preempts them (x0 = 1, QCOM_SCM_INTERRUPTED: seen on
the phone as "pas_init_image ret 1 ans 0x82"), as Linux's __scm_smc_do_quirk does: call again with
x0 = 1, the same x1..x5 and the session TrustZone left in x6, until x0 != 1.
Source fix: xnu/patches/0096 (scm_once / scm3).

Each `smc #0` becomes `b cave`; the caves are written over _fat_find (0xfffffff0074933b0), dead
code since the modem partition is ext4 (e4_mount wins, the FAT reader is never called). Only
x9-x13 are used, which the inline asm already declares clobbered (x8-x17).

Usage: patch-kernel-scm-resume.py KERNEL   (in place; refuses any other input)
"""
import hashlib
import struct
import sys

ORIG = 'f158c2c452a1afe331820031fbccf5f4ecbdbde4f969ae111c2a33e239808438'
TEXT_EXEC_VM, TEXT_EXEC_FILE = 0xfffffff007260000, 0x25c000
SITES = [0xfffffff007492474, 0xfffffff0074924f4, 0xfffffff0074927d8]    # init_image, mem_setup, auth_and_reset
CAVE = 0xfffffff0074933b0                                               # _fat_find
SMC = 0xd4000003


def mov(d, s):
    return 0xaa0003e0 | s << 16 | d


def b(at, to):
    return 0x14000000 | ((to - at) >> 2) & 0x3ffffff


def bne(at, to):
    return 0x54000001 | (((to - at) >> 2) & 0x7ffff) << 5


def cave(c, site):
    w = [mov(9, 1), mov(10, 2), mov(11, 3), mov(12, 4), mov(13, 5),
         SMC,                       # c+20: loop
         0xf100041f,                # cmp x0, #1
         None,                      # b.ne out
         mov(1, 9), mov(2, 10), mov(3, 11), mov(4, 12), mov(5, 13),
         0xd2800007,                # mov x7, #0  (x0 stays 1, x6 = session)
         None,                      # b loop
         None]                      # out: b site+4
    w[7] = bne(c + 28, c + 60)
    w[14] = b(c + 56, c + 20)
    w[15] = b(c + 60, site + 4)
    return w


path = sys.argv[1]
data = bytearray(open(path, 'rb').read())
if hashlib.sha256(data).hexdigest() != ORIG:
    sys.exit(f'{path}: not the kernel from xnu run 52301082118, refusing to patch')


def off(va):
    return va - TEXT_EXEC_VM + TEXT_EXEC_FILE


# _fat_find starts with its prologue (sub sp, sp, #0x90): make sure that is what is overwritten
first = struct.unpack_from('<I', data, off(CAVE))[0]
if first != 0xd10243ff:
    sys.exit(f'{CAVE:#x}: expected sub sp, sp, #0x90, found {first:#010x}')
n = 0
for i, site in enumerate(SITES):
    if struct.unpack_from('<I', data, off(site))[0] != SMC:
        sys.exit(f'{site:#x}: expected smc #0')
    c = CAVE + 64 * i
    for k, word in enumerate(cave(c, site)):
        struct.pack_into('<I', data, off(c) + 4 * k, word)
        n += 1
    struct.pack_into('<I', data, off(site), b(site, c))
    n += 1
open(path, 'wb').write(data)
print(f'patched {n} words: {hashlib.sha256(data).hexdigest()}')
