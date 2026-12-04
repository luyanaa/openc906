p = "C906_RTL_FACTORY/gen_rtl/rvv/regress/r2b_shared_lsu.md"
s = open(p).read()
anchor = "the vector RF port is shared and the sequencer only\nwaits for the engine at the *start* of a walk (`S_WAITENG`), not between beats.\n"
assert s.count(anchor) == 1, s.count(anchor)
add = anchor + """
### Correction (step 2ai): the RF read is not at fault, the response is

`+RVV_DBG36` (every delivery the sequencer sees) settles it.  On the two-access
program the second beat's response arrives **twice**:

```
17215000 D deliv=1 data=0000002200000011 dcpa=1010 bv=ff   <- stale, same data as beat 0
17325000 D deliv=2 data=0000006600000055 dcpa=1010 bv=ff   <- correct, 1100 ns later
```

The stale one is taken (it is next in order), so `v8` beat 1 gets beat 0's payload and
every later stage is consistent with it.  The RF port addressing, `rd_lat`,
`rw_beat_dw` and `beat_ele` are all correct; the doubleword handed over was wrong.
Both deliveries carry the beat's own address, so a consumer-side address guard cannot
filter the stale one -- the LFB must not assert `data_vld` against a previous line's
`rdata`.  Details and the LFB0 plan: `r2b_beat_delivery.md`.
"""
s = s.replace(anchor, add)
open(p, "w").write(s)
print("p244 ok")
