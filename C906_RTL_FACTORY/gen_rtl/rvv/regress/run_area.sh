#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Area of the vector lane and its segmented incrementer.
#
#   ./run_area.sh            measure the working tree
#   ./run_area.sh <rev>      measure the tree at <rev> (exports it read-only)
#
# The flow is Gowin's, because the target part is a Gowin FPGA: synth_gowin
# maps to LUT1..LUT4 and to the wide-mux cells those parts have, so the counts
# are cells the device actually contains.  A plain `abc -lut 4` run reports a
# single $lut number and is kept for continuity with earlier figures.
#
# LUT sites is the number that matters for device utilisation: a Gowin LUT4
# site implements any function of up to four inputs, so LUT1..LUT4 each occupy
# one site.  Wide muxes (MUX2_LUT5/6) are separate primitives and are reported
# separately.
#
# Requires yosys on PATH (OSS CAD Suite: /shared/oss-cad-suite).
#------------------------------------------------------------------------------
set -uo pipefail

REV=${1:-}
HERE=$(cd "$(dirname "$0")" && pwd)
RVV=$(cd "$HERE/.." && pwd)
SRC="$RVV/rtl"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# The rejected carry-select incrementer lives here as a reference so the number
# in README.md can be re-measured rather than taken on trust.
if [ "$REV" = "inc2" ]; then
    cp "$HERE/area/inc2_carry_select.v" "$WORK/aq_rvv_inc_seg.v"
    for f in aq_rvv_lane.v aq_rvv_adder64.v aq_rvv_prefix4.v aq_rvv_prefix8.v \
             aq_rvv_shifter.v aq_rvv_sh_stage.v aq_rvv_cfig.h; do
        cp "$RVV/rtl/$f" "$WORK/$f"
    done
    SRC="$WORK"
    echo "== INC2 (carry-select incrementer, not in the design)"
elif [ -n "$REV" ]; then
    for f in aq_rvv_lane.v aq_rvv_adder64.v aq_rvv_prefix4.v aq_rvv_prefix8.v \
             aq_rvv_inc_seg.v aq_rvv_shifter.v aq_rvv_sh_stage.v aq_rvv_cfig.h; do
        git -C "$RVV" show "$REV:C906_RTL_FACTORY/gen_rtl/rvv/rtl/$f" > "$WORK/$f" 2>/dev/null \
            || git -C "$(git -C "$RVV" rev-parse --show-toplevel)" show \
                 "$REV:C906_RTL_FACTORY/gen_rtl/rvv/rtl/$f" > "$WORK/$f" || exit 1
    done
    SRC="$WORK"
    echo "== rev $REV"
else
    echo "== working tree"
fi

LANE="$SRC/aq_rvv_lane.v $SRC/aq_rvv_adder64.v $SRC/aq_rvv_prefix4.v \
      $SRC/aq_rvv_prefix8.v $SRC/aq_rvv_inc_seg.v $SRC/aq_rvv_shifter.v \
      $SRC/aq_rvv_sh_stage.v"

area () {
    top=$1; shift
    yosys -p "read_verilog -I $SRC $*; synth_gowin -top $top -json $WORK/o.json; stat" \
        2>/dev/null > "$WORK/log"
    # stat prints once per hierarchy level, so only the last block (the top) counts
    awk -v t="$top" '
        /Printing statistics/ {delete n; delete m}
        /^ +[0-9]+ +LUT[1-4]$/ {n[substr($2,4,1)] += $1}
        /^ +[0-9]+ +MUX2_LUT[56]$/ {m[substr($2,9,1)] += $1}
        END {sites = n[1]+n[2]+n[3]+n[4];
             printf "  %-16s LUT1 %5d  LUT2 %5d  LUT3 %5d  LUT4 %5d  sites %6d  mux5 %5d  mux6 %4d\n",
                    t, n[1], n[2], n[3], n[4], sites, m[5], m[6]}' "$WORK/log"
}

area aq_rvv_inc_seg "$SRC/aq_rvv_inc_seg.v"
area aq_rvv_lane    $LANE
