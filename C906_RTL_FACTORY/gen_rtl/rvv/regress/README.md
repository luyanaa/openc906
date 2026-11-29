# RVV regression

Two levels, matching the state of the RVV bring-up:

1. **Unit level** (`run_unit.sh`) — runs every `rvv/tb/tb_<name>.v` against a
   DUT named `<name>.v`. The DUT is looked up in `rvv/rtl` first, then in any
   other block's `rtl/` directory (integration tests such as
   `tb_aq_idu_id_decd`). A test passes when it prints a line starting with
   `PASS`.
2. **Architectural level** (`gen_vectors.sh`) — generates the
   [chipsalliance/riscv-vector-tests](https://github.com/chipsalliance/riscv-vector-tests)
   suite for the target configuration, checked out at `deps/riscv-vector-tests`:

   | knob | value | why |
   |------|-------|-----|
   | `VLEN` | 128 | architectural vector length (vlenb = 16) |
   | `XLEN` | 64 | ELEN follows XLEN in this generator, so ELEN = 64 |
   | `MODE` | machine | bare-metal bring-up first |
   | `TEST_MODE` | self | self-checking binaries; `cosim` once a co-simulator exists |

   Prerequisites are `go >= 1.19`, `riscv64-unknown-elf-gcc` with RVV 1.0 and
   `zvl128b`, and `spike`. `gen_vectors.sh --check` reports what is missing.

## Current state

The RVV 1.0 **decode** is complete in `rvv/rtl/aq_rvv_decd.v`:

* every OP-V and vector load/store encoding from riscv-v-spec 1.0, including
  `vsetvli`/`vsetvl`/`vsetivli`, whole-register and mask memory, `vmv<nr>r`,
  `vrgatherei16`, `vfcvt`/`vfwcvt`/`vfncvt` (including `rtz` and `rod`),
  `vfrsqrt7`/`vfrec7`;
* the architectural read/write set (including `vd` as merge/accumulator
  source, `v0` as the mask/carry input, reductions reading `vs1[0]`), and a
  canonical micro-op `{form, funct6, vm, subop}`/memory descriptor;
* reserved-encoding, register-group alignment/range, destination/source
  overlap, SEW/LMUL, widening/narrowing, FP state/rounding, and `vstart`
  rules.

The IDU dispatch item (`decd_sel[5]`, dispatch code `6'h20`) and the full
3-bit `vtype` path from CP0 are wired. `misa.V` is still hardwired 0, so the
IDU traps every vector opcode; `RVV_MISA_V_EN` in `aq_idu_id_decd.v` is the
cut-over switch once the datapath exists.

The architectural suite cannot run on the core yet:

1. The execute/memory blocks are the 0.7.1 releases. They consume the legacy
   2-bit `DIS_VEC_VLMUL/VSEW` view and the old `FUNC_V*` space; the RVV 1.0
   micro-op and 3-bit `vtype` need to replace that interface.
2. The CP0 `vset*` execution path is still tied off (`aq_cp0_vector_inst`,
   `aq_cp0_iui`, `cp0_top`); only the decode/CSR state exists.
3. `misa.V` is hardwired 0 and `mstatus.VS` starts Off.

After those three items the generated binaries become the acceptance suite;
until then the runner reports the missing pieces instead of silently passing.

Layout:

```
rvv/regress/
  run_unit.sh        # unit-level regression (iverilog), exit != 0 on failure
  gen_vectors.sh     # riscv-vector-tests generator wrapper with --check
  run_all.sh         # unit tests, plus vectors when WITH_VECTORS=1
  out/               # logs and vvp binaries (git-ignored)
```
