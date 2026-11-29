# RVV regression

Two levels, matching the state of the RVV bring-up:

1. **Unit level** (`run_unit.sh`) — runs every `rvv/tb/tb_<name>.v` against
   `rvv/rtl/<name>.v` with iverilog. A test passes when it prints a line
   starting with `PASS`. This works today (aq_rvv_csr) and grows with each new
   RVV block (register file, sequencer, ALU slice, memory unit).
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

The architectural suite cannot run on the core yet: the vector
decode/dispatch path is still disabled (`misa.V = 0`, `decd_vec_inst = 0`,
`aq_cp0_float_csr` keeps `vill = 1`), so there is no DUT for `vadd.vv` and
friends. The generated binaries become the acceptance suite once the RVV
datapath (P2) can execute instructions; until then the runner reports the
missing pieces instead of silently passing.

Layout:

```
rvv/regress/
  run_unit.sh        # unit-level regression (iverilog), exit != 0 on failure
  gen_vectors.sh     # riscv-vector-tests generator wrapper with --check
  run_all.sh         # unit tests, plus vectors when WITH_VECTORS=1
  out/               # logs and vvp binaries (git-ignored)
```
