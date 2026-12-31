#!/usr/bin/env bash
# build_fplibs.sh -- build the representative FP/libc user programs and copy
# them into FPBIN_OUT (typically <work>/rootfs/bin or <work>/rootfs_v/bin).
#
#   fptest_scalar : freestanding scalar FP test, -march=rv64gc (NO V), merged
#                   into BOTH the scalar and the V images.
#   glibc_prog    : static glibc user program exercising printf_fp/strtod/libm.
#   musl_prog     : the SAME program (vtests/libc_prog.c) linked against musl,
#                   so two independent printf/strtod/libm implementations are
#                   exercised against one set of expectations (optional;
#                   skipped with a clear marker when the musl toolchain is
#                   absent).
#
# Emits BUILD_FPLIBS_OK <dir> on success and BUILD_FPLIBS_SKIP_MUSL when musl
# was not built.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
: "${FPBIN_OUT:?set FPBIN_OUT to the target binary directory}"
CROSS_COMPILE=${CROSS_COMPILE:-riscv64-linux-gnu-}
CC="${CROSS_COMPILE}gcc"
OBJDUMP="${CROSS_COMPILE}objdump"
MUSL_GCC=${MUSL_GCC:-/tmp/opencode/musl-install/bin/musl-gcc}

mkdir -p "$FPBIN_OUT"

# 1. Freestanding scalar FP test.  -march=rv64gc so the binary is legal on the
#    scalar Linux image where misa.V is 0.
"$CC" -march=rv64gc -mabi=lp64d -O2 -static -nostdlib -no-pie \
    -Wl,-e,_start -fno-stack-protector -fno-builtin -mno-relax \
    -fno-strict-aliasing \
    "$HERE/vtests/fptest_scalar.c" -o "$FPBIN_OUT/fptest_scalar"
chmod 0755 "$FPBIN_OUT/fptest_scalar"

# Hard guarantee: the scalar image has no vector unit, so no RVV instruction
# may appear in fptest_scalar.
if "$OBJDUMP" -d "$FPBIN_OUT/fptest_scalar" \
    | awk '/^[[:space:]]*[0-9a-f]+:/{print $3}' | grep -q '^v'; then
    echo "ERROR: fptest_scalar disassembly contains vector instructions" >&2
    exit 1
fi
echo "FPLIBS_SCALAR_NO_VECTOR_OK"

# 2. Static glibc program.
"$CC" -static -O2 "$HERE/vtests/libc_prog.c" -lm \
    -o "$FPBIN_OUT/glibc_prog"
chmod 0755 "$FPBIN_OUT/glibc_prog"

# 3. The same program against musl (optional).
if [ -f "$HERE/vtests/libc_prog.c" ] && [ -x "$MUSL_GCC" ]; then
    REALGCC="${CROSS_COMPILE}gcc" "$MUSL_GCC" -static -O2 -DUSE_MUSL \
        "$HERE/vtests/libc_prog.c" -lm \
        -o "$FPBIN_OUT/musl_prog"
    chmod 0755 "$FPBIN_OUT/musl_prog"
    echo "FPLIBS_MUSL_BUILT $FPBIN_OUT/musl_prog"
else
    echo "BUILD_FPLIBS_SKIP_MUSL (compiler '$MUSL_GCC' or vtests/libc_prog.c absent)"
fi

echo "BUILD_FPLIBS_OK $FPBIN_OUT"
