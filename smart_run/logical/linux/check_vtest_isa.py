#!/usr/bin/env python3
"""Audit compiler-emitted vector mnemonics against the implemented ISA.

The accepted set is derived from the committed ISA artifacts rather than a
hand-maintained list in build_v.sh:

  * rvv_int_isa.tbl/enc -- the available arithmetic encodings (the execution
                         table, already checked by gen_rvv_isa.py --check);
  * rvv_mem_legal.enc -- the legal vector load/store forms;
  * vsetvli/vsetvl/vsetivli -- the three vset encodings handled in the decoder.

Adding an instruction to the ISA table or memory table therefore widens the
Linux test audit automatically on the next build.
"""
import argparse
import collections
import os
import re
import sys

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
ISA_DIR = os.path.join(REPO, "C906_RTL_FACTORY", "gen_rtl", "rvv", "isa")

EXTRA = ("vsetvli", "vsetvl", "vsetivli")


def read_enc_mnemonics(artifact):
    path = os.path.join(ISA_DIR, artifact)
    mnemonics = set()
    with open(path) as fh:
        for line in fh:
            text = line.split("#", 1)[0].strip()
            if not text:
                continue
            fields = text.split()
            # rvv_mem_legal.enc ends with the mnemonic after the encoding
            # fields.
            mnemonics.add(fields[-1])
    if not mnemonics:
        raise SystemExit("no mnemonics read from %s" % path)
    return mnemonics


def arithmetic_mnemonics():
    # The table row names the base mnemonic and its operand forms; the actual
    # assembly spellings (vadd.vv/.vx/.vi, narrow/widen suffix rewrites, ...)
    # are exactly what gen_rvv_isa.py emits, so reuse its mapping instead of
    # duplicating it.  read_tbl() + mnemonic_for_form() also keep guard rows
    # (vmv.v.*, vfmv.v.f, ...) as their literal spellings.
    sys.path.insert(0, ISA_DIR)
    import gen_rvv_isa as gi
    mnemonics = set()
    for row in gi.read_tbl():
        for form in row["forms"]:
            mnemonics.add(row["mnemonic"] if row["guard"] != "none"
                          else gi.mnemonic_for_form(row["mnemonic"], form))
    return mnemonics


def implemented_mnemonics():
    arith = arithmetic_mnemonics()
    mem = read_enc_mnemonics("rvv_mem_legal.enc")
    return arith | mem | set(EXTRA)


def used_vector_mnemonics(dis_path):
    counts = collections.Counter()
    line_re = re.compile(r"^\s*[0-9a-f]+:\s+[0-9a-f]+\s+(\S+)")
    with open(dis_path) as fh:
        for line in fh:
            m = line_re.match(line)
            if not m:
                continue
            mnemonic = m.group(1)
            if mnemonic.startswith("v"):
                counts[mnemonic] += 1
    return counts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("disassembly", nargs="?", help="objdump -d output for rvvtests")
    ap.add_argument("--list", action="store_true",
                    help="print the auto-derived accepted set")
    args = ap.parse_args()

    allowed = implemented_mnemonics()
    if args.list:
        print("\n".join(sorted(allowed)))
        return 0

    if not args.disassembly:
        ap.error("disassembly is required unless --list is used")
    counts = used_vector_mnemonics(args.disassembly)
    bad = sorted(m for m in counts if m not in allowed)
    total = sum(counts.values())
    print("VTEST vector mnemonics in ISA artifacts: %d spellings, %d instructions"
          % (len(allowed), total))
    print("VTEST mnemonic counts:")
    for mnemonic, n in sorted(counts.items()):
        print("  %-16s %d" % (mnemonic, n))
    if bad:
        print("ERROR: compiler emitted non-subset vector mnemonics: %s"
              % ", ".join(bad), file=sys.stderr)
        for mnemonic in bad:
            print("  %-16s %d" % (mnemonic, counts[mnemonic]), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
