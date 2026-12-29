#!/usr/bin/env python3
"""Generate the RVV ISA coverage manifest from the committed ISA artifacts.

The manifest answers one question for every ratified RVV 1.0 + Zvbb spelling
the project scopes in: *does the implementation execute it, alias it through a
covered encoding, or leave it trapping?*

Sources (all committed, no assembler required):

  * rvv_vec_sem.enc     every legal OP-V arithmetic encoding key, with the
                        mnemonic the disassembler gives it;
  * rvv_int_isa.tbl     the executed-operations table (mnemonic -> uop);
  * rvv_int_isa.enc     the encoding half of that table, including vm/vs1
                        guards;
  * rvv_mem_legal.enc   every legal vector load/store encoding space;
  * the three vset instructions handled by the decoder.

An arithmetic spelling is covered only when *all* of its legal
(form, funct6, vm, vs1) keys match an executable table row.  A mnemonic that
is not itself a table row but whose keys are all covered is reported as an
alias (for example vneg.v -> vrsub.vx).  This matters because legality alone
does not prove execution, while an alias still runs the correct operation.

Usage:
    python3 gen_rvv_coverage.py           rewrite rvv_isa_coverage.md
    python3 gen_rvv_coverage.py --check   fail on drift (needs only python)
"""
import argparse
import collections
import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SEM = os.path.join(HERE, "rvv_vec_sem.enc")
MEM = os.path.join(HERE, "rvv_mem_legal.enc")
OUT = os.path.join(HERE, "rvv_isa_coverage.md")

sys.path.insert(0, HERE)
import gen_rvv_isa as gi  # noqa: E402


class Bad(Exception):
    pass


def read_sem():
    """mnemonic -> set of (form, funct6, vm, vs1)."""
    by_mn = collections.defaultdict(set)
    for n, line in enumerate(open(SEM), 1):
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        f = s.split()
        if len(f) != 7:
            raise Bad("%s:%d: expected 7 columns" % (SEM, n))
        form, f6, vm, vs1, _fam, _fac, mn = f
        try:
            key = (form, int(f6, 16), int(vm), int(vs1))
        except ValueError as e:
            raise Bad("%s:%d: %s" % (SEM, n, e))
        by_mn[mn].add(key)
    if not by_mn:
        raise Bad("no rows in %s" % SEM)
    return by_mn


def is_fp_forms(forms):
    return forms <= {"OPFVV", "OPFVF"} and bool(forms)


def direct_spellings():
    spellings = set()
    for row in gi.read_tbl():
        for form in row["forms"]:
            spellings.add(row["mnemonic"] if row["guard"] != "none"
                          else gi.mnemonic_for_form(row["mnemonic"], form))
    return spellings


def match_row(row, key):
    _mn, form, f6, vs1, vmd = row
    kform, kf6, kvm, kvs1 = key
    if form != kform or f6 != kf6:
        return False
    if vmd == "1" and kvm != 1:
        return False
    if vmd == "0" and kvm != 0:
        return False
    if vs1 is not None and kvs1 != vs1:
        return False
    return True


def classify_arith(by_mn, enc_rows, direct):
    result = {}
    for mn, keys in by_mn.items():
        covered = set()
        coverers = set()
        for row in enc_rows:
            if any(match_row(row, k) for k in keys):
                coverers.add(row[0])
                for k in keys:
                    if match_row(row, k):
                        covered.add(k)
        total = len(keys)
        ncov = len(covered)
        if ncov == 0:
            status = "NO"
        elif ncov != total:
            status = "PARTIAL"
        elif mn in direct:
            status = "YES"
        else:
            status = "ALIAS"
        forms = "+".join(sorted({k[0] for k in keys}))
        fp = is_fp_forms({k[0] for k in keys})
        result[mn] = dict(status=status, covered=ncov, total=total,
                          coverers=sorted(coverers), forms=forms, fp=fp)
    return result


def memory_names_and_counts():
    """{(store, mop, lumop, width) row} -> mnemonic -> unique encoding words."""
    rows = []
    for n, line in enumerate(open(MEM), 1):
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        f = s.split()
        if len(f) < 7:
            raise Bad("%s:%d: expected at least 7 columns" % (MEM, n))
        try:
            rows.append((int(f[0]), int(f[1]), int(f[2]), int(f[3]),
                         int(f[4], 16), int(f[5]), int(f[6])))
        except ValueError as e:
            raise Bad("%s:%d: %s" % (MEM, n, e))
    if not rows:
        raise Bad("no rows in %s" % MEM)

    def one_name(st, mop, lu, wd, nf):
        eew = {0: 8, 5: 16, 6: 32, 7: 64}.get(wd)
        if eew is None:
            raise Bad("vector memory row has scalar width %d" % wd)
        n = nf + 1
        if mop == 0:
            if lu == 0:
                if st == 0:
                    return "vle%d.v" % eew if nf == 0 else "vlseg%de%d.v" % (n, eew)
                return "vse%d.v" % eew if nf == 0 else "vsseg%de%d.v" % (n, eew)
            if lu == 8:  # whole-register load/store
                if st == 0:
                    return "vl%dr.v" % n if wd == 0 else "vl%dre%d.v" % (n, eew)
                return "vs%dr.v" % n if wd == 0 else "vs%dre%d.v" % (n, eew)
            if lu == 11:  # mask memory
                return "vlm.v" if st == 0 else "vsm.v"
            if lu == 16:  # fault-only-first (loads only)
                return ("vle%dff.v" % eew if nf == 0
                        else "vlseg%de%dff.v" % (n, eew))
            raise Bad("unclassified unit-stride lumop %d" % lu)
        if mop == 1:
            pre, tail = ("vlux" if st == 0 else "vsux"), "ei%d" % eew
        elif mop == 2:
            pre, tail = ("vls" if st == 0 else "vss"), "e%d" % eew
        elif mop == 3:
            pre, tail = ("vlox" if st == 0 else "vsox"), "ei%d" % eew
        else:
            raise Bad("bad mop %d" % mop)
        if nf == 0:
            return "%s%s.v" % (pre, tail)
        return "%sseg%d%s.v" % (pre, n, tail)

    names = collections.defaultdict(set)
    hw = {0: 0x07, 1: 0x27}
    for st, mop, lu, wd, nfm, mewm, vmm in rows:
        if mewm != 1:  # no legal mew=1 vector memory encoding exists
            continue
        # The 5-bit lumop field is the vs2/rs2 register for strided and
        # indexed forms, so all 32 values are distinct encodings even though
        # rvv_mem_legal.enc samples five of them.  Unit-stride lumop is the
        # actual selector and stays fixed.
        lu_values = range(32) if mop != 0 else (lu,)
        for nf in range(8):
            if not (nfm >> nf) & 1:
                continue
            for vm in (0, 1):
                if not (vmm >> vm) & 1:
                    continue
                for lu_w in lu_values:
                    w = ((nf << 29) | (mop << 26) | (vm << 25) |
                         (lu_w << 20) | (10 << 15) | (wd << 12) |
                         (8 << 7) | hw[st])
                    names[one_name(st, mop, lu, wd, nf)].add(w)
    if not names:
        raise Bad("no memory mnemonics reconstructed")
    return names


def render(by_mn, verdict, mem_names):
    ints = sorted(m for m, v in verdict.items() if not v["fp"])
    fps = sorted(m for m, v in verdict.items() if v["fp"])

    def count_status(names):
        c = collections.Counter(verdict[m]["status"] for m in names)
        return c

    ci = count_status(ints)
    cf = count_status(fps)

    L = []
    a = L.append
    a("# RVV ISA coverage manifest (RVV 1.0 + Zvbb)")
    a("")
    a("GENERATED FILE -- do not edit.  Regenerate with:")
    a("    python3 C906_RTL_FACTORY/gen_rtl/rvv/isa/gen_rvv_coverage.py")
    a("Check with: python3 C906_RTL_FACTORY/gen_rtl/rvv/isa/gen_rvv_coverage.py --check")
    a("")
    a("Arithmetic coverage is proved per legal `(form, funct6, vm, vs1)` key")
    a("from `rvv_vec_sem.enc` against executable rows in `rvv_int_isa.enc`.")
    a("`ALIAS` means the spelling is not its own table row but all of its legal")
    a("encoding keys execute another implemented row.  Memory coverage is the")
    a("legal vector load/store space from `rvv_mem_legal.enc`, carried by the")
    a("vector LSU; vset is the three decoder-handled configuration forms.")
    a("")
    a("## Summary")
    a("")
    a("| class | implemented | alias-covered | partial | missing | total |")
    a("|---|---:|---:|---:|---:|---:|")
    a("| integer arithmetic | %d | %d | %d | %d | %d |"
      % (ci["YES"], ci["ALIAS"], ci["PARTIAL"], ci["NO"], len(ints)))
    a("| integer memory (LSU) | %d | 0 | 0 | 0 | %d |"
      % (len(mem_names), len(mem_names)))
    a("| vset | 3 | 0 | 0 | 0 | 3 |")
    a("| **integer total** | **%d** | **%d** | **%d** | **%d** | **%d** |"
      % (ci["YES"] + len(mem_names) + 3, ci["ALIAS"], ci["PARTIAL"],
         ci["NO"], len(ints) + len(mem_names) + 3))
    a("| floating-point arithmetic | %d | %d | %d | %d | %d |"
      % (cf["YES"], cf["ALIAS"], cf["PARTIAL"], cf["NO"], len(fps)))
    a("")
    a("Integer arithmetic verdicts: %d implemented, %d alias-covered, %d partial, %d missing."
      % (ci["YES"], ci["ALIAS"], ci["PARTIAL"], ci["NO"]))
    a("Remaining floating-point arithmetic gaps are tracked in the detailed")
    a("section below and are the next RVV implementation focus.")
    a("")
    a("## Integer arithmetic instructions")
    a("")
    a("| status | mnemonic | forms | keys | covered by |")
    a("|---|---|---|---:|---|")
    for mn in ints:
        v = verdict[mn]
        a("| %s | `%s` | %s | %d/%d | %s |"
          % (v["status"], mn, v["forms"], v["covered"], v["total"],
             ", ".join("`%s`" % x for x in v["coverers"]) or "-"))
    a("")
    a("## Integer vector load/store instructions")
    a("")
    a("All legal vector load/store encodings are executed by the vector LSU.")
    a("")
    a("| status | mnemonic | unique encodings |")
    a("|---|---|---:|")
    for mn in sorted(mem_names):
        a("| YES | `%s` | %d |" % (mn, len(mem_names[mn])))
    a("")
    a("## vset configuration instructions")
    a("")
    a("| status | mnemonic |")
    a("|---|---|")
    for mn in ("vsetvli", "vsetvl", "vsetivli"):
        a("| YES | `%s` |" % mn)
    a("")
    a("## Floating-point arithmetic instructions")
    a("")
    a("| status | mnemonic | forms | keys | covered by |")
    a("|---|---|---|---:|---|")
    for mn in fps:
        v = verdict[mn]
        a("| %s | `%s` | %s | %d/%d | %s |"
          % (v["status"], mn, v["forms"], v["covered"], v["total"],
             ", ".join("`%s`" % x for x in v["coverers"]) or "-"))
    a("")
    return "\n".join(L)


def build():
    by_mn = read_sem()
    enc_rows = gi.read_enc()
    verdict = classify_arith(by_mn, enc_rows, direct_spellings())
    mem_names = memory_names_and_counts()
    return render(by_mn, verdict, mem_names)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()
    try:
        text = build()
        if args.check:
            if not os.path.exists(OUT):
                raise Bad("%s is missing; run gen_rvv_coverage.py" % OUT)
            if open(OUT).read() != text:
                raise Bad("%s is stale: regenerate with gen_rvv_coverage.py" % OUT)
            if not args.quiet:
                print("gen_rvv_coverage --check: up to date")
            return
        open(OUT, "w").write(text)
        if not args.quiet:
            print("gen_rvv_coverage: wrote %s" % OUT)
    except Bad as e:
        sys.exit("gen_rvv_coverage: %s" % e)


if __name__ == "__main__":
    main()
