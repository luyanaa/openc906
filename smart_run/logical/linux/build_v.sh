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

# 1. Compiler-generated RVV user-mode test binary (freestanding static ELF).
VTEST="$WORK/rootfs_v/bin/rvvtests"
mkdir -p "$WORK/rootfs_v/bin"
"${CROSS_COMPILE}gcc" -march=rv64gcv -mabi=lp64d -O2 -static -nostdlib -no-pie \
    -Wl,-e,_start -fno-stack-protector -fno-builtin -mno-relax \
    -fno-tree-vectorize -fno-strict-aliasing \
    "$HERE/vtests/rvvtests.c" -o "$VTEST"
"${CROSS_COMPILE}objdump" -d "$VTEST" > "$WORK/rvvtests.dis"
allowed_re='^(vadd\.vi|vfmul\.vv|vle32\.v|vle64\.v|vmv\.v\.i|vmv\.v\.x|vse32\.v|vse64\.v|vsetivli)$'
used=$(grep -E '^[[:space:]]*[0-9a-f]+:' "$WORK/rvvtests.dis" | \
       awk -F'\t' '{print $3}' | awk '{print $1}' | grep -E '^v' | sort -u || true)
bad=$(grep -vE "$allowed_re" <<<"$used" | grep -v '^$' || true)
if [ -n "$bad" ]; then
    echo "ERROR: compiler emitted non-subset vector mnemonics:" >&2
    echo "$bad" >&2
    exit 1
fi
echo "VTEST mnemonic counts:"
grep -oE '\b(vadd\.vi|vfmul\.vv|vle32\.v|vle64\.v|vmv\.v\.[ix]|vse32\.v|vse64\.v|vsetivli)\b' \
    "$WORK/rvvtests.dis" | sort | uniq -c

# 2. static BusyBox + uncompressed cpio initramfs
cp "$HERE/busybox.config" "$BUSYBOX_SRC/.config"
make -C "$BUSYBOX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" oldconfig </dev/null >/dev/null
make -C "$BUSYBOX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" >/dev/null
cp "$HERE/init_v" "$WORK/rootfs_v/init"
cp "$BUSYBOX_SRC/busybox" "$WORK/rootfs_v/bin/busybox"
chmod 0755 "$WORK/rootfs_v/init" "$WORK/rootfs_v/bin/busybox" "$VTEST"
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

# 5. OpenSBI generic fw_payload with C906 patches (expects clean source tree)
if ! grep -q "OpenC906: enable I-cache" "$OPENSBI_SRC/firmware/fw_base.S"; then
    patch -d "$OPENSBI_SRC" -p1 < "$HERE/opensbi_fw_base_mhcr.patch"
fi
if ! grep -q "rv64imafdc has no multi-letter" "$OPENSBI_SRC/platform/generic/platform.c"; then
    patch -d "$OPENSBI_SRC" -p1 < "$HERE/opensbi_platform_generic_c906.patch"
fi
if ! grep -q "FDT_SERIAL_UART8250" "$OPENSBI_SRC/platform/generic/configs/defconfig"; then
    patch -d "$OPENSBI_SRC" -p1 < "$HERE/opensbi_defconfig_c906.patch"
fi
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
