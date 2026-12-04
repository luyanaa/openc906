import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p).read()

old1 = """    if (`RTL_MEM.ram0.mem[19'h00300] !== 8'h5a ||"""
new1 = """    if (`RTL_MEM.ram0.mem[19'h00201]  !== 8'h56 ||
        `RTL_MEM.ram1.mem[19'h00201]  !== 8'h00 ||
        `RTL_MEM.ram4.mem[19'h00201]  !== 8'h67 ||
        `RTL_MEM.ram8.mem[19'h00201]  !== 8'h78 ||
        `RTL_MEM.ram12.mem[19'h00201] !== 8'h89)
      $fatal(1, "RVV_R2B_FAIL second group=%h %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00201],  `RTL_MEM.ram1.mem[19'h00201],
             `RTL_MEM.ram4.mem[19'h00201],  `RTL_MEM.ram8.mem[19'h00201],
             `RTL_MEM.ram12.mem[19'h00201]);
    if (`RTL_MEM.ram0.mem[19'h00300] !== 8'h5a ||"""
assert s.count(old1) == 1
s = s.replace(old1, new1)

old2 = """    $display("R2B sig 3000: %h%h %h%h %h%h %h%h vs=%b","""
new2 = """    $display("R2B dst2 2010: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00201],  `RTL_MEM.ram4.mem[19'h00201],
             `RTL_MEM.ram8.mem[19'h00201],  `RTL_MEM.ram12.mem[19'h00201]);
    $display("R2B sig 3000: %h%h %h%h %h%h %h%h vs=%b","""
assert s.count(old2) == 1
s = s.replace(old2, new2)
io.open(p, "w").write(s)
print("tb checks extended to the second group")
