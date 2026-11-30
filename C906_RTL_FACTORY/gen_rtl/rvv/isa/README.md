# rvv/isa — the decode table and where it comes from

One question, one answer: *what does this vector encoding do?* Before this
directory existed the answer lived in two independently hand-maintained files —
`aq_rvv_decd.v` decided legality, `aq_rvv_uop_map.v` decided the operation — and
nothing related them. That is how `vmseq.vv` came to execute as an unsigned
less-than while `vmsltu.vv` trapped.

## Artifacts

| file | kind | maintained by | contains |
|---|---|---|---|
| `rvv_int_isa.tbl` | source | **a human** | mnemonic → operation. No encodings. |
| `rvv_int_isa.enc` | generated, committed | `gen_rvv_isa.py --encode` | mnemonic → form, funct6. Read from a RISC-V assembler. |
| `../rtl/aq_rvv_isa_tbl.vh` | generated, committed | `gen_rvv_isa.py` | the Verilog table `rvv_isa_lookup()`. |

```
rvv_int_isa.tbl ──[--encode, needs llvm-mc]──> rvv_int_isa.enc
                                                      │
                                    [default, python only]
                                                      ▼
                                        ../rtl/aq_rvv_isa_tbl.vh
```

The split exists so the drift check runs on machines without a RISC-V
toolchain: the regression host only needs python.

## Adding an instruction

1. Add a row to `rvv_int_isa.tbl` naming the mnemonic and the engine operation.
2. Implement that operation in `aq_rvv_lane.v` / `aq_rvv_int_mdu.v`.
3. `python3 gen_rvv_isa.py --encode` — fails loudly if the assembler does not
   recognise the mnemonic, if it disagrees about the operand form, or if two
   rows claim the same encoding.
4. `python3 gen_rvv_isa.py` to rewrite the Verilog table.
5. `./regress/run_unit.sh` — `tb_aq_rvv_isa_tbl` sweeps every encoding and
   `gen_rvv_isa.py --check` confirms the committed files agree.

Leaving an instruction *out* of the table is how it is made to trap. There is
no second list that has to agree.

## Why the assembler is the oracle

`--encode` never stores a funct6 that a human typed. `vmsltu.vv` is `0x1a` and
`vmsgtu.vv` is a pseudoinstruction that expands to `vmsltu.vv` with swapped
operands; that distinction is not something to remember, so it is looked up.

`llvm-mc` 23.1 with `+v,+zvbb` is the reference used to produce the committed
`.enc`. Any assembler that accepts the mnemonics works:

```sh
RVV_LLVM_MC=/path/to/llvm-mc python3 gen_rvv_isa.py --encode
```

## What this does not cover yet

The table is authoritative for **execution**, not for **decode legality**.
`aq_rvv_decd.v` still owns the legality rules (operand-form availability,
group alignment, overlap, `vstart` constraints) and still hand-writes them. A
legal-but-unimplemented encoding therefore decodes as legal and traps at the
table, which is the intended behaviour, but the classes of defect that live on
the decoder side — compare-group selectors, `VFUNARY0` conversion grouping,
reserved-encoding acceptance — remain to be generated from this same table.
