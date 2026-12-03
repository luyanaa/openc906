# R2b investigation: the map, and what is left

Written after the investigation reached a state where every symptom of the two-beat R2b probe
program is explained by a located mechanism, each with the run that measured it.  Nothing in
this file is inferred from memory: each line names the probe and the commit whose log shows it.

## The program and its verdict

`sw x8 (0x1000..0x101C) -> vsetvli e32,m1 -> vle32.v v8,(0x1000) -> vle32.v v9,(0x1010) ->
vadd.vi v8 -> vadd.vi v9 -> vse32.v v8,(0x2000) -> sw 0x111,(0x3000) -> lw -> sw 0x3008 ->
vse32.v v9,(0x2010) -> sw 0x222,(0x3004) -> checks`.

Baseline with `rvv_mem_via_lsu = 1` and the vector path through the shared LSU:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00     the eight scalar stores are all there (the
R2B src 1010: 55 66 77 88                   first dump only ever covered bytes 0..15)
R2B dst 2000: 12 23 34 45                   first group right
R2B dst 2010: 01 01 01 01                   second group is vadd of zero: v9 was never loaded
R2B sig 3000: 0111 0000                     marker after the first store only
```

## Symptom -> mechanism -> evidence

| # | symptom | mechanism | evidence | state |
|---|---|---|---|---|
| 1 | first group's beat 2 read the wrong half | `dc_hit_lfb_vreg_x` matched 64B, so 0x1008 claimed the entry of 0x1000 and the half was chosen from the entry's own address | `1a9709b` (A/B: dst `12 23 12 23` -> `12 23 34 45`) | fixed |
| 2 | scalar FP load/store never issued | `vector_beat_only` was `ag_func[11] \| ag_func[10]`, and every `FUNC_*_F*` has bit 10 set, so FLD/FSD were claimed by the vector path and required a beat they could never get | `9ba7cfa` (static argument + inert where measurable) | fixed |
| 3 | fills "never returned" | not true: the fill buffer drains, every entry created is served, and a response is attributed by the rid FIFO recorded at AR time | `192a881` (DBG48/46: buffer empty at 19.955M) | hypothesis closed |
| 4 | four scalar stores "missing" | not true: the dump read one byte lane per 16 bytes; the second group lives at index 0x101 and had never been printed | `1950fe3` (dump extended; both states show all eight) | hypothesis closed |
| 5 | second `vle32` never executes | the IDU selects it for one cycle while the sequencer is still walking; `rvv_lsu_seq_req` is false for `!busy` alone and the pulse is not repeated | `61339e6`, `2bad408`, `fcbf5df` (DBG50/52/53/55) | located |
| 6 | beat address = next access's base + this walk's offset | the request-buffer entry is also written from the staged instruction (`ag_inst_vld && ag_stall`), so one entry serves two accesses | `d536040`, `d8d068b` (DBG56: `addr=1018 off=0008 src0=1010`) | located |
| 7 | load path | fixed once the walk owns its base and its first-beat offset, selected by the identity `vec_acc_vld` rather than by the level `ag_pipe_vls` | `ba31fee` (DBG56: 0x1000 then 0x1008; v8 = 11 22 33 44) | measured fixed (uncommitted) |
| 8 | first store's address still wrong | the base latch is still reloaded while a walk is in flight, and the store's beat 1 offset came out as 16 | `0976ed5` (DBG56/57 at 17605000) | open |
| 9 | `vstart` used a relative element index | `slot_b = rel & (perb-1)` with `rel` from `vstart` | `befcc3a`/`e69cd26` series | fixed |

## What remains, in order

1. **The walk's descriptor must be private and complete before its first beat**: base, start
   offset, element count, byte enables, `last`, latched at the access's start and selected by
   "this walk" (a tag), not by a per-cycle level.  Item 7 shows the base half working; item 8
   is the same defect one level down (the latch's own load event).
2. **Back-pressure**: `lsu_idu_full` must cover `rvv_lsu_seq_busy`, otherwise a vector access is
   selected for exactly one cycle and dropped (item 5).  Implemented and measured together with
   item 7; it must be committed as a pair with item 1, with a negative control for each.
3. **Store completion in three phases**: `STORE_DATA_TAKEN` (DC took the data), `STORE_ACCEPTED`
   (address/data/mask in the STB), `DRAINED` (ordering point).  `st_vld && st_ack` today
   conflates the first two.
4. **Response identity**: `deliv_cnt` -> instruction epoch + beat tag; the first walk already
   counted a third delivery (`deliv=3 idx=2`) after its own end.
5. **`ag_xx_no_op` / FENCE**: `!vsplit_on` is a window, not a count of what is in flight.

## Verified state of the tree

* HEAD passes the core smoke with every opt-in probe in `tb.v`: `RVV_R2_PASS` + `RVV_R3_PASS`
  (`43b5293`); the unit suite does not compile the tb and last measured 71 PASS / 0 FAIL.
* `rvv_mem_via_lsu = 1'b0`, and the RTL is byte-identical to `9ba7cfa`; the only differences in
  the tree are `tb.v`'s opt-in probes and `rvv/regress/*.md`.
* No experimental edit of this investigation is in the tree: every one was measured and then
  reverted, and each is documented with its numbers.

## How to reproduce any of it

```
python3 ~/rvv_tmp/sw.py on                 # rvv_mem_via_lsu = 1'b1, marked LOCAL EXPERIMENT
bash ~/rvv_tmp/b.sh                        # ~5 min, prints BUILD_OK
cp /grid/openc906/smart_run/vwork/obj_dir/Vtb ~/rvv_tmp/r2/Vtb
cd ~/rvv_tmp/r2 && ./Vtb +RVV_R2B_SMOKE +RVV_DBG<nn>
```

Probes are all opt-in and change-triggered (never `$time` windows -- those silently printed
nothing twice): 8, 10, 12-20, 22-28, 37-57.
