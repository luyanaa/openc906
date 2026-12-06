#!/bin/bash
# ab.sh <vtb-binary> <label> -- run the 18-case RVV_R2B set, one line per case:
#   <case> <label> <first sig/pass/fail line>
# Tracked twin of the git-ignored staging copy at smart_run/vwork/rvv/bin/ab.sh;
# the case set's manifest, recipes and expected signatures are pinned in
# r2b_caseset.md, next to this script.  Case dirs default to the git-ignored
# staging tree; override with CASES=<dir>.
ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
B="$(readlink -f "$1")"
L="$2"
H=$(md5sum "$B" | cut -c1-8)
CASES="${CASES:-$ROOT/smart_run/vwork/rvv/cases}"
for n in dr_2 brskip br2 v8b r2 r2t vl_all8 vl_c2 vl_d0 gap fgap fmark fence fence2 branch dr_cd_ld dr_novec dr_st; do
  dd="$CASES/$n"
  cp "$B" "$dd/vt_$H"
  r=$( cd "$dd" && timeout 900 ./vt_$H +RVV_R2B_SMOKE 2>&1 | grep -E -m1 "R2B sig|RVV_R2b_PASS|RVV_R2b_FAIL" )
  printf "%-9s %-9s %s\n" "$n" "$L" "${r:-NO-OUTPUT}"
done
