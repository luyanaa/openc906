#!/usr/bin/env python3
"""Decode the fence test's inst.pat back to mnemonics, to check the assembler output.

usage: dis_fence.py <inst.pat>
"""
import io
import sys

pat = [ln.strip() for ln in io.open(sys.argv[1]).read().split("\n") if ln.strip()]
words = [int.from_bytes(bytes.fromhex(s), "little") for s in pat]

REGS = ("zero ra sp gp tp t0 t1 t2 s0 s1 a0 a1 a2 a3 a4 a5 a6 a7 "
        "s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 t3 t4 t5 t6").split()

def sx(v, bits):
    return v - (1 << bits) if v >> (bits - 1) & 1 else v

for i, w in enumerate(words):
    pc = i * 4
    op = w & 0x7f
    rd = (w >> 7) & 0x1f
    f3 = (w >> 12) & 7
    rs1 = (w >> 15) & 0x1f
    rs2 = (w >> 20) & 0x1f
    f7 = w >> 25
    if w == 0x0d02f057:
        s = "vsetvli zero,t0,e32,m1,ta,ma"
    elif w == 0x0ff0000f:
        s = "FENCE iorw,iorw"
    elif op == 0x13:
        s = "addi %s,%s,%d" % (REGS[rd], REGS[rs1], sx((w >> 20) & 0xfff, 12))
    elif op == 0x03:
        s = "lw %s,%d(%s)" % (REGS[rd], sx((w >> 20) & 0xfff, 12), REGS[rs1])
    elif op == 0x23:
        imm = ((w >> 25) << 5) | ((w >> 7) & 0x1f)
        s = "sw %s,%d(%s)" % (REGS[rs2], sx(imm, 12), REGS[rs1])
    elif op == 0x37:
        s = "lui %s,0x%x" % (REGS[rd], (w >> 12) & 0xfffff)
    elif op == 0x73:
        s = "csrs/csrrs csr=0x%x,%s" % ((w >> 20) & 0xfff, REGS[rs1])
    elif op == 0x63:
        imm = (((w >> 31) & 1) << 12) | (((w >> 25) & 0x3f) << 5) | \
              (((w >> 8) & 0xf) << 1) | (((w >> 7) & 1) << 11)
        off = sx(imm, 13)
        s = "bne %s,%s,-> 0x%02x" % (REGS[rs1], REGS[rs2], pc + off)
    elif op == 0x6f:
        imm = (((w >> 31) & 1) << 20) | (((w >> 12) & 0xff) << 12) | \
              (((w >> 20) & 1) << 11) | (((w >> 21) & 0x3ff) << 1)
        s = "jal x%d,-> 0x%02x" % (rd, pc + sx(imm, 21))
    elif op == 0x07:
        s = "vle32.v v%d,(%s)" % (rd, REGS[rs1])
    elif op == 0x27:
        s = "vse32.v v%d,(%s)" % (rs2, REGS[rs1])
    elif op == 0x57:
        s = "vadd.vi v%d,v%d,%d" % (rd, rs2, (w >> 15) & 0x1f)
    else:
        s = "?? opcode 0x%02x" % op
    print("0x%02x  %08x  %s" % (pc, w, s))
