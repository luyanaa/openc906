import io
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = io.open(P).read()
old = """    // The data may be presented while the stage is still free: the DC takes it
    // in the cycle it creates the access.  What must not happen is presenting
    // while the stage holds *another* access -- that is how a beat's data used
    // to be absorbed by the previous beat's store (measured, make-or-break for
    // the store path: taking it only once the stage is already ours leaves the
    // access stuck in the DC stage with its data never latched).
    // ... and not in a create cycle either: the DC clears dc_wdata_vld when it
    // creates an access (it will take a vector store's data afterwards), so
    // data offered then is dropped on the floor.
"""
new = """    // Store data is offered only while the stage holds *this beat's* access, and
    // not in a create cycle: the DC clears dc_wdata_vld when it creates an access
    // and takes a vector store's data afterwards (aq_lsu_dc.v:1592, :1551), so
    // data offered in the create cycle is dropped on the floor -- measured, the
    // access then sits in the stage for ever with wdv=0.  Offering it while the
    // stage holds *another* access is the other half of the same mistake: that is
    // how a beat's store data was absorbed by the previous beat's store.
"""
assert s.count(old) == 1
io.open(P, "w").write(s.replace(old, new))
print("comment corrected")
