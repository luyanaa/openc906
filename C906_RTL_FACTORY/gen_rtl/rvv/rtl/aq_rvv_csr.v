/*Copyright 2020-2021 T-Head Semiconductor Co., Ltd.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

// &ModuleBeg; @24
//------------------------------------------------------------------------------
//                       RVV 1.0 vector CSRs and vset* unit
//------------------------------------------------------------------------------
// Configuration (see rvv/rtl/aq_rvv_cfig.h):
//   VLEN = 128 (vlenb = 16), ELEN = 64, DLEN = 64
//   LMUL 1/8 .. 8, VLMAX = VLEN/SEW * LMUL (max 128 for e8,m8)
//
// This block owns the architectural vector control state:
//   vtype  : {vill, vma, vta, vsew[2:0], vlmul[2:0]}   (RVV 1.0 layout;
//            vill is CSR bit 63, so the old 0.7.1 layout with two
//            reserved bits at [7:6] is gone)
//   vl     : 8 bits (VLMAX can be 128)
//   vstart : 7 bits
//   vxrm   : 2 bits, vxsat : 1 bit (also visible through vcsr)
//   vlenb  : 16
//
// vsetvli / vsetivli / vsetvl follow the RVV 1.0 rules:
//   - rs1 = x0              -> AVL = VLMAX
//   - AVL <= VLMAX          -> vl = AVL
//   - VLMAX < AVL < 2*VLMAX -> vl = ceil(AVL/2)
//   - AVL >= 2*VLMAX        -> vl = VLMAX
//   - reserved vtype (vsew[2], vlmul=100, or VLMAX < 1) -> vill = 1,
//     the rest of vtype is zeroed, vl = 0
//   - a successful vset* clears vstart
//
// The scalar core keeps misa.V = 0 until the execute/memory side of the
// RVV unit exists; this block is the control foundation for that work.
//------------------------------------------------------------------------------
// Configuration is kept local so the block compiles both standalone and
// inside the core filelist (iverilog does not resolve quoted includes
// relative to the source directory). aq_rvv_cfig.h mirrors these values.
`ifndef AQ_RVV_CFIG_H
`define AQ_RVV_CFIG_H
`define RVV_VLEN        128
`define RVV_VLENB       16
`define RVV_ELEN        64
`define RVV_DLEN        64
`define RVV_VLMAX_MAX   128
`define RVV_VL_W        8
`define RVV_VSTART_W    7
`define RVV_LMUL_W      3
`define RVV_SEW_W       3
`define RVV_BEATS_PER_REG 2
`define RVV_BEATS_MAX     16
`define RVV_VTYPE_VILL_BIT  63
`define RVV_VTYPE_VMA_BIT   7
`define RVV_VTYPE_VTA_BIT   6
`define RVV_VTYPE_VSEW_LSB  3
`define RVV_VTYPE_VLMUL_LSB 0
`endif

module aq_rvv_csr(
  cpurst_b,
  rvv_clk,
  vset_vld,
  vset_keep_vl,
  vset_avl_x0,
  vset_imm_vld,
  vset_uimm,
  vset_avl,
  vset_vtype,
  csr_vstart_we,
  csr_vstart_data,
  csr_vl_we,
  csr_vl_data,
  csr_vxrm_we,
  csr_vxsat_we,
  csr_vxsat_set,
  csr_vcsr_we,
  csr_wdata,
  rvv_vtype_value,
  rvv_vill,
  rvv_vsew,
  rvv_vlmul,
  rvv_vta,
  rvv_vma,
  rvv_vl,
  rvv_vl_value,
  rvv_vlmax,
  rvv_vset_vl,
  rvv_vtype_illegal,
  rvv_vstart,
  rvv_vstart_eq_0,
  rvv_vxrm,
  rvv_vxsat,
  rvv_vlenb_value
);

// &Ports; @25
input           cpurst_b;
input           rvv_clk;
input           vset_vld;
input           vset_keep_vl;
input           vset_avl_x0;
input           vset_imm_vld;
input   [4 :0]  vset_uimm;
input   [63:0]  vset_avl;
input   [63:0]  vset_vtype;
input           csr_vstart_we;
input   [6 :0]  csr_vstart_data;  // M6: separate VSTART write data
input           csr_vl_we;
input   [7 :0]  csr_vl_data;
input           csr_vxrm_we;
input           csr_vxsat_we;
input           csr_vxsat_set;   // hardware sticky set (saturation)
input           csr_vcsr_we;
input   [63:0]  csr_wdata;
output  [63:0]  rvv_vtype_value;
output          rvv_vill;
output  [2 :0]  rvv_vsew;
output  [2 :0]  rvv_vlmul;
output          rvv_vta;
output          rvv_vma;
output  [7 :0]  rvv_vl;
output  [63:0]  rvv_vl_value;
output  [7 :0]  rvv_vlmax;
output  [7 :0]  rvv_vset_vl;
output          rvv_vtype_illegal;
output  [6 :0]  rvv_vstart;
output          rvv_vstart_eq_0;
output  [1 :0]  rvv_vxrm;
output          rvv_vxsat;
output  [63:0]  rvv_vlenb_value;

// &Regs; @26
reg             vtype_vill;
reg             vtype_vma;
reg             vtype_vta;
reg     [2 :0]  vtype_vsew;
reg     [2 :0]  vtype_vlmul;
reg     [7 :0]  vl_vl;
reg     [6 :0]  vstart_vstart;
reg     [1 :0]  vxrm_vxrm;
reg             vxsat_vxsat;

// &Wires; @27
wire            cpurst_b;
wire            rvv_clk;
wire            vset_vld;
wire            vset_keep_vl;
wire            vset_avl_x0;
wire            vset_imm_vld;
wire    [4 :0]  vset_uimm;
wire    [63:0]  vset_avl;
wire    [63:0]  vset_vtype;
wire            csr_vstart_we;
wire            csr_vl_we;
wire    [7 :0]  csr_vl_data;
wire            csr_vxrm_we;
wire            csr_vxsat_we;
wire            csr_vcsr_we;
wire    [63:0]  csr_wdata;
wire    [63:0]  rvv_vtype_value;
wire            rvv_vill;
wire    [2 :0]  rvv_vsew;
wire    [2 :0]  rvv_vlmul;
wire            rvv_vta;
wire            rvv_vma;
wire    [7 :0]  rvv_vl;
wire    [63:0]  rvv_vl_value;
wire    [7 :0]  rvv_vlmax;
wire    [7 :0]  rvv_vset_vl;
wire            rvv_vtype_illegal;
wire    [6 :0]  rvv_vstart;
wire            rvv_vstart_eq_0;
wire    [1 :0]  rvv_vxrm;
wire            rvv_vxsat;
wire    [63:0]  rvv_vlenb_value;

//------------------------------------------------------------------------------
// vtype fields of the instruction being executed
//------------------------------------------------------------------------------
wire    [2 :0]  in_vlmul = vset_vtype[2:0];
wire    [2 :0]  in_vsew  = vset_vtype[5:3];
wire            in_vta   = vset_vtype[6];
wire            in_vma   = vset_vtype[7];

// elements per 128-bit register: 16 >> log2(SEW/8) = 16, 8, 4, 2
wire    [4 :0]  in_elems_per_reg = 5'd16 >> in_vsew;

// LMUL 5/6/7 = 1/8, 1/4, 1/2 -> shift right by 3/2/1; LMUL 0..3 -> shift left by 0..3
wire    [3 :0]  in_lmul_rshift = 4'd8 - {1'b0, in_vlmul};
wire    [3 :0]  in_lmul_lshift = {1'b0, in_vlmul[1:0]};
wire    [7 :0]  in_vlmax        = in_vlmul[2] ? ({3'b0, in_elems_per_reg} >> in_lmul_rshift)
                                              : ({3'b0, in_elems_per_reg} << in_lmul_lshift);

wire    [4 :0]  cur_elems_per_reg = 5'd16 >> vtype_vsew;
wire    [3 :0]  cur_lmul_lshift   = {1'b0, vtype_vlmul[1:0]};
wire    [3 :0]  cur_lmul_rshift   = 4'd8 - {1'b0, vtype_vlmul};
wire    [7 :0]  cur_vlmax         = vtype_vlmul[2] ? ({3'b0, cur_elems_per_reg} >> cur_lmul_rshift)
                                                   : ({3'b0, cur_elems_per_reg} << cur_lmul_lshift);

// reserved encodings: vsew[2] (100..111), vlmul = 100, a VLMAX below 1
// (e.g. e64 + mf4/mf8 -> 0), or a SEW/LMUL ratio above 64.
//
// The ratio limit is not the same check as VLMAX >= 1, and for a 128-bit
// vector register it is the stricter of the two: e16/mf8 has VLMAX = 1 and is
// still reserved.  qemu rejects exactly {e16/mf8, e32/mf4, e32/mf8, e64/mf2,
// e64/mf4, e64/mf8} at VLEN=128 and at VLEN=256 alike, which is the ratio and
// not the element count.  In encoded terms SEW/LMUL <= 64 is (SEW/8)/LMUL <= 8,
// and vsew already is log2(SEW/8), so the test is a comparison on fields:
// vsew - log2(LMUL) <= 3.
wire signed [4:0] in_lmul_l2 = in_vlmul[2] ? ($signed({2'b0, in_vlmul}) - 5'sd8)
                                           : $signed({2'b0, in_vlmul});
wire            in_sew_lmul_illegal = ($signed({2'b0, in_vsew}) - in_lmul_l2) > 5'sd3;
wire            in_vtype_reserved = |vset_vtype[63:8];
wire            in_vlmax_changed = in_vlmax != cur_vlmax;
wire            in_vtype_illegal = in_vtype_reserved || in_vsew[2] || (in_vlmul == 3'b100) ||
                                   in_sew_lmul_illegal || (in_vlmax == 8'b0) ||
                                   (vset_keep_vl && in_vlmax_changed);

//------------------------------------------------------------------------------
// AVL -> vl (RVV 1.0 three-way rule)
//------------------------------------------------------------------------------
wire    [63:0]  avl_use     = vset_imm_vld  ? {59'b0, vset_uimm[4:0]} :
                              vset_avl_x0   ? {56'b0, in_vlmax}       : vset_avl;
wire    [63:0]  vlmax_ext   = {56'b0, in_vlmax};
wire    [63:0]  vlmax2_ext  = {55'b0, in_vlmax, 1'b0};

wire    [7 :0]  vl_calc     = (avl_use <= vlmax_ext) ? avl_use[7:0]            :
                              (avl_use >= vlmax2_ext) ? in_vlmax               :
                              ((avl_use[7:0] >> 1) + {7'b0, avl_use[0]});

assign rvv_vset_vl[7:0] = vset_vld ? (in_vtype_illegal ? 8'b0 : vl_calc) : vl_vl;

//------------------------------------------------------------------------------
// vector control state
//------------------------------------------------------------------------------
always @ (posedge rvv_clk or negedge cpurst_b)
begin
  if (!cpurst_b) begin
    vtype_vill      <= 1'b1;   // reset: no usable vtype until vset*
    vtype_vma       <= 1'b0;
    vtype_vta       <= 1'b0;
    vtype_vsew[2:0]    <= 3'b0;
    vtype_vlmul[2:0]   <= 3'b0;
    vl_vl[7:0]         <= 8'b0;
    vstart_vstart[6:0] <= 7'b0;
    vxrm_vxrm[1:0]     <= 2'b0;
    vxsat_vxsat     <= 1'b0;
  end
  else if (vset_vld) begin
    vstart_vstart[6:0] <= 7'b0;
    if (in_vtype_illegal) begin
      vtype_vill    <= 1'b1;
      vtype_vma     <= 1'b0;
      vtype_vta     <= 1'b0;
      vtype_vsew[2:0]  <= 3'b0;
      vtype_vlmul[2:0] <= 3'b0;
      vl_vl[7:0]       <= 8'b0;
    end
    else begin
      vtype_vill    <= 1'b0;
      vtype_vma     <= in_vma;
      vtype_vta     <= in_vta;
      vtype_vsew[2:0]  <= in_vsew;
      vtype_vlmul[2:0] <= in_vlmul;
      vl_vl[7:0]       <= vl_calc;
    end
  end
  else begin
    // M6: VSTART has its own write-data path; sharing csr_wdata with
    // VXRM/VXSAT/VCSR let a simultaneous rvv_vstart_clear or RTU resume
    // update overwrite a software CSR write.
    if (csr_vstart_we)
      vstart_vstart[6:0] <= csr_vstart_data[6:0];
    // M4 (2e3): fault-only-first partial completion reduces the architectural
    // vl to the faulting element index.  The IDU is frozen for the walk, so
    // this never races a vset_vld (which keeps its outer priority above).
    if (csr_vl_we)
      vl_vl[7:0] <= csr_vl_data[7:0];
    if (csr_vxrm_we)
      vxrm_vxrm[1:0]     <= csr_wdata[1:0];
    if (csr_vxsat_we)
      vxsat_vxsat     <= csr_wdata[0];
    if (csr_vcsr_we) begin
      vxrm_vxrm[1:0]     <= csr_wdata[2:1];
      vxsat_vxsat     <= csr_wdata[0];
    end
    // Hardware saturation sets the sticky bit and is not overridden by a
    // same-cycle software write: losing a saturation event would be a silent
    // wrong result in any fixed-point kernel, while the extra set is harmless.
    if (csr_vxsat_set)
      vxsat_vxsat     <= 1'b1;
  end
end

//------------------------------------------------------------------------------
// VLMAX of the committed vtype (for the sequencer / decode)
//------------------------------------------------------------------------------
assign rvv_vlmax[7:0] = vtype_vill ? 8'b0 : cur_vlmax[7:0];

//------------------------------------------------------------------------------
// CSR read values (RVV 1.0: vill at bit 63, vma/vta at 7/6)
//------------------------------------------------------------------------------
assign rvv_vtype_value[63:0] = {vtype_vill, 55'b0, vtype_vma, vtype_vta,
                                vtype_vsew[2:0], vtype_vlmul[2:0]};
assign rvv_vl_value[63:0]    = {56'b0, vl_vl[7:0]};
assign rvv_vstart[6:0]       = vstart_vstart[6:0];
assign rvv_vstart_eq_0       = vstart_vstart[6:0] == 7'b0;
assign rvv_vxrm[1:0]         = vxrm_vxrm[1:0];
assign rvv_vxsat          = vxsat_vxsat;
assign rvv_vlenb_value[63:0] = {58'b0, 6'd16};   // VLEN/8, VLEN = 128

assign rvv_vill           = vtype_vill;
assign rvv_vsew[2:0]         = vtype_vsew[2:0];
assign rvv_vlmul[2:0]        = vtype_vlmul[2:0];
assign rvv_vta            = vtype_vta;
assign rvv_vma            = vtype_vma;
assign rvv_vl[7:0]           = vl_vl[7:0];
assign rvv_vtype_illegal     = in_vtype_illegal;

// &ModuleEnd; @28
endmodule
