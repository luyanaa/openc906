p = "/home/yanlu/rvv_tmp/mk_r2b.py"
s = open(p).read()
a = """    emit(vse32(8, a1))             # vse32.v v8, (a1)
    emit(vse32(9, a4))             # vse32.v v9, (a4)   <- back to back"""
assert s.count(a) == 1, s.count(a)
b = """    emit(vse32(8, a1))             # vse32.v v8, (a1)
    # Progress markers: a scalar store right after each vector step says how far the
    # machine got.  sig word 0 = 0x0111 means the first vector store completed, word 1
    # = 0x0222 means the second one did, word 2 = the value a scalar load reads back
    # from the first destination.
    emit(addi(t4, x0, 0x111))
    emit(sw(t4, a2, 0))
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 8))
    emit(vse32(9, a4))             # vse32.v v9, (a4)   <- back to back
    emit(addi(t4, x0, 0x222))
    emit(sw(t4, a2, 4))"""
s = s.replace(a, b)
open(p, "w").write(s)
print("p263 ok")
