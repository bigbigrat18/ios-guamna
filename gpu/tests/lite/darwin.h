/* Just enough of the iOS 16 arm64 SDK for gpu/tests, written by hand from the public ABI (no Apple
 * files): lets the test programs cross-build on Linux with clang + ld64.lld (gpu/tests/build-linux.sh). */
#ifndef GUAMNA_LITE_DARWIN_H
#define GUAMNA_LITE_DARWIN_H
#include <stddef.h>
#include <stdint.h>
#include <stdarg.h>
typedef int pid_t;
typedef long ssize_t;
typedef uint32_t useconds_t;
typedef unsigned int mach_port_t;
typedef int kern_return_t;
typedef struct __sFILE FILE;
extern FILE *__stdoutp, *__stderrp;
#define stdout __stdoutp
#define stderr __stderrp
#endif
typedef unsigned int uid_t;
