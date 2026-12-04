import re
p = "/home/yanlu/rvv_tmp/mk_r2b.py"
s = open(p).read()
a = """    emit(addi(t4, x0, 0x5a5))      # signature: every comparison passed"""
assert s.count(a) == 1, s.count(a)
b = """    # signature: every comparison passed.  0x5a5a does not fit in a 12-bit signed
    # immediate, so it has to be built as two instructions; emitting addi with it
    # silently sign-extends it into 0xfffffa5a and no run can ever match the tb.
    emit(lui(t4, 0x6))             # 0x5a5a = (0x6 << 12) + (-0x5a6)
    emit(addi(t4, t4, -0x5a6))"""
s = s.replace(a, b)
a2 = """    emit(addi(t4, x0, 0xbad))"""
assert s.count(a2) == 1
b2 = """    emit(lui(t4, 0x1))             # 0x0bad = (0x1 << 12) + (-0x453)
    emit(addi(t4, t4, -0x453))"""
s = s.replace(a2, b2)
open(p, "w").write(s)
print("p254 ok")
