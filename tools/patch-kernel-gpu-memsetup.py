#!/usr/bin/env python3
"""GPU boot 8 experiment on the run-52301082118 kernel: patch-kernel-scm-resume.py (v2), plus
TrustZone pas_mem_setup tried three ways (as is, span rounded up to 4 KiB, whole 0x2000 region),
and the failure panic line replaced with every value: zap pa, span, segment range, ret/answer of
each try. Boot 6/7 got ret 0xffcfffba from the plain call.

Code: tools/patch-kernel-gpu-memsetup.s (llvm-mc + ld.lld at 0xfffffff007493480, dead _fat_find tail;
results kept in the dead fat_why buffer).

Usage: patch-kernel-gpu-memsetup.py KERNEL   (in place; refuses any other input)
"""
import importlib.util
import os
import struct
import sys

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('scm', os.path.join(here, 'patch-kernel-scm-resume.py'))
CODE = bytes.fromhex('240000946f5d00b0efe10491e00500a9090001aac90300b4404080520040a87261008052a2018052e30314aac4fe3f9184cc7492e5031faae6031faae7031faa140000946f5d00b0efe10491e00501a9090001aac90100b4404080520040a87261008052a2018052e30314aa040084d2e5031faae6031faae7031faa050000946f5d00b0efe10491e00502a9fbfbff17ffc300d1e10b00a9e31301a9e51300f9030000d41f0400f1c1000054e10b40a9e31341a9e51340f9070080d2f9ffff17ffc30091c0035fd66f5d00b0efe10491ff8301d1f45b00a9f56b01a9e92940a9e92b02a9e92941a9e92b03a9e92942a9e92b04a98200001022690d94ff8301918ffaff176d656d5f736574757020706120256c6c78207370616e20256c6c782073656720256c6c782e2e256c6c783a2061732d697320256c6c782f256c6c782c20346b20256c6c782f256c6c782c2030783230303020256c6c782f256c6c7800')
AT = 0xfffffff007493480
SITE = 0xfffffff0074924f4          # pas_mem_setup smc (v2 sends it to its cave: re-pointed here)
FAIL = 0xfffffff007492520          # first instruction of the mem_setup failure snprintf
FAIL_CAVE = 0xfffffff007493548

path = sys.argv[1]
scm = importlib.util.module_from_spec(spec)
sys.argv = [sys.argv[0], path]
spec.loader.exec_module(scm)       # applies v2 (checks the kernel hash) and writes the file
data = bytearray(open(path, 'rb').read())
off = scm.off
if struct.unpack_from('<I', data, off(FAIL))[0] != 0xb0005d60:
    sys.exit('unexpected instruction at the failure path')
assert len(CODE) == 352
data[off(AT):off(AT) + len(CODE)] = CODE
struct.pack_into('<I', data, off(SITE), scm.b(SITE, AT))
struct.pack_into('<I', data, off(FAIL), scm.b(FAIL, FAIL_CAVE))
open(path, 'wb').write(data)
print(f'mem_setup experiment: {len(CODE)} bytes at {AT:#x}')
