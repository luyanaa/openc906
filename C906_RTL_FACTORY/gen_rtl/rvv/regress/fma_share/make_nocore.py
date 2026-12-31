#!/usr/bin/env python3
"""Generate the FP64-core-less variant of aq_rvv_scalar_fma.

The variant is the real scalar FP unit with its own FP64 core
(aq_rvv_fp_fma_top, EXP_W=11) removed: the core's operands leave as
ports and its result/flags come back in.  Nothing else is changed, so
the variant is the real scalar client of the shared-core prototype.

    python3 make_nocore.py [path-to-rtl-dir]
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RTL = sys.argv[1] if len(sys.argv) > 1 else \
    os.path.normpath(os.path.join(HERE, '..', '..', 'rtl'))
SRC = os.path.join(RTL, 'aq_rvv_scalar_fma.v')
DST = os.path.join(HERE, 'aq_rvv_scalar_fma_nocore64.v')

s = open(SRC).read()
s = s.replace('module aq_rvv_scalar_fma(',
              'module aq_rvv_scalar_fma_nocore64(', 1)
s = s.replace("""    output             ufma_rbus_fflags_vld
);""", """    output             ufma_rbus_fflags_vld,

    // shared FP64 core (layer 3) ports
    output [63:0]      core_a,
    output [63:0]      core_b,
    output [63:0]      core_c,
    output [105:0]     core_prod,
    output             core_fma,
    output [2:0]       core_rm,
    input  [63:0]      core_res,
    input  [4:0]       core_fl
);""")
old = """    aq_rvv_fp_fma_top #(.EXP_W(11), .FRAC_W(52), .W(162)) ufma64(
        .a_fp(a_ar), .b_fp(b_ar), .c_fp(c_ar),
        .prod(prod64), .fma(fused), .rm(rm_r),
        .result(res64_core), .fflags(fl64_core));"""
new = """    assign core_a    = a_ar;
    assign core_b    = b_ar;
    assign core_c    = c_ar;
    assign core_prod = prod64;
    assign core_fma  = fused;
    assign core_rm   = rm_r;
    wire [63:0] res64_core = core_res;
    wire [4:0]  fl64_core  = core_fl;"""
if old not in s:
    raise SystemExit('ERROR: the ufma64 instantiation was not found; the '
                     'scalar unit changed, update make_nocore.py')
s = s.replace(old, new)
open(DST, 'w').write(s)
print('wrote', DST)
