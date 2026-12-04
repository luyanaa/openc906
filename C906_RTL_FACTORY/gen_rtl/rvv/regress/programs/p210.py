# R2/R3 with one address space: the vector programs read their operands from
# system memory and store their results into it, so the image has to be there and
# the checks have to read the same memory the scalar path sees.
p='/home/yanlu/rvv_tmp/p210_tb.v'
s=open(p).read()

# ---- 1. operand image at 0x1000 ------------------------------------------
old = """      `RTL_MEM.ram15.mem[i+32'h4000][7:0]  = mem_data_temp[j][ 7: 0];
      j = j+1;
    end
  end
"""
assert s.count(old)==1, 'init tail anchor'
new = """      `RTL_MEM.ram15.mem[i+32'h4000][7:0]  = mem_data_temp[j][ 7: 0];
      j = j+1;
    end

    // The vector programs load their operands from 0x1000/0x1010/0x1020.  Those
    // addresses used to be the vector side's private array; with one address
    // space they are ordinary system memory, so the image belongs here.  The
    // words are 128 bits wide and each ram lane is one byte of them, byte 0 in
    // ram0, and an e32 element is little-endian inside its lane group.
    if ($test$plusargs("RVV_R2_SMOKE") | $test$plusargs("RVV_R3_SMOKE")) begin
      if ($test$plusargs("RVV_R3_SMOKE")) begin
        vw[0] = 128'h0000_0007_8000_0000_0000_0003_ffff_fffe;
        vw[1] = 128'h0000_0000_ffff_ffff_ffff_ffff_0000_0003;
        vw[2] = 128'h0000_0008_0000_0007_0000_0006_0000_0005;
        vw[3] = 128'h0000_0000_0000_0000_0000_0000_0000_0005;
      end
      else begin
        vw[0] = 128'h0000_0004_0000_0003_0000_0002_0000_0001;
        vw[1] = 128'h0000_0028_0000_001e_0000_0014_0000_000a;
        vw[2] = 128'h0;
        vw[3] = 128'h0;
      end
      for (k = 0; k < 4; k = k + 1) begin
        `RTL_MEM.ram0.mem[19'h00100+k]  = vw[k][  7:  0];
        `RTL_MEM.ram1.mem[19'h00100+k]  = vw[k][ 15:  8];
        `RTL_MEM.ram2.mem[19'h00100+k]  = vw[k][ 23: 16];
        `RTL_MEM.ram3.mem[19'h00100+k]  = vw[k][ 31: 24];
        `RTL_MEM.ram4.mem[19'h00100+k]  = vw[k][ 39: 32];
        `RTL_MEM.ram5.mem[19'h00100+k]  = vw[k][ 47: 40];
        `RTL_MEM.ram6.mem[19'h00100+k]  = vw[k][ 55: 48];
        `RTL_MEM.ram7.mem[19'h00100+k]  = vw[k][ 63: 56];
        `RTL_MEM.ram8.mem[19'h00100+k]  = vw[k][ 71: 64];
        `RTL_MEM.ram9.mem[19'h00100+k]  = vw[k][ 79: 72];
        `RTL_MEM.ram10.mem[19'h00100+k] = vw[k][ 87: 80];
        `RTL_MEM.ram11.mem[19'h00100+k] = vw[k][ 95: 88];
        `RTL_MEM.ram12.mem[19'h00100+k] = vw[k][103: 96];
        `RTL_MEM.ram13.mem[19'h00100+k] = vw[k][111:104];
        `RTL_MEM.ram14.mem[19'h00100+k] = vw[k][119:112];
        `RTL_MEM.ram15.mem[19'h00100+k] = vw[k][127:120];
      end
    end
  end
"""
s = s.replace(old, new)

# declarations for the preload and the R3 readback
old = """integer r3_beat;"""
assert s.count(old)==1, 'r3 decl anchor'
s = s.replace(old, """integer r3_beat;
reg [127:0] vw [0:3];
integer k;
reg [63:0]  r3_got;
reg [18:0]  r3_idx;""")

# ---- 2. R2 result: system memory at 0x2000 -------------------------------
old = """  if (`RVV_MEM.mem[16'h0400] === 64'h0000_0016_0000_000B &&
      `RVV_MEM.mem[16'h0401] === 64'h0000_002C_0000_0021 &&
      `CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs === 2'b11) begin
    $display("RVV_R2_PASS");
  end
  else begin
    $fatal(1, "RVV_R2_FAIL out0=%h out1=%h", `RVV_MEM.mem[16'h0400], `RVV_MEM.mem[16'h0401]);
  end"""
assert s.count(old)==1, 'R2 check anchor'
new = """  // The vector store's result, in the memory the scalar path reads: 11,22,33,44
  // as four e32 elements at 0x2000.
  if (`RTL_MEM.ram0.mem[19'h00200]  === 8'h0b &&
      `RTL_MEM.ram4.mem[19'h00200]  === 8'h16 &&
      `RTL_MEM.ram8.mem[19'h00200]  === 8'h21 &&
      `RTL_MEM.ram12.mem[19'h00200] === 8'h2c &&
      `CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs === 2'b11) begin
    $display("RVV_R2_PASS");
  end
  else begin
    $fatal(1, "RVV_R2_FAIL 2000=%h %h %h %h",
           `RTL_MEM.ram0.mem[19'h00200], `RTL_MEM.ram4.mem[19'h00200],
           `RTL_MEM.ram8.mem[19'h00200], `RTL_MEM.ram12.mem[19'h00200]);
  end"""
s = s.replace(old, new)

# ---- 3. R3 result: 20 doublewords from 0x2000 ----------------------------
old = """    for (r3_beat = 0; r3_beat < 20; r3_beat = r3_beat + 1)
      if (`RVV_MEM.mem[16'h0400 + r3_beat] !== r3_expected(r3_beat))
        $fatal(1, "RVV_R3_FAIL beat=%0d got=%h expected=%h", r3_beat,
               `RVV_MEM.mem[16'h0400 + r3_beat], r3_expected(r3_beat));"""
assert s.count(old)==1, 'R3 check anchor'
new = """    // 20 doublewords from 0x2000: two per 128-bit system-memory word, the even
    // beat in bytes 0..7 and the odd one in bytes 8..15.
    for (r3_beat = 0; r3_beat < 20; r3_beat = r3_beat + 1) begin
      r3_idx = 19'h00200 + (r3_beat / 2);
      r3_got = (r3_beat % 2 == 0)
               ? {`RTL_MEM.ram4.mem[r3_idx],  `RTL_MEM.ram0.mem[r3_idx]}
               : {`RTL_MEM.ram12.mem[r3_idx], `RTL_MEM.ram8.mem[r3_idx]};
      if (r3_got !== r3_expected(r3_beat))
        $fatal(1, "RVV_R3_FAIL beat=%0d got=%h expected=%h", r3_beat,
               r3_got, r3_expected(r3_beat));
    end"""
s = s.replace(old, new)
open(p,'w').write(s)
print('tb moved to system memory')
