p = "C906_RTL_FACTORY/gen_rtl/rvv/regress/r2b_beat_delivery.md"
s = open(p).read()
a = """Also noted, and separate: the fail path's `sw` of 0x0bad reads back as `fbad ffff` from
the scalar side.  A stored 0x00000bad that reads back with the high bits set is a second,
independent defect (scalar store data path or the reset value of the unused byte lanes);
it is not the vector bug and has not been chased.""".replace("\n", "\n")
assert s.count(a) == 1, s.count(a)
b = """Also noted, and separate -- and **not** an RTL defect: the fail path's `sw` of 0x0bad
reads back as `fbad ffff` because `~/rvv_tmp/mk_r2b.py` encodes `li t4, 0x0bad` as a single
`addi`, whose 12-bit immediate is the sign-extended 0xa5a/0xbad, so the register really
holds 0xfffffbad.  The same applies to `li t4, 0x5a5a` (the pass signature).  The test
generator needs `lui+addi` for immediates above 0x7ff; until it does, the signature the
program writes is not 0x5a5a and the tb's pass check cannot succeed even when the data is
right."""
s = s.replace(a, b)
open(p, "w").write(s)
print("p253 ok")
