p='/tmp/p212_tb.v'
s=open(p).read()
old = """    $fatal(1, "RVV_R2_FAIL 2000=%h %h %h %h",
           `RTL_MEM.ram0.mem[19'h00200], `RTL_MEM.ram4.mem[19'h00200],
           `RTL_MEM.ram8.mem[19'h00200], `RTL_MEM.ram12.mem[19'h00200]);"""
assert s.count(old)==1, 'R2 fail anchor'
new = """    $fatal(1, "RVV_R2_FAIL 2000=%h %h %h %h | 1000=%h %h %h %h 1010=%h %h %h %h",
           `RTL_MEM.ram0.mem[19'h00200], `RTL_MEM.ram4.mem[19'h00200],
           `RTL_MEM.ram8.mem[19'h00200], `RTL_MEM.ram12.mem[19'h00200],
           `RTL_MEM.ram0.mem[19'h00100], `RTL_MEM.ram4.mem[19'h00100],
           `RTL_MEM.ram8.mem[19'h00100], `RTL_MEM.ram12.mem[19'h00100],
           `RTL_MEM.ram0.mem[19'h00101], `RTL_MEM.ram4.mem[19'h00101],
           `RTL_MEM.ram8.mem[19'h00101], `RTL_MEM.ram12.mem[19'h00101]);"""
s = s.replace(old, new)
open(p,'w').write(s)
print('fail message widened')
