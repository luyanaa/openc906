#!/usr/bin/env python3
"""Generate aq_rvv_isa_tbl.vh -- the single place a funct6 value gets a meaning.

Three artifacts, one direction of flow:

    rvv_int_isa.tbl   hand-written: mnemonic -> operation.  States *what* an
                      instruction does.  Contains no encodings.
          |
          |  gen_rvv_isa.py --encode        (needs a RISC-V assembler)
          v
    rvv_int_isa.enc   generated, committed: mnemonic -> form, funct6, vm,
                      guard.  The assembler is the oracle for the encoding half,
                      so this file cannot disagree with the ratified ISA.
          |
          |  gen_rvv_isa.py                 (needs only python)
          v
    ../rtl/aq_rvv_isa_tbl.vh   generated, committed: the Verilog table.

Splitting --encode out is what lets the drift check run anywhere: machines
without a RISC-V assembler (including the regression host) can still run

    python3 gen_rvv_isa.py --check

which verifies that the committed .vh is exactly what the committed .enc and
.tbl produce, and that the .enc still covers every row of the .tbl.

Do not edit rvv_int_isa.enc or aq_rvv_isa_tbl.vh by hand.
"""
import argparse, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TBL  = os.path.join(HERE, "rvv_int_isa.tbl")
ENC  = os.path.join(HERE, "rvv_int_isa.enc")
CFIG = os.path.join(HERE, "..", "rtl", "aq_rvv_cfig.h")
OUT  = os.path.join(HERE, "..", "rtl", "aq_rvv_isa_tbl.v")

MC = os.environ.get("RVV_LLVM_MC", "llvm-mc")
MC_ATTRS = ["-mattr=+v,+zvbb"]

FORM_FUNCT3 = {"OPIVV": 0b000, "OPMVV": 0b010, "OPMVX": 0b110,
               "OPFVV": 0b001, "OPFVF": 0b101, "OPIVI": 0b011, "OPIVX": 0b100}
FORM_ORDER = ["OPIVV", "OPMVV", "OPMVX", "OPIVX", "OPIVI", "OPFVV", "OPFVF"]


class Bad(Exception):
    pass


# ----------------------------------------------------------------- table
def read_tbl():
    rows = []
    for n, line in enumerate(open(TBL), 1):
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        f = s.split()
        if len(f) != 5:
            raise Bad("%s:%d: expected 5 columns, got %d" % (TBL, n, len(f)))
        mn, form, uop, vm, guard = f
        # A row may name several forms with '+', e.g. OPIVV+OPIVX+OPIVI for
        # vadd.  Which forms exist is the ISA's business, not this file's, so
        # the assembler is the oracle: a form that has no encoding simply
        # fails to assemble below.
        forms = form.split("+")
        for f in forms:
            if f not in FORM_FUNCT3:
                raise Bad("%s:%d: bad form %r" % (TBL, n, f))
        if vm not in ("any", "1", "0"):
            raise Bad("%s:%d: bad vm %r" % (TBL, n, vm))
        if guard not in ("none", "vs2=0", "vs1"):
            raise Bad("%s:%d: bad guard %r" % (TBL, n, guard))
        rows.append(dict(line=n, mnemonic=mn, forms=forms, uop=uop,
                         vm=vm, guard=guard))
    return rows


def read_cfig():
    """macro -> (declared width, value).

    The width is kept because the generated concatenation has to pad to the
    operation field's seven bits: a 5-bit macro concatenated without padding
    puts the supported bit in the wrong place, and a 6-bit macro padded anyway
    loses a bit.  Both mistakes produce a table that looks plausible and
    rejects everything, which is why the width is read rather than assumed.
    """
    vals = {}
    for line in open(CFIG):
        m = re.match(r"`define\s+(RVV_(?:ALU|MDU|FPU)_\w+)\s+(\d+)'d(\d+)", line)
        if m:
            vals[m.group(1)] = (int(m.group(2)), int(m.group(3)))
    if not vals:
        raise Bad("no RVV_ALU_*/RVV_MDU_*/RVV_FPU_* found in %s" % CFIG)
    return vals


# -------------------------------------------------------------- encode
def assemble(text):
    try:
        p = subprocess.run([MC, "-triple=riscv64"] + MC_ATTRS + ["-show-encoding"],
                           input=text + "\n", capture_output=True, text=True)
    except FileNotFoundError:
        raise Bad("assembler %r not found; set RVV_LLVM_MC or run without --encode"
                  % MC)
    if p.returncode != 0:
        first = p.stderr.strip().splitlines()
        raise Bad("%s: %s" % (text, first[0] if first else "assembler failed"))
    m = re.search(r"encoding: \[([^\]]+)\]", p.stdout)
    if not m:
        raise Bad("%s: no encoding in output" % text)
    return int.from_bytes(bytes(int(x, 16) for x in m.group(1).split(",")),
                          "little")


def operand_candidates(form, row):
    """Spellings to try, in order.

    The multiply-accumulate family writes the scalar first (vmacc.vx vd, rs1,
    vs2) while plain multiply writes it last (vmul.vx vd, vs2, rs1).  Rather
    than encode that rule here, both orders are offered and the assembler picks
    the legal one.  Only funct6 and funct3 are taken from the result and those
    do not depend on operand order, so a wrong guess can only fail to assemble,
    never corrupt the table.
    """
    mn = row["mnemonic"]
    # Scalar-destination vector moves write an integer or floating-point
    # register, so their rd field is not a vector register; the two guarded
    # rows below would otherwise try to assemble v8 as the destination.
    if mn in ("vmv.x.s", "vcpop.m", "vfirst.m"):
        return ["a1, v2"]
    if mn == "vfmv.f.s":
        return ["ft2, v2"]
    if mn == "vid.v":
        return ["v8"]
    # The assembler enforces whole-register group alignment on the operands;
    # pick aligned pairs for the 4/8-register forms.
    if mn == "vmv4r.v":
        return ["v8, v12"]
    if mn == "vmv8r.v":
        return ["v8, v16"]
    # Merge spellings name the form in the mnemonic (vmerge.vvm/vxm/vim) and
    # take the v0 mask as a fourth operand.
    if mn.endswith(".vvm"):
        return ["v8, v2, v3, v0"]
    if mn.endswith(".vxm"):
        return ["v8, v2, a1, v0"]
    if mn.endswith(".vim"):
        return ["v8, v2, 5, v0"]
    if mn.endswith(".vfm"):
        return ["v8, v2, f1, v0"]
    if row["guard"] == "vs2=0":
        if form in ("OPIVX", "OPMVX"):
            return ["v8, a1"]                   # vmv.v.x vd, rs1
        if form == "OPIVI":
            return ["v8, 5"]                    # vmv.v.i vd, imm
        if form == "OPFVF":
            return ["v8, ft1"]                  # vfmv.v.f vd, fs1
        return ["v8, v2"]                       # vmv.v.v vd, vs2
    if row["guard"] == "vs1":
        return ["v8, v2"]                       # vzext.vfN vd, vs2
    if form in ("OPMVX", "OPIVX"):
        return ["v8, v2, a1", "v8, a1, v2"]
    if form == "OPFVF":
        return ["v8, v2, f1", "v8, f1, v2"]
    if form == "OPIVI":
        return ["v8, v2, 5", "v8, 5, v2", "v8, v2, 33", "v8, 33, v2"]
    return ["v8, v2, v1"]


SUFFIX = {"OPIVV": ".vv", "OPMVV": ".vv", "OPFVV": ".vv",
          "OPIVX": ".vx", "OPMVX": ".vx", "OPFVF": ".vf", "OPIVI": ".vi"}
W_SUFFIX = {"OPIVV": ".wv", "OPMVV": ".wv", "OPFVV": ".wv",
            "OPIVX": ".wx", "OPMVX": ".wx", "OPFVF": ".wf", "OPIVI": ".wi"}
# Spellings that are the whole mnemonic rather than a form-suffixed family
# member: extension selectors, mask logical (.mm) and merge (.vvm/.vxm/.vim).
EXT_SUFFIX = (".vf2", ".vf4", ".vf8", ".mm", ".vvm", ".vxm", ".vim", ".vfm",
              ".vm", ".vs")


def mnemonic_for_form(mn, form):
    # Extension spellings carry the source-width selector in the mnemonic
    # itself and have no operand-form suffix: vzext.vf2 is not a .vv form of
    # vzext.vf2, it is the whole spelling.
    for s in EXT_SUFFIX:
        if mn.endswith(s):
            return mn
    # The .w forms change the wide operand's suffix (.wv/.wx/.wi) rather than
    # the plain form suffix (.vv/.vx/.vi).  Detect the variant from the table
    # spelling and apply the form-appropriate substitution.
    base = mn
    for s in (".wv", ".wx", ".wi"):
        if base.endswith(s):
            return base[:-3] + W_SUFFIX[form]
    for s in (".vv", ".vx", ".vi", ".vf"):
        if base.endswith(s):
            base = base[:-3]
            break
    return base + SUFFIX[form]


def encode(rows):
    out = []
    problems = []
    for row in rows:
        for form in row["forms"]:
            # A guard row names one exact instruction (vmv.v.v is not the
            # .vv form of something called vmv.v; vzext.vf2 names the
            # selector in its spelling), so it is not rewritten.
            mn = (row["mnemonic"] if row["guard"] != "none"
                  else mnemonic_for_form(row["mnemonic"], form))
            # Every spelling that assembles is recorded, not just the first.
            # An immediate form can carry the top immediate bit in the low bit
            # of funct6 -- vror.vi's six-bit rotate amount puts imm[5] there, so
            # 0x14 and 0x15 are the two halves of one instruction -- and asking
            # for one spelling would leave half of it looking unimplemented.
            got = {}
            err = None
            for ops in operand_candidates(form, row):
                try:
                    words = assemble("%s %s" % (mn, ops))
                except Bad as e:
                    err = e
                    continue
                f3 = (words >> 12) & 7
                if f3 != FORM_FUNCT3[form]:
                    problems.append(
                        "line %d: %s assembles with funct3=%s but the table says"
                        " %s" % (row["line"], mn, format(f3, "03b"), form))
                    continue
                vm = (words >> 25) & 1
                if row["vm"] == "1" and vm != 1:
                    problems.append("line %d: %s is listed vm=1 but assembles"
                                    " with vm=%d" % (row["line"], mn, vm))
                    continue
                if row["vm"] == "0" and vm != 0:
                    problems.append("line %d: %s is listed vm=0 but assembles"
                                    " with vm=%d" % (row["line"], mn, vm))
                    continue
                if row["guard"] == "vs2=0" and ((words >> 20) & 0x1F) != 0:
                    problems.append("line %d: %s is listed vs2=0 but assembles"
                                    " with vs2=%d" % (row["line"], mn,
                                                      (words >> 20) & 0x1F))
                    continue
                f6 = (words >> 26) & 0x3F
                if row["guard"] == "vs1":
                    # The selector is part of the encoding, read from the
                    # assembler rather than written in the table.
                    got[(f6, (words >> 15) & 0x1F)] = 1
                else:
                    got[(f6, None)] = 1
            if not got:
                problems.append("line %d: %s" % (row["line"], err))
                continue
            for (f6, vs1) in sorted(got, key=lambda k: (k[0], -1 if k[1] is None else k[1])):
                out.append((row["mnemonic"], form, f6, vs1, row["vm"]))
    if problems:
        raise Bad("table rejected\n" + "\n".join("  " + p for p in problems))

    seen = {}
    for mn, form, f6, vs1, vmd in out:
        key = (form, f6, vs1, vmd)
        if key in seen and seen[key] != mn:
            raise Bad("%s and %s both claim %s funct6=0x%02x vm=%s vs1=%s"
                      % (seen[key], mn, form, f6, vmd,
                         "any" if vs1 is None else str(vs1)))
        seen[key] = mn
    # A selector-specific row cannot share its (form,funct6,vm) with an
    # unconstrained row: the unconstrained row would also claim the selector.
    for form, f6, vmd in {(f, n, d) for (_, f, n, _, d) in out}:
        specific = {v for (m, f, n, v, d) in out
                    if f == form and n == f6 and d == vmd and v is not None}
        if any(v is None for (m, f, n, v, d) in out
               if f == form and n == f6 and d == vmd):
            if specific:
                raise Bad("%s funct6=0x%02x vm=%s has both an unconstrained"
                          " row and vs1 selector rows" % (form, f6, vmd))
    return out


VM_ORDER = {"0": 0, "1": 1, "any": 2}


def write_enc(out, rows):
    by = {(r["mnemonic"]): r for r in rows}
    L = ["# rvv_int_isa.enc -- GENERATED by gen_rvv_isa.py --encode, do not edit",
         "#",
         "# The encoding half of the decode table.  Produced by assembling each",
         "# mnemonic in rvv_int_isa.tbl, so these funct6 values are what the",
         "# ratified ISA says they are rather than what somebody typed.",
         "#",
         "# Regenerate (needs a RISC-V assembler):",
         "#     python3 rvv/isa/gen_rvv_isa.py --encode",
         "#",
         "# vs1 is `any` for the usual data/register field and the exact 5-bit",
         "# selector value for the vzext/vsext extension space.  vm is the vm",
         "# predicate the tbl declares (any, 1 or 0); vm=0 is the masked-form",
         "# encoding (vmerge) and vm=1 vs2=0 is the move encoding of funct6 0x17.",
         "#",
         "# mnemonic      form   funct6  vs1    vm"]
    def sort_key(t):
        mn, form, f6, vs1, vmd = t
        return (FORM_ORDER.index(form), f6,
                -1 if vs1 is None else vs1, VM_ORDER[vmd])
    for mn, form, f6, vs1, vmd in sorted(out, key=sort_key):
        L.append("%-13s %-5s  0x%02x   %-4s   %s"
                 % (mn, form, f6,
                    "any" if vs1 is None else "0x%02x" % vs1, vmd))
    return "\n".join(L) + "\n"


def read_enc():
    rows = []
    for n, line in enumerate(open(ENC), 1):
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        f = s.split()
        if len(f) != 5:
            raise Bad("%s:%d: expected 5 columns, got %d" % (ENC, n, len(f)))
        mn, form, f6, vs1, vmd = f
        if form not in FORM_FUNCT3:
            raise Bad("%s:%d: bad form %r" % (ENC, n, form))
        if vmd not in ("any", "1", "0"):
            raise Bad("%s:%d: bad vm %r" % (ENC, n, vmd))
        if vs1 == "any":
            v = None
        else:
            v = int(vs1, 16)
            if v < 0 or v > 31:
                raise Bad("%s:%d: bad vs1 selector %r" % (ENC, n, vs1))
        rows.append((mn, form, int(f6, 16), v, vmd))
    return rows


# ---------------------------------------------------------------- emit
OP_W = 8


def op_expr(uop):
    """8-bit {supported, uop_op} with the operation padded to seven bits."""
    width = CFIG_CACHE[uop][0]
    pad = OP_W - width
    if pad < 0:
        raise Bad("%s is %d bits wide, the operation field is %d"
                  % (uop, width, OP_W))
    if pad == 0:
        return "{1'b1, `%s}" % uop
    return "{1'b1, {%d{1'b0}}, `%s}" % (pad, uop)


def check_semantics(rows):
    """The one thing a human decides is which operation a mnemonic performs.

    Every other link in the chain has an oracle: the assembler supplies the
    encoding, the golden array and drift check relate the generated files, and
    the per-op testbenches prove the arithmetic.  The mnemonic-to-operation
    pairing has none, so guard it with the weakest statement that is still
    true: the operation's own name has to appear in the instruction's name.

    This is deliberately loose -- vmsltu contains SLTU, vmacc contains MAC,
    vmadd contains MADD -- but it catches the exchange that actually happened,
    where vmseq was given the less-than operation.  It cannot tell vmulh from
    vmulhu, and it is not supposed to.
    """
    problems = []
    for row in rows:
        op = row["uop"]
        for pre in ("RVV_ALU_", "RVV_MDU_", "RVV_FPU_"):
            if op.startswith(pre):
                op = op[len(pre):]
                break
        haystack = "".join(c for c in row["mnemonic"].lower() if c.isalnum())
        if op.lower() not in haystack:
            problems.append(
                "line %d: %s is mapped to %s, but %r does not look like %r;"
                " if the pairing is intentional the mnemonics and operations"
                " have drifted apart"
                % (row["line"], row["mnemonic"], row["uop"],
                   op.lower(), haystack))
    if problems:
        raise Bad("table needs a second look\n" + "\n".join("  " + p for p in problems))


def build_entries(rows, enc):
    by = {r["mnemonic"]: r for r in rows}
    grouped = {}
    for mn, form, f6, vs1, vmd in enc:
        if mn not in by:
            raise Bad("%s lists %s, which is not in rvv_int_isa.tbl; rerun"
                      " --encode" % (ENC, mn))
        r = by[mn]
        if form not in r["forms"]:
            raise Bad("%s lists %s for form %s, but the table says %s; rerun"
                      " --encode" % (ENC, mn, form, "/".join(r["forms"])))
        if r["uop"] not in CFIG_CACHE:
            raise Bad("line %d: unknown uop macro %s" % (r["line"], r["uop"]))
        if vmd != r["vm"]:
            raise Bad("%s lists %s with vm=%s, but the table says %s; rerun"
                      " --encode" % (ENC, mn, vmd, r["vm"]))
        if r["guard"] == "vs1":
            if vs1 is None:
                raise Bad("%s needs a vs1 selector but %s says any; rerun"
                          " --encode" % (mn, ENC))
        elif vs1 is not None:
            raise Bad("%s has vs1 selector %d but the table guard is %r"
                      % (mn, vs1, r["guard"]))
        e = dict(uop=r["uop"], vm=vmd, guard=r["guard"], vs1=vs1,
                 mnemonic=mn)
        grouped.setdefault((form, f6), []).append(e)
    want = {(r["mnemonic"], f) for r in rows for f in r["forms"]}
    have = {(mn, form) for mn, form, _, _, _ in enc}
    missing = want - have
    if missing:
        raise Bad("%s is missing %d row(s), e.g. %s; rerun --encode"
                  % (ENC, len(missing), sorted(missing)[0]))
    # Deterministic order inside a (form,funct6): selector-specific rows by
    # ascending selector, then the unconstrained rows; within one selector the
    # vm predicate orders vm=0, vm=1, then any.
    for k in grouped:
        grouped[k].sort(key=lambda e: (e["vs1"] is None,
                                       -1 if e["vs1"] is None else e["vs1"],
                                       VM_ORDER[e["vm"]]))
    # Reject predicate overlap: two entries in one space may only be listed if
    # their decode conditions are disjoint.
    for (form, f6), es in grouped.items():
        for i in range(len(es)):
            for j in range(i + 1, len(es)):
                a, b = es[i], es[j]
                av = a["vs1"]; bv = b["vs1"]
                # Distinct concrete vm predicates (vm=0 vs vm=1) cannot match
                # the same instruction; vm=any matches both.
                if (a["vm"] != "any" and b["vm"] != "any" and
                        a["vm"] != b["vm"]):
                    continue
                same_vs2 = ((a["guard"] == "vs2=0") ==
                            (b["guard"] == "vs2=0"))
                if a["guard"] == "vs1" or b["guard"] == "vs1":
                    same_v1 = (av == bv)
                else:
                    same_v1 = True
                # Any pair that can match at the same time would make the table
                # ambiguous.
                if same_vs2 and same_v1:
                    raise Bad("%s funct6=0x%02x has overlapping rows %s and"
                              " %s" % (form, f6, a["mnemonic"],
                                       b["mnemonic"]))
    return grouped


def emit(entries, mc_note):
    # entries: {(form, funct6): [entry dicts]}
    all_rows = []
    for form in FORM_ORDER:
        for (ef, f6) in sorted((k for k in entries if k[0] == form),
                               key=lambda k: k[1]):
            for e in entries[(ef, f6)]:
                all_rows.append((ef, f6, e))
    n = len(all_rows)
    L = []
    a = L.append
    a("//======================================================================")
    a("// aq_rvv_isa_tbl.vh -- GENERATED FILE, DO NOT EDIT")
    a("//")
    a("// Source:    rvv/isa/rvv_int_isa.tbl   (mnemonic -> operation)")
    a("//            rvv/isa/rvv_int_isa.enc   (mnemonic -> encoding)")
    a("// Generator: rvv/isa/gen_rvv_isa.py")
    a("//")
    a("// The funct6 values below were read out of a RISC-V assembler by")
    a("// --encode, never typed by hand, so the encoding half of this mapping")
    a("// cannot drift from the ratified ISA.  The table names the operation.")
    a("//")
    a("// Every encoding the integer vector engine can execute appears here and")
    a("// nowhere else.  An encoding absent from this table is unsupported,")
    a("// which is what makes an unimplemented RVV instruction trap instead of")
    a("// quietly computing a different operation.")
    a("//")
    a("// Check for drift:  python3 rvv/isa/gen_rvv_isa.py --check")
    a("//======================================================================")
    a("")
    a("")
    a("`ifndef RVV_VLEN")
    a("`include \"aq_rvv_cfig.h\"        // RVV_ALU_*/RVV_MDU_* values")
    a("`endif")
    a("")
    a("`ifndef AQ_RVV_ISA_N")
    a("`define AQ_RVV_ISA_N %d        // rows in the table below" % n)
    a("`endif")
    a("")
    a("// %d executable encodings" % n)
    for form, f6, e in all_rows:
        guard = e["guard"]
        sel_note = ("vs1=%d" % e["vs1"]) if guard == "vs1" else ("guard=%s" % guard)
        a("//   %-13s %-5s funct6=0x%02x vm=%-3s %-11s -> %s"
          % (e["mnemonic"], form, f6, e["vm"], sel_note, e["uop"]))
    a("//")
    a("module aq_rvv_isa_tbl (")
    a("    input      [2:0] form,")
    a("    input      [5:0] funct6,")
    a("    input            vm,")
    a("    input      [4:0] vs2,")
    a("    input      [4:0] vs1,")
    a("    output reg [8:0] sel             // {supported, uop_op[7:0]}")
    a(");")
    a("    always @(*) begin")
    a("        sel = 8'd0;")
    a("        case (form)")
    for form in FORM_ORDER:
        keys = sorted(k[1] for k in entries if k[0] == form)
        if not keys:
            continue
        a("        3'b%s: begin                   // %s"
          % (format(FORM_FUNCT3[form], "03b"), form))
        a("            case (funct6)")
        for f6 in keys:
            es = entries[(form, f6)]
            def cond_of(e):
                cs = []
                if e["vm"] == "1":
                    cs.append("vm")
                elif e["vm"] == "0":
                    cs.append("!vm")
                if e["guard"] == "vs2=0":
                    cs.append("(vs2 == 5'd0)")
                if e["guard"] == "vs1":
                    cs.append("(vs1 == 5'd%d)" % e["vs1"])
                return " && ".join(cs)
            if len(es) == 1 and cond_of(es[0]) == "":
                e = es[0]
                a("            6'h%02x: sel = %-28s;  // %s"
                  % (f6, op_expr(e["uop"]), e["mnemonic"]))
                continue
            a("            6'h%02x: begin" % f6)
            open_cond = False
            for i, e in enumerate(es):
                c = cond_of(e)
                if i == 0 and c:
                    a("                if (%s)" % c)
                    open_cond = True
                elif c:
                    a("                else if (%s)" % c)
                else:
                    if open_cond:
                        a("                else")
                    else:
                        a("                if (1'b1)")
                a("                    sel = %-28s; // %s"
                  % (op_expr(e["uop"]), e["mnemonic"]))
            a("            end")
        a("            default: ;")
        a("            endcase")
        a("        end")
    a("        default: ;")
    a("        endcase")
    a("    end")
    a("endmodule")
    a("")
    a("`ifndef SYNTHESIS")
    a("// Golden tuples for the unit test.  Layout: [23:21] form, [20:15] funct6,")
    a("// [14:13] vm requirement (0=any, 1=requires vm=1, 2=requires vm=0),")
    a("// [12:8] predicate value (vs2 value for vs2=0 and unconstrained rows;")
    a("// vs1 selector for the extension rows), [7:0] uop_op.")
    a("// A test that needs to know whether an encoding is executable asks this")
    a("// array rather than keeping another list.")
    a("module aq_rvv_isa_golden (")
    # The index must span the row count: a fixed 6-bit index silently
    # aliases every row from 64 up, which is invisible until the table
    # crosses 64 entries.
    a("    input  [%d:0]  i," % (max(1, (n - 1).bit_length() - 1)))
    a("    output reg [23:0] g")
    a(");")
    a("    always @(*) begin")
    a("        g = 24'd0;")
    a("        case (i)")
    for i, (form, f6, e) in enumerate(all_rows):
        guard = e["guard"]
        if guard == "vs2=0":
            pred = 0
        elif guard == "vs1":
            pred = e["vs1"]
        else:
            pred = 2
        vmcode = {"any": 0, "1": 1, "0": 2}[e["vm"]]
        a("        %2d: g = {3'b%s, 6'h%02x, 2'd%d, 5'd%-2d, %-28s}; // %s"
          % (i, format(FORM_FUNCT3[form], "03b"), f6, vmcode, pred,
             op_expr(e["uop"]).replace("{1'b1, ", "").rstrip("}"),
             e["mnemonic"]))
    a("        default: ;")
    a("        endcase")
    a("    end")
    a("endmodule")
    a("`endif")
    a("")
    return "\n".join(L)


CFIG_CACHE = {}


def main():
    global CFIG_CACHE
    ap = argparse.ArgumentParser()
    ap.add_argument("--encode", action="store_true",
                    help="re-derive rvv_int_isa.enc from the assembler")
    ap.add_argument("--check", action="store_true",
                    help="fail if the committed files are not what the table"
                         " produces")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()

    try:
        rows = read_tbl()
        CFIG_CACHE = read_cfig()

        if args.encode:
            enc_out = encode(rows)
            open(ENC, "w").write(write_enc(enc_out, rows))
            enc_out = read_enc()
            if not args.quiet:
                print("gen_rvv_isa: wrote %s (%d rows)" % (ENC, len(enc_out)))
        else:
            if not os.path.exists(ENC):
                raise Bad("%s is missing; run --encode first" % ENC)
            enc_out = read_enc()

        check_semantics(rows)
        entries = build_entries(rows, enc_out)
        text = emit(entries, None)

        if args.check:
            if not os.path.exists(OUT):
                raise Bad("%s is missing" % OUT)
            if open(OUT).read() != text:
                raise Bad("%s is stale: it is not what rvv_int_isa.tbl and"
                          " rvv_int_isa.enc produce (a file was edited by hand,"
                          " or the table changed without regenerating)" % OUT)
            if not args.quiet:
                print("gen_rvv_isa --check: up to date, %d encodings"
                      % sum(len(v) for v in entries.values()))
            return

        open(OUT, "w").write(text)
        if not args.quiet:
            print("gen_rvv_isa: wrote %s (%d encodings)" % (OUT, sum(len(v) for v in entries.values())))
    except Bad as e:
        sys.exit("gen_rvv_isa: %s" % e)


if __name__ == "__main__":
    main()
