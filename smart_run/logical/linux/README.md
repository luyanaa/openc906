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

## Experimental V-enabled Linux bring-up (2e21)

The scalar release stays `CONFIG_RISCV_ISA_V` off in `linux.config` and
`riscv,isa = "rv64imafdc"` in `c906.dts`, matching the committed RTL
capability default `rvv_misa_vector=0` (`misa.V` reads 0, vector opcodes and
vector CSRs trap illegal, and `mstatus/sstatus.VS` is read-only Off).  The
V-enabled experiment lives in separate files beside the scalar configs:

- `c906_v.dts`: same board; the CPU node uses `riscv,isa-base = "rv64i"` and
  `riscv,isa-extensions = "i", "m", "a", "f", "d", "c", "v", "zicsr",
  "zifencei", "zicntr", "zihpm"` instead of the legacy `riscv,isa` string, so
  Linux 6.6 populates HWCAP.V via `riscv_fill_hwcap_from_ext_list` (the
  T-Head legacy-string V mask in `riscv_fill_hwcap_from_isa_string` is not
  taken).
- `linux_v.config`: `linux.config` plus `CONFIG_RISCV_ISA_V=y` and
  `CONFIG_RISCV_ISA_V_DEFAULT_ENABLE=y` (`CONFIG_DYNAMIC_SIGFRAME=y` is
  selected by Kconfig).  Kernel C files compile without F/D/V; `head.S` and
  `.option arch,+v` inline asm keep V.  OpenSBI enables `mstatus.VS` when
  the hardware `misa.V` bit is set.
- `init_v`, `rootfs_v.spec`: BusyBox initramfs that runs `/bin/rvvtests`
  before the shell handshake and prints `RVV_TESTS_RC=0`, `RVV_TESTS_PASS`
  or `RVV_TESTS_FAIL` around the test markers.
- `vtests/rvvtests.c`: freestanding static compiler-generated RVV suite
  (`riscv64-linux-gnu-gcc -march=rv64gcv -mabi=lp64d -O2 -static -nostdlib
  -ftree-vectorize`), using GCC `<riscv_vector.h>` intrinsics, scalar loops
  for autovectorization, and raw Linux syscalls.
- `check_vtest_isa.py`: derives the accepted vector mnemonic set from
  `rvv/isa/rvv_int_isa.tbl`/`.enc`, `rvv_mem_legal.enc` and the three vset
  encodings, then audits the compiler-generated instructions; adding an
  implemented ISA row widens the Linux audit automatically.  The 2e26 suite
  emits 467 vector instructions across 28 mnemonics from 314 allowed
  spellings (including `vredsum.vs`, `vrgather.vv`, `vcompress.vm`, `vid.v`
  and compiler-autovectorized `vle32.v`/`vadd.vv`/`vse32.v`).
- `build_v.sh`: builds `rvvtests`, runs `check_vtest_isa.py`, builds BusyBox +
  initramfs, Linux Image, `c906_v.dtb`, OpenSBI `fw_payload` and
  `work_v/linux_boot.hex`.  OpenSBI patches are applied only after a
  reverse/forward `patch --dry-run` confirms the tree is wholly applied or
  cleanly patchable (a partially applied tree is an error).

Build/run (external source trees are shared with the scalar scripts):

```
LINUX_SRC=... OPENSBI_SRC=... BUSYBOX_SRC=... WORK=<work_v> ./build_v.sh
# RTL model for the experiment (misa.V=1 and A4/A5 on):
RVV_MISA_VECTOR=1 RVV_SCALAR_FP_UFMA=1 RVV_VECTOR_FP_UFMA=1 \
    JOBS=... ./build_tb.sh    # produces Vsim_linux, source tree untouched
```

The four switches are compile-time defines in `aq_core.v` with committed
defaults `RVV_MEM_VIA_LSU=1`, `RVV_SCALAR_FP_UFMA=0`,
`RVV_VECTOR_FP_UFMA=0`, `RVV_MISA_VECTOR=0`; environment variables override
them for `build_tb.sh` and `regress/b.sh` without editing RTL.  The legacy
`sw*.py` helpers still flip the source defaults for historical workflows, but
are not used by the parameterised V build.  In 2e21 `build_v.sh`'s audit
recorded nine accepted mnemonics (`vsetivli` 19, `vmv.v.i` 1, `vmv.v.x` 160,
`vadd.vi` 1, `vle32.v` 2, `vle64.v` 4, `vse32.v` 195, `vse64.v` 3,
`vfmul.vv` 1); 2e22 replaces that hardcoded list with `check_vtest_isa.py`,
which derives 248 spellings from the committed ISA artifacts.

Linux RISC-V discards user vector state on syscall entry (and the signal
`rt_sigreturn` path discards the handler's vector state before restoring the
signal frame), so live-vector-preservation tests must stay in user mode
between loading and reading the vector registers.  The suite therefore uses
timer preemption, asynchronous signal delivery and page-fault restart for live
context checks, and notes that fork/exec children start with a fresh zeroed
V state:

1. `proc32`: two processes (raw `clone` fork) fill all 32 vector registers
   `v0..v31` via `vmv.v.x`, cross two shared-memory spin barriers (no syscalls
   in the live window), and verify all 32 registers after both contexts have
   been timer-preempted and switched.
2. `thread32mix`: two threads (`clone` with `CLONE_VM|CLONE_FS|CLONE_FILES|
   CLONE_SIGHAND|CLONE_THREAD|CLONE_SYSVSEM`) load all 32 vector registers plus
   all 32 scalar FP registers `f0..f31` (`fld`), cross two spin barriers, and
   verify vector lanes and raw FP bits; `vfmul` then runs a compiler-generated
   e64m1 `vle64.v` + `vfmul.vv` + `vse64.v` on the A5 path.
3. `timer`: main runs a syscall-free `vadd.vi` loop while a worker thread
   increments a shared counter; observing the counter change proves timer
   preemption while vector state is live, and all four result lanes must
   equal the iteration count.
4. `sigframe`: parent sends `SIGUSR1` asynchronously while the child spins in
   user mode with all 32 vector registers live; the handler clobbers all 32
   with compiler `vmv.v.x`/`vse32.v`; VDSO `rt_sigreturn` restores the saved
   frame and the child verifies the restored registers and handler sink.
5. `forkexec`: a forked child checks fresh all-zero vector state; another
   child fills all 32 registers and `execve`s the same binary with
   `exec-child`, which checks its first vector use reads all zeros; the parent
   waits for both.
6. `crosspage`: fresh two-page anonymous mappings with only page 0's tail
   touched; e32 store/load and e64 store/load cross into untouched page 1,
   take a demand page fault, and are retried by the kernel; final memory/data
   are checked.
7. `intmix`: timer preemption during a live loop of `vrgather.vv`,
   `vredsum.vs`, `vid.v`, `vmseq` and `vcompress.vm`; a worker thread proves
   timer preemption while the loop-carried accumulator must equal
   `5*n*(n+1)/2 (mod 2^32)` in all lanes.
8. `autovec`: a noinline scalar add loop compiled with `-ftree-vectorize`
   (emits `vle32.v`/`vadd.vv`/`vse32.v`) checks exact results across 64
   elements; `test_crosspage` alone keeps `optimize(no-tree-vectorize)` so
   its page-crossing intrinsic probes stay in hand-written form.

The same Linux Image/config/initramfs was prevalidated under
`qemu-system-riscv64 -machine virt -cpu rv64,v=true,zvbb=true,vlen=128,elen=64,vext_spec=v1.0,zvfh=true -m 128M -bios default -kernel <Image> -append "console=ttyS0 earlycon=sbi rdinit=/init initramfs_async=0"`:
all markers and `RVV_TESTS_ALL_OK` passed, including `PROC32_OK`,
`THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `INTMIX_OK`, `AUTOVEC_OK`,
`SIGFRAME_OK`, `FORKEXEC_OK` and `CROSSPAGE_OK`.  The 2e21 RTL run used the C906 `c906_v.dtb` + OpenSBI payload
built by `build_v.sh` (`Vsim_linux` md5 `df7ba02e25784b81451ac360b31f4480`,
366,795-word image md5 `031f0346d1b2a4ae66e6a6ca2b52a4a4`, then-passing at
cyc=23893147 with the six-test suite; the final 2e26 rerun with the expanded
eight-test suite is recorded below and in `v_boot_log.txt`).  OpenSBI reports
`rv64imafdcvx`, Linux reports `riscv: base ISA extensions acdfimv` /
`ELF capabilities acdfimv` (no legacy-string fallback).

The RTL run also validates the `rvv_arith_freeze` hold in `aq_core.v`
(active only when `rvv_misa_vector=1`): it keeps the instruction after an
RVV p2g op in IDU EX1 until the vector completion/trap pulse retires it, so
timer preemption and signal delivery preserve architecturally ordered PCs
and register writes.  Before the fix the RTL run failed `timer` (lane count
vs iteration count) and hung in `sigframe`.

## Captured boot transcripts (2e13 scalar and 2e26 V rerun)

`boot_log.txt` is the captured UART console output from a complete RTL run
on current HEAD with A4/A5 ON and the committed capability default
`rvv_misa_vector=0` (`sw1m0u1v1`, `Vsim_linux` md5
`6b996207915d8de5ed6eb837341a6206`): OpenSBI v1.5 banner and firmware init,
Linux 6.6.120 #7 boot to `/init`, `C906_LINUX_INIT_OK`,
`C906_LINUX_READY`, the `C906>` BusyBox prompt, the echoed command and the
shell-produced `C906_SHELL_OK` marker.  OpenSBI reports `Boot HART Base ISA
: rv64imafdcx` (no V) and Linux reports `acdfim`; the harness gate printed
`LINUX_SHELL_PASS` and `SIM_LINUX: PASS at cyc=20066350` with the
364,745-word `linux_boot.hex` (md5
`c56096d8b9828d477991015862e35940`).  The release-default scalar model
(`sw1m0u0v0`, `Vsim_linux` md5 `f40f0103326765e7c1e53a68a6030082`) produces
the same console and also passes at cyc=20066350.  The first complete RTL
boot at commit 2e13 (before A4/A5) passed the same shell check at
cyc=20068537 with Linux #5, proving Linux bring-up did not wait for the
later math work.

`v_boot_log.txt` is the full UART transcript of the 2e26 V-enabled Linux RTL
rerun (`sw1m1u1v1`, `Vsim_linux` md5
`eb1591990b0861587dc9e9d4da00bb33`, 366,795-word image md5
`1709ce5c79c461933144077d85e1dcf6`, transcript md5
`c671e87fffceee3b933a916feb446537`): OpenSBI `rv64imafdcvx`, Linux
`acdfimv` / `ELF capabilities acdfimv`, all eight tests through
`RVV_TESTS_ALL_OK` / `RVV_TESTS_RC=0` / `RVV_TESTS_PASS`, then
`C906_LINUX_READY`, `C906> echo C906_''SHELL_OK`, and `C906_SHELL_OK`; the
harness gate printed `LINUX_SHELL_PASS` and `SIM_LINUX: PASS at
cyc=24498615`.  The prior 2e21 run (six tests, `Vsim_linux` md5
`df7ba02e25784b81451ac360b31f4480`, image md5
`031f0346d1b2a4ae66e6a6ca2b52a4a4`) passed at cyc=23893147.


## 2e26 rerun: expanded RVV tests and autovectorization

The final 2e26 build uses the expanded `rvvtests.c` (eight tests:
`PROC32`, `THREAD32`, `VFMUL`, `TIMER`, `INTMIX`, `AUTOVEC`, `SIGFRAME`,
`FORKEXEC`, `CROSSPAGE`) and `build_v.sh` now removes
`-fno-tree-vectorize` and enables `-ftree-vectorize`.  The test binary has
md5 `6bb0818ff87f9a3b6ffd0b0312ef1f54` and emits 467 vector instructions over
28 mnemonics (314 spellings allowed by `check_vtest_isa.py`).  The final
V-enabled RTL model `Vsim_linux` has md5
`eb1591990b0861587dc9e9d4da00bb33`; the 366,795-word image
`final_build/linux_boot.hex` has md5
`1709ce5c79c461933144077d85e1dcf6`.  The QEMU system prevalidation passes
all markers through `RVV_TESTS_ALL_OK` / `RVV_TESTS_RC=0` / `RVV_TESTS_PASS`.

Final RTL boot result: OpenSBI `rv64imafdcvx`, Linux `acdfimv` / `ELF
capabilities acdfimv`; all markers pass in order:
`PROC32_OK`, `THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `INTMIX_OK`,
`AUTOVEC_OK`, `SIGFRAME_OK`, `FORKEXEC_OK`, `CROSSPAGE_OK`,
`RVV_TESTS_ALL_OK`, `RVV_TESTS_RC=0`, `RVV_TESTS_PASS`,
`C906_LINUX_READY`, `C906_SHELL_OK`.  The testbench printed
`LINUX_SHELL_PASS` and `SIM_LINUX: PASS at cyc=24498615`; the full UART
transcript is `v_boot_log.txt` (md5 `c671e87fffceee3b933a916feb446537`).
