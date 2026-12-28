#!/usr/bin/env python3
"""Ad-hoc code signature for a thin arm64 Mach-O (executable or dylib), on any OS.

  macho-adhoc-sign.py FILE [IDENTIFIER]

Like `codesign -f -s - FILE`: one SHA-256 CodeDirectory (version 0x20400, 4K pages, CS_ADHOC) over
the file up to the signature, in a SuperBlob at the end of __LINKEDIT. An existing signature is
replaced; otherwise an LC_CODE_SIGNATURE goes into the header's padding. Rewrites FILE in place.
"""
import hashlib, os, struct, sys

LC_SEGMENT_64, LC_CODE_SIGNATURE = 0x19, 0x1d
MH_EXECUTE = 2
PAGE_SHIFT = 12


def sign(buf, ident):
    magic, cpu, _, ftype, ncmds, sizeofcmds, flags, _ = struct.unpack_from('<8I', buf, 0)
    assert magic == 0xfeedfacf and cpu == 0x0100000c, 'not a thin arm64 Mach-O'
    off, linkedit, text, sig_cmd, first_sect = 32, None, None, None, len(buf)
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', buf, off)
        if cmd == LC_SEGMENT_64:
            name = buf[off + 8:off + 24].split(b'\0')[0]
            fileoff, filesize = struct.unpack_from('<QQ', buf, off + 40)
            if name == b'__LINKEDIT':
                linkedit = off
            if name == b'__TEXT':
                text = (fileoff, filesize)
            nsects, = struct.unpack_from('<I', buf, off + 64)
            for i in range(nsects):
                s = off + 72 + 80 * i
                soff, = struct.unpack_from('<I', buf, s + 48)
                ssize, = struct.unpack_from('<Q', buf, s + 40)
                if soff and ssize:
                    first_sect = min(first_sect, soff)
        elif cmd == LC_CODE_SIGNATURE:
            sig_cmd = off
        off += size
    assert linkedit is not None and text is not None
    buf = bytearray(buf)
    if sig_cmd is not None:
        dataoff, _ = struct.unpack_from('<II', buf, sig_cmd + 8)
        del buf[dataoff:]
    else:
        end = 32 + sizeofcmds
        assert end + 16 <= first_sect and not any(buf[end:end + 16]), 'no room for LC_CODE_SIGNATURE'
        sig_cmd = end
        struct.pack_into('<II', buf, 16, ncmds + 1, sizeofcmds + 16)
    le_fileoff, = struct.unpack_from('<Q', buf, linkedit + 40)
    assert le_fileoff <= len(buf)
    buf += b'\0' * (-len(buf) & 0xf)
    code_limit = len(buf)
    nslots = (code_limit + (1 << PAGE_SHIFT) - 1) >> PAGE_SHIFT
    ident = ident.encode() + b'\0'
    cd_len = 88 + len(ident) + 32 * nslots
    sig_len = 20 + cd_len
    sig_len += -sig_len & 0xf
    struct.pack_into('<IIII', buf, sig_cmd, LC_CODE_SIGNATURE, 16, code_limit, sig_len)
    le_filesize = code_limit + sig_len - le_fileoff
    struct.pack_into('<Q', buf, linkedit + 32, (le_filesize + 0x3fff) & ~0x3fff)     # vmsize
    struct.pack_into('<Q', buf, linkedit + 48, le_filesize)                          # filesize
    page = 1 << PAGE_SHIFT
    hashes = b''.join(hashlib.sha256(bytes(buf[o:min(o + page, code_limit)])).digest()
                      for o in range(0, code_limit, page))
    cd = struct.pack('>9I4BI', 0xfade0c02, cd_len, 0x20400, 0x2,
                     88 + len(ident), 88, 0, nslots, code_limit, 32, 2, 0, PAGE_SHIFT, 0)
    cd += struct.pack('>III', 0, 0, 0)
    cd += struct.pack('>QQQQ', 0, text[0], text[1], 1 if ftype == MH_EXECUTE else 0)
    cd += ident + hashes
    sig = struct.pack('>3I', 0xfade0cc0, 20 + len(cd), 1) + struct.pack('>II', 0, 20) + cd
    buf += sig + b'\0' * (sig_len - len(sig))
    return bytes(buf)


if __name__ == '__main__':
    path = sys.argv[1]
    ident = sys.argv[2] if len(sys.argv) > 2 else os.path.basename(path)
    data = open(path, 'rb').read()
    out = sign(data, ident)
    open(path, 'wb').write(out)
    print(f'{path}: signed ad hoc as {ident}, {len(out)} bytes')
