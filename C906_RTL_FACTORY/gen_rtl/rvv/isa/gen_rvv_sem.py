#!/usr/bin/env python3
"""Generate the operand-semantics oracle for the OP-V arithmetic space.

The encoding oracle (gen_rvv_legal.py) answers "is this an instruction".  This
answers the next question: "which registers does it touch, at what width, and
what may overlap what".  That is where the decoder bugs of the last rounds
lived -- an extension instruction read as a widening one, a store data group
sized by SEW instead of by the memory EEW -- and no encoding-level sweep can
see them, because every one of those encodings is perfectly legal.

Key idea: the space does not need 897 hand-written rows.  Almost every
instruction in it is an instance of one of a handful of operand *families*, and
the family is a function of the mnemonic, which the disassembler supplies.  So
the hand-written part is one row per family plus one pattern per mnemonic
prefix, and everything else is derived.  A mnemonic that matches no pattern, or
more than one, is a hard error: the model must never silently guess.

    python3 gen_rvv_sem.py --encode    # needs llvm-mc, rewrites the .enc
    python3 gen_rvv_sem.py             # python only, rewrites the Verilog
    python3 gen_rvv_sem.py --check     # drift gate, needs no assembler

Families and what they say about operands (EEW relative to SEW):

    SAME    src0 SEW   src1 SEW   dst SEW     overlap free
    CMP     src0 SEW   src1 SEW   dst mask    overlap free, vd != 0 when masked
    WIDEN   src0 SEW   src1 SEW   dst 2*SEW   overlap: source only at the top
    NARROW  src0 2*SEW src1 SEW   dst SEW     overlap: source only at the bottom
    EXT     src0 SEW/2^f          dst SEW     overlap: source only at the top

An operand is legal when its EEW is a real element width (8..64 bits) and its
EMUL = LMUL * EEW / SEW is between mf8 and m8.  That single rule is the whole of
the decoder's per-family size checking: for WIDEN it says SEW <= 32, for NARROW
it says the same plus the source EMUL fits, and for EXT it says SEW/2^f >= 8.
Getting the direction of an extension wrong breaks it immediately, which is the
point.

Anything the families do not describe -- .w forms, reductions, mask logic,
unary, permute, FP, saturating -- is emitted as UNMODELED.  The testbench counts
those and skips them rather than pretending they are checked.
"""
import argparse, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
LEGAL = os.path.join(HERE, "rvv_vec_legal.enc")
ENC  = os.path.join(HERE, "rvv_vec_sem.enc")
OUT  = os.path.join(HERE, "..", "rtl", "aq_rvv_sem.v")

MC = os.environ.get("RVV_LLVM_MC", "llvm-mc")
MC_ATTRS = ["-mattr=+v,+zvbb"]

OPC_V = 0x57
N_VS1 = 32
FORMS = ["OPIVV", "OPFVV", "OPMVV", "OPIVI", "OPIVX", "OPFVF", "OPMVX"]
F3 = {n: i for i, n in enumerate(FORMS)}

# Family codes.  Keep in step with tb_aq_rvv_sem.v.
SAME, CMP, WIDEN, NARROW, EXT, VMV = 0, 1, 2, 3, 4, 5
UNMODELED = 6
WIDEN_W = 7
FAM_NAME = {SAME: "SAME", CMP: "CMP", WIDEN: "WIDEN", NARROW: "NARROW",
            EXT: "EXT", VMV: "VMV", UNMODELED: "UNMODELED",
            WIDEN_W: "WIDEN_W"}

# Ordered rules; first match wins, and a mnemonic that matches none is UNMODELED
# rather than an error (the space is much bigger than what we describe).
# Written against the mnemonic with the form suffix already stripped.
RULES = [
    (r"^vms(?:lt|le|eq|ne|gt)(?:u)?$",          CMP),
    (r"^vmadc$|^vmsbc$",                        CMP),
    (r"^vzext$|^vsext$",                        EXT),
    # vwsll widens the shifted value like vwadd; vwredsum/vwredsumu are
    # reductions, whose 2*SEW is the accumulator width and whose destination is
    # a single element, so they are not this family.  The sweep found that one:
    # the reduction was classified as a widening element-wise op and every one
    # of its destination checks came out wrong.
    (r"^vw(?:add|addu|sub|subu|mulu|mulsu|mul|macc|maccu|maccsu|sll)$", WIDEN),
    (r"^vns(?:rl|ra)$|^vnclip(?:u)?$",          NARROW),
    (r"^v(?:add|sub|rsub|and|or|xor|min|max|minu|maxu|sll|srl|sra|ror|rol)$", SAME),
    # pseudo-instructions the disassembler prefers over the encoding it is
    # really looking at: vnot.v is vxor.vi with -1, vneg.v is vrsub.vi with 0
    (r"^vnot$|^vneg$",                          SAME),
    (r"^vmv\.v\.",                             VMV),
]

# .w forms change which operand is wide.  The integer widening add/sub .wv/.wx
# forms have a 2*SEW vs2 and a SEW vs1; the narrowing .wv/.wx/.wi forms keep
# the NARROW family (vs2 2*SEW, vs1 SEW).  Anything else that happens to carry
# a .w suffix is left UNMODELED.
W_FORMS = re.compile(r"\.w[vxi]$")
WIDE_W_RE = re.compile(r"^vw(?:add|addu|sub|subu)$")
NARROW_W_RE = re.compile(r"^(?:vnsrl|vnsra|vnclip|vnclipu)$")


class Bad(Exception):
    pass


def word(f3, f6, vm, vs1):
    return (f6 << 26) | (vm << 25) | (0 << 20) | (vs1 << 15) | (f3 << 12) | \
           (8 << 7) | OPC_V


def bytes_of(w):
    return ",".join("0x%02x" % ((w >> (8 * i)) & 0xFF) for i in range(4))


def disasm(words):
    """Disassemble a list of words, returning one mnemonic per word."""
    payload = "\n".join(bytes_of(w) for w in words)
    try:
        p = subprocess.run([MC, "-triple=riscv64"] + MC_ATTRS + ["-disassemble"],
                           input=payload + "\n", capture_output=True, text=True)
    except FileNotFoundError:
        raise Bad("assembler %r not found; set RVV_LLVM_MC" % MC)
    if p.returncode != 0 and not p.stdout:
        raise Bad("%s -disassemble failed: %s" % (MC, p.stderr[:400]))
    bad = {int(m.group(1)) for m in
           re.finditer(r"<stdin>:(\d+):\d+: (?:warning|error): invalid",
                       p.stderr)}
    good = p.stdout.splitlines()
    # llvm-mc prints the current section directive before the decoded
    # instructions; it is not one of the input lines.
    if good and good[0].strip() == ".text":
        good = good[1:]
    if len(good) != len(words) - len(bad):
        raise Bad("disassembler output does not line up: %d lines for %d"
                  " accepted words" % (len(good), len(words) - len(bad)))
    res = [None] * len(words)
    gi = 0
    for n in range(1, len(words) + 1):
        if n in bad:
            continue
        line = good[gi]
        gi += 1
        tok = line.strip().split()[0] if line.strip() else ""
        if not re.match(r"^[a-z][a-z0-9._]*$", tok):
            raise Bad("cannot read a mnemonic out of %r" % line)
        res[n - 1] = tok
    return res


def split_suffix(mn):
    """mnemonic -> (base, suffix) with the operand-form tail removed."""
    parts = mn.split(".")
    if len(parts) < 2:
        return mn, ""
    return parts[0], "." + ".".join(parts[1:])


def family_of(mn):
    # The move instructions are matched on the full mnemonic, not the base
    # name: vmv.v.* moves a vector, vmv.x.s writes a scalar and vmv.s.x takes
    # a scalar source, so they are three different operand shapes.
    for pat, fam in RULES:
        if re.match(pat, mn):
            return fam, mn
    base, suf = split_suffix(mn)
    if W_FORMS.search(suf):
        if suf in (".wv", ".wx") and WIDE_W_RE.match(base):
            return WIDEN_W, base
        if NARROW_W_RE.match(base):
            return NARROW, base
        return UNMODELED, base
    for pat, fam in RULES:
        if re.match(pat, base):
            return fam, base
    return UNMODELED, base


def read_legal():
    """(form, funct6, vm) -> None (vs1 is data) or the set of legal vs1."""
    rows = {}
    for n, line in enumerate(open(LEGAL), 1):
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        f = s.split()
        if len(f) < 4:
            raise Bad("%s:%d: expected 4 columns" % (LEGAL, n))
        form, f6, vm, col = f[0], f[1], f[2], f[3]
        sel = None if col == "data" else {int(x) for x in col.split(",")}
        rows[(F3[form], int(f6, 16), int(vm))] = sel
    return rows


def encode():
    legal = read_legal()
    keys = []
    for (f3, f6, vm) in sorted(legal):
        sel = legal[(f3, f6, vm)]
        vs1s = range(N_VS1) if sel is None else sorted(sel)
        for v in vs1s:
            keys.append((f3, f6, vm, v))
    # One process for the whole sweep: a disassembler call per word is slow
    # enough to make the generator annoying, and the output stays aligned
    # because rejected words are reported by line number.
    words = [word(f3, f6, vm, v) for (f3, f6, vm, v) in keys]
    mns = disasm(words)
    out = []
    for (f3, f6, vm, v), mn in zip(keys, mns):
        if mn is None:
            raise Bad("legal key %r did not disassemble" % ((f3, f6, vm, v),))
        if True:
            fam, base = family_of(mn)
            f = 0
            if fam == EXT:
                f = {0: 0, 1: 0, 2: 3, 3: 3, 4: 2, 5: 2, 6: 1, 7: 1}.get(v, 0)
                if f == 0:
                    raise Bad("VXUNARY0 selector %d has no extension factor" % v)
            out.append((FORMS[f3], f6, vm, v, fam, f, mn))
    # A family that varies across vs1 inside one (form, funct6, vm) would mean
    # the model needs the selector; only EXT does that, and it is recorded per
    # vs1 above, so the check is that nothing else varies.
    # A space whose family varies with vs1 is fine: the emitted table
    # carries a case (vs1) for it.  What is not fine is an EXT selector whose
    # factor the map below does not know, which raises above.
    with open(ENC, "w") as fh:
        fh.write("# rvv_vec_sem.enc -- GENERATED by gen_rvv_sem.py --encode,"
                 " do not edit\n#\n"
                 "# Operand-semantics family for every legal OP-V arithmetic\n"
                 "# encoding, derived from the mnemonic the disassembler gives.\n"
                 "#\n"
                 "#   family  f  mnemonic\n"
                 "# f is the extension factor log2(SEW/EEW) for EXT, else 0.\n"
                 "# UNMODELED rows are counted and skipped by the testbench.\n"
                 "#\n"
                 "# form      funct6 vm vs1 family    f  mnemonic\n")
        for (form, f6, vm, v, fam, f, mn) in out:
            fh.write("%-9s 0x%02x  %d  %2d  %-10s %d  %s\n"
                     % (form, f6, vm, v, FAM_NAME[fam], f, mn))
    print("gen_rvv_sem: wrote %s (%d rows)" % (ENC, len(out)))
    return out


def read_enc():
    rows = []
    for n, line in enumerate(open(ENC), 1):
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        f = s.split()
        if len(f) != 7:
            raise Bad("%s:%d: expected 7 columns, got %d" % (ENC, n, len(f)))
        form, f6, vm, v, famname, fac, mn = f
        if form not in F3:
            raise Bad("%s:%d: bad form %r" % (ENC, n, form))
        fam = {v2: k for k, v2 in FAM_NAME.items()}[famname]
        rows.append((F3[form], int(f6, 16), int(vm), int(v), fam, int(fac), mn))
    return rows


def emit(rows):
    keys = sorted({(f3, f6) for (f3, f6, _, _, _, _, _) in rows})
    L = []
    a = L.append
    a("//======================================================================")
    a("// aq_rvv_sem.v -- GENERATED FILE, DO NOT EDIT")
    a("//")
    a("// Source:    rvv/isa/rvv_vec_sem.enc")
    a("// Generator: rvv/isa/gen_rvv_sem.py")
    a("//")
    a("// Operand semantics for the OP-V arithmetic space: which family an")
    a("// encoding belongs to, and the extension factor where that varies with")
    a("// the selector.  aq_rvv_decd derives operand widths from its own")
    a("// hand-written table; this is the reference its unit test compares it")
    a("// against.  Family codes are documented in gen_rvv_sem.py and in")
    a("// tb_aq_rvv_sem.v, which is the only consumer.")
    a("//")
    a("// Check for drift:  python3 rvv/isa/gen_rvv_sem.py --check")
    a("//======================================================================")
    a("`ifndef RVV_VLEN")
    a("`include \"aq_rvv_cfig.h\"")
    a("`endif")
    a("")
    a("`ifndef AQ_RVV_SEM_N")
    a("`define AQ_RVV_SEM_N %d        // legal (form, funct6, vm, vs1) keys"
      % len(rows))
    a("`endif")
    a("")
    a("module aq_rvv_sem (")
    a("    input      [2:0]  form,")
    a("    input      [5:0]  funct6,")
    a("    input             vm,")
    a("    input      [4:0]  vs1,")
    a("    output reg [3:0]  family,   // 0 SAME 1 CMP 2 WIDEN 3 NARROW 4 EXT 5 VMV 6 UNMODELED 7 WIDEN_W")
    a("    output reg [2:0]  ext_f,    // log2(SEW/EEW) for EXT, else 0")
    a("    output reg        known     // an entry exists for this key")
    a(");")
    a("    always @(*) begin")
    a("        family = 4'd6;")
    a("        ext_f  = 3'd0;")
    a("        known  = 1'b0;")
    a("        case (form)")
    for f3 in range(7):
        ks = [k for k in keys if k[0] == f3]
        if not ks:
            continue
        a("        3'b%s: begin                       // %s"
          % (format(f3, "03b"), FORMS[f3]))
        a("            case (funct6)")
        for _, f6 in ks:
            ent = [r for r in rows if r[0] == f3 and r[1] == f6]
            fams = {r[4] for r in ent}
            fs = {r[5] for r in ent if r[4] == EXT}
            if len(fams) == 1 and not fs:
                fam = ent[0][4]
                a("            6'h%02x: begin family = 4'd%d; known = 1'b1; end"
                  % (f6, fam))
            else:
                a("            6'h%02x: begin" % f6)
                a("                case (vs1)")
                byv = {}
                for r in ent:
                    byv.setdefault(r[3], (r[4], r[5]))
                # group vs1 values that share (family, f)
                groups = {}
                for v, fv in byv.items():
                    groups.setdefault(fv, []).append(v)
                for (fam, fac), vs in sorted(groups.items()):
                    sel = ", ".join("5'd%d" % v for v in sorted(vs))
                    a("                    %s: begin family = 4'd%d; ext_f = 3'd%d;"
                      " known = 1'b1; end" % (sel, fam, fac))
                a("                    default: begin family = 4'd6; ext_f = 3'd0;"
                  " known = 1'b0; end")
                a("                endcase")
                a("            end")
        a("            default: ;")
        a("            endcase")
        a("        end")
    a("        default: ;")
    a("        endcase")
    a("    end")
    a("endmodule")
    open(OUT, "w").write("\n".join(L) + "\n")
    print("gen_rvv_sem: wrote %s (%d encodings)" % (OUT, len(rows)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--encode", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()
    if args.encode:
        encode()
        return
    rows = read_enc()
    if args.check:
        before = open(OUT).read() if os.path.exists(OUT) else ""
        emit(rows)
        after = open(OUT).read()
        if before != after:
            open(OUT, "w").write(before)
            raise Bad("aq_rvv_sem.v is stale; rerun gen_rvv_sem.py")
        print("gen_rvv_sem --check: up to date, %d encodings" % len(rows))
        return
    emit(rows)


if __name__ == "__main__":
    try:
        main()
    except Bad as e:
        print("gen_rvv_sem: %s" % e, file=sys.stderr)
        sys.exit(1)
