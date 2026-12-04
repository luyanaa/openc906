p='/tmp/p211_tb.v'
s=open(p).read()
old = """    if ($test$plusargs("RVV_R2_SMOKE") | $test$plusargs("RVV_R3_SMOKE")) begin
      if ($test$plusargs("RVV_R3_SMOKE")) begin"""
assert s.count(old)==1, 'guard anchor'
new = """    // The R2 case runs with no plusargs and R3 selects itself, so "not R2b" is
    // the R2 case; R2b writes its own operands with scalar stores and must not
    // be given an image.
`ifdef RVV_R2_SMOKE
    if (!$test$plusargs("RVV_R2B_SMOKE")) begin
      if ($test$plusargs("RVV_R3_SMOKE")) begin"""
s = s.replace(old, new)
old = """        `RTL_MEM.ram15.mem[19'h00100+k] = vw[k][127:120];
      end
    end
"""
assert s.count(old)==1, 'guard tail'
new = """        `RTL_MEM.ram15.mem[19'h00100+k] = vw[k][127:120];
      end
    end
`endif
"""
s = s.replace(old, new)
open(p,'w').write(s)
print('guard fixed')
