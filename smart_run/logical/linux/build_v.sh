#!/usr/bin/env bash
# Experimental V-enabled OpenC906 Linux bring-up image.
# Builds the compiler-generated RVV test binary, BusyBox initramfs, Linux
# Image with CONFIG_RISCV_ISA_V, c906_v.dtb (riscv,isa-base/extensions with
# "v"), OpenSBI fw_payload, and the 128-bit hex loader image.  It shares the
# scalar Linux source trees but writes its outputs under WORK (default work_v)
# so the scalar release image/config stays unchanged.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
: "${LINUX_SRC:?set LINUX_SRC to linux-6.6.x source}"
: "${OPENSBI_SRC:?set OPENSBI_SRC to opensbi v1.5 source}"
: "${BUSYBOX_SRC:?set BUSYBOX_SRC to busybox-1.37.0 source}"
WORK=${WORK:-"$HERE/work_v"}
CROSS_COMPILE=${CROSS_COMPILE:-riscv64-linux-gnu-}
JOBS=${JOBS:-$(nproc)}
mkdir -p "$WORK"
LOG="$WORK/build.log"
exec > >(tee "$LOG") 2>&1

# 1. Compiler-generated RVV user-mode test binaries (freestanding static ELF).
VTEST="$WORK/rootfs_v/bin/rvvtests"
mkdir -p "$WORK/rootfs_v/bin"
"${CROSS_COMPILE}gcc" -march=rv64gcv -mabi=lp64d -O2 -static -nostdlib -no-pie \
    -Wl,-e,_start -fno-stack-protector -fno-builtin -mno-relax \
    -ftree-vectorize -fno-strict-aliasing \
    "$HERE/vtests/rvvtests.c" -o "$VTEST"
"${CROSS_COMPILE}objdump" -d "$VTEST" > "$WORK/rvvtests.dis"
python3 "$HERE/check_vtest_isa.py" "$WORK/rvvtests.dis"

# LLVM-autovectorized loops (clang-19).  LMUL is capped at 1 so clang emits
# only the m1 whole-register loads/stores the core implements.
CLANG=${CLANG:-clang-19}
if ! command -v "$CLANG" >/dev/null 2>&1; then
    echo "ERROR: '$CLANG' not found (needed to build llvmautovec)" >&2
    exit 1
fi
LLVM_VTEST="$WORK/rootfs_v/bin/llvmautovec"
"$CLANG" --target=riscv64-linux-gnu -march=rv64gcv -mabi=lp64d -O2 \
    -static -nostdlib -fuse-ld=lld -ffreestanding -fno-builtin -mno-relax \
    -mllvm -riscv-v-register-bit-width-lmul=1 \
    "$HERE/vtests/llvmautovec.c" -o "$LLVM_VTEST"
"${CROSS_COMPILE}objdump" -d "$LLVM_VTEST" > "$WORK/llvmautovec.dis"
python3 "$HERE/check_vtest_isa.py" "$WORK/llvmautovec.dis"

# 2. static BusyBox + uncompressed cpio initramfs
cp "$HERE/busybox.config" "$BUSYBOX_SRC/.config"
make -C "$BUSYBOX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" oldconfig </dev/null >/dev/null
make -C "$BUSYBOX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" >/dev/null
cp "$HERE/init_v" "$WORK/rootfs_v/init"
cp "$BUSYBOX_SRC/busybox" "$WORK/rootfs_v/bin/busybox"
chmod 0755 "$WORK/rootfs_v/init" "$WORK/rootfs_v/bin/busybox" "$VTEST" "$LLVM_VTEST"
FPBIN_OUT="$WORK/rootfs_v/bin" "$HERE/build_fplibs.sh"
gcc -O2 "$LINUX_SRC/usr/gen_init_cpio.c" -o "$WORK/gen_init_cpio"
( cd "$WORK" && ./gen_init_cpio "$HERE/rootfs_v.spec" > initramfs.cpio )

# 3. V-enabled Linux Image with built-in initramfs
cp "$HERE/linux_v.config" "$LINUX_SRC/.config"
( cd "$LINUX_SRC" && ./scripts/config --set-str INITRAMFS_SOURCE "$WORK/initramfs.cpio" )
make -C "$LINUX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" olddefconfig >/dev/null
if ! make -C "$LINUX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" Image > "$WORK/kernel_build.log" 2>&1; then
    tail -80 "$WORK/kernel_build.log" >&2
    exit 1
fi
IMAGE="$LINUX_SRC/arch/riscv/boot/Image"

# 4. DTB with riscv,isa-base/extensions advertising V
"$LINUX_SRC/scripts/dtc/dtc" -I dts -O dtb -o "$WORK/c906_v.dtb" "$HERE/c906_v.dts"

# 5. OpenSBI generic fw_payload with C906 patches.  Check the actual patch
# state (reverse dry-run = already applied, forward dry-run = ready to apply)
# instead of scanning for one line, so a partially applied or stale tree fails
# instead of being misclassified.
apply_patch_once() {
    local patch_file="$1" out rc
    # Strict state check: fuzz=0 and reject patch's "Unreversed patch detected
    # / Ignoring -R" fallback, which otherwise reports rc=0 on a clean tree.
    rc=0
    out=$(patch -d "$OPENSBI_SRC" -p1 --batch --silent --reverse --fuzz=0 --dry-run < "$patch_file" 2>&1) || rc=$?
    if [ "$rc" -eq 0 ] && ! grep -q "Unreversed patch detected" <<<"$out"; then
        echo "OpenSBI patch already applied: $(basename "$patch_file")"
    elif patch -d "$OPENSBI_SRC" -p1 --batch --silent --forward --fuzz=0 --dry-run < "$patch_file" >/dev/null 2>&1; then
        patch -d "$OPENSBI_SRC" -p1 --batch --silent --forward --fuzz=0 < "$patch_file"
        echo "OpenSBI patch applied: $(basename "$patch_file")"
    else
        echo "ERROR: OpenSBI patch neither applies nor reverses cleanly: $patch_file" >&2
        exit 1
    fi
}
apply_patch_once "$HERE/opensbi_fw_base_mhcr.patch"
apply_patch_once "$HERE/opensbi_platform_generic_c906.patch"
apply_patch_once "$HERE/opensbi_defconfig_c906.patch"
if ! make -C "$OPENSBI_SRC" CROSS_COMPILE="$CROSS_COMPILE" PLATFORM=generic \
    FW_TEXT_START=0x80000000 FW_PAYLOAD=y FW_PAYLOAD_PATH="$IMAGE" \
    FW_PAYLOAD_OFFSET=0x200000 FW_FDT_PATH="$WORK/c906_v.dtb" \
    FW_FDT_PADDING=4096 FW_PAYLOAD_FDT_ADDR=0x80f00000 -j"$JOBS" \
    > "$WORK/opensbi_build.log" 2>&1; then
    tail -80 "$WORK/opensbi_build.log" >&2
    exit 1
fi

# 6. 128-bit little-endian hex loader image for tb_linux
python3 - "$OPENSBI_SRC/build/platform/generic/firmware/fw_payload.bin" \
    "$WORK/linux_boot.hex" <<'PY'
import sys
data = open(sys.argv[1], 'rb').read()
data += b'\0' * ((-len(data)) % 16)
with open(sys.argv[2], 'w') as f:
    for i in range(0, len(data), 16):
        f.write(data[i:i+16][::-1].hex() + '\n')
print('linux_boot.hex bytes=%d words=%d' % (len(data), len(data)//16))
PY
echo "BUILD_V_OK $WORK"
