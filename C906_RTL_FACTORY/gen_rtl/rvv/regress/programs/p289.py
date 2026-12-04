import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = """    $display("R2B dst 2000: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00200],  `RTL_MEM.ram4.mem[19'h00200],
             `RTL_MEM.ram8.mem[19'h00200],  `RTL_MEM.ram12.mem[19'h00200]);
"""
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = ANCH + """    // The dump above covers bytes 0..15 only -- that is the first 16 bytes of the
    // region.  The program's second group lives in the *next* 128-bit word, so it
    // has never been printed or checked.  Print it, same byte lanes.
    $display("R2B src 1010: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00101],  `RTL_MEM.ram4.mem[19'h00101],
             `RTL_MEM.ram8.mem[19'h00101],  `RTL_MEM.ram12.mem[19'h00101]);
    $display("R2B dst 2010: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00201],  `RTL_MEM.ram4.mem[19'h00201],
             `RTL_MEM.ram8.mem[19'h00201],  `RTL_MEM.ram12.mem[19'h00201]);
"""
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
