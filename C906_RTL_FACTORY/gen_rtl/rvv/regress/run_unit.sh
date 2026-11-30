#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Run the unit-level regressions under gen_rtl/rvv/tb.
#
# Every rvv/tb/tb_<name>.v is compiled with rvv/rtl/<name>.v (1:1 naming) and
# must print a line starting with "PASS" on success.
#
# Usage: ./run_unit.sh [-v]
#------------------------------------------------------------------------------
set -uo pipefail

RTL=$(cd "$(dirname "$0")/../.." && pwd)          # .../gen_rtl
RVV="$RTL/rvv"
OUT=${OUT:-"$RVV/regress/out"}
mkdir -p "$OUT"

pass=0
fail=0
skip=0

for tb in "$RVV"/tb/tb_*.v; do
  [ -e "$tb" ] || continue
  name=$(basename "$tb" .v)
  dut="rvv/rtl/${name#tb_}.v"
  log="$OUT/$name.log"

  # 1:1 naming normally resolves inside rvv/rtl; integration tests may
  # target a block in another directory (e.g. tb_aq_idu_id_decd).
  if [ ! -f "$RTL/$dut" ]; then
    for cand in "$RTL"/*/rtl/"${name#tb_}.v"; do
      if [ -f "$cand" ]; then
        dut="${cand#"$RTL"/}"
        break
      fi
    done
  fi

  if [ ! -f "$RTL/$dut" ]; then
    echo "SKIP $name (no $dut)"
    skip=$((skip + 1))
    continue
  fi

  # -y lets a DUT pull in sibling blocks (aq_idu_id_decd -> aq_rvv_decd)
  if ! iverilog -g2012 -I "$RVV/rtl" -I "$RVV/tb" -I "$RTL/idu/rtl" -I "$RTL/iu/rtl" \
       -y "$RVV/rtl" -y "$RTL/idu/rtl" -y "$RTL/iu/rtl" \
       -o "$OUT/$name.vvp" "$RTL/$dut" "$tb" >"$log" 2>&1; then
    echo "FAIL $name (compile)"
    fail=$((fail + 1))
    [ "${1:-}" = "-v" ] && tail -5 "$log"
    continue
  fi

  if ! vvp "$OUT/$name.vvp" >>"$log" 2>&1; then
    echo "FAIL $name (run)"
    fail=$((fail + 1))
    [ "${1:-}" = "-v" ] && tail -5 "$log"
    continue
  fi

  if grep -q '^PASS' "$log"; then
    echo "PASS $name"
    pass=$((pass + 1))
  else
    echo "FAIL $name (no PASS line)"
    fail=$((fail + 1))
    [ "${1:-}" = "-v" ] && tail -8 "$log"
  fi
done

echo "----------------------------------------"
echo "unit regression: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
