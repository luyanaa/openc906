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

# The decode table is generated and committed; fail early if the committed
# copy is not what rvv_int_isa.tbl and rvv_int_isa.enc produce.  This needs no
# RISC-V assembler, so it runs here as well as on a workstation.
for gen in gen_rvv_isa gen_rvv_legal gen_rvv_mem gen_rvv_sem gen_rvv_mem_sem gen_rvv_coverage; do
  if [ -f "$RVV/isa/$gen.py" ]; then
    if python3 "$RVV/isa/$gen.py" --check --quiet >"$OUT/$gen.log" 2>&1; then
      echo "PASS $gen --check"
      pass=$((pass + 1))
    else
      echo "FAIL $gen --check (generated file drift, see $OUT/$gen.log)"
      sed -n "1,5p" "$OUT/$gen.log"
      fail=$((fail + 1))
    fi
  fi
done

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

  # Some tests exercise a generated header rather than a module, e.g.
  # tb_aq_rvv_isa_tbl -> rtl/aq_rvv_isa_tbl.vh.  Those compile standalone.
  if [ -f "$RTL/$dut" ]; then
    srcs=("$RTL/$dut" "$tb")
  elif [ -f "$RVV/rtl/${name#tb_}.vh" ]; then
    srcs=("$tb")
  else
    echo "SKIP $name (no $dut)"
    skip=$((skip + 1))
    continue
  fi

  # -y lets a DUT pull in sibling blocks (aq_idu_id_decd -> aq_rvv_decd;
  # the rf backend chain -> the vidu file and the clk cell)
  if ! iverilog -g2012 -I "$RVV/rtl" -I "$RVV/tb" -I "$RTL/idu/rtl" -I "$RTL/iu/rtl" \
       -y "$RVV/rtl" -y "$RTL/idu/rtl" -y "$RTL/iu/rtl" -y "$RTL/vidu/rtl" -y "$RTL/clk/rtl" \
       -o "$OUT/$name.vvp" "${srcs[@]}" >"$log" 2>&1; then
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
