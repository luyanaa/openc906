#!/usr/bin/env bash
# Rebuild the OpenC906 L0/L1 bring-up images (BusyBox+initramfs -> Linux Image
# -> DTB -> OpenSBI fw_payload -> 128-bit hex loader image).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
: "${LINUX_SRC:?set LINUX_SRC to linux-6.6.x source}"
: "${OPENSBI_SRC:?set OPENSBI_SRC to opensbi v1.5 source}"
: "${BUSYBOX_SRC:?set BUSYBOX_SRC to busybox-1.37.0 source}"
WORK=${WORK:-"$HERE/work"}
CROSS_COMPILE=${CROSS_COMPILE:-riscv64-linux-gnu-}
JOBS=${JOBS:-$(nproc)}
mkdir -p "$WORK"

# 1. static BusyBox + uncompressed cpio initramfs
cp "$HERE/busybox.config" "$BUSYBOX_SRC/.config"
make -C "$BUSYBOX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" oldconfig </dev/null >/dev/null
make -C "$BUSYBOX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" >/dev/null
rm -rf "$WORK/rootfs"
mkdir -p "$WORK/rootfs/bin"
cp "$HERE/init" "$WORK/rootfs/init"
cp "$BUSYBOX_SRC/busybox" "$WORK/rootfs/bin/busybox"
chmod 0755 "$WORK/rootfs/init" "$WORK/rootfs/bin/busybox"
FPBIN_OUT="$WORK/rootfs/bin" "$HERE/build_fplibs.sh"
gcc -O2 "$LINUX_SRC/usr/gen_init_cpio.c" -o "$WORK/gen_init_cpio"
( cd "$WORK" && ./gen_init_cpio "$HERE/rootfs.spec" > initramfs.cpio )

# 2. Linux Image with built-in uncompressed initramfs
cp "$HERE/linux.config" "$LINUX_SRC/.config"
( cd "$LINUX_SRC" && ./scripts/config --set-str INITRAMFS_SOURCE "$WORK/initramfs.cpio" )
make -C "$LINUX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" olddefconfig >/dev/null
make -C "$LINUX_SRC" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" Image >/dev/null
IMAGE="$LINUX_SRC/arch/riscv/boot/Image"

# 3. DTB
"$LINUX_SRC/scripts/dtc/dtc" -I dts -O dtb -o "$WORK/c906.dtb" "$HERE/c906.dts"

# 4. OpenSBI generic fw_payload with C906 patches.  Check the actual patch
# state rather than one marker string so partial/stale trees are diagnosed.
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
make -C "$OPENSBI_SRC" CROSS_COMPILE="$CROSS_COMPILE" PLATFORM=generic \
    FW_TEXT_START=0x80000000 FW_PAYLOAD=y FW_PAYLOAD_PATH="$IMAGE" \
    FW_PAYLOAD_OFFSET=0x200000 FW_FDT_PATH="$WORK/c906.dtb" \
    FW_FDT_PADDING=4096 FW_PAYLOAD_FDT_ADDR=0x80f00000 -j"$JOBS" >/dev/null

# 5. 128-bit little-endian hex loader image for tb_linux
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
