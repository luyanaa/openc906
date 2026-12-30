#!/usr/bin/env python3
"""Independent RVV behaviour-compliance differential against QEMU.

The programs come from ../programs/mk_isa_compliance.py.  Normal rows execute
the same instruction stream under qemu-riscv64 user mode (the same data at
0x2400 and 16-byte signature at 0x3000 convention as run_a3_qemu.py).  The
four M-mode trap rows execute under qemu-system-riscv64 at 0x80000000 so
mcause/mepc and state preservation are measured by an independent full ISA
model rather than hand-pinned; the program itself computes its data/signature
and trap-handler addresses PC-relatively so the identical words run on the RTL
loader (base 0) and under qemu-system (base 0x80000000).

The runner prints one line per mode with both signatures and a final
PASS/FAIL line.  Pins are written with --emit-pins and compared otherwise.
"""
import argparse
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REGRESS = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REGRESS, "programs"))

import run_a3_qemu as a3
import mk_isa_compliance as mk

MK = os.path.join(REGRESS, "programs", "mk_isa_compliance.py")
PINS_DEFAULT = os.path.join(HERE, "isa_compliance_pins.txt")
QEMU_CPU = a3.QEMU_CPU
PARK = mk.PARK
CSRW_MSTATUS_T0 = 0x30029073
QEMU_SYS_BASE = 0x80000000
SIG_OFF = 0x3000


def read_pat(path):
    return [int.from_bytes(bytes.fromhex(x), "little")
            for x in open(path).read().split()]


def generate_pat(mode, workdir):
    pat = os.path.join(workdir, "inst.pat")
    g = subprocess.run(["python3", MK, pat, mode], capture_output=True, text=True)
    if g.returncode != 0:
        raise RuntimeError("mk_isa_compliance failed: " + g.stderr)
    return pat


def _range_pair(imm):
    hi = (imm + 0x800) >> 12
    lo = imm - (hi << 12)
    return hi, lo


def build_qemu_user_elf(mode, outdir):
    pat = generate_pat(mode, outdir)
    words = read_pat(pat)
    if mode in mk.TRAP_MODES:
        raise RuntimeError("trap mode must use qemu-system")
    if words and words[-1] == PARK:
        words.pop()
    lines = []
    for w in words:
        if w == CSRW_MSTATUS_T0:
            w = mk.NOP
        lines.append("  .insn 4, 0x%08x" % w)
    asm = """.section .text
.globl _start
_start:
  .option push
  .option norvc
""" + "\n".join(lines) + """
  li a0, 1
  li a1, 0x3000
  li a2, 16
  li a7, 64
  ecall
  li a0, 0
  li a7, 93
  ecall
  .option pop
.section .data, "aw", @progbits
  .space 0x1c00
"""
    sfile = os.path.join(outdir, "ref.S")
    ldfile = os.path.join(outdir, "ref.ld")
    elf = os.path.join(outdir, "ref.elf")
    open(sfile, "w").write(asm)
    open(ldfile, "w").write("""ENTRY(_start)
SECTIONS {
  . = 0x1000; .text : { *(.text) }
  . = 0x2400; .data : { *(.data) }
  /DISCARD/ : { *(.comment) *(.riscv.attributes) }
}
""")
    c = subprocess.run(["riscv64-linux-gnu-gcc", "-nostdlib", "-static",
                        "-march=rv64gcv_zvbb", "-mabi=lp64d", "-T", ldfile,
                        sfile, "-o", elf], capture_output=True, text=True)
    if c.returncode != 0:
        raise RuntimeError("gcc failed: " + c.stderr)
    return elf


def qemu_user_signature(mode, workdir):
    elf = build_qemu_user_elf(mode, workdir)
    r = subprocess.run(["timeout", "30", "qemu-riscv64", "-cpu", QEMU_CPU, elf],
                       capture_output=True)
    if r.returncode != 0:
        raise RuntimeError("qemu-riscv64 rc=%s err=%s" %
                           (r.returncode, r.stderr.decode(errors="replace")[:160]))
    if len(r.stdout) != 16:
        raise RuntimeError("qemu-riscv64 output %d bytes (expected 16)" %
                           len(r.stdout))
    return bytes(r.stdout)


def build_qemu_system_elf(mode, outdir):
    pat = generate_pat(mode, outdir)
    words = list(read_pat(pat))
    n = len(words)
    # Jump from the RTL park word to the UART epilogue appended after all words
    # (including the trap handler that sits after the park word).
    park_idx = None
    for i, w in enumerate(words):
        if w == PARK:
            park_idx = i
            break
    if park_idx is None:
        raise RuntimeError("trap program has no park word")
    words[park_idx] = mk.jal(0, (n - park_idx) * 4)
    lines = []
    for w in words:
        lines.append("  .insn 4, 0x%08x" % w)
    # epilogue starts at word index n -> PC = base + 4*n
    imm = SIG_OFF - 4 * n
    hi, lo = _range_pair(imm)
    epilogue = """
  auipc a0, %d
  addi a0, a0, %d
  li t4, 0x10000000
  li t6, 16
print_loop:
  lbu t0, 0(a0)
  li t1, 2
nib_loop:
  srli t2, t0, 4
  li t3, 10
  blt t2, t3, digit
  addi t2, t2, 0x57
  j put
digit:
  addi t2, t2, 0x30
put:
  sb t2, 0(t4)
  slli t0, t0, 4
  andi t0, t0, 0xff
  addi t1, t1, -1
  bne t1, x0, nib_loop
  addi a0, a0, 1
  addi t6, t6, -1
  bne t6, x0, print_loop
  li t2, 10
  sb t2, 0(t4)
  li t2, 0x100000
  li t3, 0x5555
  sw t3, 0(t2)
  j .
""" % (hi, lo)
    asm = """.section .text
.globl _start
_start:
  .option push
  .option norvc
""" + "\n".join(lines) + epilogue + """
  .option pop
.section .data, "aw", @progbits
  .space 0x2000
"""
    sfile = os.path.join(outdir, "sys.S")
    ldfile = os.path.join(outdir, "sys.ld")
    elf = os.path.join(outdir, "sys.elf")
    open(sfile, "w").write(asm)
    open(ldfile, "w").write("""ENTRY(_start)
SECTIONS {
  . = 0x80000000; .text : { *(.text) }
  . = 0x80002000; .data : { *(.data) }
  /DISCARD/ : { *(.comment) *(.riscv.attributes) }
}
""")
    c = subprocess.run(["riscv64-linux-gnu-gcc", "-nostdlib", "-static",
                        "-march=rv64gcv_zvbb", "-mabi=lp64d", "-T", ldfile,
                        sfile, "-o", elf], capture_output=True, text=True)
    if c.returncode != 0:
        raise RuntimeError("gcc failed: " + c.stderr)
    return elf


def qemu_system_signature(mode, workdir):
    elf = build_qemu_system_elf(mode, workdir)
    r = subprocess.run(["timeout", "30", "qemu-system-riscv64",
                        "-machine", "virt", "-bios", "none",
                        "-cpu", QEMU_CPU, "-nographic", "-serial", "stdio",
                        "-monitor", "none", "-kernel", elf],
                       capture_output=True)
    out = r.stdout + r.stderr
    m = re.search(rb"(?m)^([0-9a-f]{32})\s*$", out)
    if not m:
        raise RuntimeError("qemu-system signature missing rc=%s tail=%r" %
                           (r.returncode, out[-300:]))
    return bytes.fromhex(m.group(1).decode())


def qemu_signature(mode, workdir):
    if mode in mk.TRAP_MODES:
        return qemu_system_signature(mode, workdir)
    return qemu_user_signature(mode, workdir)


def rtl_signature(mode, binary):
    with tempfile.TemporaryDirectory(prefix="isac_rtl_") as d:
        generate_pat(mode, d)
        if os.path.exists(a3.DATA_PAT):
            shutil.copyfile(a3.DATA_PAT, os.path.join(d, "data.pat"))
        args = ["timeout", "180", binary, "+RVV_R2B_SMOKE"]
        try:
            r = subprocess.run(args, cwd=d, capture_output=True, text=True,
                               timeout=210)
        except subprocess.TimeoutExpired:
            raise RuntimeError("RTL timeout")
        log = r.stdout + r.stderr
        m = re.search(r"R2B sig 3000:\s*((?:[0-9a-f]{4}\s+){7}[0-9a-f]{4})\s+vs=",
                      log, re.M)
        if not m:
            raise RuntimeError("RTL signature missing (rc=%s) log_tail=%r" %
                               (r.returncode, log[-300:]))
        rb = bytearray()
        for grp in m.group(1).split():
            rb += int(grp, 16).to_bytes(2, "big")[::-1]
        return bytes(rb)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bin", help="full-core Verilator binary (vtb)")
    ap.add_argument("--modes", nargs="*", help="subset of modes")
    ap.add_argument("--pins", default=PINS_DEFAULT,
                    help="pinned QEMU signature file (default: "
                         "isa_compliance_pins.txt)")
    ap.add_argument("--emit-pins", action="store_true",
                    help="write the pinned expected QEMU signatures")
    ap.add_argument("--jobs", type=int, default=8)
    args = ap.parse_args()

    for tool in ("riscv64-linux-gnu-gcc", "qemu-riscv64",
                 "qemu-system-riscv64"):
        if not shutil.which(tool):
            print("SKIP run_isa_compliance (%s not found)" % tool)
            return 0
    modes = args.modes or list(mk.MODES)
    for m in modes:
        if m not in mk.MODES:
            print("unknown compliance mode %s" % m)
            return 2
    if args.bin:
        if not os.path.exists(args.bin):
            print("missing binary %s" % args.bin)
            return 2
        args.bin = os.path.abspath(args.bin)

    pins = a3.load_pins(args.pins) if os.path.exists(args.pins) else {}
    if not args.emit_pins and not pins:
        print("FAIL run_isa_compliance: missing pin file %s" % args.pins)
        return 2

    def run_qemu(m):
        try:
            with tempfile.TemporaryDirectory(prefix="isac_q_") as d:
                return m, qemu_signature(m, d), None
        except Exception as e:
            return m, b"", str(e)

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
        qres = list(ex.map(run_qemu, modes))

    if args.emit_pins:
        with open(args.pins, "w") as fh:
            fh.write("# ISA behaviour-compliance QEMU reference signatures "
                     "(16 bytes at 0x3000)\n")
            fh.write("# generated by run_isa_compliance.py; normal rows from "
                     "qemu-riscv64 user mode,\n")
            fh.write("# trap rows from qemu-system-riscv64 M-mode\n")
            for m, sig, err in qres:
                if err:
                    raise RuntimeError("cannot emit pins: %s: %s" % (m, err))
                fh.write("%-28s %s\n" % (m, sig.hex()))
        pins = {m: sig for m, sig, _ in qres}

    rres_by = {}
    if args.bin:
        def run_rtl(m):
            try:
                return m, rtl_signature(m, args.bin), None
            except Exception as e:
                return m, b"", str(e)
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
            for m, sig, err in ex.map(run_rtl, modes):
                rres_by[m] = (sig, err)

    zero = bytes(16)
    failures = []
    for m, qsig, qerr in qres:
        rsig, rerr = rres_by.get(m, (b"", None))
        status = "OK"
        detail = ""
        if qerr:
            status = "FAIL"
            detail = "QEMU-ERR: " + qerr
        elif qsig == zero:
            status = "FAIL"
            detail = "VACUOUS-QEMU-ZERO"
        elif m in pins and pins[m] != qsig:
            status = "FAIL"
            detail = "PIN-DIFF: pin=%s" % pins[m].hex()
        elif m not in pins:
            status = "FAIL"
            detail = "PIN-MISSING"
        if args.bin and status == "OK":
            if rerr:
                status = "FAIL"
                detail = "RTL-ERR: " + rerr
            elif rsig == zero:
                status = "FAIL"
                detail = "VACUOUS-RTL-ZERO"
            elif rsig != qsig:
                status = "FAIL"
                detail = "RTL-DIFF"
        if status != "OK":
            failures.append(m)
        qtxt = qsig.hex() if qsig else "-"
        rtxt = rsig.hex() if (args.bin and rsig) else "-"
        if args.bin:
            print("%-28s | QEMU %s | RTL %s | %-4s %s" %
                  (m, qtxt, rtxt, status, detail))
        else:
            print("%-28s | QEMU %s | %-4s %s" %
                  (m, qtxt, status, detail))

    if failures:
        print("FAIL run_isa_compliance: %d failures: %s" %
              (len(failures), ",".join(failures)))
        return 1
    print("PASS run_isa_compliance: %d modes%s" %
          (len(modes), " (QEMU + RTL)" if args.bin else " (QEMU pins)"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
