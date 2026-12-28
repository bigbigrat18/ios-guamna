#!/bin/sh
# Cross-build the phone's GPU test programs on Linux (no Mac, no Apple SDK): clang + ld64.lld with
# the hand-written headers and link stubs in lite/, ad-hoc signed by the linker. libOSMesa (a
# mesa.yml artifact) is signed with tools/macho-adhoc-sign.py.
#   gpu/tests/build-linux.sh LIBOSMESA OUTDIR      (run from the repo root)
set -eu
MESA=$1 OUT=$2
CLANG=${CLANG:-clang}
LD=${LD64:-$(command -v ld64.lld || ls /usr/bin/ld64.lld-* /usr/lib/llvm-*/bin/ld64.lld 2>/dev/null | tail -1)}
T=gpu/tests
mkdir -p "$OUT"
cp "$MESA" "$OUT/libOSMesa.8.dylib"
chmod u+w "$OUT/libOSMesa.8.dylib"
python3 tools/macho-adhoc-sign.py "$OUT/libOSMesa.8.dylib"
for p in gl_test guamna-run; do
  $CLANG -target arm64-apple-ios16.0 -nostdlibinc -I$T/lite -O2 -Wall -c $T/$p.c -o "$OUT/$p.o"
done
L="$LD -arch arm64 -platform_version ios 16.0 16.0 -dead_strip -adhoc_codesign"
$L -o "$OUT/gl_test" "$OUT/gl_test.o" $T/lite/libSystem.tbd $T/lite/IOKit.tbd "$OUT/libOSMesa.8.dylib"
$L -o "$OUT/guamna-run" "$OUT/guamna-run.o" $T/lite/libSystem.tbd $T/lite/IOKit.tbd
rm -f "$OUT"/*.o
(cd "$OUT" && sha256sum gl_test guamna-run libOSMesa.8.dylib > SHA256SUMS)
ls -l "$OUT"
