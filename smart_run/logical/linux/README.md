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
  and `/bin/llvmautovec` before the shell handshake and prints
  `RVV_TESTS_RC=0`, `RVV_TESTS_PASS` or `RVV_TESTS_FAIL` around the RVV
  test markers, and `LLVMAUTOVEC_RC=0` / `LLVM_TESTS_PASS` (or
  `LLVM_TESTS_FAIL`) around the LLVM-autovectorized test.
- `vtests/rvvtests.c`: freestanding static compiler-generated RVV suite
  (`riscv64-linux-gnu-gcc -march=rv64gcv -mabi=lp64d -O2 -static -nostdlib
  -ftree-vectorize`), using GCC `<riscv_vector.h>` intrinsics, scalar loops
  for autovectorization, and raw Linux syscalls.
- `vtests/llvmautovec.c`: freestanding static LLVM-autovectorized FP loops
  (matmul 8x8, 8-tap FIR, reduction, `i32`->`f32`, `f32`->`i32`) built with
  `clang-19 -march=rv64gcv -O2 -mllvm -riscv-v-register-bit-width-lmul=1` and
  checked against `optnone` scalar references; raw Linux syscalls.
- `check_vtest_isa.py`: derives the accepted vector mnemonic set from
  `rvv/isa/rvv_int_isa.tbl`/`.enc`, `rvv_mem_legal.enc` and the three vset
  encodings, then audits the compiler-generated instructions; adding an
  implemented ISA row widens the Linux audit automatically.  The 2e26 suite
  emits 467 vector instructions across 28 mnemonics from 314 allowed
  spellings (including `vredsum.vs`, `vrgather.vv`, `vcompress.vm`, `vid.v`
  and compiler-autovectorized `vle32.v`/`vadd.vv`/`vse32.v`).
- `build_v.sh`: builds `rvvtests` (GCC) and `llvmautovec` (clang-19), runs
  `check_vtest_isa.py` on both disassemblies, builds BusyBox + initramfs,
  Linux Image, `c906_v.dtb`, OpenSBI `fw_payload` and
  `work_v/linux_boot.hex`.  OpenSBI patches are applied only after a
  reverse/forward `patch --dry-run` confirms the tree is wholly applied or
  cleanly patchable (a partially applied tree is an error).

Build/run (external source trees are shared with the scalar scripts):

```
LINUX_SRC=... OPENSBI_SRC=... BUSYBOX_SRC=... WORK=<work_v> ./build_v.sh
# llvmautovec needs clang-19 and ld.lld; override the compiler with CLANG=...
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

The original eight-test Linux Image/config/initramfs was prevalidated under
`qemu-system-riscv64 -nographic -machine virt -cpu rv64,v=true,zvbb=true,vlen=128,elen=64,vext_spec=v1.0,zvfh=true -m 128M -bios default -kernel <Image> -append "console=ttyS0 earlycon=sbi rdinit=/init initramfs_async=0"`:
all markers and `RVV_TESTS_ALL_OK` passed, including `PROC32_OK`,
`THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `INTMIX_OK`, `AUTOVEC_OK`,
`SIGFRAME_OK`, `FORKEXEC_OK` and `CROSSPAGE_OK`.  The 2e21 RTL run used the C906 `c906_v.dtb` + OpenSBI payload
built by `build_v.sh` (`Vsim_linux` md5 `df7ba02e25784b81451ac360b31f4480`,
366,795-word image md5 `031f0346d1b2a4ae66e6a6ca2b52a4a4`, then-passing at
cyc=23893147 with the six-test suite; the final 2e26 rerun with the expanded
eight-test suite is recorded below and in `v_boot_log.txt`).  OpenSBI reports
`rv64imafdcvx`, Linux reports `riscv: base ISA extensions acdfimv` /
`ELF capabilities acdfimv` (no legacy-string fallback).

### 2e33 RVV suite expansion: scalar FP, interleaving, CSR context and autovectorization

`rvvtests.c` now extends the suite with five more tests, all inside the
same `RVV_TESTS_ALL_OK` gate:

9. `fpcov` (`FPCOV_OK`): scalar FP32/FP64 `fmadd`, exact and inexact
   `fdiv`/`fsqrt`, `fcvt.s.d`/`fcvt.d.s` (exact, inexact, overflow,
   underflow), `fcvt.w.wu.l.d` and `fcvt.d.w.wu.l` conversions including
   out-of-range `NV`, the five `frm` rounding modes (RNE/RTZ/RDN/RUP/RMM)
   on halfway values, and sticky `fflags` (NX/OF/UF/NV).
10. `fpvec` (`FPVEC_OK`): eight pairs of interleaved scalar and vector FP
    operations against the shared FP datapath - scalar `add.d`/`mul.d`/
    `fmadd.d` alternating with vector `vfmacc.vv`, `vfadd.vv`,
    `vfwadd.vv` and `vfwcvt.f.f.v` - checking both scalar and vector
    results and raw FP bits.
11. `fpcsr` (`FPCSR_OK`): `fflags`, `frm`, `vcsr` and `vxsat` context
    preservation across a thread switch (a worker clobbers its own FPU
    and vector CSR state) and across an asynchronous signal (the handler
    changes the values and `rt_sigreturn` must restore the interrupted
    frame).
12. `fpreempt` (`FPREEMPT_OK`): timer preemption during a live FP64
    ordered reduction (`vfredosum.vs`) loop and during a loop of widening
    FP add and conversion (`vfwadd.vv` + `vfwcvt.f.f.v`); the exact
    per-iteration accumulator check proves no beat was lost or duplicated
    across the preemption.
13. `fpautovec` (`FPAUTOVEC_OK`): GCC autovectorized FP64 8x8 matmul,
    8-tap FIR, FP reduction and `i32`->`f32` / `f32`->`i32` conversion
    loops, each compared against a `no-tree-vectorize` scalar reference.

The V image also carries a second freestanding binary,
`vtests/llvmautovec.c`, built by `clang-19` with
`-mllvm -riscv-v-register-bit-width-lmul=1` and autovectorized by LLVM.
Its five kernels cover the same shapes (FP64 8x8 matmul, 8-tap FIR, FP
reduction, `i32`->`f32`, `f32`->`i32`) against `optnone` scalar references;
LMUL is capped at 1 so clang emits only the m1 whole-register loads/stores
the core implements.  It prints `LLVMAUTOVEC_START`, then
`LLVMAUTOVEC_OK` or `LLVMAUTOVEC_FAIL CODE=<n>`; `init_v` adds
`LLVMAUTOVEC_RC=0` and `LLVM_TESTS_PASS`/`LLVM_TESTS_FAIL`.  Its
disassembly emits 130 vector instructions over the same 376 allowed
spellings (including `vfmacc.vf`, `vfmacc.vv`, `vfmul.vf`, `vfwcvt.f.x.v`,
`vfcvt.f.x.v`, `vfcvt.rtz.x.f.v` and `vfredosum.vs`) and is audited by
`check_vtest_isa.py` at build time.

The final `rvvtests` binary emits 647 vector instructions over 376
spellings allowed by `rvvtests` ISA artifacts (including `vfmacc.vv`,
`vfadd.vv`, `vfwadd.vv`, `vfwcvt.f.f.v` and `vfredosum.vs`);
`check_vtest_isa.py` rejects any mnemonic not in `rvv_int_isa.tbl`.
Before the 2e33 decoder fix, RTL runs reached `FPCOV_OK`, `FPVEC_OK`,
`FPCSR_OK` and `FPREEMPT_OK`, then stalled in `vec_matmul8` (the first
`fpautovec` matmul loop), which is the same compressed `c.fld` decode
bug described below.  With the decoder fixed, `vec_matmul8` now passes,
but `fpreempt` fails in its loop B (rc=14, `FPREEMPT_FAIL`,
`TEST_FAIL_CODE=0x0000000e`); the second 2e33 RTL fix below removes the
spurious LSU completion that causes that failure.

The 2e33 V image (13-test `rvvtests`, `llvmautovec`, glibc and musl) was
prevalidated under the same `qemu-system-riscv64` command through
`FP_SCALAR_RC=0`, `RVV_TESTS_ALL_OK`/`RVV_TESTS_PASS`, `LLVMAUTOVEC_OK`/
`LLVM_TESTS_PASS`, `GCLIBC_OK`, `MUSL_OK`, `C906_FP_ALL_OK` and
`C906_LINUX_READY`.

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

## Scalar FP and glibc/musl user program coverage

Both the scalar and the V-enabled initramfs now carry three additional
representative user programs so the RTL is exercised by real C-library code,
not only the freestanding RVV suite:

- `vtests/fptest_scalar.c`: freestanding (`-nostdlib`, raw Linux syscalls)
  scalar FP test.  It covers FP64/FP32 `fmadd`/`fmsub`/`fnmadd`/`fnmsub`,
  `fdiv`/`fsqrt` (exact and correctly-rounded inexact cases), all `fcvt.*`
  conversions listed above, `fmin`/`fmax`, `fsgnj*`, `feq`/`flt`/`fle`,
  `frm` rounding-mode sensitivity (RNE/RTZ/RDN/RUP/RMM), `fflags` sticky
  NX/UF/OF/DZ/NV checks, and a live FPR accumulator kept across a raw
  `sched_yield` syscall.  It is built with `-march=rv64gc -mabi=lp64d`
  (never `rv64gcv`) so it contains zero vector instructions and runs on the
  scalar image where `misa.V` is 0; `build_fplibs.sh` re-checks the
  disassembly for `v*` mnemonics before accepting it.  Prints
  `FP_SCALAR_OK` / `FP_SCALAR_FAIL` and exits 0 or a distinct non-zero code.
- `vtests/libc_prog.c`: one static C-library program, built twice - against
  glibc (`/bin/glibc_prog`, `GCLIBC_*` markers) and against musl
  (`/bin/musl_prog`, `-DUSE_MUSL`, `MUSL_*` markers).  glibc and musl
  have independent `printf`/`strtod`/`libm` implementations, so the pair
  widens the scalar FP coverage while the expectations stay identical by
  construction.  It exercises `printf_fp` (`%f`, `%.17g`, `%e`),
  `strtod`/`strtof`, `strtol`/`strtoul`, `memcpy`/`memset`/`memmove`/
  `strlen`, `qsort` on ints and doubles, `malloc`/`realloc`/`calloc`/`free`,
  libm (`sqrt`, `pow`, `exp`, `sin`, `cos`, `log`, `fmod`) and `stdio`
  `fopen`/`fwrite`/`fread`/`fseek` on a temp file in the writable initramfs
  root (with `tmpfile()` fallback, tolerated if no writable fs).  Prints
  `GCLIBC_OK`/`GCLIBC_FAIL CODE=<n>` (glibc) or `MUSL_OK`/`MUSL_FAIL CODE=<n>`
  (musl) and exits 0 or a distinct code.
  Fixed checks: `strtod("3.14159265358979")` bits `0x400921fb54442d11`,
  `strtod("0.1")` bits `0x3fb999999999999a`, `strtod("1e-320")` bits
  `0x7e8`, `sqrt(4.0)==2.0`, `pow(2.0,10.0)==1024.0`, `fmod(10.5,3.0)==1.5`,
  exact `printf` strings.

`build_fplibs.sh` builds the three binaries into `$FPBIN_OUT`
(`build_all.sh` passes `$WORK/rootfs/bin`, `build_v.sh` passes
`$WORK/rootfs_v/bin`) and emits `BUILD_FPLIBS_OK <dir>`, plus
`BUILD_FPLIBS_SKIP_MUSL` when no musl toolchain/source is available.  The
musl toolchain used here was built once, out of tree, with:

```
cd /tmp/opencode && tar xf musl-1.2.5.tar.gz && cd musl-1.2.5
./configure --target=riscv64-linux-musl --prefix=/tmp/opencode/musl-install \
    --disable-shared CROSS_COMPILE=riscv64-linux-gnu- \
    CC=riscv64-linux-gnu-gcc
make -j$(nproc) && make install
# then, the musl build of the shared program:
REALGCC=riscv64-linux-gnu-gcc /tmp/opencode/musl-install/bin/musl-gcc \
    -static -O2 -DUSE_MUSL vtests/libc_prog.c -lm -o musl_prog
```

`build_fplibs.sh` defaults `MUSL_GCC` to
`/tmp/opencode/musl-install/bin/musl-gcc`; override `MUSL_GCC` to point
elsewhere, or build the toolchain out of tree with the commands above.
The `.spec` files install `/bin/musl_prog`, so the musl build of the
program is required for these images; when the compiler is absent
`build_fplibs.sh` prints `BUILD_FPLIBS_SKIP_MUSL` and `gen_init_cpio`
then rejects the missing file instead of silently omitting the program.

`rootfs.spec`/`rootfs_v.spec` install `/bin/fptest_scalar`, `/bin/glibc_prog`
and `/bin/musl_prog`.  `init` runs the scalar test, then the glibc and musl
programs, echoing `FP_SCALAR_RC=<rc>`, `GCLIBC_RC=<rc>`,
`MUSL_RC=<rc|SKIP>`, then `C906_FP_ALL_OK` only if every present program
returned 0 (else `C906_FP_ALL_FAIL`), before the unchanged
`C906_LINUX_READY` banner and interactive shell.  `init_v` runs the scalar
test, then `/bin/rvvtests`, then the same glibc/musl block, keeping the
existing `RVV_TESTS_RC=`/`RVV_TESTS_PASS`/`RVV_TESTS_FAIL` reporting
intact.  The freestanding programs run before the C-library programs in both
images so the scalar-FP and RVV markers appear first in the console
transcript; all programs are still required to return 0 for
`C906_FP_ALL_OK`.  Boot log tokens added: `FP_SCALAR_START`, `FP_SCALAR_OK`,
`FP_SCALAR_FAIL`, `FP_SCALAR_FAIL_CODE=`, `FP_SCALAR_RC=`, `GCLIBC_START`,
`GCLIBC_FMT`, `GCLIBC_OK`, `GCLIBC_FAIL`, `GCLIBC_RC=`, `MUSL_START`,
`MUSL_FMT`, `MUSL_OK`, `MUSL_FAIL`, `MUSL_RC=`, `C906_FP_ALL_OK`,
`C906_FP_ALL_FAIL`.

All three binaries were also smoke-tested out of tree under
`qemu-riscv64` (user mode) before RTL use: `fptest_scalar` printed
`FP_SCALAR_OK`, `glibc_prog` printed `GCLIBC_OK`, and `musl_prog` printed
`MUSL_OK`, all exiting 0.

## RTL result: compressed FP-load destination decode fixed

### Symptom and corrected diagnosis

The first RTL runs of the C-library programs reached `GCLIBC_FMT` and then
stopped retiring instructions; a V-enabled run also stopped while executing
the same glibc program.  An earlier working note blamed the memory/allocator
path, but that conclusion was wrong: it came from reading the
64-entry retired-PC ring in slot order and from treating the IF-stage fetch
PC as the stalled instruction PC.  Two testbench corrections made the real
stall visible:

* `tb_linux.v` now prints the retired-PC ring chronologically as
  `(ret_pc_idx + k) & 63`: `k=0` is the oldest slot and `k=63` is the newest
  retired PC.  `HANG_DETECTED` prints the rotation index (`ring_wr=<ret_pc_idx>`)
  and the `HANG_RETPC` lines are rotated with it.  The old unrotated print
  started at slot 0, so after the ring wrapped its "last" PCs were stale
  slots rather than the most recently retired instructions.
* The event ring's `ev_pc` field is the IF-stage `pcgen_ifpc`, not the
  dispatched instruction PC; it identifies fetch context only.  The
  `HANG_EV` ring plus the `HANG_WBT`/`HANG_WBT2` probes dump the last 512
  FP write-back events and the WBT entry state at the stall.

With the rotated ring and WBT probes the true stall is:

* **Scalar `glibc_prog`** (`check_qsort` double sortedness loop):
  `HANG_DETECTED cyc=26442454 last_retire_cyc=25442453 idle=1000001
  ifpc=0x10cd8 ring_wr=40`; the retired PCs are in `0x10d3a..0x10d52`,
  the newest retired PC is `0x10d4c`, and the loop's compressed
  `c.fld fa5,0(a5)` is at `0x10d4a` (encoding `0x239c`, `rd'=7` ->
  `f15`).  `HANG_WBT` shows entry 7 stuck with `wb=0`, `cnt=1`,
  `inst_type=VLSU` (`wb=...7f`, `cnt=00000080`, `type=00008080`), and
  `HANG_WBT2` shows `split_fp` holding a VLSU-type `dst=7` instruction
  blocked by WAW (`dstv_vld=1 dstv_reg=7 dstv_type=1`).
* **V-enabled `rvvtests`** (`vec_matmul8` loop):
  `HANG_DETECTED cyc=30908919 last_retire_cyc=29908918 idle=1000001
  ifpc=0x10f04 ring_wr=29`; the newest retired PC is `0x10eec`
  (`mv a5,a6`), and the next loop body begins with compressed
  `c.fld fa5,8(a1)` at `0x10ee8` (encoding `0x259c`, `rd'=7` -> `f15`)
  followed by `vfmv.v.f v3,fa5` at `0x10eee` and the inner loop at
  `0x10ef2..0x10f06`.  `HANG_WBT` shows entry 11 stuck with `wb=0`,
  `cnt=0`, `inst_type=VLSU` (`wb=fffff7ff`, `cnt=00000000`,
  `type=00008800`); EV509 creates `dst=11/type=1` while the write-back
  goes to entry 15.

Root cause: `aq_idu_id_decd.v` drove the shared dispatch destination slot
with raw instruction bits, `assign x_decd_dstv_reg[4:0] = x_inst[11:7];`.
For 32-bit scalar FP and vector instructions those bits are the
architectural destination field, but for 16-bit compressed FP loads
`inst[11:7]` contains `rs1'`/immediate bits rather than `rd'`.  The
decoded destination of the compressed `c.fld fa5` (encoding `0x239c` or
`0x259c`, `rd'=7`) is `f15`, while raw bits `[11:7]` are 7 (scalar) or
11 (vector).  The FP/FLSU writeback table therefore created and tracked
entry 7/11 as busy, waiting for a writeback that never came (the actual
writeback used the decoded `f15` and cleared entry 15).  When the loop
reused the same compressed load, the stale busy entry produced a WAW
stall in the FP dispatch path; the scalar case had `cnt=1` so the
VLSU/VLSU WAW exemption no longer applied, leaving `split_fp` blocked.
Retirement stopped and the pending timer interrupt (`int_vld` had MTIP)
could not make progress.  Both hangs share this decoder bug because both
programs execute compressed `c.fld fa5` in a loop; they are unrelated to
allocator growth, memcpy, WBT arbitration, or the LSU read path.

Fix: in `aq_idu_id_decd.v` the shared destination slot uses the decoder's
existing architectural FP destination for non-vector instructions, while
vector instructions keep the raw `inst[11:7]` view:

```
assign x_decd_dstv_reg[4:0] = decd_inst_vec ? x_inst[11:7] : x_decd_dstf_reg[4:0];
```

Scalar FP/FLSU consumers of `IDU_DSTV_REG`/`DIS_VEC_DSTV_REG` (the FP
dispatch and writeback table) now see `f15` for compressed loads, matching
the LSU/FP writeback.  `tb_aq_idu_id_decd.v` adds checks for `c.fld`
(`0x239c` -> destination 15, not 7) and `c.fldsp` (`0x2702` -> 14).

### Second RTL fix: spurious completion at the vector request-buffer pop

After the `c.fld` decoder fix, the V-enabled `rvvtests` run reached
`FPCOV_OK`, `FPVEC_OK`, `FPCSR_OK`, and failed `fpreempt` loop B with
rc=14 (`FPREEMPT_FAIL`, `TEST_FAIL_CODE=0x0000000e`).  The failure was a
spurious LSU completion pulse in the vector request-buffer pop cycle.

Loop B executes a widening FP add (`vfwadd.vv`) and conversion
(`vfwcvt.f.f.v`) feeding two `m2` `vse64` stores, with a scalar
`fld`/`fadd.d` chain accumulating into `a2`.  In the failing iteration
the vector `vse64` walk had completed, and in the cycle where its request
buffer entry was valid and popped (`agbuf=1`, `pop=1`, `agiv=1`,
`agdp=1`, `vsbusy=0`, `vsdone=1`), the AG pipe still presented the
buffered vector function word (`ag_pipe_func` muxes on
`ag_req_buffer_vld`) while `ag_pipe_vls=0`.  It therefore looked like a
scalar completion and raised `ag_pipe_cmplt_req`, `ag_pipe_cmplt_normal`
and `ag_pipe_cmplt_dp` (cycle 2654 in the directed trace).  The pulses
were credited to the next, not-yet-issued instruction - the `fld` at
`0x268`.  EX2 latched PC `0x26c` and the timer interrupt retired at EPC
`0x26c`, while the `fld` at `0x268` had never executed; the accumulator
signature after eight iterations was `0x403d4000` instead of
`0x403f8000` (missing 2.25).  A directed trace of the normal `dr_2`
program showed the same pop-cycle completion pulses without a pending
interrupt.

Fix in `aq_lsu_ag.v`: suppress the normal completion outputs while the
request buffer holds a vector access, identified by the FVLS bit
`ag_req_buffer_func[11]` (the vector LSU function encoding; scalar FP
carries bit 10, integer neither):

```
wire ag_vec_buffer_hold = ag_req_buffer_vld && ag_req_buffer_func[11];
assign ag_pipe_cmplt_req = ag_pipe_inst_vld && !ag_stall && !vsplit_no_inst
                           && !ag_req_buffer_expt_ff
                           && (normal_cmplt_inst && !ag_vec_buffer_hold
                               || ag_pipe_expt_vld);
assign ag_pipe_cmplt_normal = ... && normal_cmplt_inst && !ag_vec_buffer_hold;
assign ag_pipe_cmplt_dp = ag_pipe_dp_sel && !vsplit_no_inst
                          && !ag_req_buffer_expt_ff && !ag_vec_buffer_hold
                          && (!ag_pipe_vls || ag_pipe_vls_cmplt_dp);
```

The exception path stays live through `ag_pipe_expt_vld`; the vector
instruction's own handover completes on the cycle before the buffer
entry becomes valid (`ag_pipe_vls_cmplt`), and scalar replay entries have
`func[11]=0`, so they are unaffected.

Probe evidence with the fixed RTL (S-mode CLINT timer probe with a
Linux-style save/poison/restore handler on loop B):

* the fixed cycle trace shows the pop cycle with `agcpl=0 agcpln=0`,
  then the real `fld` at `0x268` issuing and completing in the next
  cycle (`dpc=0268`, `agcpl=1`) and the trap retiring at `pc=0268
  npc=026c` with the exact accumulator `0x403f8000` (previously
  `0x403d4000`);
* a timer-offset sweep `d0=1430..1470` (`N=8`, `DRE=50000`) passes all
  41 points with `iters=8`, `acc=0x403f8000` and `sepc` in
  `0x260..0x270`, for both the full Linux-style handler and the minimal
  save/restore handler;
* multi-tick sweeps (`DRE=2000..5000`, `N=8`/`N=64`) pass with exact
  accumulator and tick counts;
* the 18-case R2B set reproduces the pinned table (`dr_2` `0010`,
  `r2` `... 0012` plus `RVV_R2b_PASS`, `bdly_v` `000f`);
* the `a3fpwloop`/`a3fpwirq`/`a3fpwctx` rows and all 45 A3 QEMU+RTL
  differential modes pass.

### Final RTL result

Both final images were rebuilt with the fix and booted on the final RTL:

* **Scalar default configuration** (`sw1m0u0v0`: `RVV_MEM_VIA_LSU=1`,
  `RVV_MISA_VECTOR=0`, `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`)
  with the rebuilt `work_v5` image (405,705 words, md5
  `c1a460058bee5aef646487cffdf0f696`; rebuilt `Vsim_linux` md5
  `7d3d7f37a88aa0f86b0f780ef6354784`): OpenSBI `rv64imafdcx`,
  `FP_SCALAR_RC=0`, `GCLIBC_RC=0`, `MUSL_RC=0`, `C906_FP_ALL_OK`,
  `C906_LINUX_READY`, the console shell command and `C906_SHELL_OK`,
  then `LINUX_SHELL_PASS` and `SIM_LINUX: PASS at cyc=34996049`.
* **V-enabled configuration** (`sw1m1u1v1`) with the rebuilt `work_v5v_ll`
  image (408,779 words, md5 `f31e1f45f8c388475befc0735e40f4ec`;
  rebuilt `Vsim_linux` md5 `5cf4246bb49966813b52d0d661cd9b1e`): OpenSBI
  `rv64imafdcvx`, Linux `ELF capabilities acdfimv`, `FP_SCALAR_RC=0`,
  `RVV_TESTS_RC=0` / `RVV_TESTS_PASS` (all thirteen test groups; every
  expected marker emitted: `PROC32_OK`, `THREAD32_OK`, `VFMUL_OK`,
  `TIMER_OK`, `INTMIX_OK`, `AUTOVEC_OK`, `SIGFRAME_OK`, `FORKEXEC_OK`,
  `CROSSPAGE_OK`, `FPCOV_OK`, `FPVEC_OK`, `FPCSR_OK`, `FPREEMPT_OK`,
  `FPAUTOVEC_OK`, including the `vec_matmul8` loop), `LLVMAUTOVEC_OK`,
  `LLVMAUTOVEC_RC=0`,
  `LLVM_TESTS_PASS`, `GCLIBC_RC=0`, `MUSL_RC=0`, `C906_FP_ALL_OK`,
  `C906_LINUX_READY`, `C906_SHELL_OK`, then `LINUX_SHELL_PASS` and
  `SIM_LINUX: PASS at cyc=42694777`.

The earlier `SIM_LINUX: PASS at cyc=24498615` record above is the 2e26
RVV-only image (no C-library programs); these two runs are the first full
scalar-FP + glibc + musl + RVV/LLVM RTL passes.
