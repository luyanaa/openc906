#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Full-core PPA baseline for openC906 (area, registers, timing proxy).
#
#   ./run_core_ppa.sh [rev ...]           # default rev: HEAD
#   FLOW=flat ./run_core_ppa.sh [rev ...] # full-core flat flow only
#   FLOW=hier ./run_core_ppa.sh [rev ...] # hierarchical no-flatten flow only
#   FLOW=both (default)                   # both flows; needed for the report
#
# The flow is Gowin FPGA synthesis-only (Yosys synth_gowin -noalu):
#   * export the revision's gen_rtl tree read-only into out/core_ppa/<rev>/tree;
#   * strip simulation-only $fatal tripwires and lower the runtime-bound
#     widen_beat/widen_mask loops in aq_rvv_beat_conv (a template revision
#     guard, never the working tree);
#   * read headers first, source files, and blackbox aq_f_spsram_* SRAM
#     wrappers so 17 SRAM macro instances / 583,552 bits are reported as macro
#     bits instead of being mapped into LUTRAM;
#   * synth_gowin -noalu maps LUT1..LUT4 (no ALU primitives, no wide muxes);
#     a plain ABC LUT4 script keeps full-core runtime tractable (the default
#     ABC9 run is too slow on the ~200k-cell core);
#   * flat flow (default flatten in coarse) gives the primary full-core totals
#     and JSON for timing; hier flow (-noflatten) gives the per-module
#     hierarchical stat table.  Strictly, flat totals are smaller than
#     no-flatten totals because parent constants propagate across hierarchy
#     once flattened; the two are reported separately, not mixed.
#
# Timing is a pre-placement synthesis-only proxy: LUT/DFF/RAM arcs are the
# maximum specify delays from Gowin cells_sim.v (ps); combinational SCCs are
# detected and cut; no place-and-route, clock tree, or macro timing is claimed.
#
# Requires yosys 0.70+ on PATH (OSS CAD Suite: /opt/oss-cad-suite/bin/yosys).
# Full run is ~22 min/rev (flat) + ~8 min/rev (hier); logs and JSON are under
# regress/out/core_ppa/<rev>/ (git-ignored).  The exported tree honours the
# aq_core compile-time switches from the environment (0/1):
#   RVV_MEM_VIA_LSU RVV_MISA_VECTOR RVV_SCALAR_FP_UFMA RVV_VECTOR_FP_UFMA
# Set RVV_MISA_VECTOR=1 for a measurement that keeps the vector datapath.
#------------------------------------------------------------------------------
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null || (cd "$HERE/../../../.." && pwd))
YOSYS=${YOSYS:-/opt/oss-cad-suite/bin/yosys}
[ -x "$YOSYS" ] || YOSYS=${YOSYS:-yosys}
command -v "$YOSYS" >/dev/null 2>&1 || { echo "missing yosys" >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "missing python3" >&2; exit 1; }
OUT=${OUT:-"$HERE/out/core_ppa"}
FLOW=${FLOW:-both}
case "$FLOW" in flat|hier|both) ;; *) echo "bad FLOW=$FLOW (flat|hier|both)" >&2; exit 2;; esac
mkdir -p "$OUT"

ABC_SCRIPT='+strash; &get -n; &fraig -x; &put; scorr; dc2; dretime; strash; dch -f; if -K 4'

export_tree() {
    local rev=$1 tree=$2
    rm -rf "$tree"; mkdir -p "$tree"
    git -C "$ROOT" archive "$rev" C906_RTL_FACTORY/gen_rtl C906_RTL_FACTORY/gen_rtl/filelists | tar -x -C "$tree" || return 1
    python3 - "$tree" <<'PY'
import glob, os, re, sys
tree = sys.argv[1]
core = tree + '/C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v'
if os.path.exists(core):
    cs = open(core).read()
    for key in ('RVV_MEM_VIA_LSU', 'RVV_MISA_VECTOR',
                'RVV_SCALAR_FP_UFMA', 'RVV_VECTOR_FP_UFMA'):
        val = os.environ.get(key)
        if val in ('0', '1'):
            cs2 = re.sub(r'(`define\s+%s\s+)[0-9]+' % key, r'\g<1>' + val, cs)
            if cs2 == cs and not re.search(r'`define\s+%s\s+%s\b' % (key, val), cs):
                raise SystemExit('failed to set %s=%s in exported aq_core.v' % (key, val))
            cs = cs2
    open(core, 'w').write(cs)
for f in glob.glob(tree + '/C906_RTL_FACTORY/gen_rtl/**/*.v', recursive=True):
    if '/tb/' in f: continue
    s = open(f).read(); o = s
    if '$fatal' in s:
        out = []
        for line in s.splitlines(True):
            if '$fatal' in line and not line.lstrip().startswith(('//', '/*')):
                line = re.sub(r'\$fatal\s*\([^;\n]*\)\s*;', ';', line)
            out.append(line)
        s = ''.join(out)
    if 'aq_rvv_beat_conv.v' in f and 'for (i = 0; i < de; i = i + 1)' in s:
        reps = [
('''            for (i = 0; i < de; i = i + 1) begin
                j = ph * de + i;
                case (s)''', '''            for (i = 0; i < 8; i = i + 1) begin
              if (i < de) begin
                j = ph * de + i;
                case (s)'''),
('''                3'd2: widen_beat[i*32 +: 32] = sv[31:0];
                default: widen_beat[i*64 +: 64] = sv;
                endcase
            end
        end
    endfunction''', '''                3'd2: widen_beat[i*32 +: 32] = sv[31:0];
                default: widen_beat[i*64 +: 64] = sv;
                endcase
              end
            end
        end
    endfunction'''),
('''            for (i = 0; i < de; i = i + 1) begin
                j = ph * de + i;
                if (j < 8) widen_mask[i] = m[j];
            end''', '''            for (i = 0; i < 8; i = i + 1) begin
              if (i < de) begin
                j = ph * de + i;
                if (j < 8) widen_mask[i] = m[j];
              end
            end''')]
        for a, b in reps:
            if a in s: s = s.replace(a, b, 1)
    if s != o:
        open(f, 'w').write(s)
PY
}

gen_scripts() {
    local rev=$1 tree=$2 outdir=$3
    python3 - "$tree/C906_RTL_FACTORY" "$tree" "$outdir" "$ABC_SCRIPT" <<'PY'
import glob, os, sys
cb, tree, outdir, abc = sys.argv[1:5]
files, hdrs, libs, incs = [], [], [], set()
for fl in [cb + '/gen_rtl/filelists/C906_asic_rtl.fl',
           cb + '/gen_rtl/filelists/tdt_dmi_top_rtl.fl']:
    for line in open(fl):
        line = line.strip()
        if not line or line.startswith('//'): continue
        line = line.replace('${CODE_BASE_PATH}', cb)
        if line.startswith(('+libext', '-y', '-v')): continue
        p = line.split()[0]
        if p.endswith('.v'):
            (libs if '/fpga/rtl/aq_f_spsram_' in p else files).append(p)
            incs.add(os.path.dirname(p))
        elif p.endswith(('.h', '.vh')):
            hdrs.append(p); incs.add(os.path.dirname(p))
for d in list(incs):
    for h in glob.glob(d + '/*.h') + glob.glob(d + '/*.vh'):
        if h not in hdrs: hdrs.append(h)
opts = ' '.join('-I' + d for d in sorted(incs))
read = ('read_verilog %s %s; read_verilog %s %s; read_verilog -lib %s;\n' %
        (opts, ' '.join(hdrs), opts, ' '.join(files), ' '.join(libs)))
abc_line = 'abc -lut 4 -script "%s"\n' % abc
flat = read + (
    'synth_gowin -noalu -top openC906 -run begin:map_luts\n'
    + abc_line +
    'opt_clean\n'
    'synth_gowin -noalu -top openC906 -run map_cells:check\n'
    'stat\n'
    'select -module openC906\n'
    'write_json -selected %s/flat.json\n' % outdir)
hier = read + (
    'synth_gowin -noalu -noflatten -top openC906 -run begin:map_luts\n'
    + abc_line +
    'opt_clean\n'
    'synth_gowin -noalu -noflatten -top openC906 -run map_cells:check\n'
    'stat\n'
    'hierarchy -top openC906 -purge_lib\n'
    'flatten\n'
    'opt_clean\n'
    'stat\n')
open(outdir + '/flat.ys', 'w').write(flat)
open(outdir + '/hier.ys', 'w').write(hier)
PY
}

run_yosys() {
    local rev=$1 flow=$2 outdir="$OUT/$1"
    "$YOSYS" -q -s "$outdir/$flow.ys" -l "$outdir/$flow.log" > "$outdir/$flow.out" 2>&1 || {
        echo "FAIL $rev ($flow): yosys failed" >&2
        tail -20 "$outdir/$flow.log" >&2
        return 1
    }
}

measure_rev() {
    local rev=$1 outdir="$OUT/$1"
    mkdir -p "$outdir"
    export_tree "$rev" "$outdir/tree" || { echo "FAIL $rev: export/tree" >&2; return 1; }
    gen_scripts "$rev" "$outdir/tree" "$outdir" || return 1
    local args=(--tag "$rev")
    if [ "$FLOW" = flat ] || [ "$FLOW" = both ]; then
        run_yosys "$rev" flat "$outdir" || return 1
        args+=(--flat-log "$outdir/flat.log" --flat-json "$outdir/flat.json")
    fi
    if [ "$FLOW" = hier ] || [ "$FLOW" = both ]; then
        run_yosys "$rev" hier "$outdir" || return 1
        args+=(--hier-log "$outdir/hier.log")
    fi
    python3 "$HERE/core_ppa_report.py" "${args[@]}" | tee "$outdir/summary.txt"
}

if [ $# -eq 0 ]; then set -- HEAD; fi
for rev in "$@"; do measure_rev "$rev" || exit 1; done
