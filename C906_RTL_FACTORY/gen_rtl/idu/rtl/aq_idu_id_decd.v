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

// &Depend("cpu_cfig.h"); @27
// &Depend("aq_idu_cfig.h"); @28
`ifndef FUNC_WIDTH
`include "aq_idu_cfig.h"
`endif
// &ModuleBeg; @29
module aq_idu_id_decd #(
    parameter RVV_MISA_V_EN = 1'b0
)(
  cp0_idu_cskyee,
  cp0_idu_frm,
  cp0_idu_fs,
  cp0_idu_ucme,
  cp0_idu_vill,
  cp0_idu_vl_zero,
  cp0_idu_vs,
  cp0_idu_vstart,
  cp0_yy_priv_mode,
  decd_dp_inst_data,
  dp_decd_inst,
  dp_decd_vlmul,
  dp_decd_vsew,
  rtu_yy_xx_dbgon,
  rvv_misa_vector
);

// &Ports; @30
input            cp0_idu_cskyee;                 
input   [2  :0]  cp0_idu_frm;                    
input   [1  :0]  cp0_idu_fs;                     
input            cp0_idu_ucme;                   
input            cp0_idu_vill;                   
input            cp0_idu_vl_zero;                
input   [1  :0]  cp0_idu_vs;                     
input   [6  :0]  cp0_idu_vstart;                 
input   [1  :0]  cp0_yy_priv_mode;               
input   [31 :0]  dp_decd_inst;                   
input   [2  :0]  dp_decd_vlmul;                  
input   [2  :0]  dp_decd_vsew;                   
input            rtu_yy_xx_dbgon;                
input            rvv_misa_vector;
output  [264:0]  decd_dp_inst_data;              

// &Regs; @31
reg              decd_16_dst0_vld;               
reg              decd_16_dstf_vld;               
reg     [9  :0]  decd_16_eu;                     
reg     [19 :0]  decd_16_func;                   
reg              decd_16_illegal;                
reg              decd_16_src0_vld;               
reg              decd_16_src1_imm_vld;           
reg              decd_16_src1_vld;               
reg              decd_16_src2_imm_vld;           
reg              decd_16_src2_vld;               
reg              decd_16_srcf1_vld;              
reg              decd_16_srcf2_vld;              
reg              decd_32_dst0_vld;               
reg              decd_32_dste_vld;               
reg              decd_32_dstf_vld;               
reg              decd_32_dstv_vld;               
reg     [9  :0]  decd_32_eu;                     
reg     [19 :0]  decd_32_func;                   
reg              decd_32_illegal;                
reg              decd_32_src0_vld;               
reg              decd_32_src1_imm_vld;           
reg              decd_32_src1_vld;               
reg              decd_32_src2_imm_vld;           
reg              decd_32_src2_vld;               
reg              decd_32_srcf0_vld;              
reg              decd_32_srcf1_vld;              
reg              decd_32_srcf2_vld;              
reg              decd_32_srcv0_vld;              
reg              decd_32_srcv1_vld;              
reg              decd_32_srcv2_vld;              
reg     [9  :0]  decd_cache_eu;                  
reg     [19 :0]  decd_cache_func;                
reg              decd_cache_illegal;             
reg              decd_cache_src0_vld;            
reg     [264:0]  decd_dp_inst_data;              
reg              decd_fp0_dst0_vld;              
reg              decd_fp0_dste_vld;              
reg              decd_fp0_dstf_vld;              
reg     [9  :0]  decd_fp0_eu;                    
reg     [19 :0]  decd_fp0_func;                  
reg              decd_fp0_illegal;               
reg              decd_fp0_src0_vld;              
reg              decd_fp0_src1_vld;              
reg              decd_fp0_srcf0_vld;             
reg              decd_fp0_srcf1_vld;             
reg              decd_fp1_dst0_vld;              
reg              decd_fp1_dste_vld;              
reg              decd_fp1_dstf_vld;              
reg     [9  :0]  decd_fp1_eu;                    
reg     [19 :0]  decd_fp1_func;                  
reg              decd_fp1_illegal;               
reg              decd_fp1_src0_vld;              
reg              decd_fp1_srcf0_vld;             
reg              decd_fp1_srcf1_vld;             
reg              decd_fp1_srcf2_vld;             
reg              decd_fp_dst0_vld;               
reg              decd_fp_dste_vld;               
reg              decd_fp_dstf_vld;               
reg     [9  :0]  decd_fp_eu;                     
reg     [19 :0]  decd_fp_func;                   
reg              decd_fp_inst_illegal;           
reg              decd_fp_src0_vld;               
reg              decd_fp_src1_vld;               
reg              decd_fp_srcf0_vld;              
reg              decd_fp_srcf1_vld;              
reg              decd_fp_srcf2_vld;              
reg              decd_perf_dst0_vld;             
reg              decd_perf_dst1_vld;             
reg              decd_perf_dstf_vld;             
reg     [9  :0]  decd_perf_eu;                   
reg     [19 :0]  decd_perf_func;                 
reg              decd_perf_illegal;              
reg              decd_perf_src0_vld;             
reg              decd_perf_src1_imm_vld;         
reg              decd_perf_src1_vld;             
reg              decd_perf_src2_imm_vld;         
reg              decd_perf_src2_vld;             
reg              decd_perf_srcf1_vld;            
reg              decd_perf_srcf2_vld;            
wire             decd_vec_illegal;               
wire             vec_vld;                        
wire             vec_illegal;                    
wire [3:0]       vec_grp;                        
wire [2:0]       vec_form;                       
wire [9:0]       vec_eu;                         
wire [19:0]      vec_func;                       
wire             vec_is_vset;                    
wire             vec_vsetvl;                     
wire             vec_vset_imm;                   
wire             vec_imm_zero;                   
wire             vec_vm;                         
wire [4:0]       vec_vd;                         
wire [4:0]       vec_vs1;                        
wire [4:0]       vec_vs2;                        
wire [2:0]       vec_width;                      
wire [2:0]       vec_nf;                         
wire [1:0]       vec_mop;                        
wire             vec_mew;                        
wire             vec_ff;                         
wire [4:0]       vec_lumop;                      
wire             vec_dstv_vld;                   
wire             vec_dstv_late_vld;              
wire             vec_dste_vld;                   
wire             vec_dst0_vld;                   
wire             vec_dstf_vld;                   
wire             vec_srcv0_vld;                  
wire             vec_srcv1_vld;                  
wire             vec_srcv2_vld;                  
wire             vec_srcvm_vld;                  
wire [4:0]       vec_srcv0_reg;                  
wire [4:0]       vec_srcv1_reg;                  
wire [4:0]       vec_srcv2_reg;                  
wire             vec_src0_vld;                   
wire             vec_src1_vld;                   
wire             vec_src1_imm_vld;               
wire             vec_srcf1_vld;                  
wire             vec_lsu_load;                   
wire             vec_lsu_store;                  
reg              x_decd_dst0_vld;                
reg              x_decd_dst1_vld;                
reg              x_decd_dste_vld;                
reg              x_decd_dstf_vld;                
reg              x_decd_dstv_late_vld;           
reg              x_decd_dstv_vld;                
reg     [9  :0]  x_decd_eu;                      
reg     [19 :0]  x_decd_func;                    
reg              x_decd_src0_vld;                
reg     [63 :0]  x_decd_src1_imm;                
reg              x_decd_src1_imm_vld;            
reg              x_decd_src1_vld;                
reg     [63 :0]  x_decd_src2_imm;                
reg              x_decd_src2_imm_vld;            
reg              x_decd_src2_vld;                
reg              x_decd_srcf0_vld;               
reg              x_decd_srcf1_vld;               
reg     [4  :0]  x_decd_srcf2_reg;               
reg              x_decd_srcf2_vld;               
wire     [4  :0]  x_decd_srcv0_reg;               
reg              x_decd_srcv0_vld;               
wire     [4  :0]  x_decd_srcv1_reg;               
reg              x_decd_srcv1_vld;               
wire     [4  :0]  x_decd_srcv2_reg;               
reg              x_decd_srcv2_vld;               

// &Wires; @32
wire             cp0_idu_cskyee;                 
wire    [2  :0]  cp0_idu_frm;                    
wire    [1  :0]  cp0_idu_fs;                     
wire             cp0_idu_ucme;                   
wire             cp0_idu_vill;                   
wire             cp0_idu_vl_zero;                
wire    [1  :0]  cp0_idu_vs;                     
wire    [6  :0]  cp0_idu_vstart;                 
wire    [1  :0]  cp0_yy_priv_mode;               
wire             decd_c_illegal;                 
wire    [9  :0]  decd_caddi4spn_src1_imm;        
wire    [9  :0]  decd_caddisp_src1_imm;          
wire             decd_debug_illegal;             
wire    [4  :0]  decd_dst0_reg;                  
wire    [4  :0]  decd_dst1_reg;                  
wire             decd_flsu_illegal;              
wire             decd_fp0_sel;                   
wire             decd_fp1_sel;                   
wire             decd_fp_illegal;                
wire             decd_fp_sel;                    
wire             decd_i_illegal;                 
wire             decd_inst_cls;                  
wire             decd_inst_cls_sp;               
wire             decd_inst_dst0_reg_16bit_3_high; 
wire             decd_inst_dst0_reg_16bit_3_low; 
wire             decd_inst_dst0_reg_16bit_5;     
wire             decd_inst_dst0_reg_16bit_x1;    
wire             decd_inst_dst0_reg_32bit;       
wire             decd_inst_dstf_reg_16bit;       
wire             decd_inst_dstf_reg_16bit_high;  
wire             decd_inst_dstf_reg_16bit_low;   
wire             decd_inst_dstf_reg_32bit;       
wire             decd_inst_dstf_reg_32bit_low;   
wire             decd_inst_fcvtfx;               
wire             decd_inst_fls;                  
wire             decd_inst_fmv;                  
wire             decd_inst_src0_reg_16bit_3;     
wire             decd_inst_src0_reg_16bit_5;     
wire             decd_inst_src0_reg_32bit;       
wire             decd_inst_src0_reg_cmv;         
wire             decd_inst_src0_reg_r2;          
wire             decd_inst_src1_reg_16bit_3;     
wire             decd_inst_src1_reg_16bit_5;     
wire             decd_inst_src1_reg_32bit;       
wire             decd_inst_src2_reg_16bit_3;     
wire             decd_inst_src2_reg_16bit_5;     
wire             decd_inst_src2_reg_32bit_11_7;  
wire             decd_inst_src2_reg_32bit_24_20; 
wire             decd_inst_srcf1_reg_16bit;      
wire             decd_inst_srcf1_reg_16bit_low;  
wire             decd_inst_srcf1_reg_32bit;      
wire             decd_inst_srcf1_reg_32bit_low;  
wire             decd_inst_vec;                  
wire             decd_inst_vls;                  
wire             decd_length;                    
wire    [1  :0]  decd_lsr_src3_imm;              
wire             decd_lsr_src3_imm_vld;          
wire             decd_lsu_illegal;               
wire             decd_memidx_base_upd;           
wire             decd_memidx_illegal;            
wire    [5  :0]  decd_sel;                       
wire    [4  :0]  decd_src0_reg;                  
wire             decd_src1_imm_c_branch_mask;    
wire    [15 :0]  decd_src1_imm_sel;              
wire    [4  :0]  decd_src1_reg;                  
wire             decd_src2_16bit_mask;           
wire    [6  :0]  decd_src2_imm_sel;              
wire    [63 :0]  decd_src2_inst16_c_j_imm;       
wire    [63 :0]  decd_src2_inst16_cbranch_imm;   
wire    [63 :0]  decd_src2_inst32_branch_imm;    
wire    [63 :0]  decd_src2_inst32_jal_imm;       
wire    [4  :0]  decd_src2_reg;                  
wire             decd_srcv0_srcv1_switch;        
wire             decd_srcv1_srcv2_switch;        
wire    [31 :0]  dp_decd_inst;                   
wire    [2  :0]  dp_decd_vlmul;                  
wire    [2  :0]  dp_decd_vsew;                   
wire             fp_dynamic_rounding_illegal;    
wire             fp_fs_illegal;                  
wire             fp_static_rounding_illegal;     
wire             rtu_yy_xx_dbgon;                
wire    [19 :0]  vfcvt_func;                     
wire    [5  :0]  x_decd_dst0_reg;                
wire    [5  :0]  x_decd_dst1_reg;                
wire    [4  :0]  x_decd_dstf_reg;                
wire    [4  :0]  x_decd_dstv_reg;                
wire             x_decd_illegal;                 
wire             x_decd_length;                  
wire    [31 :0]  x_decd_opcode;                  
wire    [5  :0]  x_decd_src0_reg;                
wire    [5  :0]  x_decd_src1_reg;                
wire    [5  :0]  x_decd_src2_reg;                
wire    [4  :0]  x_decd_srcf0_reg;               
wire    [4  :0]  x_decd_srcf1_reg;               
reg              x_decd_srcvm_vld;               
wire    [3  :0]  x_decd_vec_split_type;          
wire    [31 :0]  x_inst;                         
wire    [2  :0]  x_vlmul;                        
wire    [2  :0]  x_vsew;                         


//==========================================================
//                      Input Data
//==========================================================
assign x_inst[31:0] = dp_decd_inst[31:0];
assign x_vsew[2:0]  = dp_decd_vsew[2:0];
assign x_vlmul[2:0] = dp_decd_vlmul[2:0];

//==========================================================
//                      Output Data
//==========================================================
// &CombBeg; @44
always @( x_decd_eu[9:0]
       or x_decd_srcvm_vld
       or x_decd_dstf_vld
       or x_decd_srcf2_vld
       or x_decd_dst0_vld
       or x_decd_vec_split_type[3:0]
       or x_decd_src1_imm[63:0]
       or x_decd_dstv_reg[4:0]
       or x_decd_dst1_vld
       or x_decd_src1_imm_vld
       or x_decd_dst0_reg[5:0]
       or x_decd_srcv1_vld
       or x_decd_srcv1_reg[4:0]
       or x_decd_src2_vld
       or x_decd_src0_vld
       or x_decd_src2_imm_vld
       or x_decd_srcv0_reg[4:0]
       or x_decd_src2_imm[63:0]
       or x_decd_srcv2_reg[4:0]
       or x_decd_srcf1_vld
       or x_decd_illegal
       or x_decd_func[19:0]
       or x_decd_dstv_late_vld
       or x_decd_dste_vld
       or x_decd_srcf0_vld
       or x_decd_src1_reg[5:0]
       or x_decd_srcv0_vld
       or x_decd_src1_vld
       or x_decd_dstv_vld
       or x_decd_length
       or x_decd_src0_reg[5:0]
       or x_decd_srcv2_vld
       or x_decd_opcode[31:0]
       or x_decd_src2_reg[5:0]
       or x_decd_dst1_reg[5:0])
begin
  decd_dp_inst_data[`IDU_WIDTH-1:0]                            = {`IDU_WIDTH{1'b0}};
  if(1'b1) begin
  decd_dp_inst_data[`IDU_FUNC:`IDU_FUNC-`FUNC_WIDTH+1]         = x_decd_func[`FUNC_WIDTH-1:0];
  decd_dp_inst_data[`IDU_EU:`IDU_EU-`EU_WIDTH+1]               = x_decd_eu[`EU_WIDTH-1:0];
  decd_dp_inst_data[`IDU_OPCODE:`IDU_OPCODE-31]                = x_decd_opcode[31:0];
  decd_dp_inst_data[`IDU_VEC_SPLIT_TYPE:`IDU_VEC_SPLIT_TYPE-3] = x_decd_vec_split_type[3:0];
  decd_dp_inst_data[`IDU_ILLEGAL]                              = x_decd_illegal;
  decd_dp_inst_data[`IDU_LENGTH]                               = x_decd_length;
  decd_dp_inst_data[`IDU_SRC2_IMM:`IDU_SRC2_IMM-63]            = x_decd_src2_imm[63:0];
  decd_dp_inst_data[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63]            = x_decd_src1_imm[63:0];
  decd_dp_inst_data[`IDU_SRC2_IMM_VLD]                         = x_decd_src2_imm_vld;
  decd_dp_inst_data[`IDU_SRC1_IMM_VLD]                         = x_decd_src1_imm_vld;
  decd_dp_inst_data[`IDU_DSTV_REG:`IDU_DSTV_REG-4]             = x_decd_dstv_reg[4:0];
  decd_dp_inst_data[`IDU_SRCV2_REG:`IDU_SRCV2_REG-4]           = x_decd_srcv2_reg[4:0];
  decd_dp_inst_data[`IDU_SRCV1_REG:`IDU_SRCV1_REG-4]           = x_decd_srcv1_reg[4:0];
  decd_dp_inst_data[`IDU_SRCV0_REG:`IDU_SRCV0_REG-4]           = x_decd_srcv0_reg[4:0];
  decd_dp_inst_data[`IDU_DST1_REG:`IDU_DST1_REG-5]             = x_decd_dst1_reg[5:0];
  decd_dp_inst_data[`IDU_DST0_REG:`IDU_DST0_REG-5]             = x_decd_dst0_reg[5:0];
  decd_dp_inst_data[`IDU_SRC2_REG:`IDU_SRC2_REG-5]             = x_decd_src2_reg[5:0];
  decd_dp_inst_data[`IDU_SRC1_REG:`IDU_SRC1_REG-5]             = x_decd_src1_reg[5:0];
  decd_dp_inst_data[`IDU_SRC0_REG:`IDU_SRC0_REG-5]             = x_decd_src0_reg[5:0];
  decd_dp_inst_data[`IDU_DSTV_LATE_VLD]                        = x_decd_dstv_late_vld;
  decd_dp_inst_data[`IDU_DSTV_VLD]                             = x_decd_dstv_vld;
  decd_dp_inst_data[`IDU_SRCVM_VLD]                            = x_decd_srcvm_vld;
  decd_dp_inst_data[`IDU_SRCV2_VLD]                            = x_decd_srcv2_vld;
  decd_dp_inst_data[`IDU_SRCV1_VLD]                            = x_decd_srcv1_vld;
  decd_dp_inst_data[`IDU_SRCV0_VLD]                            = x_decd_srcv0_vld;
  decd_dp_inst_data[`IDU_DSTE_VLD]                             = x_decd_dste_vld;
  decd_dp_inst_data[`IDU_DSTF_VLD]                             = x_decd_dstf_vld;
  decd_dp_inst_data[`IDU_SRCF2_VLD]                            = x_decd_srcf2_vld;
  decd_dp_inst_data[`IDU_SRCF1_VLD]                            = x_decd_srcf1_vld;
  decd_dp_inst_data[`IDU_SRCF0_VLD]                            = x_decd_srcf0_vld;
  decd_dp_inst_data[`IDU_DST1_VLD]                             = x_decd_dst1_vld;
  decd_dp_inst_data[`IDU_DST0_VLD]                             = x_decd_dst0_vld;
  decd_dp_inst_data[`IDU_SRC2_VLD]                             = x_decd_src2_vld;
  decd_dp_inst_data[`IDU_SRC1_VLD]                             = x_decd_src1_vld;
  decd_dp_inst_data[`IDU_SRC0_VLD]                             = x_decd_src0_vld;
 end
// &CombEnd; @83
end

//==========================================================
//               Decode Instruction Length
//==========================================================
assign decd_length         = (x_inst[1:0] == 2'b11);

assign x_decd_opcode[31:0] = decd_length ? x_inst[31:0] : {16'b0,x_inst[15:0]}; 
assign x_decd_length       = decd_length;

//==========================================================
//               Other Decoded Information
//==========================================================
//----------------------------------------------------------
//                   Vector Split Type
//----------------------------------------------------------
assign x_decd_vec_split_type[3:0] = `VEC_SPLIT_NON;

//==========================================================
//                       Immediate
//==========================================================
//----------------------------------------------------------
//                   Immediate Selection
//----------------------------------------------------------
//32 bit imm20
assign decd_src1_imm_sel[0]   = (x_inst[6:0] == 7'b0110111)
                             || (x_inst[6:0] == 7'b0010111);
//32 bit imm12
assign decd_src1_imm_sel[1]   = (x_inst[1:0] == 2'b11)
                                && !decd_src1_imm_sel[0]
                                && !decd_src1_imm_sel[5]
                                && !decd_src1_imm_sel[12]
                                && !decd_inst_vec;
//16 bit imm6
assign decd_src1_imm_sel[2]   = (x_inst[1:0] != 2'b11)
                                && !decd_src1_imm_sel[3]
                                && !decd_src1_imm_sel[4]
                                && !decd_src1_imm_sel[6]
                                && !decd_src1_imm_sel[7]
                                && !decd_src1_imm_sel[8]
                                && !decd_src1_imm_sel[9]
                                && !decd_src1_imm_sel[10]
                                && !decd_src1_imm_sel[11];
//16 bit caddisp
assign decd_src1_imm_sel[3]   = ({x_inst[15:13],x_inst[11:7],
                                  x_inst[1:0]} == 10'b011_00010_01);
//16 bit caddi4spn
assign decd_src1_imm_sel[4]   = ({x_inst[15:13],x_inst[1:0]}
                                 == 5'b000_00);
//32 bit store
assign decd_src1_imm_sel[5]   = (x_inst[6:0] == 7'b0100011)
                             || ({x_inst[14],x_inst[6:0]} == 8'b0_0100111);

//16 bit c.lwsp
assign decd_src1_imm_sel[6]   = {x_inst[15:13],x_inst[1:0]} == 5'b01010;

//16 bit c.lw/c.sw
assign decd_src1_imm_sel[7]   = {x_inst[14:13],x_inst[1:0]} == 4'b1000;

//16 bit c.swsp
assign decd_src1_imm_sel[8]   = {x_inst[15:13],x_inst[1:0]} == 5'b11010;

//16 bit c.fld/c.fsd/c.ld/c.sd
assign decd_src1_imm_sel[9]   = ({x_inst[13],x_inst[1:0]} == 3'b1_00);

//16 bit c.fldsp/c.ldsp
assign decd_src1_imm_sel[10]  = {x_inst[15],x_inst[13],x_inst[1:0]} == 4'b0_1_10;

//16 bit c.fsdsp/c.sdsp
assign decd_src1_imm_sel[11]  = {x_inst[15],x_inst[13],x_inst[1:0]} == 4'b1_1_10;

//lsi 
assign decd_src1_imm_sel[12]  = x_inst[6:0] == 7'b0001011 
                                && x_inst[14:13] == 2'b10 
                                && x_inst[27];
// vector opivi
// vector OPIVI: 5-bit sign-extended immediate (inst[19:15])
assign decd_src1_imm_sel[13]  = decd_inst_vec && (x_inst[14:12] == 3'b011) &&
                                !vec_vset_imm && !vec_imm_zero;
// vsetivli: 5-bit zero-extended uimm AVL
assign decd_src1_imm_sel[14]  = decd_inst_vec && vec_vset_imm;
// OPIVI gather/slide/shift amounts are zero-extended
assign decd_src1_imm_sel[15]  = decd_inst_vec && vec_imm_zero;

//16 bit branch mask
assign decd_src1_imm_c_branch_mask = (x_inst[15:14] == 2'b11) ||
                                     (x_inst[15:12] == 4'b1000 && x_inst[6:2] != 5'b0 && x_inst[1:0] == 2'b10);

//----------------------------------------------------------
//                   Source 1 immediate
//----------------------------------------------------------
assign decd_caddisp_src1_imm[9:0]   = {x_inst[12],x_inst[4:3],
                                       x_inst[5], x_inst[2],
                                       x_inst[6], 4'b0};

assign decd_caddi4spn_src1_imm[9:0] = {x_inst[10:7],x_inst[12:11],
                                       x_inst[5], x_inst[6],2'b0};

// &CombBeg; @175
always @(*)
begin
  case(decd_src1_imm_sel[15:0])
    16'h01  : x_decd_src1_imm[63:0] = {{32{x_inst[31]}}, x_inst[31:12], 12'b0};
    16'h02  : x_decd_src1_imm[63:0] = {{52{x_inst[31]}},x_inst[31:20]};
    16'h04  : x_decd_src1_imm[63:0] = {{58{x_inst[12]}},
                                           x_inst[12],x_inst[6:2]} & {64{!decd_src1_imm_c_branch_mask}};
    16'h08  : x_decd_src1_imm[63:0] = {{54{decd_caddisp_src1_imm[9]}},
                                           decd_caddisp_src1_imm[9:0]};
    16'h10  : x_decd_src1_imm[63:0] = {54'b0, decd_caddi4spn_src1_imm[9:0]};
    16'h20  : x_decd_src1_imm[63:0] = {{53{x_inst[31]}}, x_inst[30:25], x_inst[11:7]};
    16'h40  : x_decd_src1_imm[63:0] = {56'b0, x_inst[3:2],x_inst[12],x_inst[6:4],2'b0};
    16'h80  : x_decd_src1_imm[63:0] = {57'b0, x_inst[5],x_inst[12:10],x_inst[6],2'b0};
    16'h100 : x_decd_src1_imm[63:0] = {56'b0, x_inst[8:7], x_inst[12:9], 2'b0};
    16'h200 : x_decd_src1_imm[63:0] = {56'b0, x_inst[6:5], x_inst[12:10], 3'b0};
    16'h400 : x_decd_src1_imm[63:0] = {55'b0, x_inst[4:2], x_inst[12], x_inst[6:5],3'b0};
    16'h800 : x_decd_src1_imm[63:0] = {55'b0, x_inst[9:7], x_inst[12:10], 3'b0};
    16'h2000: x_decd_src1_imm[63:0] = {{59{x_inst[19]}}, x_inst[19:15]};
    16'h4000: x_decd_src1_imm[63:0] = {59'b0, x_inst[19:15]};
    16'h8000: x_decd_src1_imm[63:0] = {59'b0, x_inst[19:15]};
    default : x_decd_src1_imm[63:0] = {64{1'bx}};
  endcase
// &CombEnd; @195
end

//----------------------------------------------------------
//                   Immediate Selection
//----------------------------------------------------------
//32 bit imm20
assign decd_src2_imm_sel[0]   = (x_inst[6:0] == 7'b0010111);

//32 bit imm12
assign decd_src2_imm_sel[1]   = (x_inst[1:0] == 2'b11)
                                && !decd_src2_imm_sel[0]
                                && !decd_src2_imm_sel[3]
                                && !decd_src2_imm_sel[4];
//16 bit imm6
assign decd_src2_imm_sel[2]   = (x_inst[1:0] != 2'b11)
                                && !(|decd_src2_imm_sel[6:5]);

// 32 bit branch
assign decd_src2_imm_sel[3]   = (x_inst[6:0] == 7'b1100011);

// 32 bit jal
assign decd_src2_imm_sel[4]   = (x_inst[6:0] == 7'b1101111);

//16 bit c.branch imm8
assign decd_src2_imm_sel[5]   = (x_inst[1:0] != 2'b11) && (x_inst[15:14] == 2'b11);

// 16 bit c.j
assign decd_src2_imm_sel[6]   = (x_inst[1:0] != 2'b11) && (x_inst[15:13] == 3'b101);

// 16 bit c.jr/jalr mask
assign decd_src2_16bit_mask   = (x_inst[1:0] != 2'b11) && (x_inst[15:14] == 2'b10);

//----------------------------------------------------------
//                   Source 2 immediate
//----------------------------------------------------------
assign decd_src2_inst32_branch_imm[63:0]  = {{51{x_inst[31]}}, x_inst[31],
                                             x_inst[7], x_inst[30:25], x_inst[11:8],1'b0};
assign decd_src2_inst32_jal_imm[63:0]     = {{44{x_inst[31]}}, x_inst[19:12], x_inst[20],
                                             x_inst[30:21], 1'b0};
assign decd_src2_inst16_cbranch_imm[63:0] = {{55{x_inst[12]}}, x_inst[12], x_inst[6:5], x_inst[2],
                                             x_inst[11:10], x_inst[4:3], 1'b0};
assign decd_src2_inst16_c_j_imm[63:0]     = {{52{x_inst[12]}}, x_inst[12], x_inst[8], x_inst[10:9],
                                             x_inst[6], x_inst[7], x_inst[2], x_inst[11],
                                             x_inst[5:3],1'b0};

// &CombBeg; @240
always @( decd_src2_inst16_cbranch_imm[63:0]
       or decd_src2_inst32_jal_imm[63:0]
       or decd_src2_imm_sel[6:0]
       or decd_src2_inst16_c_j_imm[63:0]
       or decd_src2_16bit_mask
       or decd_src2_inst32_branch_imm[63:0]
       or x_inst[31:12]
       or x_inst[6:2])
begin
  case(decd_src2_imm_sel[6:0])
    7'h01   : x_decd_src2_imm[63:0] = {{32{x_inst[31]}}, x_inst[31:12], 12'b0};
    7'h02   : x_decd_src2_imm[63:0] = {{52{x_inst[31]}},x_inst[31:20]};
    7'h04   : x_decd_src2_imm[63:0] = {{58{x_inst[12]}},
                                     x_inst[12],x_inst[6:2]} & {64{!decd_src2_16bit_mask}};
    7'h08   : x_decd_src2_imm[63:0] = decd_src2_inst32_branch_imm[63:0];
    7'h10   : x_decd_src2_imm[63:0] = decd_src2_inst32_jal_imm[63:0];
    7'h20   : x_decd_src2_imm[63:0] = decd_src2_inst16_cbranch_imm[63:0];
    7'h40   : x_decd_src2_imm[63:0] = decd_src2_inst16_c_j_imm[63:0];
    default: x_decd_src2_imm[63:0] = {64{1'bx}};
  endcase
// &CombEnd; @252
end

//----------------------------------------------------------
//                   Source 3 immediate
//----------------------------------------------------------
//src3 immediate is only used by lsr inst
assign decd_lsr_src3_imm_vld  = (x_inst[6:0] == 7'b0001011) 
                             && x_inst[14] 
                             && !x_inst[27];
assign decd_lsr_src3_imm[1:0] = x_inst[26:25] & {2{decd_lsr_src3_imm_vld}};

//==========================================================
//              Decode Source Register Index
//==========================================================
//----------------------------------------------------------
//                  Source 0 Register Index
//----------------------------------------------------------
//same like instruction type, the register index has been
//optimazied for timing by ignoring invalid instructions
//so add new instruction should carefully check these logic
assign decd_inst_src0_reg_32bit   = (x_inst[1:0] == 2'b11);
assign decd_inst_src0_reg_16bit_5 = (({x_inst[1:0],x_inst[15]} == 3'b01_0)
                                    || (x_inst[1:0] == 2'b10))
                                       && !decd_inst_src0_reg_r2
                                       && !decd_inst_src0_reg_cmv;
assign decd_inst_src0_reg_cmv     = ({x_inst[1:0],x_inst[15:12]} == 6'b10_1000)
                                    && (x_inst[6:2] != 5'd0); //c.mv
assign decd_inst_src0_reg_16bit_3 = (({x_inst[1:0],x_inst[15]} == 3'b01_1)
                                    || (x_inst[1:0] == 2'b00))
                                       && !decd_inst_src0_reg_r2;
assign decd_inst_src0_reg_r2      = ({x_inst[14:13],x_inst[1:0]} == 4'b00_00) //c.addi4spn
                                    || (x_inst[1:0] == 2'b10) //c. load and store
                                       && (x_inst[15:13] != 3'b000)
                                       && (x_inst[15:13] != 3'b100);
//index select
assign decd_src0_reg[4:0] =
           {5{decd_inst_src0_reg_32bit}}   & x_inst[19:15]
         | {5{decd_inst_src0_reg_16bit_5}} & x_inst[11:7]
         | {5{decd_inst_src0_reg_cmv}}     & x_inst[6:2]
         | {5{decd_inst_src0_reg_16bit_3}} & {2'd1, x_inst[9:7]}
         | {5{decd_inst_src0_reg_r2}}      & 5'd2;
//output
// A vector access is an address, not an ALU operand: rs1 is its base, exactly as
// for a scalar load, and that is the operand the AG adds the beat offset to
// (aq_lsu_ag.v:1301, ag_addr = ag_pipe_src0_data + ag_pipe_addr_offset).  Only a
// vector *arithmetic* op puts something else here -- vs2, which aq_rvv_decd.v:1055
// also uses as the stride register for the strided form.
assign x_decd_src0_reg[5:0] = decd_inst_vec
                              ? (vec_lsu_sel ? {1'b0,x_inst[19:15]}
                                             : {1'b0,x_inst[24:20]})
                              : {1'b0,decd_src0_reg[4:0]};

//----------------------------------------------------------
//                  Source 1 Register Index
//----------------------------------------------------------
assign decd_inst_src1_reg_32bit     = (x_inst[1:0] == 2'b11) && !decd_inst_fmv && !decd_inst_fcvtfx;
assign decd_inst_src1_reg_16bit_5   = (x_inst[1:0] == 2'b10);
assign decd_inst_src1_reg_16bit_3   = (x_inst[1:0] == 2'b00)
                                   || (x_inst[1:0] == 2'b01);
 assign decd_inst_fmv               = (x_inst[31:28] == 4'b1111)
                                   && (x_inst[6:0] == 7'b1010011);  
 assign decd_inst_fcvtfx            = (x_inst[31:28] == 4'b1101)
                                   && (x_inst[6:0] == 7'b1010011);  
//index select
assign decd_src1_reg[4:0] =
           {5{decd_inst_src1_reg_32bit}}   & x_inst[24:20]
         | {5{decd_inst_src1_reg_16bit_5}} & x_inst[6:2]
         | {5{decd_inst_src1_reg_16bit_3}} & {2'd1, x_inst[4:2]}
         | {5{decd_inst_fmv
              ||decd_inst_fcvtfx}}         & {x_inst[19:15]};

//output
// M3 (2e2): a strided vector load/store carries x[rs2] (the signed byte
// stride) as its second scalar operand.  The scalar src1 read is the only
// vector-memory scalar port beyond the base in src0 (the decoder already
// marks src1_vld for C_LOAD/C_STORE), so strided forms take rs2 here and
// every other vector op keeps its existing rs1 source.  The AG ignores src1
// for the address; the sequencer captures it as the descriptor's stride.
wire decd_vec_mem = decd_inst_vec
                    && ((x_inst[6:0] == 7'b0000111)
                        || (x_inst[6:0] == 7'b0100111));
assign x_decd_src1_reg[5:0] = decd_inst_vec
    ? ((decd_vec_mem && (x_inst[27:26] == 2'b10))
       ? {1'b0, x_inst[24:20]}
       : {1'b0, x_inst[19:15]})
    : {1'b0, decd_src1_reg[4:0]};

//----------------------------------------------------------
//                  Source 2 Register Index
//----------------------------------------------------------
assign decd_inst_src2_reg_32bit_24_20  = (x_inst[6:0] == 7'b0100011) 
                                      || (x_inst[6:0]==7'b0100111) && (!x_inst[14] && |x_inst[13:12]);
assign decd_inst_src2_reg_32bit_11_7   = (x_inst[1:0] == 2'b11) && !decd_inst_src2_reg_32bit_24_20;
//assign decd_inst_src2_reg_16bit_5      = ({x_inst[1:0],x_inst[15]} == 3'b01_0) 
//                                       || (x_inst[1:0] == 2'b10);
//assign decd_inst_src2_reg_16bit_3_high = ({x_inst[1:0],x_inst[15]} == 3'b01_1);
//assign decd_inst_src2_reg_16bit_3_low  =  (x_inst[1:0] == 2'b00);
assign decd_inst_src2_reg_16bit_3      = ({x_inst[1:0],x_inst[15]} == 3'b00_1);
assign decd_inst_src2_reg_16bit_5      = ({x_inst[1:0],x_inst[15]} == 3'b10_1);

//index select
assign decd_src2_reg[4:0] =
           {5{decd_inst_src2_reg_32bit_24_20}}  & x_inst[24:20]
         | {5{decd_inst_src2_reg_32bit_11_7}}   & x_inst[11:7]
         | {5{decd_inst_src2_reg_16bit_3}}      & {2'd1,x_inst[4:2]}
         | {5{decd_inst_src2_reg_16bit_5}}      & x_inst[6:2];
//         | {5{decd_inst_src2_reg_16bit_5}}      & x_inst[11:7]
//         | {5{decd_inst_src2_reg_16bit_3_high}} & {2'd1, x_inst[9:7]}
//         | {5{decd_inst_src2_reg_16bit_3_low}}  & {2'd1, x_inst[4:2]}
//         | {5{decd_inst_vec}}                   & x_inst[11:7];
//output
assign x_decd_src2_reg[5:0] = {1'b0,decd_src2_reg[4:0]};

//==========================================================
//            Decode Destination Register Index
//==========================================================
//same like instruction type, the register index has been
//optimazied for timing by ignoring invalid instructions
//so add new instruction should carefully check these logic

//----------------------------------------------------------
//          Decode destination 0 register index
//----------------------------------------------------------
assign decd_inst_dst0_reg_32bit        =  (x_inst[1:0] == 2'b11);
assign decd_inst_dst0_reg_16bit_5      = ({x_inst[1:0],x_inst[15]} == 3'b01_0)
                                       || (x_inst[1:0] == 2'b10)
                                          && ({x_inst[15:12],x_inst[6:2]} != 9'b1001_00000);
assign decd_inst_dst0_reg_16bit_3_high = ({x_inst[1:0],x_inst[15]} == 3'b01_1);
assign decd_inst_dst0_reg_16bit_3_low  =  (x_inst[1:0] == 2'b00);
assign decd_inst_dst0_reg_16bit_x1     =  ({x_inst[15:12],x_inst[6:0]} == 11'b1001_00000_10);

//index select
assign decd_dst0_reg[4:0] =
           {5{decd_inst_dst0_reg_32bit}}        & x_inst[11:7]
         | {5{decd_inst_dst0_reg_16bit_5}}      & x_inst[11:7]
         | {5{decd_inst_dst0_reg_16bit_3_high}} & {2'd1, x_inst[9:7]}
         | {5{decd_inst_dst0_reg_16bit_3_low}}  & {2'd1, x_inst[4:2]}
         | {5{decd_inst_dst0_reg_16bit_x1}}     & 5'd1;
//output
assign x_decd_dst0_reg[5:0] = {1'b0,decd_dst0_reg[4:0]};

//----------------------------------------------------------
//          Decode destination 1 register index
//----------------------------------------------------------
//index select
assign decd_dst1_reg[4:0] = x_inst[19:15];
//output
assign x_decd_dst1_reg[5:0] = {1'b0,decd_dst1_reg[4:0]};

//==========================================================
//            Decode Scalar FP Source Register Index
//==========================================================
//----------------------------------------------------------
//               Scalar FP Source 0 Register Index
//----------------------------------------------------------
//same like instruction type, the register index has been
//optimazied for timing by ignoring invalid instructio
//so add new instruction should carefully check these logic
assign x_decd_srcf0_reg[4:0] = (decd_inst_vls) 
                               ? x_inst[24:20]
                               : x_inst[19:15];

//----------------------------------------------------------
//               Scalar FP Source 1 Register Index
//----------------------------------------------------------
assign decd_inst_srcf1_reg_32bit     = (x_inst[1:0] == 2'b11)
                                       && (x_inst[6:0] != 7'b0001011)
                                       && !decd_inst_vec;
assign decd_inst_srcf1_reg_32bit_low = (x_inst[1:0] == 2'b11)
                                       && (x_inst[6:0] == 7'b0001011);
assign decd_inst_srcf1_reg_16bit     = (x_inst[1:0] == 2'b10);
assign decd_inst_srcf1_reg_16bit_low = (x_inst[1:0] == 2'b00);

assign x_decd_srcf1_reg[4:0] =
           {5{decd_inst_srcf1_reg_32bit}}     & x_inst[24:20]
         | {5{decd_inst_srcf1_reg_32bit_low}} & x_inst[11:7]
         | {5{decd_inst_srcf1_reg_16bit}}     & x_inst[6:2]
         | {5{decd_inst_srcf1_reg_16bit_low}} & {2'd1, x_inst[4:2]}
         | {5{decd_inst_vec}}                 & x_inst[19:15];

//----------------------------------------------------------
//               Scalar FP Source 2 Register Index
//----------------------------------------------------------
//perf_inst 
assign decd_inst_vls    = x_inst[6:0]==7'b0001011;

//// no other srcf2_vld inst except st
// c.fsd || c.fsdsp
assign decd_inst_cls_sp    = (x_inst[1:0]==2'b10);
assign decd_inst_cls       = (x_inst[1:0]==2'b00);
assign decd_inst_fls       = ((x_inst[6:0]==7'b0100111) || (x_inst[6:0]==7'b0000111)) &&
                             (!x_inst[14] && |x_inst[13:12]);
// &CombBeg; @430
always @( x_inst[24:20]
       or x_inst[4:2]
       or decd_inst_vls
       or decd_inst_cls_sp
       or x_inst[31:27]
       or decd_inst_cls
       or x_inst[11:2]
       or decd_inst_fls)
begin
case({decd_inst_vls,decd_inst_fls,decd_inst_cls_sp,decd_inst_cls})
  4'b1000: x_decd_srcf2_reg[4:0] = x_inst[11: 7];
  4'b0100: x_decd_srcf2_reg[4:0] = x_inst[24:20];
  4'b0010: x_decd_srcf2_reg[4:0] = x_inst[6:2];
  4'b0001: x_decd_srcf2_reg[4:0] = {2'b1,x_inst[4:2]};
  default: x_decd_srcf2_reg[4:0] = x_inst[31:27];
endcase

// &CombEnd; @439
end

//==========================================================
//            Decode Destination Register Index
//==========================================================
//same like instruction type, the register index has been
//optimazied for timing by ignoring invalid instructions
//so add new instruction should carefully check these logic
assign decd_inst_dstf_reg_32bit      = (x_inst[6:0]==7'b0100111) && (!x_inst[14] && |x_inst[13:12]);
assign decd_inst_dstf_reg_32bit_low  = (x_inst[1:0] == 2'b11) && !decd_inst_dstf_reg_32bit;
assign decd_inst_dstf_reg_16bit_high = {x_inst[15],x_inst[1:0]} == 3'b010;
assign decd_inst_dstf_reg_16bit      = {x_inst[15],x_inst[13],x_inst[1:0]} == 4'b1110;
assign decd_inst_dstf_reg_16bit_low  = (x_inst[1:0] == 2'b00);

assign x_decd_dstf_reg[4:0] =
           {5{decd_inst_dstf_reg_32bit}}      & x_inst[24:20]
         | {5{decd_inst_dstf_reg_32bit_low}}  & x_inst[11:7]
         | {5{decd_inst_dstf_reg_16bit_high}} & x_inst[11:7]
         | {5{decd_inst_dstf_reg_16bit}}      & x_inst[6:2]
         | {5{decd_inst_dstf_reg_16bit_low}}  & {2'd1, x_inst[4:2]}
         | {5{decd_inst_vec}}                 & x_inst[11:7];

//==========================================================
//                 Illegal inst Decoder
//==========================================================
//32 bit decode instruction within inst[31:25],[14:12],[6:0]
//16 bit decode instruction within inst[15:10],[6:5],[1:0]
//decode illegal definition beyond main decoder scope here

//----------------------------------------------------------
//                Base Illegal Instruction
//----------------------------------------------------------
assign decd_i_illegal =
     ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0000000_000_1110011)
     && ({x_inst[24:15],x_inst[11:7]} != 15'b0) //ecall
     && ({x_inst[24:15],x_inst[11:7]} != 15'h400) //ebreak
  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0111101_000_1110011)
     && (({x_inst[24:15],x_inst[11:7]} != 15'h4800) || !rtu_yy_xx_dbgon) //dret
  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0001000_000_1110011)
     && ({x_inst[24:15],x_inst[11:7]} != 15'h800) //sret
     && ({x_inst[24:15],x_inst[11:7]} != 15'h1400) //wfi
  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0011000_000_1110011)
     && ({x_inst[24:15],x_inst[11:7]} != 15'h800) //mret
  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0001001_000_1110011)
     && (x_inst[11:7] != 5'b0) //sfence.vma
  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0010001_000_1110011)
//     && ((x_inst[11:7] != 5'b0) //hfence.vvma
//         || !cp0_yy_hyper)
//  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b0110001_000_1110011)
//     && ((x_inst[11:7] != 5'b0) //hfence.gvma
//         || !cp0_yy_hyper)
  || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b00010_010_0101111)
     && (x_inst[24:20] != 5'b0) //lr.w
  || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b00010_011_0101111)
     && (x_inst[24:20] != 5'b0) //lr.d
  || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b10000_001_0001011)
     && (x_inst[24:20] != 5'b0) //tstnbz,rev,ff0,ff1
  || ({x_inst[31:25],x_inst[14:12],x_inst[6:0]} == 17'b1001000_001_0001011)
     && (x_inst[24:20] != 5'b0); //revw

//----------------------------------------------------------
//                  C Illegal Instruction
//----------------------------------------------------------
assign decd_c_illegal =
     ({x_inst[15:13], x_inst[1:0]} == 5'b000_00)
     && (x_inst[12:5] == 8'b0) //c.addi4spn
  || ({x_inst[15:13], x_inst[1:0]} == 5'b001_01)
     && (x_inst[11:7] == 5'b0) //c.addiw
  || ({x_inst[15:13], x_inst[1:0]} == 5'b011_01)
     && ({x_inst[12],x_inst[6:2]} == 6'b0) //c.addi16sp / c.lui
  || ({x_inst[15:13], x_inst[1:0]} == 5'b010_10)
     && (x_inst[11:7] == 5'b0) //c.lwsp
  || ({x_inst[15:13], x_inst[1:0]} == 5'b011_10)
     && (x_inst[11:7] == 5'b0) //c.ldsp
  || ({x_inst[15:12], x_inst[1:0]} == 6'b1000_10)
     && (x_inst[6:2] == 5'b0) //c.jr
     && (x_inst[11:7] == 5'b0);

//----------------------------------------------------------
//            FP load/store Illegal Instruction
//----------------------------------------------------------
//FP load/store illegal:
//when FS=0,execute RV64F/D inst will trigger illegal
assign decd_flsu_illegal =
     (({x_inst[15:13], x_inst[1:0]} == 5'b001_00)     //c.fld
   || ({x_inst[15:13], x_inst[1:0]} == 5'b101_00) //c.fsd
   || ({x_inst[15:13], x_inst[1:0]} == 5'b001_10) //c.fldsp
   || ({x_inst[15:13], x_inst[1:0]} == 5'b101_10) //c.fsdsp
   || ((x_inst[6:0] == 7'b0000111) || (x_inst[6:0] == 7'b0100111)) //flh/flw/fld/fsh/fsw/fsd
      && ((x_inst[14:12]==3'b001)
          || (x_inst[14:12]==3'b010)
          || (x_inst[14:12]==3'b011))
   //if cskyee=0, decd_32_illegal will be 1 due to decd_sel[4] for flr/fsr
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01000_110_0001011) //flrw
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01100_110_0001011) //flrd
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01010_110_0001011) //flurw
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01110_110_0001011) //flurd
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01000_111_0001011) //fsrw
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01100_111_0001011) //fsrd
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01010_111_0001011) //fsurw
   || ({x_inst[31:27],x_inst[14:12],x_inst[6:0]} == 15'b01110_111_0001011))//fsurd
   && (cp0_idu_fs[1:0] == 2'b00);

//------------------------------------------------------------------------------
// XuanTie C906 errata: XTheadMemIdx base-update load with rd == rs1 (reserved)
//------------------------------------------------------------------------------
// Reference: https://github.com/revyos/xuantie-c900-bugs  ("C906 halt sequence")
//            C906 User Manual 15.5.10: "rd 和 rs1 不可相等"
//
// 分析：
//   14 条带基址自增的 load（th.lbib/lbia/lhib/lhia/lwib/lwia/ldib/ldia/
//   lbuib/lbuia/lhuib/lhuia/lwuib/lwuia）在 rd == rs1 时属于保留编码，
//   必须报非法指令异常。本译码器原先没有该检查，于是保留编码被正常执行：
//   dst0 = rd（load 数据）、dst1 = rs1（基址自增），一条指令产生两次写回。
//   IDU 写回表 aq_idu_id_wbt_entry 对同一目的寄存器只做一次 create 计数
//   （create_en = create0_en || create1_en），但 LSU 实际发两次写回，
//   2 位 pending 计数器从 0 回绕到 3，WB_INT_VLD 卡在 0；之后任何以该寄存器
//   为目的的指令都会在 aq_idu_id_ctrl 的 WAW 判定处永久停顿，表现为
//   "machine hang"（errata 里 1000 次跑 250 次挂死的那个 PoC）。
//   这里在译码阶段把该保留编码判为非法指令，符合手册与 RISC-V 约定。
//------------------------------------------------------------------------------
assign decd_memidx_base_upd = (x_inst[6:0] == 7'b0001011) && (x_inst[14:12] == 3'b100)
                           && ( (x_inst[31:27] == 5'b00001)  // th.lbib
                             || (x_inst[31:27] == 5'b00011)  // th.lbia
                             || (x_inst[31:27] == 5'b00101)  // th.lhib
                             || (x_inst[31:27] == 5'b00111)  // th.lhia
                             || (x_inst[31:27] == 5'b01001)  // th.lwib
                             || (x_inst[31:27] == 5'b01011)  // th.lwia
                             || (x_inst[31:27] == 5'b01101)  // th.ldib
                             || (x_inst[31:27] == 5'b01111)  // th.ldia
                             || (x_inst[31:27] == 5'b10001)  // th.lbuib
                             || (x_inst[31:27] == 5'b10011)  // th.lbuia
                             || (x_inst[31:27] == 5'b10101)  // th.lhuib
                             || (x_inst[31:27] == 5'b10111)  // th.lhuia
                             || (x_inst[31:27] == 5'b11001)  // th.lwuib
                             || (x_inst[31:27] == 5'b11011)); // th.lwuia
assign decd_memidx_illegal  = decd_memidx_base_upd && (x_inst[11:7] == x_inst[19:15]);

assign decd_lsu_illegal = decd_flsu_illegal || decd_memidx_illegal;

// &CombBeg; @562
// &CombEnd; @573
// &CombBeg; @575
// &CombEnd; @588
// &CombBeg; @593
// &CombEnd; @600
// &CombBeg; @602
// &CombEnd; @609

//----------------------------------------------------------
//                 FP Illegal Instruction
//----------------------------------------------------------
//FP extension illegal
//1. rounding mode == 3'b101 or rounding mode = 3'b110
//2. rounding mode == 3'b111 and fcsr[7:5] == 3'b101~3'b111
//3. FS==0,execute RV64F/D inst or read/write fcsr/fflags/frm/fxcr
//   read/write fcsr/... will decode in `EU_CP0
assign fp_static_rounding_illegal  = (x_inst[14:12] == 3'b101)
                                  || (x_inst[14:12] == 3'b110);
assign fp_dynamic_rounding_illegal = (x_inst[14:12] == 3'b111)
                                  && ((cp0_idu_frm[2:0] == 3'b101)
                                      ||(cp0_idu_frm[2:0] == 3'b110)
                                      ||(cp0_idu_frm[2:0] == 3'b111));
assign fp_fs_illegal   = (cp0_idu_fs[1:0] == 2'b00); //off
assign decd_fp_illegal =  decd_fp_inst_illegal
                       || fp_static_rounding_illegal
                       || fp_dynamic_rounding_illegal
                       || fp_fs_illegal;

//----------------------------------------------------------
//                Debug Illegal Instruction
//----------------------------------------------------------
//when in debug mode, inst with pc src or dest will be illegal
assign decd_debug_illegal = (x_decd_eu[`EU_WIDTH-1:0] == `EU_BJU);

//----------------------------------------------------------
//               Illegal Instruction Result
//----------------------------------------------------------
//output all illegal
assign x_decd_illegal = decd_32_illegal    && decd_sel[0]
                     || decd_16_illegal    && decd_sel[1]
                     || decd_i_illegal
                     || decd_c_illegal
                     || decd_lsu_illegal
                     || decd_fp_illegal    && decd_sel[2]
                     || decd_cache_illegal && decd_sel[3]
                     || decd_perf_illegal  && decd_sel[4]
                     || decd_vec_illegal   && decd_sel[5]
                     || decd_debug_illegal && rtu_yy_xx_dbgon;

//==========================================================
//          Full Decoder for valid and illegal inst
//==========================================================
//the destination and source valid signal and invalid
//instruction exception is hard to optimazied for timing,
//so here implement a full decoder for: type, dst0_vld, dst_c_vld
//src0_vld, src1_vld, srcc_vld, dstf_vld, dste_vld, srcf0_vld,
//srcf1_vld, srcf2_vld, inv_expt
//----------------------------------------------------------
//                  Decoder Result Selection
//----------------------------------------------------------

assign decd_fp_sel  = (x_inst[6:0] == 7'b1010011)
                   || ({x_inst[6:4],x_inst[1:0]} == 5'b10011);

//32 bits
assign decd_sel[0] = decd_length
                     && !decd_fp_sel
                     && !decd_sel[3]
                     && !decd_sel[4]
                     && !decd_sel[5];
//16 bits
assign decd_sel[1] = !decd_length;
//fp -- vector loads/stores share 0x07/0x27 and win by width encoding
assign decd_sel[2] = decd_fp_sel && !decd_sel[5];
//cache
assign decd_sel[3] = ({x_inst[31:26],x_inst[14:0]}
                     == 21'b000000_000_00000_0001011)
                     && cp0_idu_cskyee;
//perf
assign decd_sel[4] = (x_inst[6:0] == 7'b0001011)
                     && (x_inst[14:12] != 3'b000)
                     && cp0_idu_cskyee;
//vector: aq_rvv_decd claims 0x57, and 0x07/0x27 only for the vector
//width encodings (000/101/110/111); scalar FLH/FLW/FLD/FLQ stay in the
//FP decode.
assign decd_sel[5] = decd_inst_vec;

// &CombBeg; @750
always @(*)
begin
  // vector-only side band (all other classes drive it low)
  x_decd_srcvm_vld = 1'b0;
  case(decd_sel[5:0])
    6'h1: begin
      x_decd_eu[`EU_WIDTH-1:0]     = decd_32_eu[`EU_WIDTH-1:0];
      x_decd_func[`FUNC_WIDTH-1:0] = decd_32_func[`FUNC_WIDTH-1:0];
      x_decd_dst0_vld              = decd_32_dst0_vld;
      x_decd_dst1_vld              = 1'b0;
      x_decd_dstf_vld              = decd_32_dstf_vld;
      x_decd_dstv_late_vld         = 1'b0;
      x_decd_dstv_vld              = decd_32_dstv_vld;
      x_decd_dste_vld              = decd_32_dste_vld;
      x_decd_src0_vld              = decd_32_src0_vld;
      x_decd_src1_vld              = decd_32_src1_vld;
      x_decd_src1_imm_vld          = decd_32_src1_imm_vld;
      x_decd_src2_vld              = decd_32_src2_vld;
      x_decd_src2_imm_vld          = decd_32_src2_imm_vld;
      x_decd_srcf0_vld             = decd_32_srcf0_vld;
      x_decd_srcf1_vld             = decd_32_srcf1_vld;
      x_decd_srcf2_vld             = decd_32_srcf2_vld;
      x_decd_srcv0_vld             = decd_32_srcv0_vld;
      x_decd_srcv1_vld             = decd_32_srcv1_vld;
      x_decd_srcv2_vld             = decd_32_srcv2_vld;
    end
    6'h2: begin
      x_decd_eu[`EU_WIDTH-1:0]     = decd_16_eu[`EU_WIDTH-1:0];
      x_decd_func[`FUNC_WIDTH-1:0] = decd_16_func[`FUNC_WIDTH-1:0];
      x_decd_dst0_vld              = decd_16_dst0_vld;
      x_decd_dst1_vld              = 1'b0;
      x_decd_dstf_vld              = decd_16_dstf_vld;
      x_decd_dstv_late_vld         = 1'b0;
      x_decd_dstv_vld              = 1'b0;
      x_decd_dste_vld              = 1'b0;
      x_decd_src0_vld              = decd_16_src0_vld;
      x_decd_src1_vld              = decd_16_src1_vld;
      x_decd_src1_imm_vld          = decd_16_src1_imm_vld;
      x_decd_src2_vld              = decd_16_src2_vld;
      x_decd_src2_imm_vld          = decd_16_src2_imm_vld;
      x_decd_srcf0_vld             = 1'b0;
      x_decd_srcf1_vld             = decd_16_srcf1_vld;
      x_decd_srcf2_vld             = decd_16_srcf2_vld;
      x_decd_srcv0_vld             = 1'b0;
      x_decd_srcv1_vld             = 1'b0;
      x_decd_srcv2_vld             = 1'b0;
    end
    6'h4: begin
      x_decd_eu[`EU_WIDTH-1:0]     = decd_fp_eu[`EU_WIDTH-1:0];
      x_decd_func[`FUNC_WIDTH-1:0] = decd_fp_func[`FUNC_WIDTH-1:0]
                                   | {1'b0,x_inst[14:12],{`FUNC_WIDTH-4{1'b0}}};
      x_decd_dst0_vld              = decd_fp_dst0_vld;
      x_decd_dst1_vld              = 1'b0;
      x_decd_dstf_vld              = decd_fp_dstf_vld;
      x_decd_dstv_late_vld         = 1'b0;
      x_decd_dstv_vld              = 1'b0;
      x_decd_dste_vld              = decd_fp_dste_vld;
      x_decd_src0_vld              = decd_fp_src0_vld;
      x_decd_src1_vld              = decd_fp_src1_vld;
      x_decd_src1_imm_vld          = 1'b0;
      x_decd_src2_vld              = 1'b0;
      x_decd_src2_imm_vld          = 1'b0;
      x_decd_srcf0_vld             = decd_fp_srcf0_vld;
      x_decd_srcf1_vld             = decd_fp_srcf1_vld;
      x_decd_srcf2_vld             = decd_fp_srcf2_vld;
      x_decd_srcv0_vld             = 1'b0;
      x_decd_srcv1_vld             = 1'b0;
      x_decd_srcv2_vld             = 1'b0;
    end
    6'h8: begin
      x_decd_eu[`EU_WIDTH-1:0]     = decd_cache_eu[`EU_WIDTH-1:0];
      x_decd_func[`FUNC_WIDTH-1:0] = decd_cache_func[`FUNC_WIDTH-1:0];
      x_decd_dst0_vld              = 1'b0;
      x_decd_dst1_vld              = 1'b0;
      x_decd_dstf_vld              = 1'b0;
      x_decd_dstv_late_vld         = 1'b0;
      x_decd_dstv_vld              = 1'b0;
      x_decd_dste_vld              = 1'b0;
      x_decd_src0_vld              = decd_cache_src0_vld;
      x_decd_src1_vld              = 1'b0;
      x_decd_src1_imm_vld          = 1'b0;
      x_decd_src2_vld              = 1'b0;
      x_decd_src2_imm_vld          = 1'b0;
      x_decd_srcf0_vld             = 1'b0;
      x_decd_srcf1_vld             = 1'b0;
      x_decd_srcf2_vld             = 1'b0;
      x_decd_srcv0_vld             = 1'b0;
      x_decd_srcv1_vld             = 1'b0;
      x_decd_srcv2_vld             = 1'b0;
    end
    6'h10: begin
      x_decd_eu[`EU_WIDTH-1:0]     = decd_perf_eu[`EU_WIDTH-1:0];
      x_decd_func[`FUNC_WIDTH-1:0] = decd_perf_func[`FUNC_WIDTH-1:0]
                                   | {{`FUNC_WIDTH-16{1'b0}},decd_lsr_src3_imm[1],10'b0,decd_lsr_src3_imm[0],{4{1'b0}}};
      x_decd_dst0_vld              = decd_perf_dst0_vld;
      x_decd_dst1_vld              = decd_perf_dst1_vld;
      x_decd_dstf_vld              = decd_perf_dstf_vld;
      x_decd_dstv_late_vld         = 1'b0;
      x_decd_dstv_vld              = 1'b0;
      x_decd_dste_vld              = 1'b0;
      x_decd_src0_vld              = decd_perf_src0_vld;
      x_decd_src1_vld              = decd_perf_src1_vld;
      x_decd_src1_imm_vld          = decd_perf_src1_imm_vld;
      x_decd_src2_vld              = decd_perf_src2_vld;
      x_decd_src2_imm_vld          = decd_perf_src2_imm_vld;
      x_decd_srcf0_vld             = 1'b0;
      x_decd_srcf1_vld             = decd_perf_srcf1_vld;
      x_decd_srcf2_vld             = decd_perf_srcf2_vld;
      x_decd_srcv0_vld             = 1'b0;
      x_decd_srcv1_vld             = 1'b0;
      x_decd_srcv2_vld             = 1'b0;
    end
    6'h20: begin
      x_decd_eu[`EU_WIDTH-1:0]     = vec_eu[`EU_WIDTH-1:0];
      x_decd_func[`FUNC_WIDTH-1:0] = vec_lsu_sel
                                   ? vec_lsu_func[`FUNC_WIDTH-1:0]
                                   : (vec_is_vset
                                      ? (vec_vsetvl ? `FUNC_VSETVL : `FUNC_VSETVLI)
                                      : vec_func[`FUNC_WIDTH-1:0]);
      x_decd_dst0_vld              = vec_dst0_vld;
      x_decd_dst1_vld              = 1'b0;
      x_decd_dstf_vld              = vec_dstf_vld;
      x_decd_dstv_late_vld         = vec_dstv_late_vld;
      x_decd_dstv_vld              = vec_dstv_vld;
      x_decd_dste_vld              = vec_dste_vld;
      x_decd_src0_vld              = vec_src0_vld;
      x_decd_src1_vld              = vec_src1_vld;
      x_decd_src1_imm_vld          = vec_src1_imm_vld;
      x_decd_src2_vld              = 1'b0;
      x_decd_src2_imm_vld          = 1'b0;
      x_decd_srcf0_vld             = 1'b0;
      x_decd_srcf1_vld             = vec_srcf1_vld;
      x_decd_srcf2_vld             = 1'b0;
      x_decd_srcv0_vld             = vec_srcv0_vld;
      x_decd_srcv1_vld             = vec_srcv1_vld;
      x_decd_srcv2_vld             = vec_srcv2_vld;
      x_decd_srcvm_vld             = vec_srcvm_vld;
    end
    default: begin
      x_decd_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'bx}};
      x_decd_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'bx}};
      x_decd_dst0_vld              = 1'bx;
      x_decd_dst1_vld              = 1'bx;
      x_decd_dstf_vld              = 1'bx;
      x_decd_dstv_late_vld         = 1'bx;
      x_decd_dstv_vld              = 1'bx;
      x_decd_dste_vld              = 1'bx;
      x_decd_src0_vld              = 1'bx;
      x_decd_src1_vld              = 1'bx;
      x_decd_src1_imm_vld          = 1'bx;
      x_decd_src2_vld              = 1'bx;
      x_decd_src2_imm_vld          = 1'bx;
      x_decd_srcf0_vld             = 1'bx;
      x_decd_srcf1_vld             = 1'bx;
      x_decd_srcf2_vld             = 1'bx;
      x_decd_srcv0_vld             = 1'bx;
      x_decd_srcv1_vld             = 1'bx;
      x_decd_srcv2_vld             = 1'bx;
    end
  endcase
// &CombEnd; @904
end

//----------------------------------------------------------
//                   16 bits Full Decoder
//----------------------------------------------------------
// &CombBeg; @909
always @( x_inst[1:0]
       or x_inst[15:2])
begin
  //initialize decoded information value
  decd_16_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'b0}};
  decd_16_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'b0}};
  //operand prepare information: valid, and types
  decd_16_dst0_vld              = 1'b0;
  decd_16_dstf_vld              = 1'b0;
  decd_16_src0_vld              = 1'b0;
  decd_16_src1_vld              = 1'b0;
  decd_16_src1_imm_vld          = 1'b0;
  decd_16_src2_vld              = 1'b0;
  decd_16_src2_imm_vld          = 1'b0;
  decd_16_srcf1_vld             = 1'b0;
  decd_16_srcf2_vld             = 1'b0;
  //illegal instruction
  decd_16_illegal               = 1'b0;

  casez({x_inst[15:10], x_inst[6:5], x_inst[1:0]})
    //16-bits instructions decode logic
    10'b000???_??00:begin //c.addi4spn
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_ADDI4SPN;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b001???_??00:begin //c.fld
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_FLD;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dstf_vld              = 1'b1;
      end
    10'b010???_??00:begin //c.lw
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_LW;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b011???_??00:begin //c.ld
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_LD;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b101???_??00:begin //c.fsd
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_FSD;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_srcf2_vld             = 1'b1;
      end
    10'b110???_??00:begin //c.sw
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SW;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_src2_vld              = 1'b1;
      end
    10'b111???_??00:begin //c.sd
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SD;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_src2_vld              = 1'b1;
      end
    10'b000???_??01:begin //c.addi / c.nop
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_ADDI;
      decd_16_src0_vld              = (x_inst[11:7] != 5'b0);
      decd_16_src1_imm_vld          = (x_inst[11:7] != 5'b0);
      decd_16_dst0_vld              = (x_inst[11:7] != 5'b0);
      end
    10'b001???_??01:begin //c.addiw
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_ADDIW;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b010???_??01:begin //c.li
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_LI;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b011???_??01:begin //c.addi16sp, c.lui
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = (x_inst[11:7] == 5'd2) ? `FUNC_C_ADDI16SP
                                                             : `FUNC_C_LUI;
      decd_16_src0_vld              = (x_inst[11:7] == 5'd2);
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100?00_??01:begin //c.srli
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SRLI;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100?01_??01:begin //c.srai
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SRAI;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100?10_??01:begin //c.andi
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_ANDI;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100011_0001:begin //c.sub
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SUB;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_vld              = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100011_0101:begin //c.xor
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_XOR;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_vld              = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100011_1001:begin //c.or
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_OR;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_vld              = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100011_1101:begin //c.and
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_AND;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_vld              = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100111_0001:begin //c.subw
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SUBW;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_vld              = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b100111_0101:begin //c.addw
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_ADDW;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_vld              = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b101???_??01:begin //c.j
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_J;
      decd_16_src2_imm_vld          = 1'b1;
      end
    10'b110???_??01:begin //c.beqz
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_BEQZ;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_src2_imm_vld          = 1'b1;
      decd_16_src0_vld              = 1'b1;
      end
    10'b111???_??01:begin //c.bnez
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_BNEZ;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_src2_imm_vld          = 1'b1;
      decd_16_src0_vld              = 1'b1;
      end
    10'b000???_??10:begin //c.slli
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SLLI;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b001???_??10:begin //c.fldsp
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_FLDSP;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dstf_vld              = 1'b1;
      end
    10'b010???_??10:begin //c.lwsp
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_LWSP;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b011???_??10:begin //c.ldsp
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_LDSP;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_dst0_vld              = 1'b1;
      end
    10'b1000??_??10:begin //c.jr / c.mv
      decd_16_eu[`EU_WIDTH-1:0]     = (x_inst[6:2] == 5'b0) ? `EU_BJU : `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = (x_inst[6:2] == 5'b0) ? `FUNC_C_JR
                                                            : `FUNC_C_MV;
      decd_16_src1_imm_vld          = (x_inst[6:2] != 5'b0);
      decd_16_src2_imm_vld          = (x_inst[6:2] == 5'b0);
      decd_16_src0_vld              = 1'b1;
      decd_16_dst0_vld              = (x_inst[6:2] != 5'b0);
      end
    10'b1001??_??10:begin //c.jalr / c.add //c.ebreak
      decd_16_eu[`EU_WIDTH-1:0]     = (x_inst[6:2] == 5'b0)
                                      ? ((x_inst[11:7] == 5'b0) ? `EU_CP0 : `EU_BJU)
                                      : `EU_ALU;
      decd_16_func[`FUNC_WIDTH-1:0] = (x_inst[6:2] == 5'b0)
                                      ? ((x_inst[11:7] == 5'b0) ? `FUNC_EBREAK :  `FUNC_C_JALR)
                                      :  `FUNC_C_ADD;
      decd_16_src0_vld              = (x_inst[11:7] != 5'b0);
      decd_16_src2_imm_vld          = (x_inst[6:2] == 5'b0) && (x_inst[11:7] != 5'b0);
      decd_16_src1_vld              = (x_inst[11:7] != 5'b0)
                                      && (x_inst[6:2] != 5'b0);
      decd_16_dst0_vld              = (x_inst[11:2] != 10'b0000011100);
      end
    10'b101???_??10:begin //c.fsdsp
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_FSDSP;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_srcf2_vld             = 1'b1;
      end
    10'b110???_??10:begin //c.swsp
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SWSP;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_src2_vld              = 1'b1;
      end
    10'b111???_??10:begin //c.sdsp
      decd_16_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_16_func[`FUNC_WIDTH-1:0] = `FUNC_C_SDSP;
      decd_16_src0_vld              = 1'b1;
      decd_16_src1_imm_vld          = 1'b1;
      decd_16_src2_vld              = 1'b1;
      end
    default:begin                //invalid instruction
      //deal in fence
      decd_16_illegal               = 1'b1;  //invalid instruction exception
    end
  endcase
// &CombEnd; @1171
end


//----------------------------------------------------------
//                   32 bits Full Decoder
//----------------------------------------------------------
// &CombBeg; @1177
always @( x_inst[14:12]
       or x_inst[31:25]
       or x_inst[6:2]
       or x_inst[20])
begin
  //initialize decoded information value
  decd_32_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'b0}};
  decd_32_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'b0}};
  //operand prepare information: valid, and types
  decd_32_dst0_vld              = 1'b0;
  decd_32_dstf_vld              = 1'b0;
  decd_32_dste_vld              = 1'b0;
  decd_32_src0_vld              = 1'b0;
  decd_32_src1_vld              = 1'b0;
  decd_32_src1_imm_vld          = 1'b0;
  decd_32_src2_vld              = 1'b0;
  decd_32_src2_imm_vld          = 1'b0;
  decd_32_srcf0_vld             = 1'b0;
  decd_32_srcf1_vld             = 1'b0;
  decd_32_srcf2_vld             = 1'b0;
  decd_32_srcv0_vld             = 1'b0;
  decd_32_srcv1_vld             = 1'b0;
  decd_32_srcv2_vld             = 1'b0;
  decd_32_dstv_vld              = 1'b0;
  //illegal instruction
  decd_32_illegal               = 1'b0;

  casez({x_inst[31:25], x_inst[14:12], x_inst[6:2]})
    //16-bits instructions decode logic
    //32-bits instructions decode logic
    15'b?????_?????01101:begin //lui
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LUI;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b??????????00101:begin //auipc
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_AUIPC;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b??????????11011:begin //jal (dst0_vlddeal in split)
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_JAL;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????00011001:begin //jalr (dst0_vlddeal in split)
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_JALR;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????00011000:begin //beq
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_BEQ;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_src1_vld              = 1'b1;
      end
    15'b???????00111000:begin //bne
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_BNE;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_src1_vld              = 1'b1;
      end
    15'b???????10011000:begin //blt
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_BLT;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_src1_vld              = 1'b1;
      end
    15'b???????10111000:begin //bge
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_BGE;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_src1_vld              = 1'b1;
      end
    15'b???????11011000:begin //bltu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_BLTU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_src1_vld              = 1'b1;
      end
    15'b???????11111000:begin //bgeu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_BJU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_BGEU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_imm_vld          = 1'b1;
      decd_32_src1_vld              = 1'b1;
      end
    15'b???????00000000:begin //lb
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LB;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????00100000:begin //lh
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LH;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????01000000:begin //lw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????01100000:begin //ld
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LD;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????10000000:begin //lbu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LBU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????10100000:begin //lhu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LHU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????11000000:begin //lwu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LWU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????00100001:begin //flh
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FLH;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dstf_vld              = 1'b1;
      end
    15'b???????01000001:begin //flw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FLW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dstf_vld              = 1'b1;
      end
    15'b???????01100001:begin //fld
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FLD;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dstf_vld              = 1'b1;
      end
    15'b???????00001000:begin //sb
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SB;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_src2_vld              = 1'b1;
      end
    15'b???????00101000:begin //sh
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SH;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_src2_vld              = 1'b1;
      end
    15'b???????01001000:begin //sw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_src2_vld              = 1'b1;
      end
    15'b???????01101000:begin //sd
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SD;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_src2_vld              = 1'b1;
      end
    15'b???????00101001:begin //fsh
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FSH; 
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_srcf2_vld             = 1'b1;
      end
    15'b???????01001001:begin //fsw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FSW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_srcf2_vld             = 1'b1;
      end
    15'b???????01101001:begin //fsd
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FSD;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_srcf2_vld             = 1'b1;
      end
    15'b???????00000100:begin //addi
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_ADDDI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????01000100:begin //slti
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLTI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????01100100:begin //sltiu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLTIU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????10000100:begin //xori
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_XORI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????11000100:begin //ori
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_ORI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????11100100:begin //andi
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_ANDI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000?00100100:begin //slli
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLLI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000?10100100:begin //srli
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRLI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b010000?10100100:begin //srai
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRAI;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????00000110:begin //addiw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_ADDIW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000000100110:begin //slliw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLLIW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000010100110:begin //srliw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRLIW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b010000010100110:begin //sraiw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRAIW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000000001110:begin //addw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_ADDW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b010000000001110:begin //subw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SUBW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000000101110:begin //sllw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLLW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000010101110:begin //srlw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRLW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b010000010101110:begin //sraw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRAW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000000001100:begin //add
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_ADD;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b010000000001100:begin //sub
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SUB;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000000101100:begin //sll
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLL;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000001001100:begin //slt
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLT;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000001101100:begin //sltu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SLTU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000010001100:begin //xor
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_XOR;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000010101100:begin //srl
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRL;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b010000010101100:begin //sra
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SRA;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000011001100:begin //or
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_OR;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000011101100:begin //and
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_AND;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000100001100:begin //mul
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_MUL;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000100101100:begin //mulh
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_MULH;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000101001100:begin //mulhsu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_MULHSU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000101101100:begin //mulhu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_MULHU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000110001100:begin //div
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_DIV;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000110101100:begin //divu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_DIVU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000111001100:begin //rem
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_REM;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000111101100:begin //remu
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_REMU;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000100001110:begin //mulw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_MULW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000110001110:begin //divw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_DIVW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000110101110:begin //divuw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_DIVUW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000111001110:begin //remw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_REMW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b000000111101110:begin //remuw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_DIV;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_REMUW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b00010??01001011:begin //lr.w
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LR_W;
      decd_32_src0_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b00011??01001011:begin //sc.w
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SC_W;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b00000??01001011:begin //amoadd.w
      //deal in fence / split
      end
    15'b00001??01001011:begin //amoswap.w
      //deal in fence / split
      end
    15'b00100??01001011:begin //amoxor.w
      //deal in fence / split
      end
    15'b01100??01001011:begin //amoand.w
      //deal in fence / split
      end
    15'b01000??01001011:begin //amoor.w
      //deal in fence / split
      end
    15'b10000??01001011:begin //amomin.w
      //deal in fence / split
      end
    15'b10100??01001011:begin //amomax.w
      //deal in fence / split
      end
    15'b11000??01001011:begin //amominu.w
      //deal in fence / split
      end
    15'b11100??01001011:begin //amomaxu.w
      //deal in fence / split
      end
    15'b00010??01101011:begin //lr.d
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_LR_D;
      decd_32_src0_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b00011??01101011:begin //sc.d
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_SC_D;
      decd_32_src0_vld              = 1'b1;
      decd_32_src2_vld              = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b00000??01101011:begin //amoadd.d
      //deal in fence / split
      end
    15'b00001??01101011:begin //amoswap.d
      //deal in fence / split
      end
    15'b00100??01101011:begin //amoxor.d
      //deal in fence / split
      end
    15'b01100??01101011:begin //amoand.d
      //deal in fence / split
      end
    15'b01000??01101011:begin //amoor.d
      //deal in fence / split
      end
    15'b10000??01101011:begin //amomin.d
      //deal in fence / split
      end
    15'b10100??01101011:begin //amomax.d
      //deal in fence / split
      end
    15'b11000??01101011:begin //amominu.d
      //deal in fence / split
      end
    15'b11100??01101011:begin //amomaxu.d
      //deal in fence / split
      end
    15'b???????00000011:begin //fence
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FENCE;
      end
    15'b???????00100011:begin //fence.i
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_FENCEI;
      end
    15'b000000000011100:begin //ecall ebreak
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = x_inst[20] ? `FUNC_EBREAK
                                                 : `FUNC_ECALL;
      end
    15'b011110100011100:begin //dret
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_DRET;
      end
    15'b000100000011100:begin //sret wfi
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = x_inst[20] ? `FUNC_WFI
                                                 : `FUNC_SRET;
      end
    15'b000100100011100:begin //sfence.vma
      //deal in fence / split
      end
    15'b001100000011100:begin //mret
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_MRET;
      end
    15'b???????00111100:begin //csrrw
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_CSRRW;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????01011100:begin //csrrs
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_CSRRS;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????01111100:begin //csrrc
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_CSRRC;
      decd_32_src0_vld              = 1'b1;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????10111100:begin //csrwi
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_CSRRWI;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????11011100:begin //csrsi
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_CSRRSI;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    15'b???????11111100:begin //csrci
      decd_32_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_32_func[`FUNC_WIDTH-1:0] = `FUNC_CSRRCI;
      decd_32_src1_imm_vld          = 1'b1;
      decd_32_dst0_vld              = 1'b1;
      end
    default:begin                //invalid instruction
      //deal in fence
      decd_32_illegal               = 1'b1;  //invalid instruction exception
    end
  endcase
// &CombEnd; @2150
end

//----------------------------------------------------------
//       FP part0 Full Decoder(except fused multiply add)
//----------------------------------------------------------
// &CombBeg; @2155
always @( x_inst[14:12]
       or x_inst[31:20])
begin
  //initialize decoded information value
  decd_fp0_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'b0}};
  decd_fp0_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'b0}};
  //operand prepare information: valid, and types
  decd_fp0_dst0_vld              = 1'b0;
  decd_fp0_dstf_vld              = 1'b0;
  decd_fp0_dste_vld              = 1'b0;
  decd_fp0_src0_vld              = 1'b0;
  decd_fp0_src1_vld              = 1'b0;
  decd_fp0_srcf0_vld             = 1'b0;
  decd_fp0_srcf1_vld             = 1'b0;
  //illegal instruction
  decd_fp0_illegal               = 1'b0;

  casez({x_inst[31:20], x_inst[14:12]})
    15'b0001010????????: begin  //fmul.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMULH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
     15'b0000010????????: begin  //fadd.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FADDH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0000110????????: begin  //fsub.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSUBH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0001110????????: begin  //fdiv.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FDSU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FDIVH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b010111000000???: begin  //fsqrt.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FDSU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSQRTH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b0010010?????000: begin  //fsgnj.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010010?????001: begin  //fsgnjn.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJNH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010010?????010: begin  //fsgnjx.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJXH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010110?????000: begin  //fmin.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMINH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010110?????001: begin  //fmax.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMAXH;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b110001000000???: begin  //fcvt.w.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_SI32_F16;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b110001000001???: begin  //fcvt.wu.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_UI32_F16;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b111001000000000: begin  //fmv.x.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMV_SI16_F16;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b1010010?????010: begin //feq.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FEQH;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b1010010?????001: begin //flt.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FLTH;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b1010010?????000: begin //fle.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FLEH;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b111001000000001: begin //fclass.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCLASSH;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b110101000000???: begin //fcvt.h.w
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F16_SI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110101000001???: begin //fcvt.h.wu
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F16_UI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b111101000000000: begin  //fmv.h.x
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMV_F16_SI16;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;
      end
    15'b110001000010???: begin //fcvt.l.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_SI64_F16;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110001000011???: begin //fcvt.lu.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_UI64_F16;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110101000010???: begin //fcvt.h.l
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F16_SI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110101000011???: begin //fcvt.h.lu
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F16_UI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b010000000010???: begin //fcvt.s.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F32_F16;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b010001000000???: begin //fcvt.h.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F16_F32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b010000100010???: begin //fcvt.d.h
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F64_F16;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b010001000001???: begin //fcvt.h.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F16_F64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end

    15'b0000000????????: begin  //fadd.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FADDS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0000100????????: begin  //fsub.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSUBS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0001000????????: begin  //fmul.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMULS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0001100????????: begin  //fdiv.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FDSU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FDIVS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b010110000000???: begin  //fsqrt.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FDSU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSQRTS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b0010000?????000: begin  //fsgnj.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010000?????001: begin  //fsgnjn.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJNS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010000?????010: begin //fsgnjx.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJXS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010100?????000: begin //fmin.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMINS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010100?????001: begin //fmax.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMAXS;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b110000000000???: begin //fcvt.w.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_SI32_F32;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b110000000001???: begin //fcvt.wu.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_UI32_F32;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b111000000000000: begin //fmv.x.w
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMV_SI32_F32;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b1010000?????010: begin //feq.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FEQS;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b1010000?????001: begin //flt.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FLTS;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b1010000?????000: begin //fle.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FLES;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b111000000000001: begin //fclass.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCLASSS;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b110100000000???: begin //fcvt.s.w
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F32_SI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110100000001???: begin //fcvt.s.wu
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F32_UI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b111100000000000: begin  //fmv.w.x
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMV_F32_SI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;
      end
    15'b110000000010???: begin //fcvt.l.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_SI64_F32;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110000000011???: begin //fcvt.lu.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_UI64_F32;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110100000010???: begin //fcvt.s.l
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F32_SI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110100000011???: begin //fcvt.s.lu
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F32_UI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b0000001????????: begin  //fadd.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FADDD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0000101????????: begin  //fsub.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSUBD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0001001????????: begin  //fmul.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMULD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0001101????????: begin  //fdiv.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FDSU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FDIVD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b010110100000???: begin  //fsqrt.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FDSU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSQRTD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b0010001?????000: begin  //fsgnj.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010001?????001: begin  //fsgnjn.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJND;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010001?????010: begin //fsgnjx.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FSGNJXD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010101?????000: begin //fmin.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMIND;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b0010101?????001: begin //fmax.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMAXD;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b010000000001???: begin //fcvt.s.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F32_F64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b010000100000???: begin //fcvt.d.s
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F64_F32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b0;
      end
    15'b1010001?????010: begin //feq.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FEQD;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b1010001?????001: begin //flt.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FLTD;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b1010001?????000: begin //fle.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FALU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FLED;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_dste_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      decd_fp0_srcf1_vld             = 1'b1;
      end
    15'b111000100000001: begin //fclass.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCLASSD;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b110000100000???: begin //fcvt.w.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_SI32_F64;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110000100001???: begin //fcvt.wu.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_UI32_F64;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110100100000???: begin //fcvt.d.w
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F64_SI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110100100001???: begin //fcvt.d.wu
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F64_UI32;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110000100010???: begin //fcvt.l.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_SI64_F64;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110000100011???: begin //fcvt.lu.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_UI64_F64;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b111000100000000: begin //fmv.x.d
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMV_SI64_F64;
      decd_fp0_dst0_vld              = 1'b1;
      decd_fp0_srcf0_vld             = 1'b1;
      end
    15'b110100100010???: begin //fcvt.d.l
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F64_SI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b110100100011???: begin //fcvt.d.lu
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FCVT;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FCVT_F64_UI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;      
      decd_fp0_dste_vld              = 1'b1;      
      end
    15'b111100100000000: begin  //fmv.d.x
      decd_fp0_eu[`EU_WIDTH-1:0]     = `EU_FSPU;
      decd_fp0_func[`FUNC_WIDTH-1:0] = `FUNC_FMV_F64_SI64;
      decd_fp0_dstf_vld              = 1'b1;
      decd_fp0_src1_vld              = 1'b1;
      end
    default:             begin  //invalid instruction
      //deal in fence
      decd_fp0_illegal               = 1'b1;  //invalid instruction exception
    end
  endcase
// &CombEnd; @2749
end

//----------------------------------------------------------
//       FP part1 Full Decoder(fused multiply add)
//----------------------------------------------------------
// &CombBeg; @2754
always @( x_inst[4:2]
       or x_inst[26:25])
begin
  //initialize decoded information value
  decd_fp1_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'b0}};
  decd_fp1_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'b0}};
  //operand prepare information: valid, and types
  decd_fp1_dst0_vld              = 1'b0;
  decd_fp1_dstf_vld              = 1'b0;
  decd_fp1_dste_vld              = 1'b0;
  decd_fp1_src0_vld              = 1'b0;
  decd_fp1_srcf0_vld             = 1'b0;
  decd_fp1_srcf1_vld             = 1'b0;
  decd_fp1_srcf2_vld             = 1'b0;
  //illegal instruction
  decd_fp1_illegal               = 1'b0;

  casez({x_inst[26:25], x_inst[4:2]})
    5'b10000: begin //fmadd.h
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FMADDH;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b10001: begin //fmsub.h
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FMSUBH;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b10010: begin //fnmsub.h
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FNMSUBH;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b10011: begin //fnmadd.h
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FNMADDH;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b00000: begin //fmadd.s
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FMADDS;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b00001: begin //fmsub.s
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FMSUBS;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b00010: begin //fnmsub.s
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FNMSUBS;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b00011: begin //fnmadd.s
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FNMADDS;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b01000: begin //fmadd.d
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FMADDD;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b01001: begin //fmsub.d
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FMSUBD;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b01010: begin //fnmsub.d
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FNMSUBD;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    5'b01011: begin //fnmadd.d
      decd_fp1_eu[`EU_WIDTH-1:0]     = `EU_FMAU;
      decd_fp1_func[`FUNC_WIDTH-1:0] = `FUNC_FNMADDD;
      decd_fp1_dstf_vld              = 1'b1;
      decd_fp1_dste_vld              = 1'b1;
      decd_fp1_srcf0_vld             = 1'b1;
      decd_fp1_srcf1_vld             = 1'b1;
      decd_fp1_srcf2_vld             = 1'b1;
      end
    default:             begin  //invalid instruction
      //deal in fence
      decd_fp1_illegal               = 1'b1;  //invalid instruction exception
    end
  endcase
// &CombEnd; @2883
end

assign decd_fp0_sel = x_inst[6:0] == 7'b1010011;
assign decd_fp1_sel = {x_inst[6:4],x_inst[1:0]} == 5'b10011;

// &CombBeg; @2888
always @( decd_fp1_eu[9:0]
       or decd_fp0_dst0_vld
       or decd_fp1_sel
       or decd_fp0_src1_vld
       or decd_fp0_srcf1_vld
       or decd_fp0_src0_vld
       or decd_fp0_func[19:0]
       or decd_fp0_illegal
       or decd_fp0_sel
       or decd_fp1_func[19:0]
       or decd_fp1_dste_vld
       or decd_fp1_illegal
       or decd_fp1_srcf2_vld
       or decd_fp0_dstf_vld
       or decd_fp1_dstf_vld
       or decd_fp0_srcf0_vld
       or decd_fp1_srcf1_vld
       or decd_fp0_eu[9:0]
       or decd_fp1_src0_vld
       or decd_fp1_dst0_vld
       or decd_fp0_dste_vld
       or decd_fp1_srcf0_vld)
begin
  case({decd_fp1_sel,decd_fp0_sel})
    2'h1: begin
      decd_fp_eu[`EU_WIDTH-1:0]     = decd_fp0_eu[`EU_WIDTH-1:0];
      decd_fp_func[`FUNC_WIDTH-1:0] = decd_fp0_func[`FUNC_WIDTH-1:0];
      decd_fp_dst0_vld              = decd_fp0_dst0_vld;
      decd_fp_dstf_vld              = decd_fp0_dstf_vld;
      decd_fp_dste_vld              = decd_fp0_dste_vld;
      decd_fp_src0_vld              = decd_fp0_src0_vld;
      decd_fp_src1_vld              = decd_fp0_src1_vld;
      decd_fp_srcf0_vld             = decd_fp0_srcf0_vld;
      decd_fp_srcf1_vld             = decd_fp0_srcf1_vld;
      decd_fp_srcf2_vld             = 1'b0;
      decd_fp_inst_illegal          = decd_fp0_illegal;
    end
    2'h2: begin
      decd_fp_eu[`EU_WIDTH-1:0]     = decd_fp1_eu[`EU_WIDTH-1:0];
      decd_fp_func[`FUNC_WIDTH-1:0] = decd_fp1_func[`FUNC_WIDTH-1:0];
      decd_fp_dst0_vld              = decd_fp1_dst0_vld;
      decd_fp_dstf_vld              = decd_fp1_dstf_vld;
      decd_fp_dste_vld              = decd_fp1_dste_vld;
      decd_fp_src0_vld              = decd_fp1_src0_vld;
      decd_fp_src1_vld              = 1'b0;
      decd_fp_srcf0_vld             = decd_fp1_srcf0_vld;
      decd_fp_srcf1_vld             = decd_fp1_srcf1_vld;
      decd_fp_srcf2_vld             = decd_fp1_srcf2_vld;
      decd_fp_inst_illegal          = decd_fp1_illegal;
    end
    default: begin
      decd_fp_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'bx}};
      decd_fp_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'bx}};
      decd_fp_dst0_vld              = 1'bx;
      decd_fp_dstf_vld              = 1'bx;
      decd_fp_dste_vld              = 1'bx;
      decd_fp_src0_vld              = 1'bx;
      decd_fp_src1_vld              = 1'bx;
      decd_fp_srcf0_vld             = 1'bx;
      decd_fp_srcf1_vld             = 1'bx;
      decd_fp_srcf2_vld             = 1'bx;
      decd_fp_inst_illegal          = 1'bx;
    end
  endcase
// &CombEnd; @2930
end

//----------------------------------------------------------
//              Cache Extension Full Decoder
//----------------------------------------------------------
// &CombBeg; @2935
always @( cp0_idu_ucme
       or cp0_yy_priv_mode[1:0]
       or rtu_yy_xx_dbgon
       or x_inst[25:15])
begin
  //initialize decoded information value
  decd_cache_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'b0}};
  decd_cache_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'b0}};
  //operand prepare information: valid, and types
  decd_cache_src0_vld              = 1'b0;
  //illegal instruction
  decd_cache_illegal               = 1'b0;

  casez({x_inst[25],x_inst[24:20],x_inst[19:15]})
    //32-bits instructions decode logic
    11'b0_00010_00000:begin //dcache.iall
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_IALL;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_00001_00000:begin //dcache.call
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CALL;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_00011_00000:begin //dcache.ciall
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CIALL;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_00010_?????:begin //dcache.isw
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_ISW;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_00001_?????:begin //dcache.csw
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CSW;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_00011_?????:begin //dcache.cisw
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CISW;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_00110_?????:begin //dcache.iva
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_IVA;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_00101_?????:begin //dcache.cva
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CVA;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && (!cp0_idu_ucme && !rtu_yy_xx_dbgon);
      end
    11'b1_00100_?????:begin //dcache.cval1
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CVAL1;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && (!cp0_idu_ucme && !rtu_yy_xx_dbgon);
      end
    11'b1_00111_?????:begin //dcache.civa
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CIVA;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && (!cp0_idu_ucme && !rtu_yy_xx_dbgon);
      end
    11'b1_01010_?????:begin //dcache.ipa
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_IPA;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_01001_?????:begin //dcache.cpa
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CPA;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_01000_?????:begin //dcache.cpal1
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CPAL1;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_01011_?????:begin //dcache.cipa
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_DCACHE_CIPA;
      decd_cache_src0_vld              = 1'b1;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_10000_00000:begin //icache.iall
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_FENCEI;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_10001_00000:begin //icache.ialls
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_FENCEI;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b1_10000_?????:begin //icache.iva
      //deal in fence / split
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && (!cp0_idu_ucme && !rtu_yy_xx_dbgon);
      end
    11'b1_11000_?????:begin //icache.ipa
      //deal in fence / split
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_10110_00000:begin //l2cache.iall
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_CACHE;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_10101_00000:begin //l2cache.call
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_CACHE;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_10111_00000:begin //l2cache.ciall
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_CACHE;
      decd_cache_illegal               = cp0_yy_priv_mode[1:0] == 2'b0
                                      && !rtu_yy_xx_dbgon;
      end
    11'b0_11000_00000:begin //sync
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_SYNC;
      end
    11'b0_11001_00000:begin //sync.s
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_SYNC;
      end
    11'b0_11010_00000:begin //sync.i
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_SYNCI;
      end
    11'b0_11011_00000:begin //sync.is
      decd_cache_eu[`EU_WIDTH-1:0]     = `EU_CP0;
      decd_cache_func[`FUNC_WIDTH-1:0] = `FUNC_SYNCI;
      end
    default: begin                //invalid instruction
      //deal in fence
      decd_cache_illegal               = 1'b1;  //invalid instruction exception
    end
  endcase
// &CombEnd; @3102
end

//----------------------------------------------------------
//           Performance Extension Full Decoder
//----------------------------------------------------------
// &CombBeg; @3107
always @( x_inst[14:12]
       or x_inst[31:25])
begin
  //initialize decoded information value
  decd_perf_eu[`EU_WIDTH-1:0]     = {`EU_WIDTH{1'b0}};
  decd_perf_func[`FUNC_WIDTH-1:0] = {`FUNC_WIDTH{1'b0}};
  //operand prepare information: valid, and types
  decd_perf_src0_vld              = 1'b0;
  decd_perf_src1_vld              = 1'b0;
  decd_perf_src1_imm_vld          = 1'b0;
  decd_perf_src2_vld              = 1'b0;
  decd_perf_src2_imm_vld          = 1'b0;
  decd_perf_dst0_vld              = 1'b0;
  decd_perf_dst1_vld              = 1'b0;
  decd_perf_srcf1_vld             = 1'b0;
  decd_perf_srcf2_vld             = 1'b0;
  decd_perf_dstf_vld              = 1'b0;
  //illegal instruction
  decd_perf_illegal               = 1'b0;

  casez({x_inst[31:25],x_inst[14:12]})
    //32-bits instructions decode logic
    10'b00000??001:begin //addsl
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_ADDSL;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src2_imm_vld          = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b000100?001:begin //srri
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SRRI;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0001010001:begin //srriw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SRRIW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b1000000001:begin //tstnbz
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_TSTNBZ;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b1000001001:begin //rev
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_REV;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b1000010001:begin //ff0
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FF0;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b1000011001:begin //ff1
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FF1;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b100010?001:begin //tst
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_TST;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b1001000001:begin //revw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_REVW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0100000001:begin //mveqz
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MVEQZ;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0100001001:begin //mvnez
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MVNEZ;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0010000001:begin //mula
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MULA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0010001001:begin //muls
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MULS;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0010010001:begin //mulaw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MULAW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0010011001:begin //mulsw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MULSW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0010100001:begin //mulah
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MULAH;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b0010101001:begin //mulsh
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_MULT;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_MULSH;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b???????010:begin //ext
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_EXT;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b???????011:begin //extu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_ALU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_EXTU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b00000??100:begin //lrb
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b00100??100:begin //lrh
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRH;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b01000??100:begin //lrw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b01100??100:begin //lrd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b10000??100:begin //lrbu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRBU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b10100??100:begin //lrhu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRHU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b11000??100:begin //lrwu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LRWU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b00010??100:begin //lurb
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b00110??100:begin //lurh
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURH;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b01010??100:begin //lurw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b01110??100:begin //lurd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b10010??100:begin //lurbu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURBU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b10110??100:begin //lurhu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURHU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b11010??100:begin //lurwu
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LURWU;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      end
    10'b00001??100:begin //lbib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LBIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b00011??100:begin //lbia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LBIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b00101??100:begin //lhib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LHIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b00111??100:begin //lhia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LHIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01001??100:begin //lwib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LWIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01011??100:begin //lwia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LWIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01101??100:begin //ldib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LDIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01111??100:begin //ldia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LDIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b10001??100:begin //lbuib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LBUIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b10011??100:begin //lbuia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LBUIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b10101??100:begin //lhuib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LHUIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b10111??100:begin //lhuia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LHUIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b11001??100:begin //lwuib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LWUIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b11011??100:begin //lwuia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_LWUIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_dst0_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b11100??100:begin //lwd
      //deal in fence / split
      end
    10'b11110??100:begin //lwud
      //deal in fence / split
      end
    10'b11111??100:begin //ldd
      //deal in fence / split
      end
    10'b00000??101:begin //srb
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SRB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b00100??101:begin //srh
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SRH;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b01000??101:begin //srw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SRW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b01100??101:begin //srd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SRD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b00010??101:begin //surb
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SURB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b00110??101:begin //surh
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SURH;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b01010??101:begin //surw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SURW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b01110??101:begin //surd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SURD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      end
    10'b00001??101:begin //sbib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SBIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b00011??101:begin //sbia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SBIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b00101??101:begin //shib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SHIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b00111??101:begin //shia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SHIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01001??101:begin //swib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SWIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01011??101:begin //swia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SWIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01101??101:begin //sdib
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SDIB;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b01111??101:begin //sdia
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_LSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_SDIA;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_imm_vld          = 1'b1;
      decd_perf_src2_vld              = 1'b1;
      decd_perf_dst1_vld              = 1'b1;
      end
    10'b11100??101:begin //swd
      //deal in fence / split
      end
    10'b11111??101:begin //sdd
      //deal in fence / split
      end
    10'b01000??110:begin //flrw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FLRW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dstf_vld              = 1'b1;
      end
    10'b01100??110:begin //flrd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FLRD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dstf_vld              = 1'b1;
      end
    10'b01010??110:begin //flurw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FLURW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dstf_vld              = 1'b1;
      end
    10'b01110??110:begin //flurd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FLURD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_dstf_vld              = 1'b1;
      end
    10'b01000??111:begin //fsrw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FSRW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_srcf2_vld             = 1'b1;
      end
    10'b01100??111:begin //fsrd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FSRD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_srcf2_vld             = 1'b1;
      end
    10'b01010??111:begin //fsurw
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FSURW;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_srcf2_vld             = 1'b1;
      end
    10'b01110??111:begin //fsurd
      decd_perf_eu[`EU_WIDTH-1:0]     = `EU_FLSU;
      decd_perf_func[`FUNC_WIDTH-1:0] = `FUNC_FSURD;
      decd_perf_src0_vld              = 1'b1;
      decd_perf_src1_vld              = 1'b1;
      decd_perf_srcf2_vld             = 1'b1;
      end

    default: begin                //invalid instruction
      //deal in fence
      decd_perf_illegal               = 1'b1;  //invalid instruction exception
    end
  endcase
// &CombEnd; @3673
end


//==========================================================
//     Vector decode -- RVV 1.0
//==========================================================
// aq_rvv_decd owns the whole RVV 1.0 instruction table: operand form,
// vset*, loads/stores (including whole-register and mask forms), the
// architectural read/write set, EU class, canonical micro-op, and the
// reserved-encoding / alignment / overlap / SEW-LMUL / FP-state rules.
//
// Trap rule: a reserved encoding or an unsupported vtype is illegal;
// vset*, whole-register loads/stores and vmv<nr>r are independent of
// vtype and stay legal when vill=1.  When the core capability switch
// rvv_misa_vector (misa.V) is 0 the IDU traps every vector opcode;
// RVV_MISA_V_EN is the compile-time cut-over that enables the runtime
// capability/VS/encoding trap set.  mstatus.VS=Off traps all vector
// instructions, including vset*.
// The LSU does not take our micro-op word: it decides that an EX1 op is a
// vector access from two bits of the 0.7.1 func encoding
// (aq_lsu_dc.v:1436-1475, FVLS=11, FFLS=10), and that decision is what turns on
// per-element byte enables, the store-data port and the absence of a GPR
// writeback.  aq_rvv_lsu_func maps (sew, mop, store, ff) onto that encoding; it
// is used below for the func field of a vector load/store and for nothing else.
wire [19:0] vec_lsu_func;
wire        vec_lsu_sel;

// M3 (2e2): the func width is the DATA element width of the access.  For
// unit-stride and strided forms that is the instruction's own width EEW
// (vec_width[1:0], injective over the legal width encodings; a reserved
// width traps in decode before the LSU sees it).  For indexed forms the
// instruction's width sizes the INDEX vector, and the data is SEW/LMUL, so
// the func width there is vtype's SEW (x_vsew[1:0]).  With the func width at
// this data width, element_size == sew on every vector access and the DC's
// legacy re-spacing tables pass the packed bytes through untouched.
wire [1:0] vec_lsu_eew;
assign vec_lsu_eew = ((vec_mop == 2'b01) || (vec_mop == 2'b11))
                     ? x_vsew[1:0] : vec_width[1:0];

aq_rvv_lsu_func u_aq_rvv_lsu_func (
    .eew   (vec_lsu_eew),
    .mop   (vec_mop[1:0]),
    .lumop (vec_lumop[4:0]),
    .store (vec_lsu_store),
    .ff    (vec_ff),
    .func  (vec_lsu_func)
);

assign vec_lsu_sel = vec_lsu_load | vec_lsu_store;

aq_rvv_decd u_aq_rvv_decd (
    .inst         (x_inst[31:0]),
    .rvv_vill     (cp0_idu_vill),
    .rvv_vsew     (x_vsew[2:0]),
    .rvv_vlmul    (x_vlmul[2:0]),
    .rvv_vstart   (cp0_idu_vstart[6:0]),
    .cp0_frm      (cp0_idu_frm[2:0]),
    .cp0_fs       (cp0_idu_fs[1:0]),
    .vec_vld      (vec_vld),
    .vec_illegal  (vec_illegal),
    .vec_op_legal (),
    .vec_grp      (vec_grp),
    .vec_form     (vec_form),
    .vec_eu       (vec_eu),
    .vec_func     (vec_func),
    .vec_vset     (vec_is_vset),
    .vec_vsetvl   (vec_vsetvl),
    .vec_vset_imm (vec_vset_imm),
    .vec_imm_zero (vec_imm_zero),
    .vec_imm_kind (),
    .vec_vm       (vec_vm),
    .vec_vd       (vec_vd),
    .vec_vs1      (vec_vs1),
    .vec_vs2      (vec_vs2),
    .vec_width    (vec_width),
    .vec_nf       (vec_nf),
    .vec_mop      (vec_mop),
    .vec_mew      (vec_mew),
    .vec_ff       (vec_ff),
    .vec_lumop    (vec_lumop),
    .vec_dstv_vld (vec_dstv_vld),
    .vec_dstv_late_vld (vec_dstv_late_vld),
    .vec_dste_vld (vec_dste_vld),
    .vec_dst0_vld (vec_dst0_vld),
    .vec_dstf_vld (vec_dstf_vld),
    .vec_srcv0_vld(vec_srcv0_vld),
    .vec_srcv1_vld(vec_srcv1_vld),
    .vec_srcv2_vld(vec_srcv2_vld),
    .vec_srcvm_vld(vec_srcvm_vld),
    .vec_srcv0_reg(vec_srcv0_reg),
    .vec_srcv1_reg(vec_srcv1_reg),
    .vec_srcv2_reg(vec_srcv2_reg),
    .vec_src0_vld (vec_src0_vld),
    .vec_src1_vld (vec_src1_vld),
    .vec_src1_imm_vld(vec_src1_imm_vld),
    .vec_srcf1_vld(vec_srcf1_vld),
    .vec_lsu_load (vec_lsu_load),
    .vec_lsu_store(vec_lsu_store),
    .vec_dst_eew  (),
    .vec_dst_emul (),
    .vec_s0_eew   (),
    .vec_s0_emul  (),
    .vec_s1_eew   (),
    .vec_s1_emul  ()
);

assign decd_inst_vec = vec_vld;

// mstatus.VS=Off makes every vector instruction illegal, including vset*.
wire vec_trap = vec_illegal || (cp0_idu_vs[1:0] == 2'b00);

// The unit-test/default view keeps the historical misa.V=0 trap so the
// existing decoder test can check decode-side fields.  aq_idu_top, which
// drives the architectural core, sets RVV_MISA_V_EN=1 and uses the runtime
// rvv_misa_vector capability plus mstatus.VS/vtype/encoding trap set.
// Unsupported but architecturally legal vector encodings reach the vector
// unit and trap precisely there.
assign decd_vec_illegal = RVV_MISA_V_EN ? (vec_trap || !rvv_misa_vector)
                                        : vec_vld;

// Architectural vector register fields.  vs2/vs1 are in the same bit
// positions as the scalar fields; the decoder supplies the actual
// operand register for the accumulator/merge third source.  The destination
// slot is shared with the scalar FP/FLSU datapath, where the architectural
// destination is the decoded FP register: compressed c.fld cannot use raw
// x_inst[11:7], which contains immediate and rs1' bits rather than rd'.
assign x_decd_dstv_reg[4:0] = decd_inst_vec ? x_inst[11:7] : x_decd_dstf_reg[4:0];
assign x_decd_srcv0_reg[4:0] = decd_inst_vec ? vec_srcv0_reg[4:0]
                                             : x_decd_srcf0_reg[4:0];
assign x_decd_srcv1_reg[4:0] = decd_inst_vec ? vec_srcv1_reg[4:0]
                                             : x_decd_srcf1_reg[4:0];
assign x_decd_srcv2_reg[4:0] = decd_inst_vec ? vec_srcv2_reg[4:0]
                                             : x_decd_srcf2_reg[4:0];

//================================================
//        assertion
//================================================
// &Force("nonport","flag"); @6612
// &Force("nonport","clk"); @6613
// &Force("nonport","rst"); @6614
// &Force("input","forever_cpuclk"); @6654
// &Force("input","ctrl_dis_inst_vld"); @6655
// &Force("input","ctrl_dp_ex1_stall"); @6656
// &Force("input","split_dp_inst_sel"); @6657
// &Force("input","ifu_idu_id_expt_acc_error"); @6658
// &Force("input","ifu_idu_id_expt_page_fault"); @6659
// &Force("input","idu_ex1_expt_illegal"); @6660
// &Force("input","cp0_rtu_ex1_expt_vec"); @6661
// &Force("bus","cp0_rtu_ex1_expt_vec",3,0); @6662


// &ModuleEnd; @6714
endmodule


