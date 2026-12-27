# OpenC906 scalar Linux bring-up (L0/L1)

External source trees used by the build (not committed):
- `LINUX_SRC`    : Linux 6.6.x source tree
- `OPENSBI_SRC`  : OpenSBI v1.5 source tree
- `BUSYBOX_SRC`  : BusyBox 1.37 source tree

The DTB exposes 16 MiB of RAM aliased at `0x80000000`, moves the APB UART to
the uncached C906 sysmap region at `0x90015000`, and uses `thead,c900-clint`
(`mtimecmp` at +0x4000, time CSR as MTIME).  `timebase-frequency` is 50 MHz:
the RTL mtime counter increments once per simulated core clock, so with
HZ=250 a 50 MHz timebase gives a 200k-core-cycle tick.  A 1 MHz timebase
makes the tick period 4k cycles and the handler consumes essentially the
whole CPU, starving init after the timer starts.

## Build chain

1. BusyBox static ash-only rootfs (`rootfs.spec`, `init`):
   - `cp busybox.config $BUSYBOX_SRC/.config`
   - `make -C $BUSYBOX_SRC ARCH=riscv CROSS_COMPILE=riscv64-linux-gnu- oldconfig`
   - `make -C $BUSYBOX_SRC ARCH=riscv CROSS_COMPILE=riscv64-linux-gnu- -j`
   - build `gen_init_cpio`, emit uncompressed `initramfs.cpio`
2. Linux Image (minimal scalar config, `INIT_STACK_NONE`, `NONPORTABLE`, no
   EFI/VT/procfs/sysfs/tmpfs/devtmpfs/PTYs; built-in uncompressed initramfs;
   `CRYPTO=y` with `CRYPTO_MANAGER_DISABLE_TESTS=y` to skip the BLAKE2s
   runtime self-test, which is ~7M core cycles of pure software crypto on
   RTL; `initramfs_async=0` in the command line unpacks the initramfs
   synchronously rather than waiting for the async worker after initcalls):
   - `cp linux.config $LINUX_SRC/.config`
   - `( cd $LINUX_SRC && scripts/config --set-str INITRAMFS_SOURCE <work>/initramfs.cpio )`
   - `make -C $LINUX_SRC ARCH=riscv CROSS_COMPILE=riscv64-linux-gnu- olddefconfig Image`
3. DTB: `dtc -I dts -O dtb -o c906.dtb c906.dts`.
4. OpenSBI generic `fw_payload` with the three patches in this directory:
   - `opensbi_fw_base_mhcr.patch`: enable C906 MHCR IE/DE/WA, clear
     MXSTATUS.MAEE so page walks use the fixed sysmap PMA (cached RAM,
     uncached UART alias/APB), and `fence.i` before relocation.
   - `opensbi_defconfig_c906.patch`: minimal generic platform drivers/SBI
     extensions (UART8250, PLIC, MSWI, MTIMER, legacy console) to reduce
     firmware size/FDT scan overhead.
   - `opensbi_platform_generic_c906.patch`: direct C906 single-hart OpenSBI
     init (fixed UART/PLIC/CLINT addresses, no post-boot FDT scans; static
     reserved-memory and PLIC M_EXT fixup live in `c906.dts`).  It also sets
     C906's PLIC TEE control bit (`PLIC+0x1ffffc = 1`) so S-mode can access
     the PLIC priority/enable/threshold/claim registers; without it Linux's
     `__plic_init` takes a load access fault on the first context enable
     read (`PSLVERR` from the PLIC bus interface).
   Build with `FW_TEXT_START=0x80000000 FW_PAYLOAD_OFFSET=0x200000
   FW_FDT_PATH=c906.dtb FW_FDT_PADDING=4096 FW_PAYLOAD_FDT_ADDR=0x80f00000`.
   The default generic `FW_PAYLOAD_FDT_OFFSET=0x2200000` (0x82200000) lies
   outside 16 MiB RAM, so `FW_PAYLOAD_FDT_ADDR=0x80f00000` is required.
5. Hex loader image (`linux_boot.hex`) is fw_payload.bin grouped into 128-bit
   little-endian words for `tb_linux.v`.

## RTL harness

- `smart_run/logical/tb/tb_linux.v` + `sim_linux.cpp`, compiled with
  `verilator --cc --exe --build --no-timing ... --top-module tb_linux`.
- `soc #(.RVBA(40'h80000000))` starts the core at the RAM alias.
- AXI/AHB/APB aliases add uncached MMIO window 0x90000000..0x900fffff
  normalized back to 0x10000000.. for UART register decode.
- The testbench snoops UART THR writes for the console log and bit-bangs
  `echo C906_''SHELL_OK\n` into UART RX after seeing `C906> `.  The demo UART
  has a single-byte RBR and no FIFO, so between command bytes the testbench
  waits 1023 idle cycles *and* until hardware `LSR.DR` clears, preventing the
  Linux 8250 handler from losing a byte when an interrupt is delayed.
- Run: `./Vsim_linux +BOOT_WORDS=<words> +MAX_CYCLES=... +PROGRESS=...`.
- Build helper scripts: `build_all.sh` (rebuilds BusyBox/initramfs, Linux,
  DTB, OpenSBI payload and `work/linux_boot.hex` from the checked-in configs;
  requires `LINUX_SRC`, `OPENSBI_SRC`, `BUSYBOX_SRC`, optional `WORK`),
  `build_tb.sh` (Verilator model), `run_linux.sh` (runs `work/linux_boot.hex`
  in `work/`).

## Captured boot transcripts (2e13 and current HEAD)

`boot_log.txt` is the captured UART console output from a complete RTL run
on current RTL HEAD (2e16 `401811d`, after A4/A5; `build_tb.sh` rebuilt at
2e17): OpenSBI v1.5 banner and firmware init, Linux 6.6.120 #7 boot to
`/init`, `C906_LINUX_INIT_OK`, `C906_LINUX_READY`, the `C906>` BusyBox
prompt, the echoed command and the shell-produced `C906_SHELL_OK` marker.
The harness gate printed `LINUX_SHELL_PASS` and `SIM_LINUX: PASS at
cyc=20067306` with the 364,745-word `linux_boot.hex`.  The first complete
RTL boot at commit 2e13 (before A4/A5) passed the same shell check at
cyc=20068537 with Linux #5, proving Linux bring-up did not wait for the
later math work.
