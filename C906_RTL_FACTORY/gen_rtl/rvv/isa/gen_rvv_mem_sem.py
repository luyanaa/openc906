#!/usr/bin/env python3
"""Generate the vector memory operand-semantics oracle.

The arithmetic oracle (gen_rvv_sem.py) has to disassemble, because which
operand family an OP-V encoding belongs to is only visible in the mnemonic.
Vector memory is different: the *fields* say it outright.  mop separates
unit-stride from strided from indexed, and for unit-stride lumop separates
the plain form from whole-register, mask and fault-only-first.  So this
generator needs no assembler at all -- it reads the legal-encoding table
that gen_rvv_mem.py already produced and attaches an operand family to
every legal key.

What the families describe is where the operand groups are and how big
they are, which is the part the decoder has to get right and the part that
two recent bugs got wrong:

  - a store carries its data in the vs3 field, not vs1, and that group is
    sized by the *memory* EEW (unit-stride/strided) or by SEW (indexed);
  - an indexed op reads its index at the memory EEW but its data at SEW.

Families (codes match rtl/aq_rvv_mem_sem.v and tb/tb_aq_rvv_mem_sem.v):

  0 UNIT      mop=00 lumop=00000    data at EEW,  nf fields
  1 FF        mop=00 lumop=10000    as UNIT, load only
  2 STRIDED   mop=10                as UNIT
  3 INDEXED   mop=01,11             data at SEW, nf fields; index at EEW
  4 WHOLE     mop=00 lumop=01000    one group of nreg = nf+1 registers
  5 MASKMEM   mop=00 lumop=01011    one register, nf = 0
  6 UNMODELED -- no legal encoding, the decoder must not claim it

Usage:
    gen_rvv_mem_sem.py            regenerate rtl/aq_rvv_mem_sem.v
    gen_rvv_mem_sem.py --check    exit 1 if the checked-in file drifted
    gen_rvv_mem_sem.py --quiet    (accepted, no effect: nothing is printed)
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ENC = os.path.join(HERE, "rvv_mem_legal.enc")
OUT = os.path.abspath(os.path.join(HERE, os.pardir, "rtl", "aq_rvv_mem_sem.v"))

UNIT, FF, STRIDED, INDEXED, WHOLE, MASKMEM, UNMODELED = range(7)

FAM_CODE = {
    "UNIT": UNIT, "FF": FF, "STRIDED": STRIDED, "INDEXED": INDEXED,
    "WHOLE": WHOLE, "MASKMEM": MASKMEM,
}

# lumop only means something for unit-stride; for strided and indexed the
# same five bits are the vs2 register number and every value displaces the
# same instruction (rvv_mem_legal.enc lists all five, identical).
UNIT_LUMOP = {0: "UNIT", 8: "WHOLE", 11: "MASKMEM", 16: "FF"}


def family_of(mop, lumop):
    if mop == 0:
        return UNIT_LUMOP.get(lumop)
    if mop == 2:
        return "STRIDED"
    if mop in (1, 3):
        return "INDEXED"
    return None


def family_from_mnemonic(mn):
    """The same classification, read off the disassembler's mnemonic.

    Kept as a cross-check rather than as the source: the encoding fields are
    authoritative, but a mapping written by hand from a table and a mapping
    read back off what an assembler actually calls the instruction disagreeing
    is exactly the failure mode that cost two earlier rounds.  build() asserts
    the two agree on every row.
    """
    if mn.startswith("vlm") or mn.startswith("vsm"):
        return "MASKMEM"
    if mn.endswith("ff.v"):
        return "FF"
    if "uxei" in mn or "oxei" in mn:
        return "INDEXED"
    if re.match(r"^vs\d+r\.v$", mn) or re.match(r"^vl\d+re?\d*\.v$", mn):
        return "WHOLE"
    if mn.startswith("vlse") or mn.startswith("vsse"):
        return "STRIDED"
    return "UNIT"


def read_rows():
    """(store, mop, lumop, width) -> (nf_mask, mew_mask, vm_mask, mnemonic)"""
    rows = {}
    with open(ENC) as fh:
        for line in fh:
            if line.startswith("#") or not line.strip():
                continue
            f = line.split()
            assert len(f) >= 8, line
            key = (int(f[0]), int(f[1], 0), int(f[2], 0), int(f[3], 0))
            rows[key] = (int(f[4], 0), int(f[5], 0), int(f[6], 0), f[7])
    assert rows, "rvv_mem_legal.enc is empty"
    return rows


def build(rows):
    """Expand the masks into one entry per legal key.

    Key: (store, mop, lumop-or-vs2, width, nf, vm).  For mop != 0 the fifth
    field is folded to zero because the table is keyed by instruction, not
    by which register the index happens to live in.
    """
    keys = {}
    mew_seen = 0
    for (store, mop, lumop, width), (nfm, mewm, vmm, mn) in rows.items():
        mew_seen |= mewm
        fam = family_of(mop, lumop)
        assert fam is not None, "unclassified memory encoding %s" % (mn,)
        assert fam == family_from_mnemonic(mn), (
            "field family %s disagrees with the disassembly %s for (%d,%d,%d,%d)"
            % (fam, mn, store, mop, lumop, width))
        lkey = lumop if mop == 0 else 0
        for nf in range(8):
            if not (nfm >> nf) & 1:
                continue
            for vm in range(2):
                if not (vmm >> vm) & 1:
                    continue
                k = (store, mop, lkey, width, nf, vm)
                assert k not in keys or keys[k] == FAM_CODE[fam], (
                    "conflicting families for %s" % (k,))
                keys[k] = FAM_CODE[fam]
    # Not a stylistic check: mew=1 has no vector memory encoding at all, so
    # the decoder's mew!=0 rejection is unconditional and this oracle only
    # needs to sweep mew=0.
    assert mew_seen == 0b01, "mew=1 appeared in a legal memory encoding"
    return keys


def wrap(items, per=8):
    lines = []
    for i in range(0, len(items), per):
        lines.append(", ".join(items[i:i + per]))
    return lines


def emit(keys):
    groups = {}
    for (store, mop, lkey, width, nf, vm), fam in keys.items():
        groups.setdefault((mop, lkey), {}).setdefault(fam, []).append(
            (store, vm, nf, width))

    L = []
    a = L.append
    a("//======================================================================")
    a("// aq_rvv_mem_sem.v -- GENERATED FILE, DO NOT EDIT")
    a("//")
    a("// Source:    rvv/isa/rvv_mem_legal.enc")
    a("// Generator: rvv/isa/gen_rvv_mem_sem.py")
    a("//")
    a("// Operand families for the vector load/store space: given an encoding")
    a("// that is legal at all, which register groups does it touch and how")
    a("// wide is each one.  aq_rvv_decd derives those widths from its own")
    a("// hand-written table; tb_aq_rvv_mem_sem compares the two.  Family")
    a("// codes are documented in gen_rvv_mem_sem.py.")
    a("//")
    a("// Keys are (store, mop, lumop, width, nf, vm).  lumop is folded to")
    a("// zero when mop != 0: those bits are the vs2 register number there,")
    a("// not an operation selector.")
    a("//")
    a("// Check for drift:  python3 rvv/isa/gen_rvv_mem_sem.py --check")
    a("//======================================================================")
    a("`ifndef RVV_VLEN")
    a("`include \"aq_rvv_cfig.h\"")
    a("`endif")
    a("")
    a("`ifndef AQ_RVV_MEM_SEM_N")
    a("`define AQ_RVV_MEM_SEM_N %d        // legal (store, mop, lumop, width, nf, vm) keys" % len(keys))
    a("`endif")
    a("")
    a("module aq_rvv_mem_sem (")
    a("    input             store,")
    a("    input      [1:0]  mop,")
    a("    input      [4:0]  lumop,")
    a("    input      [2:0]  width,")
    a("    input      [2:0]  nf,")
    a("    input             vm,")
    a("    output reg [3:0]  family,   // 0 UNIT 1 FF 2 STRIDED 3 INDEXED 4 WHOLE 5 MASKMEM")
    a("    output reg        known     // an entry exists for this key")
    a(");")
    a("    always @(*) begin")
    a("        family = 4'd6;")
    a("        known  = 1'b0;")
    a("        case (mop)")
    for mop in (0, 1, 2, 3):
        sub = [g for g in groups if g[0] == mop]
        if not sub:
            continue
        a("        2'b%s: begin" % format(mop, "02b"))
        a("            case (lumop)")
        for g in sorted(sub):
            lkey = g[1]
            a("            5'd%d: begin" % lkey)
            for fam in sorted(groups[g]):
                items = ["8'h%02x" % ((s << 7) | (v << 6) | (n << 3) | w)
                         for (s, v, n, w) in sorted(groups[g][fam])]
                a("                // %s" % [k for k, v in FAM_CODE.items() if v == fam][0])
                a("                case ({store, vm, nf, width})")
                body = wrap(items)
                for i, bw in enumerate(body):
                    if len(body) == 1:
                        a("                %s: begin family = 4'd%d; known = 1'b1; end" % (bw, fam))
                    elif i == 0:
                        a("                %s," % bw)
                    elif i == len(body) - 1:
                        a("                %s: begin family = 4'd%d; known = 1'b1; end" % (bw, fam))
                    else:
                        a("                %s," % bw)
                a("                default: ;")
                a("                endcase")
            a("            end")
        a("            default: ;")
        a("            endcase")
        a("        end")
    a("        default: ;")
    a("        endcase")
    a("    end")
    a("endmodule")
    return "\n".join(L) + "\n"


def main(argv):
    text = emit(build(read_rows()))
    check = "--check" in argv
    if check:
        try:
            old = open(OUT).read()
        except IOError:
            sys.stderr.write("gen_rvv_mem_sem: %s is missing\n" % OUT)
            return 1
        if old != text:
            sys.stderr.write("gen_rvv_mem_sem: %s is stale, regenerate\n" % OUT)
            return 1
        return 0
    with open(OUT, "w") as fh:
        fh.write(text)
    sys.stderr.write("gen_rvv_mem_sem: wrote %s\n" % OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
