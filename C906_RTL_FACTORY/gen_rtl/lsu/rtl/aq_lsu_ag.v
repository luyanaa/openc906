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

// &Depend("aq_dtu_cfig.h"); @18
// &Depend("cpu_cfig.h"); @19
// &Depend("aq_lsu_cfig.h"); @20

// &ModuleBeg; @22
module aq_lsu_ag(
  ag_arb_data_idx,
  ag_arb_data_req,
  ag_arb_data_way,
  ag_arb_tag_idx,
  ag_arb_tag_req,
  ag_arb_tag_sel,
  ag_arb_tag_way,
  ag_dbginfo,
  ag_dc_addr,
  ag_dc_amo_func,
  ag_dc_buf,
  ag_dc_bytes_vld,
  ag_dc_ca,
  ag_dc_data_shift,
  ag_dc_dest_reg,
  ag_dc_expt_vld,
  ag_dc_expt_tval,
  ag_dc_expt_vec,
  ag_dc_fp_squashed,
  ag_dc_func,
  ag_dc_hint_size,
  ag_dc_inst_pc,
  ag_dc_inst_vld,
  ag_dc_inst_vld_dp,
  ag_dc_inst_vld_gate,
  ag_dc_pf_amr_mask,
  ag_dc_priv_mode,
  ag_dc_sec,
  ag_dc_sew,
  ag_dc_sh,
  ag_dc_so,
  ag_dc_src2_depd,
  ag_dc_src2_reg,
  ag_dc_st_data,
  ag_dc_unalign,
  ag_dc_unalign_last,
  ag_dc_vec_nop,
  ag_dc_virt_idx,
  ag_dc_va,
  ag_dc_vlsu_split_cnt,
  ag_dc_vlsu_split_last,
  ag_dc_vlsu_vl_update,
  ag_dc_vlsu_vl_upval,
  ag_dc_vlsu_wdata_shift,
  ag_dtu_addr,
  ag_dtu_addr_ready,
  ag_dtu_amo_type,
  ag_dtu_bytes_vld,
  ag_dtu_data,
  ag_dtu_data_chk_mask,
  ag_dtu_data_vld,
  ag_dtu_halt_info,
  ag_dtu_mem_access_size,
  ag_dtu_pipe_down,
  ag_dtu_req,
  ag_dtu_req_gate,
  ag_dtu_split_last,
  ag_dtu_st_type,
  ag_inst_store,
  ag_xx_no_op,
  arb_ag_grant,
  cp0_lsu_icg_en,
  cp0_lsu_mm,
  cp0_lsu_mpp,
  cp0_lsu_mprv,
  cp0_yy_priv_mode,
  cpurst_b,
  da_xx_fwd_data,
  da_xx_fwd_dst_reg,
  da_xx_fwd_vld,
  dc_ag_stall,
  dc_xx_dcache_req_mask,
  dtif_ag_cmplt_ready,
  dtif_ag_fsm_idle,
  dtif_ag_halt_info,
  dtif_ag_halt_info_up,
  dtif_ag_pipedown_mask,
  dtif_ag_stall,
  dtif_ag_trig_en,
  forever_cpuclk,
  idu_lsu_ex1_dp_sel,
  idu_lsu_ex1_dst0_reg,
  idu_lsu_ex1_dst1_reg,
  idu_lsu_ex1_func,
  idu_lsu_ex1_gateclk_sel,
  idu_lsu_ex1_halt_info,
  idu_lsu_ex1_length,
  idu_lsu_ex1_sel,
  idu_lsu_ex1_split,
  idu_lsu_ex1_src0_data,
  idu_lsu_ex1_src1_data,
  idu_lsu_ex1_src2_data,
  idu_lsu_ex1_src2_ready,
  idu_lsu_ex1_src2_reg,
  idu_lsu_ex1_vlmul,
  idu_lsu_ex1_vsew,
  ifu_lsu_warm_up,
  vlsu_lsu_vsew,
  vlsu_elem_mode,
  vlsu_elem_offset,
  vlsu_beat_req,
  vlsu_owns_ex1,
  vlsu_beat_store,
  vlsu_abort,
  lsu_fp_squash,
  vlsu_vl,
  vlsu_vs_ack,
  vlsu_vs_stall,
  vlsu_vs_start,
  vlsu_vstart,
  vlsu_vs_idle,
  iu_lsu_ex1_cur_pc,
  lsu_idu_full,
  lsu_idu_global_full,
  lsu_mmu_abort,
  lsu_mmu_priv_mode,
  lsu_mmu_st_inst,
  lsu_mmu_va,
  lsu_mmu_va_vld,
  lsu_rtu_ex1_buffer_vld,
  lsu_rtu_ex1_cmplt,
  lsu_rtu_ex1_cmplt_dp,
  lsu_rtu_ex1_cmplt_for_pcgen,
  lsu_rtu_ex1_data,
  lsu_rtu_ex1_dest_reg,
  lsu_rtu_ex1_expt_tval,
  lsu_rtu_ex1_expt_vec,
  lsu_rtu_ex1_expt_vld,
  lsu_rtu_ex1_fs_dirty,
  lsu_rtu_ex1_halt_info,
  lsu_rtu_ex1_inst_len,
  lsu_rtu_ex1_inst_split,
  lsu_rtu_ex1_tval2_vld,
  lsu_rtu_ex1_vs_dirty,
  lsu_rtu_ex1_vstart,
  lsu_rtu_ex1_vstart_vld,
  lsu_rtu_ex1_wb_dp,
  lsu_rtu_ex1_wb_vld,
  lsu_rtu_ex2_tval2,
  mcic_ag_stall,
  mmu_lsu_access_fault,
  mmu_lsu_buf,
  mmu_lsu_ca,
  mmu_lsu_pa,
  mmu_lsu_pa_vld,
  mmu_lsu_page_fault,
  mmu_lsu_sec,
  mmu_lsu_sh,
  mmu_lsu_so,
  pad_yy_icg_scan_en,
  rtu_yy_xx_flush
);

// &Ports; @23
input           arb_ag_grant;                  
input           cp0_lsu_icg_en;                
input           cp0_lsu_mm;                    
input   [1 :0]  cp0_lsu_mpp;                   
input           cp0_lsu_mprv;                  
input   [1 :0]  cp0_yy_priv_mode;              
input           cpurst_b;                      
input   [63:0]  da_xx_fwd_data;                
input   [5 :0]  da_xx_fwd_dst_reg;             
input           da_xx_fwd_vld;                 
input           dc_ag_stall;                   
input           dc_xx_dcache_req_mask;         
input           dtif_ag_cmplt_ready;           
input           dtif_ag_fsm_idle;              
input   [21:0]  dtif_ag_halt_info;             
input           dtif_ag_halt_info_up;          
input           dtif_ag_pipedown_mask;         
input           dtif_ag_stall;                 
input           dtif_ag_trig_en;               
input           forever_cpuclk;                
input           idu_lsu_ex1_dp_sel;            
input   [5 :0]  idu_lsu_ex1_dst0_reg;          
input   [5 :0]  idu_lsu_ex1_dst1_reg;          
input   [19:0]  idu_lsu_ex1_func;              
input           idu_lsu_ex1_gateclk_sel;       
input   [21:0]  idu_lsu_ex1_halt_info;         
input           idu_lsu_ex1_length;            
input           idu_lsu_ex1_sel;               
input           idu_lsu_ex1_split;             
input   [63:0]  idu_lsu_ex1_src0_data;         
input   [63:0]  idu_lsu_ex1_src1_data;         
input   [63:0]  idu_lsu_ex1_src2_data;         
input           idu_lsu_ex1_src2_ready;        
input   [5 :0]  idu_lsu_ex1_src2_reg;          
input   [1 :0]  idu_lsu_ex1_vlmul;             
input   [1 :0]  idu_lsu_ex1_vsew;              
input           ifu_lsu_warm_up;               
// Vector element sequencer side port.  The LSU holds one beat per EX1_VA, so
// the sequencer is told when a vector access starts, how long it is, and when
// a beat has been accepted; everything else it needs is the SEW it already
// has from the instruction.  These four are tied low in aq_lsu_top until the
// vector sequencer in the core drives them.
input   [1 :0]  vlsu_lsu_vsew;                 
// M3 (2e2): element-walk mode and the sequencer's per-element byte offset
// from the instruction base.  One element per beat, address = base + offset.
input           vlsu_elem_mode;
input   [63:0]  vlsu_elem_offset;
input           vlsu_beat_req;

// The RVV bridge owns the EX1 slot only for a vector memory instruction.  This is an
// explicit signal from the core (rvv_mem_via_lsu && the slot holds a vector access)
// instead of a re-derivation from the function bits: FUNC_FFLS shares bit 10 with
// every scalar float load and store (FUNC_FLW/FLD/FSW/FSD/FLH/FSH and the C.* forms
// are all 12'b0111_0000_xxxx, so bit 10 is 1 for all of them), which put scalar
// FLD/FSD/FLW/FSW into the vector beat ownership domain.  There ag_dc_inst_vld_dp
// requires vlsu_beat_req, so the access could never be issued -- and the gate was not
// conditioned on the switch, so "RVV memory off" did not protect the float path.
input           vlsu_owns_ex1;                 
input           vlsu_beat_store;               
// M4 (2e3): the sequencer hit an exception and leaves the walk; clear the
// vector request entry / splitter without waiting for the architectural flush.
input           vlsu_abort;                   
// P0: flush/trap squash window: a scalar FP access accepted while the
// pipeline is being flushed is tagged and dropped at the DC without side effects.
input           lsu_fp_squash;
input   [7 :0]  vlsu_vl;                       
input           vlsu_vs_ack;                   
input           vlsu_vs_stall;                 
input           vlsu_vs_start;                 
input   [6 :0]  vlsu_vstart;                   
output          vlsu_vs_idle;                  
input   [15:0]  iu_lsu_ex1_cur_pc;             
input           mcic_ag_stall;                 
input           mmu_lsu_access_fault;          
input           mmu_lsu_buf;                   
input           mmu_lsu_ca;                    
input   [27:0]  mmu_lsu_pa;                    
input           mmu_lsu_pa_vld;                
input           mmu_lsu_page_fault;            
input           mmu_lsu_sec;                   
input           mmu_lsu_sh;                    
input           mmu_lsu_so;                    
input           pad_yy_icg_scan_en;            
input           rtu_yy_xx_flush;               
output  [13:0]  ag_arb_data_idx;               
output          ag_arb_data_req;               
output  [3 :0]  ag_arb_data_way;               
output  [11:0]  ag_arb_tag_idx;                
output          ag_arb_tag_req;                
output  [3 :0]  ag_arb_tag_sel;                
output  [3 :0]  ag_arb_tag_way;                
output  [7 :0]  ag_dbginfo;                    
output  [39:0]  ag_dc_addr;                    
output  [4 :0]  ag_dc_amo_func;                
output          ag_dc_buf;                     
output  [7 :0]  ag_dc_bytes_vld;               
output          ag_dc_ca;                      
output  [3 :0]  ag_dc_data_shift;              
output  [5 :0]  ag_dc_dest_reg;                
output          ag_dc_expt_vld;                
output  [39:0]  ag_dc_expt_tval;               
output  [4 :0]  ag_dc_expt_vec;
output          ag_dc_fp_squashed;                
output  [19:0]  ag_dc_func;                    
output  [4 :0]  ag_dc_hint_size;               
output  [15:0]  ag_dc_inst_pc;                 
output          ag_dc_inst_vld;                
output          ag_dc_inst_vld_dp;             
output          ag_dc_inst_vld_gate;           
output          ag_dc_pf_amr_mask;             
output  [1 :0]  ag_dc_priv_mode;               
output          ag_dc_sec;                     
output  [1 :0]  ag_dc_sew;                     
output          ag_dc_sh;                      
output          ag_dc_so;                      
output          ag_dc_src2_depd;               
output  [5 :0]  ag_dc_src2_reg;                
output  [63:0]  ag_dc_st_data;                 
output          ag_dc_unalign;                 
output          ag_dc_unalign_last;            
output          ag_dc_vec_nop;                 
output  [1 :0]  ag_dc_virt_idx;                
output  [39:0]  ag_dc_va;                      
output  [9 :0]  ag_dc_vlsu_split_cnt;          
output          ag_dc_vlsu_split_last;         
output          ag_dc_vlsu_vl_update;          
output  [6 :0]  ag_dc_vlsu_vl_upval;           
output  [3 :0]  ag_dc_vlsu_wdata_shift;        
output  [39:0]  ag_dtu_addr;                   
output          ag_dtu_addr_ready;             
output          ag_dtu_amo_type;               
output  [15:0]  ag_dtu_bytes_vld;              
output  [63:0]  ag_dtu_data;                   
output          ag_dtu_data_chk_mask;          
output          ag_dtu_data_vld;               
output  [21:0]  ag_dtu_halt_info;              
output  [2 :0]  ag_dtu_mem_access_size;        
output          ag_dtu_pipe_down;              
output          ag_dtu_req;                    
output          ag_dtu_req_gate;               
output          ag_dtu_split_last;             
output          ag_dtu_st_type;                
output          ag_inst_store;                 
output          ag_xx_no_op;                   
output          lsu_idu_full;                  
output          lsu_idu_global_full;           
output          lsu_mmu_abort;                 
output  [1 :0]  lsu_mmu_priv_mode;             
output          lsu_mmu_st_inst;               
output  [51:0]  lsu_mmu_va;                    
output          lsu_mmu_va_vld;                
output          lsu_rtu_ex1_buffer_vld;        
output          lsu_rtu_ex1_cmplt;             
output          lsu_rtu_ex1_cmplt_dp;          
output          lsu_rtu_ex1_cmplt_for_pcgen;   
output  [63:0]  lsu_rtu_ex1_data;              
output  [5 :0]  lsu_rtu_ex1_dest_reg;          
output  [39:0]  lsu_rtu_ex1_expt_tval;         
output  [4 :0]  lsu_rtu_ex1_expt_vec;          
output          lsu_rtu_ex1_expt_vld;          
output          lsu_rtu_ex1_fs_dirty;          
output  [21:0]  lsu_rtu_ex1_halt_info;         
output          lsu_rtu_ex1_inst_len;          
output          lsu_rtu_ex1_inst_split;        
output          lsu_rtu_ex1_tval2_vld;         
output          lsu_rtu_ex1_vs_dirty;          
output  [6 :0]  lsu_rtu_ex1_vstart;            
output          lsu_rtu_ex1_vstart_vld;        
output          lsu_rtu_ex1_wb_dp;             
output          lsu_rtu_ex1_wb_vld;            
output  [39:0]  lsu_rtu_ex2_tval2;             

// &Regs; @24
reg     [3 :0]  ag_addr_align;                 
reg     [63:0]  ag_offset_aft_shift;           
reg     [2 :0]  ag_pipe_access_size_ori;       
reg     [7 :0]  ag_pipe_bytes_vld_high;        
reg     [7 :0]  ag_pipe_bytes_vld_low;         
reg     [5 :0]  ag_pipe_dst0_reg;              
reg     [5 :0]  ag_pipe_dst1_reg;              
reg     [4 :0]  ag_pipe_expt_vec;              
reg     [21:0]  ag_pipe_halt_info;             
reg             ag_pipe_id_split;              
reg             ag_pipe_inst_len;              
reg     [1 :0]  ag_pipe_lmul;                  
reg             ag_pipe_misalign_unmask;       
reg     [15:0]  ag_pipe_pc;                    
reg     [1 :0]  ag_pipe_priv_mode;             
reg     [1 :0]  ag_pipe_sew;                   
reg     [7 :0]  ag_pipe_src1_imm;              
reg     [63:0]  ag_pipe_src2_data;             
reg             ag_pipe_src2_depd;             
reg     [5 :0]  ag_pipe_src2_reg;              
reg     [5 :0]  ag_req_buffer_dst0_reg;        
reg     [5 :0]  ag_req_buffer_dst1_reg;        
reg             ag_req_buffer_expt_ff;         
reg     [19:0]  ag_req_buffer_func;            
reg     [21:0]  ag_req_buffer_halt_info;       
reg             ag_req_buffer_id_split;        
reg             ag_req_buffer_inst_len;        
reg     [1 :0]  ag_req_buffer_lmul;            
reg     [15:0]  ag_req_buffer_pc;              
reg     [1 :0]  ag_req_buffer_priv_mode;       
reg     [1 :0]  ag_req_buffer_sew;             
reg     [63:0]  ag_req_buffer_src0_data;       
reg     [63:0]  ag_req_buffer_src1_data;       
reg     [7 :0]  ag_req_buffer_src1_imm;        
reg     [63:0]  ag_req_buffer_src2_data_ori;   
reg             ag_req_buffer_src2_depd;       
reg     [5 :0]  ag_req_buffer_src2_reg;        
reg     [39:0]  ag_req_buffer_tval2;           
reg             ag_req_buffer_vld;
reg             ag_req_buffer_squashed;             
reg             ag_req_buffer_vld_rep1;        
reg             ag_req_buffer_vld_rep2;        
reg     [3 :0]  hint_addr_low;                 
reg     [2 :0]  max_access_size;               
reg             target_ca_ff;                  
reg             unalign_cur_state;             
reg             unalign_next_state;            
reg             vls_unalign;                   
reg     [3 :0]  wdata_shift_for_vlsu;          

// &Wires; @25
wire    [7 :0]  access_bytes_vld;              
wire    [63:0]  ag_addr;                       
wire    [13:0]  ag_arb_data_idx;               
wire            ag_arb_data_req;               
wire    [3 :0]  ag_arb_data_way;               
wire    [11:0]  ag_arb_tag_idx;                
wire            ag_arb_tag_req;                
wire    [3 :0]  ag_arb_tag_sel;                
wire    [3 :0]  ag_arb_tag_way;                
wire            ag_clk;                        
wire            ag_clk_en;                     
wire    [63:0]  ag_create_offset;              
wire    [7 :0]  ag_dbginfo;                    
wire    [39:0]  ag_dc_addr;                    
wire    [4 :0]  ag_dc_amo_func;                
wire            ag_dc_buf;                     
wire    [7 :0]  ag_dc_bytes_vld;               
wire            ag_dc_ca;                      
wire    [3 :0]  ag_dc_data_shift;              
wire    [5 :0]  ag_dc_dest_reg;                
wire            ag_dc_expt_vld;                
wire    [39:0]  ag_dc_expt_tval;               
wire    [4 :0]  ag_dc_expt_vec;
wire             ag_dc_fp_squashed;                
wire    [19:0]  ag_dc_func;                    
wire    [4 :0]  ag_dc_hint_size;               
wire    [15:0]  ag_dc_inst_pc;                 
wire            ag_dc_inst_vld;                
wire            ag_dc_inst_vld_dp;             
wire            ag_dc_inst_vld_gate;           
wire            ag_dc_pf_amr_mask;             
wire            ag_dc_pipe_mask;               
wire    [1 :0]  ag_dc_priv_mode;               
wire            ag_dc_sec;                     
wire    [1 :0]  ag_dc_sew;                     
wire            ag_dc_sh;                      
wire            ag_dc_so;                      
wire            ag_dc_src2_depd;               
wire    [5 :0]  ag_dc_src2_reg;                
wire    [63:0]  ag_dc_st_data;                 
wire            ag_dc_unalign;                 
wire            ag_dc_unalign_last;            
wire            ag_dc_vec_nop;                 
wire    [1 :0]  ag_dc_virt_idx;                
wire    [39:0]  ag_dc_va;                      
wire    [9 :0]  ag_dc_vlsu_split_cnt;          
wire            ag_dc_vlsu_split_last;         
wire            ag_dc_vlsu_vl_update;          
wire    [6 :0]  ag_dc_vlsu_vl_upval;           
wire    [3 :0]  ag_dc_vlsu_wdata_shift;        
wire            ag_dcache_grnt;                
wire            ag_dp_sel;                     
wire    [5 :0]  ag_dst0_reg;                   
wire    [5 :0]  ag_dst1_reg;                   
wire    [39:0]  ag_dtu_addr;                   
wire            ag_dtu_addr_ready;             
wire            ag_dtu_amo_type;               
wire    [15:0]  ag_dtu_bytes_vld;              
wire    [63:0]  ag_dtu_data;                   
wire            ag_dtu_data_chk_mask;          
wire            ag_dtu_data_vld;               
wire    [21:0]  ag_dtu_halt_info;              
wire    [2 :0]  ag_dtu_mem_access_size;        
wire            ag_dtu_pipe_down;              
wire            ag_dtu_req;                    
wire            ag_dtu_req_gate;               
wire            ag_dtu_split_last;             
wire            ag_dtu_st_type;                
wire    [19:0]  ag_func;                       
wire            ag_fwd_da;                     
wire            ag_gateclk_sel;                
wire    [21:0]  ag_halt_info;                  
wire            ag_id_split;                   
wire            ag_inst_len;                   
wire            ag_inst_store;                 
wire            ag_inst_vld;                   
wire    [1 :0]  ag_lmul;                       
wire    [1 :0]  ag_offset_shift;               
wire    [15:0]  ag_pc;                         
wire    [15:0]  ag_pipe_access_bytes_vld;      
wire            ag_pipe_access_fault;          
wire            ag_pipe_access_fault_with_page; 
wire    [3 :0]  ag_pipe_access_size;           
wire    [63:0]  ag_pipe_addr;                  
wire    [63:0]  ag_pipe_addr_offset;           
wire            ag_pipe_amo;                   
wire            ag_pipe_atomic;                
wire            ag_pipe_base_sel;              
wire            ag_pipe_boundary_unmask;       
wire    [7 :0]  ag_pipe_bytes_vld;             
wire    [7 :0]  ag_pipe_bytes_vld_cross;       
wire    [7 :0]  ag_pipe_bytes_vld_unalign;     
wire            ag_pipe_ca;                    
wire            ag_pipe_clk;                   
wire            ag_pipe_clk_en;                
wire            ag_pipe_cmplt_dp;              
wire            ag_pipe_cmplt_normal;          
wire            ag_pipe_cmplt_req;             
wire            ag_pipe_dca_pa;                
wire            ag_pipe_dca_st;                
wire            ag_pipe_dp_sel;                
wire            ag_pipe_dt_cancel;             
wire    [39:0]  ag_pipe_expt_tval;             
wire            ag_pipe_expt_vld;              
wire            ag_pipe_expt_vld_ori;          
wire            ag_pipe_fls;                   
wire            ag_pipe_fof_not_first;         
wire    [19:0]  ag_pipe_func;                  
wire            ag_pipe_inst_dca;              
wire            ag_pipe_inst_fof;              
wire            ag_pipe_inst_ld;               
wire            ag_pipe_inst_lsi;              
wire            ag_pipe_inst_st;               
wire            ag_pipe_inst_unalign;          
wire            ag_pipe_inst_vld;              
wire            ag_pipe_last_inst;             
wire            ag_pipe_lsi_offset_mask;       
wire            ag_pipe_misalign_no_page;      
wire            ag_pipe_misalign_with_page;    
wire            ag_pipe_mmu_expt;              
wire            ag_pipe_mmu_req;               
wire    [39:0]  ag_pipe_pa;                    
wire            ag_pipe_page_fault;            
wire            ag_pipe_sel;                   
wire    [1 :0]  ag_pipe_size;                  
wire    [63:0]  ag_pipe_src0_data;             
wire    [7 :0]  ag_pipe_src1_imm_aft_mask;     
wire            ag_pipe_tlb_miss;              
wire            ag_pipe_unalign;               
wire            ag_pipe_unalign_fsm_start;     
wire            ag_pipe_unalign_last;          
wire            ag_pipe_unalign_permit;        
wire            ag_pipe_unalign_req;           
wire            ag_pipe_unalign_req_dp;        
wire            ag_pipe_unit_stride;           
wire    [3 :0]  ag_pipe_va_add_access_size;    
wire    [3 :0]  ag_pipe_va_add_unalign;        
wire            ag_pipe_vls;                   
wire            ag_pipe_vls_cmplt;             
wire            ag_pipe_vls_cmplt_dp;          
wire    [1 :0]  ag_priv_mode;                  
wire            ag_req_buffer_create_dp;       
wire            ag_req_buffer_create_vld;      
wire            ag_req_buffer_fwd_da;          
wire            ag_req_buffer_pop_vld;         
wire    [63:0]  ag_req_buffer_src2_data;       
wire    [63:0]  ag_req_buffer_st_fwd_data;     
wire            ag_req_buffer_st_fwd_vld;      
wire            ag_self_stall;                 
wire    [1 :0]  ag_sew;                        
wire    [63:0]  ag_src0_data;                  
wire    [63:0]  ag_src1_aft_mask;              
wire    [63:0]  ag_src1_data;                  
wire    [63:0]  ag_src2_data;                  
wire    [63:0]  ag_src2_data_ori;              
wire            ag_src2_depd;                  
wire            ag_src2_depd_aft_fwd;          
wire    [5 :0]  ag_src2_reg;                   
wire    [63:0]  ag_st_fwd_data;                
wire            ag_st_fwd_vld;                 
wire            ag_stall;                      
wire            ag_vsplit_start;               
wire            ag_warm_up;                    
wire            ag_xx_no_op;                   
wire            arb_ag_grant;                  
wire    [7 :0]  bytes_vld_vmask;               
wire            cp0_lsu_icg_en;                
wire            cp0_lsu_mm;                    
wire    [1 :0]  cp0_lsu_mpp;                   
wire            cp0_lsu_mprv;                  
wire    [1 :0]  cp0_yy_priv_mode;              
wire            cpurst_b;                      
wire    [63:0]  da_fwd_data;                   
wire    [5 :0]  da_fwd_reg;                    
wire            da_fwd_vld;                    
wire    [63:0]  da_xx_fwd_data;                
wire    [5 :0]  da_xx_fwd_dst_reg;             
wire            da_xx_fwd_vld;                 
wire            dc_ag_stall;                   
wire            dc_xx_dcache_req_mask;         
wire            dcache_data_req;               
wire            dcache_req_mask;               
wire            dcache_tag_req;                
wire            dt_cmplt_ready;                
wire            dt_fsm_idle;                   
wire    [21:0]  dt_halt_info;                  
wire            dt_halt_info_up;               
wire            dt_pipedown_mask;              
wire            dt_stall;                      
wire            dt_trig_en;                    
wire            dtif_ag_cmplt_ready;           
wire            dtif_ag_fsm_idle;              
wire    [21:0]  dtif_ag_halt_info;             
wire            dtif_ag_halt_info_up;          
wire            dtif_ag_pipedown_mask;         
wire            dtif_ag_stall;                 
wire            dtif_ag_trig_en;               
wire            first_element_active;          
wire    [6 :0]  first_no_mask_cnt;             
wire            forever_cpuclk;                
wire            idu_lsu_ex1_dp_sel;            
wire    [5 :0]  idu_lsu_ex1_dst0_reg;          
wire    [5 :0]  idu_lsu_ex1_dst1_reg;          
wire    [19:0]  idu_lsu_ex1_func;              
wire            idu_lsu_ex1_gateclk_sel;       
wire    [21:0]  idu_lsu_ex1_halt_info;         
wire            idu_lsu_ex1_length;            
wire            idu_lsu_ex1_sel;               
wire            idu_lsu_ex1_split;             
wire    [63:0]  idu_lsu_ex1_src0_data;         
wire    [63:0]  idu_lsu_ex1_src1_data;         
wire    [63:0]  idu_lsu_ex1_src2_data;         
wire            idu_lsu_ex1_src2_ready;        
wire    [5 :0]  idu_lsu_ex1_src2_reg;          
wire    [1 :0]  idu_lsu_ex1_vlmul;             
wire    [1 :0]  idu_lsu_ex1_vsew;              
wire            ifu_lsu_warm_up;               
wire    [1 :0]  vlsu_lsu_vsew;                 
wire            vlsu_elem_mode;
wire    [63:0]  vlsu_elem_offset;
wire            vlsu_beat_req;                 
wire            vlsu_beat_store;               
wire            vlsu_abort;                    
wire             lsu_fp_squash;
wire    [7 :0]  vlsu_vl;                       
wire            vlsu_vs_ack;                   
wire            vlsu_vs_stall;                 
wire            vlsu_vs_start;                 
wire    [6 :0]  vlsu_vstart;                   
wire            vlsu_vs_idle;                  
wire            vsplit_busy;                   
wire            vsplit_done;                   
wire    [7 :0]  vsplit_first_ele;              
wire    [6 :0]  vsplit_vl_upval;               
wire    [15:0]  iu_lsu_ex1_cur_pc;             
wire            lsu_full_stall;                
wire            lsu_idu_full;                  
wire            lsu_idu_global_full;           
wire            lsu_iu_ex1_lsi_dp;             
wire    [5 :0]  lsu_iu_ex1_lsi_dst_reg;        
wire    [63:0]  lsu_iu_ex1_lsi_imm;            
wire            lsu_iu_ex1_lsi_sel;            
wire    [63:0]  lsu_iu_ex1_lsi_src0;           
wire            lsu_mmu_abort;                 
wire    [1 :0]  lsu_mmu_priv_mode;             
wire            lsu_mmu_st_inst;               
wire    [51:0]  lsu_mmu_va;                    
wire            lsu_mmu_va_vld;                
wire            lsu_rtu_ex1_buffer_vld;        
wire            lsu_rtu_ex1_cmplt;             
wire            lsu_rtu_ex1_cmplt_dp;          
wire            lsu_rtu_ex1_cmplt_for_pcgen;   
wire    [63:0]  lsu_rtu_ex1_data;              
wire    [5 :0]  lsu_rtu_ex1_dest_reg;          
wire    [39:0]  lsu_rtu_ex1_expt_tval;         
wire    [4 :0]  lsu_rtu_ex1_expt_vec;          
wire            lsu_rtu_ex1_expt_vld;          
wire            lsu_rtu_ex1_fs_dirty;          
wire    [21:0]  lsu_rtu_ex1_halt_info;         
wire            lsu_rtu_ex1_inst_len;          
wire            lsu_rtu_ex1_inst_split;        
wire            lsu_rtu_ex1_tval2_vld;         
wire            lsu_rtu_ex1_vs_dirty;          
wire    [6 :0]  lsu_rtu_ex1_vstart;            
wire            lsu_rtu_ex1_vstart_vld;        
wire            lsu_rtu_ex1_wb_dp;             
wire            lsu_rtu_ex1_wb_vld;            
wire    [39:0]  lsu_rtu_ex2_tval2;             
wire            mcic_ag_stall;                 
wire            mmu_access_fault;              
wire            mmu_buf;                       
wire            mmu_ca;                        
wire            mmu_lsu_access_fault;          
wire            mmu_lsu_buf;                   
wire            mmu_lsu_ca;                    
wire    [27:0]  mmu_lsu_pa;                    
wire            mmu_lsu_pa_vld;                
wire            mmu_lsu_page_fault;            
wire            mmu_lsu_sec;                   
wire            mmu_lsu_sh;                    
wire            mmu_lsu_so;                    
wire    [27:0]  mmu_pa;                        
wire            mmu_pa_vld;                    
wire            mmu_page_fault;                
wire            mmu_sec;                       
wire            mmu_sh;                        
wire            mmu_so;                        
wire            normal_cmplt_inst;             
wire            pad_yy_icg_scan_en;            
wire            rtu_yy_xx_flush;               
wire    [63:0]  split_update_base;             
wire            split_update_base_en;          
wire    [63:0]  split_update_offset;           
wire            split_update_offset_en;        
wire            target_ca;                     
wire            target_up;                     
wire            unalign_src_up;                
wire    [63:0]  unalign_up_offset;             
wire            vector_nop;                    
wire    [3 :0]  vsplit_acc_cnt;                
wire    [3 :0]  vsplit_access_size;            
// Element size decode for the vector path.  The two-bit SEW field the
// dispatch payload carries is injective over the legal widths (00/01/10/11 =
// 8/16/32/64 bits), so e64 needs no wider field -- it needed a decoder, which
// this block did not have: the size side was hardwired to zero and the two
// hand-spelled cases below knew BYTE/HALF/WORD only.
wire    [3 :0]  vsew_elem_bytes;
wire    [2 :0]  vsew_elem_l2;
wire    [3 :0]  vsew_per_beat;
wire    [3 :0]  vsew_align_mask;
wire    [7 :0]  vsew_elem_mask;
wire    [7 :0]  vsew_lane_mask;
wire    [3 :0]  vsplit_n_ele;
wire    [3 :0]  vsew_byte_shift;

aq_lsu_vsew_dec  x_aq_lsu_vsew_dec (
  .sew        (ag_pipe_sew[1:0]  ),
  .offset     (ag_addr[2:0]      ),
  .acc_cnt    (vsplit_acc_cnt[3:0]),
  .elem_bytes (vsew_elem_bytes   ),
  .elem_l2    (vsew_elem_l2      ),
  .per_beat   (vsew_per_beat     ),
  .align_mask (vsew_align_mask   ),
  .elem_mask  (vsew_elem_mask    ),
  .lane_mask  (vsew_lane_mask    ),
  .byte_shift (vsew_byte_shift   ),
  .n_ele      (vsplit_n_ele[3:0] )
);
wire    [4 :0]  vsplit_amr_hint_size;          
wire            vsplit_base_up;                
wire    [7 :0]  vsplit_ele_next_align;         
wire            vsplit_finish_once;            
wire            vsplit_last;                   
wire            vsplit_mmu_req_mask;           
wire            vsplit_no_inst;                
wire            vsplit_no_op;                  
wire            vsplit_offset_up;              
wire            vsplit_on;                     
wire            vsplit_part_fwd;               
wire            vsplit_pf_mask;                
wire    [1 :0]  vsplit_round_bit;              
wire            vsplit_stall;                  
wire    [63:0]  vsplit_start_off;
wire            vsplit_first_beat;
wire    [63:0]  vsplit_up_offset;              
wire    [2:0]   ag_vsplit_base_off;


parameter BYTE        = 2'b00,
          HALF        = 2'b01,
          WORD        = 2'b10,
          DWORD       = 2'b11;

//================================================
//        input interface
//================================================
//--------- from idu-------------------------
//control
assign ag_gateclk_sel = idu_lsu_ex1_gateclk_sel;
assign ag_dp_sel      = idu_lsu_ex1_dp_sel;
assign ag_inst_vld    = idu_lsu_ex1_sel;
assign ag_id_split    = idu_lsu_ex1_split;

//data path
assign ag_src0_data[63:0]     = idu_lsu_ex1_src0_data[63:0]; 
assign ag_src1_data[63:0]     = idu_lsu_ex1_src1_data[63:0];
assign ag_src2_data_ori[63:0] = idu_lsu_ex1_src2_data[63:0];

assign ag_dst0_reg[5:0] =  idu_lsu_ex1_dst0_reg[5:0];
assign ag_dst1_reg[5:0] =  idu_lsu_ex1_dst1_reg[5:0];
assign ag_src2_reg[5:0] =  idu_lsu_ex1_src2_reg[5:0];
assign ag_src2_depd     =  !idu_lsu_ex1_src2_ready;

assign ag_func[`FUNC_WIDTH-1:0] = idu_lsu_ex1_func[`FUNC_WIDTH-1:0];

// The EX1 slot this block also serves carries a *scalar* access, and its
// DIS_INT_VSEW field is whatever the last scalar instruction left there -- for a
// vector access issued from the RVV side that field is stale.  Two bits cannot
// express "e8/e16/e32/e64" twice over: reading it here made an e32 walk advance
// eight bytes per element and split each element's data across a doubleword, so
// vse32.v v8,(a1) wrote 0x2000 twice and never 0x2004.  A vector access
// therefore takes its SEW from the sequencer that owns it, and the EX1 field is
// used only when the sequencer has nothing in flight.
wire    ag_vec_inflight;
assign  ag_vec_inflight  = vlsu_vs_start | vsplit_busy;
assign  ag_sew[1:0]      = ag_vec_inflight ? vlsu_lsu_vsew[1:0]
                                           : idu_lsu_ex1_vsew[1:0];
// M3 (2e2): element-walk access (masked unit-stride, strided, indexed).  One
// element per beat at base + sequencer-supplied offset: the unit-stride
// assumptions below -- low-address beat alignment, the contiguous beat lane
// mask, +8 offset stepping, base re-installation -- are bypassed while this
// is high.  It is high from the start pulse (vsplit_busy rises one cycle
// later, the seq's mode is valid at the start) through the last beat.
wire    ag_elem_mode;
assign  ag_elem_mode    = vlsu_elem_mode && (vlsu_vs_start || vsplit_busy);
assign ag_lmul[1:0] = idu_lsu_ex1_vlmul[1:0];

assign ag_priv_mode[1:0] = cp0_lsu_mprv 
                           ? cp0_lsu_mpp[1:0]
                           : cp0_yy_priv_mode[1:0];

//other info
assign ag_inst_len       = idu_lsu_ex1_length;

assign ag_halt_info[`TDT_HINFO_WIDTH-1:0] = idu_lsu_ex1_halt_info[`TDT_HINFO_WIDTH-1:0];

assign ag_offset_shift[1:0] = {idu_lsu_ex1_func[15],idu_lsu_ex1_func[4]};

assign ag_pc[15:0] = iu_lsu_ex1_cur_pc[15:0];
 
//--------- from mmu-------------------------
assign mmu_pa_vld = mmu_lsu_pa_vld;
assign mmu_ca     = mmu_lsu_ca;
assign mmu_so     = mmu_lsu_so;
assign mmu_buf    = mmu_lsu_buf;
assign mmu_sec    = mmu_lsu_sec;
assign mmu_sh     = mmu_lsu_sh;

assign mmu_page_fault   = mmu_lsu_page_fault;
assign mmu_access_fault = mmu_lsu_access_fault;

assign mmu_pa[`PA_WIDTH-13:0] = mmu_lsu_pa[`PA_WIDTH-13:0];
//--------- from dtif-------------------------
//cmplt/pipe stall
assign dt_stall         = dtif_ag_stall; 
assign dt_cmplt_ready   = dtif_ag_cmplt_ready;
assign dt_fsm_idle      = dtif_ag_fsm_idle;
assign dt_pipedown_mask = dtif_ag_pipedown_mask;

//half info
assign dt_halt_info_up                    = dtif_ag_halt_info_up;
assign dt_halt_info[`TDT_HINFO_WIDTH-1:0] = dtif_ag_halt_info[`TDT_HINFO_WIDTH-1:0];

//other
// &Force("nonport", "dt_trig_en"); @94
assign dt_trig_en = dtif_ag_trig_en;

//--------- from others-------------------------
//from arb
assign ag_dcache_grnt = arb_ag_grant;
//from fwd data
//assign rtu_fwd_vld        = rtu_lsu_wb_fwd_vld;
//assign rtu_fwd_reg[5:0]   = rtu_lsu_wb_fwd_reg[5:0];
//assign rtu_fwd_fls        = rtu_lsu_wb_fwd_fls;
//assign rtu_fwd_data[63:0] = rtu_lsu_wb_fwd_data[63:0];

//other
assign ag_warm_up = ifu_lsu_warm_up;

assign dcache_req_mask = dc_xx_dcache_req_mask;

//internal fwd
assign da_fwd_vld        = da_xx_fwd_vld;
assign da_fwd_reg[5:0]   = da_xx_fwd_dst_reg[5:0];
assign da_fwd_data[63:0] = da_xx_fwd_data[63:0];
//================================================
//        ag_req_buffer
//================================================
//to cut timing,use ag_req_buffer to save request
assign ag_clk_en = ag_gateclk_sel || ag_warm_up;

// &Instance("gated_clk_cell", "x_aq_lsu_ag_gated_clk"); @121
gated_clk_cell  x_aq_lsu_ag_gated_clk (
  .clk_in             (forever_cpuclk    ),
  .clk_out            (ag_clk            ),
  .external_en        (1'b0              ),
  .global_en          (1'b1              ),
  .local_en           (ag_clk_en         ),
  .module_en          (cp0_lsu_icg_en    ),
  .pad_yy_icg_scan_en (pad_yy_icg_scan_en)
);

// &Connect(.clk_in      (forever_cpuclk), @122
//          .external_en (1'b0), @123
//          .global_en   (1'b1), @124
//          .module_en   (cp0_lsu_icg_en), @125
//          .local_en    (ag_clk_en), @126
//          .clk_out     (ag_clk)); @127

assign ag_pipe_clk_en = ag_gateclk_sel
                        || ag_warm_up 
                        || vlsu_vs_start
                        || ag_req_buffer_expt_ff
                        || ag_req_buffer_vld
                        || ag_req_buffer_vld_rep1;

// &Instance("gated_clk_cell", "x_aq_lsu_ag_pipe_gated_clk"); @135
gated_clk_cell  x_aq_lsu_ag_pipe_gated_clk (
  .clk_in             (forever_cpuclk    ),
  .clk_out            (ag_pipe_clk       ),
  .external_en        (1'b0              ),
  .global_en          (1'b1              ),
  .local_en           (ag_pipe_clk_en    ),
  .module_en          (cp0_lsu_icg_en    ),
  .pad_yy_icg_scan_en (pad_yy_icg_scan_en)
);

// &Connect(.clk_in      (forever_cpuclk), @136
//          .external_en (1'b0), @137
//          .global_en   (1'b1), @138
//          .module_en   (cp0_lsu_icg_en), @139
//          .local_en    (ag_pipe_clk_en), @140
//          .clk_out     (ag_pipe_clk)); @141

assign ag_req_buffer_create_vld = ag_inst_vld 
                                     && ag_stall
                                  || ag_pipe_unalign_req
                                     && !unalign_cur_state 
                                  || ag_vsplit_start
                                     && !vsplit_finish_once
                                     && !ag_req_buffer_vld; // LOCAL EXPERIMENT
// The third term used to be qualified by !vsplit_on (= !vsplit_busy), which is
// the walk's own notion of being in flight -- and it is still high in the cycle
// the *next* access's start pulse arrives, because the walker only falls back to
// idle in the cycle after its last beat.  Measured with the sequencer's busy
// holding the slot: the second vle32.v's start pulse landed in exactly that
// cycle, the entry was never created, the beats were then run out of the dead
// IDU slot and addressed at 0, the DC's load never came back, and the walk sat
// in S_ELEM for ever.  What the term has to exclude is an entry that already
// exists (the walk runs out of it, and it is popped after the last beat), which
// is ag_req_buffer_vld itself. 

assign ag_req_buffer_create_dp  = ag_dp_sel;

assign ag_pipe_last_inst     = !ag_pipe_vls
                                   && (!ag_pipe_unalign
                                       || ag_pipe_unalign_last)
                               || vsplit_last;

// A vector entry may only be popped in the cycle the beat it carries is actually
// created.  ag_pipe_last_inst is vsplit_last for a vector access, and vsplit_last
// is already true while the last element is *waiting* to be dispatched -- so the
// entry was consumed before its beat went out, ag_pipe_dp_sel fell to 0
// (ag_dp_sel is the scalar issue slot, empty here), and the last element could
// never be created at all.  Measured: element 3 of a 4-element vse32.v sat with
// beat_req high, the data presented, the DC idle and dc_ag_create_vld=0.
wire vec_pop_ok;
// The walk is over when its last element is acknowledged: latch that, because
// the create pulse of the last beat is gone by then and vsplit_busy has already
// fallen while vec_rb is still set.
reg  vec_last_acked;
// ... and it belongs to one access.  Clearing it only on the pop leaves it set
// across accesses, and it then satisfies vec_pop_ok for a beat of the *next*
// access: measured, the second beat of the vse32.v that follows the vle32.v was
// popped before it was created and addressed at 0 (the replay entry had already
// fallen back to the dead IDU slot).  A new walk starts a new answer.
always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    vec_last_acked <= 1'b0;
  else if (ag_req_buffer_pop_vld || vlsu_vs_start || vlsu_abort)
    vec_last_acked <= 1'b0;
  else if (vlsu_vs_ack && vsplit_last)
    vec_last_acked <= 1'b1;
end
// For a vector access the entry may only go when a beat is actually being
// presented.  ag_dc_inst_vld alone is not that: for a store the sequencer
// reads the beat out of the VRF before it asks for the beat, so there are
// cycles in which the AG could present a beat but nothing asks for one, and
// popping then threw the instruction away -- measured, the second beat of a
// vse32.v was addressed at 0 because the buffer's base and offset had both
// fallen back to the live (long gone) IDU slot.
assign vec_pop_ok = !(vsplit_busy || vec_rb) || (ag_dc_inst_vld && vlsu_beat_req)
                    || vec_last_acked;

assign ag_req_buffer_pop_vld = ag_req_buffer_vld
                               && !ag_stall
                               && (dt_fsm_idle || dt_cmplt_ready) 
                               && (vec_acc_vld ? vec_last_acked
                                               : (ag_pipe_last_inst && vec_pop_ok)); // LOCAL EXPERIMENT
// A vector entry is popped by one fact and one only: the walk's last element was
// acknowledged (vec_last_acked).  Every other route to ag_pipe_last_inst is a
// guess about timing -- vsplit_last is combinational off the walker's element
// counter, ag_pipe_vls falls a cycle before the beat's create pulse, and for a
// store the sequencer reads the VRF before it asks for the beat, so there are
// whole cycles in which the entry exists and nothing is presenting it.  Popped
// in one of those, the walk had no entry left: measured, the vse32.v's beats
// were addressed from the dead IDU slot (addr 0, func 60420) and the store's
// access sat in the DC stage waiting for data that never came.  The scalar path
// does not have vec_acc_vld set, so it keeps the old condition unchanged.

//for expt flush,should mask cmplt until flush
always@(posedge ag_pipe_clk)
begin
  if (ag_req_buffer_create_vld || ag_req_buffer_create_dp || ag_warm_up)
    ag_req_buffer_squashed <= lsu_fp_squash;
end
assign ag_dc_fp_squashed = ag_req_buffer_vld ? ag_req_buffer_squashed
                                            : lsu_fp_squash;

always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    ag_req_buffer_expt_ff <= 1'b0;
  else if (rtu_yy_xx_flush || vlsu_abort) 
    ag_req_buffer_expt_ff <= 1'b0;
  else if (ag_pipe_cmplt_req && ag_pipe_expt_vld) 
    ag_req_buffer_expt_ff <= 1'b1;
end

always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    ag_req_buffer_vld <= 1'b0;
  else if (rtu_yy_xx_flush || vlsu_abort) 
    ag_req_buffer_vld <= 1'b0;
  else if (ag_req_buffer_create_vld) 
    ag_req_buffer_vld <= 1'b1;
  else if(ag_req_buffer_pop_vld)
    ag_req_buffer_vld <= 1'b0;
end

always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    ag_req_buffer_vld_rep1 <= 1'b0;
  else if (rtu_yy_xx_flush || vlsu_abort) 
    ag_req_buffer_vld_rep1 <= 1'b0;
  else if (ag_req_buffer_create_vld) 
    ag_req_buffer_vld_rep1 <= 1'b1;
  else if(ag_req_buffer_pop_vld)
    ag_req_buffer_vld_rep1 <= 1'b0;
end

always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    ag_req_buffer_vld_rep2 <= 1'b0;
  else if (rtu_yy_xx_flush || vlsu_abort) 
    ag_req_buffer_vld_rep2 <= 1'b0;
  else if (ag_req_buffer_create_vld) 
    ag_req_buffer_vld_rep2 <= 1'b1;
  else if(ag_req_buffer_pop_vld)
    ag_req_buffer_vld_rep2 <= 1'b0;
end

always@(posedge ag_clk)
begin
  if (ag_req_buffer_create_dp || ag_warm_up) begin
     ag_req_buffer_dst0_reg[5:0]    <= ag_dst0_reg[5:0];
     ag_req_buffer_dst1_reg[5:0]    <= ag_dst1_reg[5:0];
     ag_req_buffer_src2_reg[5:0]    <= ag_src2_reg[5:0];
     ag_req_buffer_func[`FUNC_WIDTH-1:0]   <= ag_func[`FUNC_WIDTH-1:0];
     ag_req_buffer_id_split         <= ag_id_split;
     ag_req_buffer_inst_len         <= ag_inst_len;
     ag_req_buffer_src1_imm[7:0]    <= ag_src1_data[7:0];
     ag_req_buffer_pc[15:0]         <= ag_pc[15:0];
     ag_req_buffer_lmul[1:0]        <= ag_lmul[1:0];
     ag_req_buffer_priv_mode[1:0]   <= ag_priv_mode[1:0];
  end
end
// The vector entry's sew is the sequencer's captured EEW at the fire pulse,
// not the dispatch-time slot value.  The shared capture above is enabled by
// the dp-select cycle, which a vector create never has (measured: dps=0 at
// every vs_start create), so without this the entry inherited whatever the
// last scalar/EX1 dispatch left behind -- a whole-form walk at EEW != SEW
// then ran the splitter at vtype's width: measured, vl2re8.v at e64 walked
// the elements eight bytes apart (asz=8) and the walker's count never met
// the sequencer's, and vs8r.v at e32 ran its re-fired walk at asz=4 for the
// same reason.  The fire pulse is exactly the cycle the entry is validated
// and ag_vec_inflight already routes ag_sew to the sequencer there, so the
// capture lands the correct EEW with no race.  Between fire and the walk's
// end any rewrite is benign: ag_vec_inflight is high for the whole walk, so
// ag_sew is the same vlsu_lsu_vsew the fire captured.
always@(posedge ag_pipe_clk)
begin
  if(ag_req_buffer_create_dp || ag_warm_up || vlsu_vs_start)
     ag_req_buffer_sew[1:0]         <= ag_sew[1:0];
end

//for src0/src1, address should be unpdated for split
always@(posedge ag_pipe_clk)
begin
  if(split_update_base_en)
     ag_req_buffer_src0_data[63:0]  <= split_update_base[63:0];
  else if(ag_req_buffer_create_dp || ag_warm_up)
     ag_req_buffer_src0_data[63:0]  <= ag_src0_data[63:0];
end

always@(posedge ag_pipe_clk)
begin
  if(split_update_offset_en)
     ag_req_buffer_src1_data[63:0]   <= split_update_offset[63:0];
  else if(ag_req_buffer_create_dp || ag_warm_up) 
     ag_req_buffer_src1_data[63:0]   <= ag_create_offset[63:0];
end

//for st wdata,fwd logic should also be implemented
always@(posedge ag_pipe_clk)
begin
  if (ag_req_buffer_create_dp || ag_warm_up)
  begin
    ag_req_buffer_src2_depd           <= ag_src2_depd_aft_fwd;
    ag_req_buffer_src2_data_ori[63:0] <= ag_src2_data[63:0];
  end
  else if(ag_req_buffer_st_fwd_vld) 
  begin
    ag_req_buffer_src2_depd           <= 1'b0;
    ag_req_buffer_src2_data_ori[63:0] <= ag_req_buffer_st_fwd_data[63:0];
  end
end

//for bkpt trigger, halt info will update
always@(posedge ag_pipe_clk)
begin
  if(ag_req_buffer_create_dp || ag_warm_up) 
     ag_req_buffer_halt_info[`TDT_HINFO_WIDTH-1:0]  <= ag_halt_info[`TDT_HINFO_WIDTH-1:0];
  else if(dt_halt_info_up)
     ag_req_buffer_halt_info[`TDT_HINFO_WIDTH-1:0]  <= dt_halt_info[`TDT_HINFO_WIDTH-1:0];
end

//for t1 trigger
always@(posedge ag_pipe_clk)
begin
  if(dt_halt_info_up && dt_halt_info[`TDT_HINFO_MATCH] && !ag_req_buffer_halt_info[`TDT_HINFO_MATCH] || ag_warm_up)
     ag_req_buffer_tval2[`PA_WIDTH-1:0]  <= ag_pipe_expt_tval[`PA_WIDTH-1:0];
end

//-----------------------------------------------
//  st fwd logic 
//-----------------------------------------------
//ag req fwd data
//assign ag_fwd_rtu = rtu_fwd_vld 
//                    && (ag_src2_reg[5:0] == rtu_fwd_reg[5:0]);

assign ag_fwd_da  = da_fwd_vld
                    && (ag_src2_reg[5:0] == da_fwd_reg[5:0]); 

assign ag_st_fwd_vld  = ag_src2_depd 
                        && ag_fwd_da;

assign ag_st_fwd_data[63:0] =  da_fwd_data[63:0]; 

assign ag_src2_data[63:0] = ag_st_fwd_vld
                            ? ag_st_fwd_data[63:0]
                            : ag_src2_data_ori[63:0];

assign ag_src2_depd_aft_fwd = ag_src2_depd && !ag_st_fwd_vld;  

//ag req buffer fwd data
assign ag_req_buffer_fwd_da  = da_fwd_vld 
                               && (ag_req_buffer_src2_reg[5:0] == da_fwd_reg[5:0]);

assign ag_req_buffer_st_fwd_vld  = ag_req_buffer_vld
                                   && ag_req_buffer_src2_depd 
                                   && ag_req_buffer_fwd_da;

assign ag_req_buffer_st_fwd_data[63:0] = da_fwd_data[63:0]; 

assign ag_req_buffer_src2_data[63:0] = ag_req_buffer_st_fwd_vld
                                       ? ag_req_buffer_st_fwd_data[63:0]
                                       : ag_req_buffer_src2_data_ori[63:0]; 
//-----------------------------------------------
//        pipe arbiter
//-----------------------------------------------
assign ag_pipe_sel = ag_gateclk_sel || ag_req_buffer_vld;

assign ag_pipe_dp_sel = ag_dp_sel || ag_req_buffer_vld;

assign ag_pipe_inst_vld = ag_inst_vld || ag_req_buffer_vld;

// &CombBeg; @317
always @( ag_pc[15:0]
       or ag_req_buffer_inst_len
       or ag_src2_reg[5:0]
       or ag_req_buffer_src1_imm[7:0]
       or ag_src1_data[7:0]
       or ag_sew[1:0]
       or ag_req_buffer_lmul[1:0]
       or ag_lmul[1:0]
       or ag_req_buffer_pc[15:0]
       or ag_src2_data[63:0]
       or ag_req_buffer_id_split
       or ag_req_buffer_dst0_reg[5:0]
       or ag_req_buffer_vld
       or ag_req_buffer_sew[1:0]
       or ag_req_buffer_src2_depd
       or ag_dst0_reg[5:0]
       or ag_req_buffer_src2_reg[5:0]
       or ag_req_buffer_st_fwd_vld
       or ag_halt_info[21:0]
       or ag_req_buffer_src2_data[63:0]
       or ag_req_buffer_dst1_reg[5:0]
       or ag_req_buffer_halt_info[21:0]
       or ag_src2_depd_aft_fwd
       or ag_inst_len
       or ag_priv_mode[1:0]
       or ag_req_buffer_priv_mode[1:0]
       or ag_dst1_reg[5:0]
       or ag_id_split)
begin
  if(ag_req_buffer_vld)
  begin
  ag_pipe_src2_data[63:0]       = ag_req_buffer_src2_data[63:0];
  ag_pipe_dst0_reg[5:0]         = ag_req_buffer_dst0_reg[5:0];
  ag_pipe_dst1_reg[5:0]         = ag_req_buffer_dst1_reg[5:0];
  ag_pipe_src2_reg[5:0]         = ag_req_buffer_src2_reg[5:0];
  ag_pipe_src2_depd             = ag_req_buffer_src2_depd && !ag_req_buffer_st_fwd_vld;
  ag_pipe_id_split              = ag_req_buffer_id_split;
  ag_pipe_inst_len              = ag_req_buffer_inst_len;
  ag_pipe_src1_imm[7:0]         = ag_req_buffer_src1_imm[7:0];
  ag_pipe_halt_info[`TDT_HINFO_WIDTH-1:0] = ag_req_buffer_halt_info[`TDT_HINFO_WIDTH-1:0];
  ag_pipe_pc[15:0]              = ag_req_buffer_pc[15:0];
  ag_pipe_sew[1:0]              = ag_req_buffer_sew[1:0];
  ag_pipe_lmul[1:0]             = ag_req_buffer_lmul[1:0];
  ag_pipe_priv_mode[1:0]        = ag_req_buffer_priv_mode[1:0];
  end
  else
  begin
  ag_pipe_src2_data[63:0]       = ag_src2_data[63:0];
  ag_pipe_dst0_reg[5:0]         = ag_dst0_reg[5:0];
  ag_pipe_dst1_reg[5:0]         = ag_dst1_reg[5:0];
  ag_pipe_src2_reg[5:0]         = ag_src2_reg[5:0];
  ag_pipe_src2_depd             = ag_src2_depd_aft_fwd;
  ag_pipe_id_split              = ag_id_split;
  ag_pipe_inst_len              = ag_inst_len;
  ag_pipe_src1_imm[7:0]         = ag_src1_data[7:0];
  ag_pipe_halt_info[`TDT_HINFO_WIDTH-1:0] = ag_halt_info[`TDT_HINFO_WIDTH-1:0];
  ag_pipe_pc[15:0]              = ag_pc[15:0];
  ag_pipe_sew[1:0]              = ag_sew[1:0];
  ag_pipe_lmul[1:0]             = ag_lmul[1:0];
  ag_pipe_priv_mode[1:0]        = ag_priv_mode[1:0];
  end
// &CombEnd; @350
end

assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];

assign ag_pipe_func[`FUNC_WIDTH-1:0] = ag_req_buffer_vld_rep1
                                       ? ag_req_buffer_func[`FUNC_WIDTH-1:0]
                                       : ag_func[`FUNC_WIDTH-1:0];

// A vector access needs its own offset for the first beat, and only there: the
// sequencer installs that offset into the request buffer entry as the access is
// created, so every beat that runs out of the buffer already carries it.  The
// cycle before the entry is valid is still the instruction's own offset, and
// element `vstart` can sit in a later doubleword than element 0 (a misaligned
// base with a vstart past the doubleword boundary), so the first beat is
// addressed with the sequencer's start offset instead.
//
// M3 (2e2): in element-walk mode the offset is not a beat schedule at all --
// it is the current element's own byte offset from the instruction base,
// decided by the sequencer (base+i*EEW, base+i*stride, base+index[i]), and
// the base stays the instruction's rs1 for the whole walk.
assign ag_pipe_addr_offset[63:0] = ag_elem_mode
                                   ? vlsu_elem_offset[63:0]
                                   : ag_req_buffer_vld_rep2
                                     ? ag_req_buffer_src1_data[63:0]
                                     : (ag_pipe_vls && vsplit_first_beat)
                                       ? vsplit_start_off[63:0]
                                       : ag_offset_aft_shift[63:0];

//================================================
//        ag control
//================================================
//-----------------------------------------------
//   decode
//-----------------------------------------------
assign ag_pipe_base_sel        = ag_pipe_sel;

assign ag_pipe_size[1:0]   = ag_pipe_func[3:2];
// This slot carries a vector access exactly when the element sequencer has one
// in flight.  Tied low in aq_lsu_top for now, so nothing below changes until the
// core's vector sequencer drives vlsu_vs_start.
assign ag_pipe_vls         = vsplit_busy;
assign ag_pipe_fls         = ag_pipe_func[10];
assign ag_pipe_vls_cmplt   = 1'b0;
assign ag_pipe_vls_cmplt_dp= 1'b0;

//-----------------------------------------------
//   stall 
//-----------------------------------------------
//to cut timing,use different stall here
//for id/ex1 pipe and unalign/vsplit
assign lsu_full_stall = ag_req_buffer_vld;

//ag self stall
assign ag_pipe_tlb_miss = ag_pipe_mmu_req
                          && !mmu_pa_vld;

assign ag_self_stall = ag_pipe_tlb_miss
                       || mcic_ag_stall
                       || dt_stall
                       || vsplit_stall
                       || !ag_dcache_grnt
                       || ag_pipe_ca 
                          && !target_ca_ff;

//for ag pipedown
assign ag_stall = dc_ag_stall
                  || ag_self_stall; 
//-----------------------------------------------
// unalign load/store 
//-----------------------------------------------
//--------------prepare--------------------------
//misalign check
// &CombBeg; @426
always @( ag_addr[2:0]
       or ag_pipe_size[1:0])
begin
  case(ag_pipe_size[1:0])
    HALF : ag_pipe_misalign_unmask = ag_addr[0];
    WORD : ag_pipe_misalign_unmask = |ag_addr[1:0];
    DWORD: ag_pipe_misalign_unmask = |ag_addr[2:0];
    default : ag_pipe_misalign_unmask = 1'b0;
  endcase
// &CombEnd; @433
end

//unalign check,only cross boundary will split
// &CombBeg; @436
always @( ag_pipe_size[1:0])
begin
case(ag_pipe_size[1:0])
  BYTE: ag_pipe_access_size_ori[2:0] = 3'b000;
  HALF: ag_pipe_access_size_ori[2:0] = 3'b001;
  WORD: ag_pipe_access_size_ori[2:0] = 3'b011;
  DWORD:ag_pipe_access_size_ori[2:0] = 3'b111;
  default:ag_pipe_access_size_ori[2:0] = 3'b0;
endcase
// &CombEnd; @444
end

//for timing,use original size judge
assign ag_pipe_va_add_unalign[3:0] = {1'b0,ag_addr[2:0]} + {1'b0,ag_pipe_access_size_ori[2:0]};
assign ag_pipe_boundary_unmask     = ag_pipe_va_add_unalign[3];

assign ag_pipe_unalign_permit = cp0_lsu_mm
                                && ag_pipe_inst_unalign
                                && !ag_pipe_vls;

assign ag_pipe_unalign_req = ag_pipe_inst_vld 
                             && ag_pipe_unalign_permit
                             && ag_pipe_boundary_unmask; 

assign ag_pipe_unalign_req_dp  = ag_pipe_dp_sel
                                 && ag_pipe_unalign_permit 
                                 && ag_pipe_boundary_unmask; 

assign ag_pipe_unalign_fsm_start = ag_pipe_unalign_req
                                   && !ag_stall;

assign ag_pipe_misalign_no_page = ag_pipe_misalign_unmask
                                  && !ag_pipe_inst_dca
                                  && !ag_pipe_unalign_permit;
//--------------FSM--------------------------
parameter UNALIGN_IDLE  = 1'b0;
parameter UNALIGN_SECD  = 1'b1;

always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    unalign_cur_state <= UNALIGN_IDLE;
  else if (rtu_yy_xx_flush)
    unalign_cur_state <= UNALIGN_IDLE;
  else
    unalign_cur_state <= unalign_next_state;
end

// &CombBeg; @487
always @( unalign_cur_state
       or ag_req_buffer_pop_vld
       or ag_pipe_unalign_fsm_start)
begin
  case(unalign_cur_state)
  UNALIGN_IDLE:begin
    if (ag_pipe_unalign_fsm_start)
      unalign_next_state = UNALIGN_SECD;
    else
      unalign_next_state = UNALIGN_IDLE;
  end
  UNALIGN_SECD:begin
    if (ag_req_buffer_pop_vld)
      unalign_next_state = UNALIGN_IDLE;
    else
      unalign_next_state = UNALIGN_SECD;
  end
  default:unalign_next_state = UNALIGN_IDLE;
  endcase
// &CombEnd; @503
end

//for src update

assign unalign_src_up      = ag_pipe_unalign_fsm_start;
//assign unalign_src_up_gate = ag_pipe_unalign_req;

assign unalign_up_offset[63:0] = 64'h8;

assign ag_pipe_unalign      = ag_pipe_unalign_req_dp  || unalign_cur_state;
assign ag_pipe_unalign_last = unalign_cur_state;

//for lsi,when base update,should use 0 as imm
assign ag_pipe_lsi_offset_mask = !(unalign_cur_state
                                   && ag_pipe_func[8]);

assign ag_pipe_src1_imm_aft_mask[7:0] = {8{ag_pipe_lsi_offset_mask}}
                                         & ag_pipe_src1_imm[7:0];
//-----------------------------------------------
// cmplt req 
//-----------------------------------------------
assign normal_cmplt_inst = dt_fsm_idle
                              && (!ag_pipe_unalign
                                    && (!ag_pipe_vls 
                                         || ag_pipe_vls_cmplt)
                                  || ag_pipe_unalign_last)
                           || dt_cmplt_ready;

// A request-buffer entry that belongs to a vector access replays the walk's
// beats after the instruction itself has already completed at its EX1 AG
// handover.  While the entry is valid (ag_req_buffer_vld) it presents the
// buffer's function word, whose FVLS bit (func[11]) is the LSU's own marker
// for a vector access (scalar FP carries FFLS=10, integer neither).  That
// presentation must not raise a normal completion: the sequencer is idle in
// the stalled handover cycle before the walk starts and again after the last
// beat until ag_req_buffer_pop_vld, and with ag_pipe_vls = vsplit_busy = 0
// the replay otherwise looks like a scalar access to these gates.  Measured
// (test_fpreempt loop B): the vector vse64's entry popped while an interrupt
// was pending, and the pop cycle raised ag_pipe_cmplt_req/_dp against the
// next (unissued) fld at 0x268; EX2 latched its PC and the interrupt retired
// at EPC 0x26c, skipping the fld.  Scalar replay, scalar unaligned/split and
// the instruction's own handover (buffer not yet valid) are untouched, and
// the exception path stays live through ag_pipe_expt_vld so a faulting beat
// still completes.
wire ag_vec_buffer_hold = ag_req_buffer_vld && ag_req_buffer_func[11];

assign ag_pipe_cmplt_req = ag_pipe_inst_vld 
                           && !ag_stall 
                           && !vsplit_no_inst 
                           && !ag_req_buffer_expt_ff 
                           && (normal_cmplt_inst && !ag_vec_buffer_hold
                               || ag_pipe_expt_vld);

assign ag_pipe_cmplt_normal = ag_pipe_inst_vld 
                              && !ag_stall 
                              && !vsplit_no_inst 
                              && !ag_req_buffer_expt_ff 
                              && normal_cmplt_inst
                              && !ag_vec_buffer_hold;

assign ag_pipe_cmplt_dp = ag_pipe_dp_sel
                          && !vsplit_no_inst 
                          && !ag_req_buffer_expt_ff 
                          && !ag_vec_buffer_hold
                          && (!ag_pipe_vls
                              || ag_pipe_vls_cmplt_dp); 

//================================================
//        ag data path
//================================================
//-----------------------------------------------
// inst decode
//-----------------------------------------------
assign ag_pipe_atomic   = ag_pipe_func[5];
assign ag_pipe_amo      = &ag_pipe_func[5:4];
assign ag_pipe_inst_dca = ag_pipe_func[6];
assign ag_pipe_inst_ld  = !ag_pipe_func[0] && !ag_pipe_inst_dca; 
// A vector access takes its direction from the sequencer that owns it.  From the
// EX1 slot it read ag_pipe_func[0] of the last scalar instruction, so a vse32.v
// arrived at the DC with dc_st_inst=0 while dc_vfls=1 -- and the DC's store path
// is gated on dc_st_inst (dc_stb_req, :1835), so the vector store was carried to
// the bus with the store-data register never written: one awvalid/wvalid/bvalid
// burst of zeros, measured.
assign ag_pipe_inst_st  = (vsplit_busy || vec_rb) ? vlsu_beat_store
                                                 : ag_pipe_func[0];
assign ag_pipe_dca_st   = ag_pipe_inst_dca || ag_pipe_inst_st;
assign ag_pipe_dca_pa   = ag_pipe_inst_dca && ag_pipe_func[3];

// Element-walk accesses address the raw element (ag_dc_addr keeps the low
// bits) even when the instruction's mop code says unit-stride (masked
// unit-stride): each element is its own scalar-like access at base+offset.
assign ag_pipe_unit_stride  = ag_pipe_vls && !ag_elem_mode
                              && (ag_pipe_func[13:12] == 2'b0);

assign ag_pipe_inst_unalign = !(ag_pipe_inst_dca || ag_pipe_atomic);

assign ag_pipe_inst_lsi = ag_pipe_func[7];
assign ag_pipe_inst_fof = ag_pipe_func[14];
//-----------------------------------------------
// address generator
//-----------------------------------------------
//for timing,mask src1 before enter request buffer
assign ag_src1_aft_mask[63:0] = {{32{ag_func[9]}} & ag_src1_data[63:32],
                                 {32{ag_func[8]}} & ag_src1_data[31:0]};

// &CombBeg; @581
always @( ag_offset_shift[1:0]
       or ag_src1_aft_mask[63:0])
begin
  case(ag_offset_shift[1:0])
  2'h0: ag_offset_aft_shift[63:0] = ag_src1_aft_mask[63:0]; 
  2'h1: ag_offset_aft_shift[63:0] = {ag_src1_aft_mask[62:0],1'b0}; 
  2'h2: ag_offset_aft_shift[63:0] = {ag_src1_aft_mask[61:0],2'b0}; 
  2'h3: ag_offset_aft_shift[63:0] = {ag_src1_aft_mask[60:0],3'b0}; 
  default: ag_offset_aft_shift[63:0] = {64{1'bx}};
  endcase
// &CombEnd; @589
end

assign ag_create_offset[63:0] = ag_func[11] && ag_func[12]
                                ? ag_src1_data[63:0]
                                : ag_offset_aft_shift[63:0];

assign ag_addr[63:0]   = ({64{ag_pipe_base_sel}} & ag_pipe_src0_data[63:0])
                         + ag_pipe_addr_offset[63:0];

assign ag_pipe_addr[63:0] = unalign_cur_state
                            ? {ag_addr[63:3],3'b0}
                            : ag_addr[63:0];

// &CombBeg; @608
always @( ag_pipe_vls
       or ag_addr[3:0]
       or vsew_align_mask[3:0])
begin
  // A vector element is naturally aligned by its SEW, not by the scalar size
  // field: func[3:2] carries the vector operation here, so the old
  // {vls,ag_pipe_size} case could not say e64 either.  The decoder gives the
  // element's alignment mask for every legal SEW, including 3'b111.
  ag_addr_align[3:0] = ag_pipe_vls ? (ag_addr[3:0] & ~vsew_align_mask[3:0])
                                   : ag_addr[3:0];
// &CombEnd; @617
end
//-----------------------------------------------
// src update
//-----------------------------------------------
assign split_update_base_en            = unalign_src_up
                                         || (vsplit_base_up && !ag_elem_mode);
assign split_update_offset_en          = unalign_src_up
                                         || (vsplit_offset_up && !ag_elem_mode);
assign split_update_base[63:0]         = ag_addr[63:0];
assign split_update_offset[63:0]       = unalign_src_up
                                         ? unalign_up_offset[63:0]
                                         : vsplit_up_offset[63:0];
//-----------------------------------------------
// cacheable attribute prediction 
//-----------------------------------------------
assign target_ca = ag_pipe_ca;
assign target_up = ag_pipe_dp_sel  
                   && (mmu_pa_vld
                       || !ag_pipe_mmu_req
                           && ag_pipe_ca);
always@(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    target_ca_ff <= 1'b0;
  else if (target_up)
    target_ca_ff <= target_ca;
end
//-----------------------------------------------
// bytes_vld generator 
//-----------------------------------------------
assign ag_pipe_access_size[3:0] = ag_pipe_vls
                                 ? vsplit_access_size[3:0]
                                 : {1'b0,ag_pipe_access_size_ori[2:0]};

// &CombBeg; @652
// &CombEnd; @672
// &CombBeg; @674
// &CombEnd; @694
assign ag_pipe_va_add_access_size[3:0] = {1'b0,ag_addr_align[2:0]} + {1'b0,ag_pipe_access_size[2:0]};

// &CombBeg; @698
always @( ag_addr_align[2:0])
begin
case(ag_addr_align[2:0])
  3'h0:ag_pipe_bytes_vld_high[7:0] = 8'hff;
  3'h1:ag_pipe_bytes_vld_high[7:0] = 8'hfe;
  3'h2:ag_pipe_bytes_vld_high[7:0] = 8'hfc;
  3'h3:ag_pipe_bytes_vld_high[7:0] = 8'hf8;
  3'h4:ag_pipe_bytes_vld_high[7:0] = 8'hf0;
  3'h5:ag_pipe_bytes_vld_high[7:0] = 8'he0;
  3'h6:ag_pipe_bytes_vld_high[7:0] = 8'hc0;
  3'h7:ag_pipe_bytes_vld_high[7:0] = 8'h80;
  default:ag_pipe_bytes_vld_high[7:0] = {8{1'bx}};
endcase
// &CombEnd; @710
end

// &CombBeg; @712
always @( ag_pipe_va_add_access_size[2:0])
begin
case(ag_pipe_va_add_access_size[2:0])
  3'h0:ag_pipe_bytes_vld_low[7:0] = 8'h01;
  3'h1:ag_pipe_bytes_vld_low[7:0] = 8'h03;
  3'h2:ag_pipe_bytes_vld_low[7:0] = 8'h07;
  3'h3:ag_pipe_bytes_vld_low[7:0] = 8'h0f;
  3'h4:ag_pipe_bytes_vld_low[7:0] = 8'h1f;
  3'h5:ag_pipe_bytes_vld_low[7:0] = 8'h3f;
  3'h6:ag_pipe_bytes_vld_low[7:0] = 8'h7f;
  3'h7:ag_pipe_bytes_vld_low[7:0] = 8'hff;
  default:ag_pipe_bytes_vld_low[7:0] = {8{1'bx}};
endcase
// &CombEnd; @724
end

assign ag_pipe_bytes_vld_cross[`LSU_BYTEW-1:0] = ag_pipe_bytes_vld_low[`LSU_BYTEW-1:0]
                                                 & ag_pipe_bytes_vld_high[`LSU_BYTEW-1:0];

assign ag_pipe_bytes_vld_unalign[`LSU_BYTEW-1:0] = ag_pipe_unalign_last
                                                   ? ag_pipe_bytes_vld_low[`LSU_BYTEW-1:0]
                                                   : ag_pipe_bytes_vld_high[`LSU_BYTEW-1:0];

assign ag_pipe_bytes_vld[`LSU_BYTEW-1:0] = ag_pipe_boundary_unmask
                                           ? ag_pipe_bytes_vld_unalign[`LSU_BYTEW-1:0]
                                           : ag_pipe_bytes_vld_cross[`LSU_BYTEW-1:0];
//-----------------------------------------------
// expt and vec generator 
//-----------------------------------------------
assign ag_pipe_misalign_with_page = ag_pipe_inst_vld
                                    && ag_pipe_misalign_unmask
                                    && !ag_pipe_inst_dca
                                    && mmu_pa_vld 
                                    && mmu_so;

assign ag_pipe_access_fault_with_page = ag_pipe_inst_vld
                                        && mmu_pa_vld 
                                        && (mmu_so
                                               && ag_pipe_vls
                                            || !mmu_ca
                                               && ag_pipe_amo);

assign ag_pipe_page_fault   = mmu_pa_vld
                              && mmu_page_fault;
assign ag_pipe_access_fault = mmu_pa_vld
                              && !ag_pipe_inst_dca
                              && mmu_access_fault;

assign ag_pipe_mmu_expt = ag_pipe_page_fault || ag_pipe_access_fault;  

assign ag_pipe_expt_vld_ori = ag_pipe_misalign_no_page
                              ||  ag_pipe_mmu_expt
                              ||  ag_pipe_dt_cancel
                              ||  ag_pipe_misalign_with_page
                              ||  ag_pipe_access_fault_with_page;

assign ag_pipe_fof_not_first = ag_pipe_inst_fof
                               && !ag_pipe_dt_cancel
                               && !first_element_active; 

// M4 (2e3): a vector beat may only raise the exception while the sequencer
// is actually asking for that beat.  Between beats the request buffer stays
// valid and presents the instruction's base (element offset 0) to the AG; a
// restart base that is not aligned to the raw EEW (indexed/strided forms, or
// a handler-fixed base) would otherwise fire a phantom exception during the
// sequencer's setup states, set ag_req_buffer_expt_ff and nop every later
// vector beat.  Scalar accesses keep ag_pipe_vls=0 and are untouched.
assign ag_pipe_expt_vld = ag_pipe_expt_vld_ori
                          && !vector_nop
                          && !ag_pipe_fof_not_first
                          && (!ag_pipe_vls || vlsu_beat_req);

// &CombBeg; @775
always @( ag_pipe_inst_st
       or ag_pipe_page_fault
       or ag_pipe_access_fault_with_page
       or ag_pipe_access_fault
       or ag_pipe_misalign_no_page
       or ag_pipe_misalign_with_page
       or ag_pipe_atomic
       or ag_pipe_dt_cancel)
begin
if(ag_pipe_dt_cancel)
  // A DTU watchpoint cancels the beat before it reaches memory.  Its
  // architectural exception is the breakpoint cause (3), matching the
  // scalar trigger path; the old default fell through to cause 0.
  ag_pipe_expt_vec[4:0]   = 5'd3;
else if(ag_pipe_misalign_no_page && (ag_pipe_atomic || ag_pipe_inst_st))
  ag_pipe_expt_vec[4:0]   = 5'd6;
else if(ag_pipe_misalign_no_page)
  ag_pipe_expt_vec[4:0]   = 5'd4;
else if(ag_pipe_page_fault && (ag_pipe_inst_st || ag_pipe_atomic))
  ag_pipe_expt_vec[4:0]   = 5'd15;
else if(ag_pipe_page_fault)
  ag_pipe_expt_vec[4:0]   = 5'd13;
else if(ag_pipe_access_fault && (ag_pipe_inst_st || ag_pipe_atomic))
  ag_pipe_expt_vec[4:0]   = 5'd7;
else if(ag_pipe_access_fault)
  ag_pipe_expt_vec[4:0]   = 5'd5;
else if(ag_pipe_misalign_with_page && ag_pipe_inst_st)
  ag_pipe_expt_vec[4:0]   = 5'd6;
else if(ag_pipe_misalign_with_page)
  ag_pipe_expt_vec[4:0]   = 5'd4;
else if(ag_pipe_access_fault_with_page && (ag_pipe_inst_st || ag_pipe_atomic))
  ag_pipe_expt_vec[4:0]   = 5'd7;
else if(ag_pipe_access_fault_with_page)
  ag_pipe_expt_vec[4:0]   = 5'd5;
else
  ag_pipe_expt_vec[4:0]   = 5'd0;
// &CombEnd; @798
end
//-----------------------------------------------
//  memory data bkpt 
//-----------------------------------------------
//for simplicity,always use 16 bit bytes_vld
assign access_bytes_vld[7:0] = ag_pipe_vls
                               ? bytes_vld_vmask[7:0]
                               : ag_pipe_bytes_vld[7:0];

assign ag_pipe_access_bytes_vld[15:0] = ag_pipe_addr[3]
                                        ? {access_bytes_vld[7:0],8'b0}
                                        : {8'b0,access_bytes_vld[7:0]};

//dtu cancel
assign ag_pipe_dt_cancel = ag_pipe_halt_info[`TDT_HINFO_CANCEL];

//tval select
assign ag_pipe_expt_tval[`PA_WIDTH-1:0] = ag_pipe_dt_cancel && ag_pipe_id_split
                                          ? {`PA_WIDTH{1'b0}}
                                          : ag_pipe_addr[`PA_WIDTH-1:0];

//================================================
//        MMU translate
//================================================
//dcache.pa will not request mmu
assign ag_pipe_mmu_req = !ag_pipe_dca_pa && !vsplit_mmu_req_mask;
assign ag_pipe_ca      = mmu_ca || ag_pipe_dca_pa; 

assign ag_pipe_pa[`PA_WIDTH-1:0] = {mmu_pa[`PA_WIDTH-13:0],ag_pipe_addr[11:0]};
//================================================
//        local monitor
//================================================
//assign ag_pipe_sc_pass = ag_pipe_inst_sc
//                         && ag_pipe_ex_pass;
//================================================
//        vector split
//================================================
// The sequencer's start_off feeds ag_pipe_addr_offset for the first beat, so
// taking base_off from ag_addr[2:0] closes a combinational loop:
// ag_addr -> base_off -> start_off -> ag_pipe_addr_offset -> ag_addr.
// Reproduce the access address from its two inputs instead, deliberately
// excluding the start_off term; on the start cycle (busy=0) this is exactly
// the instruction's base + offset, which is the base_off start_off needs.
wire [63:0] ag_vsplit_off_pre;
assign ag_vsplit_off_pre[63:0] = ag_elem_mode
                                 ? vlsu_elem_offset[63:0]
                                 : ag_req_buffer_vld_rep2
                                   ? ag_req_buffer_src1_data[63:0]
                                   : ag_offset_aft_shift[63:0];
assign ag_vsplit_base_off[2:0] = ({3{ag_pipe_base_sel}} & ag_pipe_src0_data[2:0])
                                 + ag_vsplit_off_pre[2:0];

// &Instance("aq_lsu_vsplit", "x_aq_lsu_vsplit"); @860
// &Instance("aq_lsu_vmask_extract", "x_aq_lsu_vmask_extract"); @862
// &Force("nonport", "ag_pipe_lmul"); @864
// The element's own size, in bytes.  Consumed only when ag_pipe_vls is set
// (ag_pipe_access_size below), so the scalar path is untouched.
assign vsplit_access_size[3:0] = vsew_elem_bytes[3:0];

// Element sequencer: which element this beat starts at, how much of the beat
// is spent, and whether the vector ends inside it.  `vsplit_on` -- and with it
// the whole vector path -- is exactly "the sequencer has a vector access in
// flight in this EX1 slot", which is a definition rather than a constant.
aq_lsu_vsplit  x_aq_lsu_vsplit (
  .rvv_clk    (ag_pipe_clk     ),
  .rst_b      (cpurst_b        ),
  .flush      (rtu_yy_xx_flush | vlsu_abort),
  .start      (vlsu_vs_start   ),
  .beat_ack   (vlsu_vs_ack     ),
  .sew        (ag_pipe_sew[1:0]),
  .vl         (vlsu_vl         ),
  .vstart     (vlsu_vstart     ),
  .base_off   (ag_vsplit_base_off[2:0]),
  .elem_mode  (ag_elem_mode    ),
  .busy       (vsplit_busy     ),
  .done       (vsplit_done     ),
  .last       (vsplit_last     ),
  .first_ele  (vsplit_first_ele),
  .ele_next   (vsplit_ele_next_align[7:0]),
  .acc_cnt    (vsplit_acc_cnt[3:0]),
  .per_beat   (),
  .vl_upval   (vsplit_vl_upval ),
  .start_off  (vsplit_start_off),
  .first_beat (vsplit_first_beat),
  .up_offset  (vsplit_up_offset),
  .base_up    (vsplit_base_up  ),
  .offset_up  (vsplit_offset_up)
);
// Elements this access carries.  The sequencer is the only block that knows:
// one doubleword's worth of elements, or fewer when the doubleword's slots run
// out or the vector ends inside it.
assign vsplit_n_ele[3:0] = vsplit_ele_next_align[3:0] - vsplit_first_ele[3:0];
assign vsplit_no_op   = !vsplit_busy;
// The replay loop.  The AG runs a vector access out of one request-buffer entry
// that it re-runs every cycle: ag_req_buffer_vld -> ag_pipe_inst_vld (:999) and
// ag_pipe_addr_offset (:1074), with the entry popped on ag_pipe_last_inst
// (:838-843) which for a vector access is exactly vsplit_last.  Two things were
// missing for that loop to exist at all in this fork:
//
//   ag_vsplit_start  creates the entry (ag_req_buffer_create_vld :829-833).  It
//                    was tied low, so no vector access could ever be buffered,
//                    which means no beat could ever be issued.
//   vsplit_stall     throttles the pipe (ag_self_stall :1105-1113) while the
//                    consumer cannot take another beat.
assign vsplit_on      = vsplit_busy;
// Nothing of a vector access is left in this pipe: the element sequencer is
// idle AND the request-buffer entry its beats are addressed from is gone.  The
// core's sequencer may only start a new walk on this, because vsplit ignores a
// start pulse in the cycle its own busy is still high -- one cycle after the
// last ack -- and that pulse is gone by then.  Measured: the second vle32.v's
// start landed in exactly that cycle, its walk was never initialised,
// vsplit_last stayed 0, and the walker had nothing to run the beats out of.
// It is *not* "and no request-buffer entry": the access that is waiting to
// start has one already (it is created at the cycle the IDU hands it over, so
// that its address is the instruction's own), and asking for it to be gone
// deadlocks against the pop gate that waits for the walk.  What has to be gone
// is the *previous* access's, and that is exactly vec_last_acked: it latches at
// the previous walk's last ack and clears when its entry is popped.
assign vlsu_vs_idle = !vsplit_busy && !vec_last_acked;
assign vsplit_stall   = vlsu_vs_stall;
reg  vec_rb;
always @(posedge ag_pipe_clk or negedge cpurst_b) begin
    if (!cpurst_b)
        vec_rb <= 1'b0;
    else if (vlsu_vs_start)
        vec_rb <= 1'b1;
    else if (ag_req_buffer_pop_vld || vlsu_abort || rtu_yy_xx_flush)
        vec_rb <= 1'b0;
end
assign vsplit_no_inst = 1'b0;
// ---- who may present a vector access ---------------------------------
// One explicit fact about the pipe slot: it holds a vector access, from its
// dispatch until its request-buffer entry is gone after the walk completed.
// An OR of windows (vsplit_busy, vec_rb, vec_last_acked) does not cover the
// cycles between "the walk finished" and "the entry is popped".
reg vec_acc_vld;
always @(posedge ag_pipe_clk or negedge cpurst_b) begin
    if (!cpurst_b)
        vec_acc_vld <= 1'b0;
    else if (vlsu_vs_start)
        vec_acc_vld <= 1'b1;
    // ... and it starts at the cycle the IDU hands the access over, which is a
    // cycle (or more) before the sequencer can start the walk: a store has to
    // read the VRF first, and the sequencer only fires when the pipe is free.
    // Its request-buffer entry is created at that presentation cycle and must
    // live until the walk's last beat is acknowledged, so the pop gate below
    // needs the same window.
    else if (ag_inst_vld && vlsu_owns_ex1)
        vec_acc_vld <= 1'b1;
    // ... and it ends when the walk has finished and its entry is gone, or on
    // flush, or as soon as a scalar instruction arrives in the IDU slot: that
    // one is proof the pipe does not hold a vector access any more, and it does
    // not depend on the walk's own end being visible in one cycle.
    else if (rtu_yy_xx_flush || vlsu_abort
             || (vsplit_done && !vsplit_busy && !ag_req_buffer_vld)
             || (ag_inst_vld && !(ag_func[11] | ag_func[10])))
        vec_acc_vld <= 1'b0;
end
// A vector load/store is still issued into this pipe's EX1 slot, and the
// presentation mux falls back to the IDU's slot whenever the request-buffer
// entry is not valid (ag_pipe_dp_sel = ag_dp_sel || ag_req_buffer_vld, :1063;
// ag_pipe_inst_vld = ag_inst_vld || ag_req_buffer_vld, :1065).  Such a
// presentation is an access for the *instruction* -- its own address, func and
// a scalar-looking mask (ag_pipe_vls = vsplit_busy = 0) -- which no beat of any
// walk owns.  Measured (Step 2ag): pa=0x1010 with rbv2=0 and ag_pipe_addr=0
// while vsplit_up_offset already carried the right 8/10.
// A vector access is presented only by the sequencer's own request; the slot may be
// held to a beat only while the bridge owns it.  Both come from the core now
// (vlsu_owns_ex1 = rvv_mem_via_lsu && EX1 holds a vector access), so a scalar float
// load or store is never gated by the beat handshake.
// vec_acc_vld clears one cycle late: its clear arm needs `ag_inst_vld &&
// !(ag_func[11]|ag_func[10])`, which is true in the same cycle the scalar
// instruction is presented.  With the stale flag still set the presentation is
// gated by `(!vector_beat_only || vlsu_beat_req)` in ag_dc_inst_vld_dp
// (:1925-1930), while ag_dc_inst_vld (:1886) uses another gate and stays up, so
// the access is valid for one cycle, is never created, and completes anyway.
// Measured (Step 2bw): pad=0x2000, ag_pipe_dp_sel=1, vec_acc_vld=1,
// vlsu_beat_req=0, ag_dc_create_vld=0 -- the first scalar load after a vector
// store retired with the cache never asked to run it.
//
// A scalar instruction in the slot is proof the pipe holds no vector access, so
// the sticky flag must not gate it.  The buffer-entry test keeps a replayed beat
// out of this: with the walk's entry still valid the address comes from the
// buffer (:1074), and presenting it as the scalar's access would mix two
// accesses' address and function bits.
wire vec_acc_scalar_now = ag_inst_vld && !vlsu_owns_ex1 && !ag_req_buffer_vld;
wire vector_beat_only   = vec_acc_vld && !vec_acc_scalar_now
                          || vlsu_vs_start || vlsu_owns_ex1;
assign vsplit_mmu_req_mask = 1'b0;
assign vsplit_part_fwd     = 1'b0;
assign vector_nop = 1'b0;

// One pulse starts both halves of a vector access: the element sequencer and
// the request-buffer entry its beats are run out of.  They come from the same
// signal because they have to agree about which element is first.
assign ag_vsplit_start       = vlsu_vs_start;
// Byte-valid mask of one element.  A scalar access already has its mask in
// ag_pipe_bytes_vld; a vector element does not, and taking the whole
// doubleword (the old constant) would make an e8 store write eight bytes.
// Unit-stride beats use the beat's contiguous lanes (vsew_lane_mask);
// element-walk accesses use the single element's own lanes at the access
// address's low bits (vsew_elem_mask), which vsew_dec builds from ag_addr.
assign bytes_vld_vmask[`LSU_BYTEW-1:0] = ag_pipe_vls
                                        ? {{(`LSU_BYTEW-8){1'b0}},
                                           (ag_elem_mode ? vsew_elem_mask[7:0]
                                                         : vsew_lane_mask[7:0])}
                                        : {`LSU_BYTEW{1'b1}};
assign first_element_active   = 1'b1;
assign first_no_mask_cnt[6:0] = 7'b0;

// vsplit_ele_next_align and vsplit_last come from the sequencer above, and so
// does the address of the next beat: the element this access starts at is not
// known to the AG, only to the sequencer, so the walk advances by what the
// sequencer consumed (vsplit_up_offset) rather than by a fixed beat stride.
// The 10-bit split count is {round_bit[1:0], ele_next[7:0]}; VLEN 128 needs at
// most 16 elements, so the two extra bits stay zero until a wider VLEN arrives.
assign vsplit_round_bit[1:0] = 2'b0;
assign vsplit_finish_once = 1'b0;
assign vsplit_pf_mask     = 1'b0;
assign vsplit_amr_hint_size[4:0] = 5'b0;


//-----------------vls st data shift---------------------
// &CombBeg; @894
always @( ag_pipe_vls
       or ag_pipe_sew[1:0]
       or vsplit_part_fwd
       or vsplit_acc_cnt[3:0])
begin
  // The element index already consumed in this beat, scaled by the element
  // size.  The old case spelled out BYTE/HALF/WORD and sent e64 to the default
  // arm, i.e. a zero shift for the only width where the whole beat is one
  // element.
  wdata_shift_for_vlsu[3:0] = (ag_pipe_vls && vsplit_part_fwd)
                              ? vsew_byte_shift[3:0]
                              : 4'b0;
// &CombEnd;  @904
end

//-----------------for pfu/amr--------------------
// &CombBeg; @907
always @( ag_pipe_sew[1:0]
       or ag_pipe_size[1:0])
begin
  case({ag_pipe_size[1:0],ag_pipe_sew[1:0]})
  {BYTE,HALF}: max_access_size[2:0] = 3'b010;
  {BYTE,WORD}: max_access_size[2:0] = 3'b001;
  {HALF,WORD}: max_access_size[2:0] = 3'b010;
  default:     max_access_size[2:0] = 3'b011;
  endcase
// &CombEnd; @923
end

// &CombBeg; @925
always @( ag_addr[3:0]
       or max_access_size[2:0])
begin
  case(max_access_size[2:0])
  3'b001: hint_addr_low[3:0] = {ag_addr[3:1],1'b0};
  3'b010: hint_addr_low[3:0] = {ag_addr[3:2],2'b0};
  3'b011: hint_addr_low[3:0] = {ag_addr[3],3'b0};
  3'b100: hint_addr_low[3:0] = 4'b0;
  default:hint_addr_low[3:0] = ag_addr[3:0];
  endcase
// &CombEnd; @933
end

// &CombBeg; @935
always @( ag_addr[3:0]
       or max_access_size[2:0])
begin
  case(max_access_size[2:0])
  3'b001: vls_unalign = ag_addr[0];
  3'b010: vls_unalign = |ag_addr[1:0];
  3'b011: vls_unalign = |ag_addr[2:0];
  3'b100: vls_unalign = |ag_addr[3:0];
  default:vls_unalign = 1'b0;
  endcase
// &CombEnd; @943
end

//================================================
//        dcache arb
//================================================
assign dcache_tag_req  = ag_pipe_sel && target_ca_ff && !dcache_req_mask;
assign dcache_data_req = ag_pipe_sel && target_ca_ff && (!ag_pipe_dca_st || ag_pipe_amo) && !dcache_req_mask;
//================================================
//        pipedown ctrl
//================================================
assign ag_dc_pipe_mask = ag_pipe_expt_vld
                            && !ag_pipe_vls
                            && !(ag_pipe_inst_ld && ag_pipe_unalign_last)
                         || ag_req_buffer_expt_ff
                            && ag_pipe_unalign_last
                         || dt_pipedown_mask;

//================================================
//        output interface
//================================================
//-----------------------------------------------
// Output to mmu
//-----------------------------------------------
assign lsu_mmu_va_vld   = ag_pipe_dp_sel 
                          && ag_pipe_mmu_req;
assign lsu_mmu_va[51:0] = ag_pipe_addr[63:12];
assign lsu_mmu_st_inst  = ag_pipe_inst_st;
assign lsu_mmu_abort    = rtu_yy_xx_flush;

assign lsu_mmu_priv_mode[1:0] = ag_pipe_priv_mode[1:0];
//-----------------------------------------------
// dcache interface
//-----------------------------------------------
assign ag_arb_tag_req       = dcache_tag_req; 
assign ag_arb_tag_idx[11:0] = ag_pipe_addr[11:0];
assign ag_arb_tag_way[3:0]  = 4'b1111;
assign ag_arb_tag_sel[3:0]  = 4'b1111;

assign ag_arb_data_req       = dcache_data_req;
assign ag_arb_data_way[3:0]  = 4'b1111;
assign ag_arb_data_idx[13:0] = ag_pipe_addr[13:0];

//&Instance("aq_lsu_arb", "x_aq_lsu_arb");

//-----------------------------------------------
// dc pipedown signal
//-----------------------------------------------
//ag info
assign ag_dc_inst_vld            = ag_pipe_inst_vld
                                   && !ag_self_stall
                                   && !vsplit_no_inst
                                   && !ag_dc_pipe_mask
                                   && (!(vsplit_busy || vec_rb) || vlsu_beat_req)
                                   // A raw vector memory instruction sitting in
                                   // the EX1 slot with no beat request must not
                                   // enter the DC stage: the fields are only
                                   // latched by ag_dc_inst_vld_dp, so the state
                                   // machine would otherwise come up holding the
                                   // previous access's dc_pa/vls and issue a
                                   // phantom miss (duplicate LFB, duplicate tag
                                   // in another way).  Same ownership and ack
                                   // stall gates as _dp, so _vld implies _dp and
                                   // an IDLE->DCS transition always latches.
                                   && (!vector_beat_only || vlsu_beat_req)
                                   && !vlsu_vs_stall;
// Also gated by the sequencer's request.  ag_dc_inst_vld_dp is ag_ptw_vld_dp in
// the DC and ag_ptw_vld_dp has exactly one consumer, ag_dc_create_vld
// (aq_lsu_dc.v:1346, :1448), so this only decides *when* an access is created --
// unlike vsplit_no_inst, which feeds both this and ag_dc_inst_vld and therefore
// also drops the validity of an access already in the stage.
// The presentation also needs an instruction: idu_lsu_ex1_dp_sel captures the
// operands a cycle or more before idu_lsu_ex1_sel says the op may issue, and
// in that window a vector memory instruction sits in the slot with neither
// vlsu_owns_ex1 (that is rvv_lsu_ex1_vec, sel-qualified) nor the sequencer's
// request.  Measured (wholevstst): vs2r.v at vstart=EVL was dp-captured in
// exactly that window, vector_beat_only was still 0, and a phantom vector
// *store* access with the instruction's raw function bits was created in the
// DC -- the sequencer correctly ran no walk for the null case, so no beat
// ever owned the phantom and its store data never arrived, dc_st_reply held
// forever.  Every legitimate create carries its own validity: scalar and
// vector-beat access presentation are inst-qualified already (ag_pipe_inst_vld
// covers both the live slot and the replayed entry), and the unaligned and
// vector replays hold their own request-buffer entry valid.
// M3 (2e2): the create pulse (ag_ptw_vld_dp's only consumer is
// ag_dc_create_vld) must also respect the vector acknowledgement stall.
// lsu_stall is high the cycle after a beat is acknowledged, while the
// splitter has not yet advanced the request buffer's offset: a create there
// sampled the previous beat's address with the next beat's tag (measured in
// eewld8: a phantom 0x2410 access created in the ack cycle, then overwritten
// by the real 0x2418 one -- a latent duplicate-LFB hazard).  The scalar path
// has lsu_stall 0 throughout, so nothing scalar moves.
assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel
                                   && ag_pipe_inst_vld
                                   && !vsplit_no_inst
                                   // a vector access is created only when the
                                   // sequencer asks for that beat, and not
                                   // while the DTU address check is in flight:
                                   // a watchpoint cancel must land before the
                                   // beat reaches the DC/LFB, or its load
                                   // completes and the trigger trap is
                                   // attributed to the next instruction.
                                   && (!vector_beat_only || (vlsu_beat_req
                                                             && !dt_stall))
                                   && !vlsu_vs_stall;
assign ag_dc_inst_vld_gate       = ag_pipe_sel;
assign ag_dc_addr[`PA_WIDTH-1:4] = ag_pipe_mmu_req
                                   ? ag_pipe_pa[`PA_WIDTH-1:4]
                                   : ag_pipe_addr[`PA_WIDTH-1:4];
assign ag_dc_addr[3:0]           = ag_pipe_unit_stride
                                   ? hint_addr_low[3:0]
                                   : ag_pipe_addr[3:0];
// A vector request covers one element, and its lanes are that element's lanes
// inside the doubleword (vsew_elem_mask is built at ag_addr[2:0],
// aq_lsu_vsew_dec.v:44-49).  ag_pipe_bytes_vld is the same width of mask but
// built from the low end of the doubleword, which is right for a scalar access
// and wrong for every element but the first -- so the vector arm has to override
// it for loads as well as stores, not just for stores.
assign ag_dc_bytes_vld[`LSU_BYTEW-1:0] = ag_pipe_vls
                                         ? bytes_vld_vmask[`LSU_BYTEW-1:0]
                                         : ag_pipe_bytes_vld[`LSU_BYTEW-1:0];
assign ag_dc_hint_size[4:0]      = ag_pipe_unalign & !ag_pipe_unalign_last
                                   ? 5'h0
                                   : ag_pipe_vls
                                     ? vsplit_amr_hint_size[4:0]
                                     : {1'b0,ag_pipe_access_size[3:0]} + 5'h1;
assign ag_dc_unalign             = ag_pipe_unalign;
assign ag_dc_unalign_last        = ag_pipe_unalign_last;
assign ag_dc_src2_depd           = ag_pipe_src2_depd;
assign ag_dc_virt_idx[1:0]       = ag_pipe_addr[13:12];
// XuanTie C906 errata: LFB 需要保存访问的虚拟地址，用于总线错误的 mtval/stval。
// ag_pipe_addr 是 MMU 之前的 VA（ag_dc_addr 是翻译后的 PA），这里单独送一份。
assign ag_dc_va[`PA_WIDTH-1:0]   = ag_pipe_addr[`PA_WIDTH-1:0];

//for prefetch
assign ag_dc_inst_pc[15:0]       = ag_pipe_pc[15:0];
assign ag_dc_pf_amr_mask         = ag_pipe_unit_stride && vls_unalign
                                   || ag_pipe_vls && vsplit_pf_mask
                                   || ag_pipe_id_split
                                   || ag_pipe_unalign && !ag_pipe_unalign_last;

//page info
assign ag_dc_buf = mmu_buf || ag_pipe_dca_pa;
assign ag_dc_ca  = ag_pipe_ca;
assign ag_dc_so  = mmu_so  && !ag_pipe_dca_pa;
assign ag_dc_sh  = mmu_sh  || ag_pipe_dca_pa; 
assign ag_dc_sec = mmu_sec && !ag_pipe_dca_pa;

assign ag_dc_priv_mode[1:0] = ag_pipe_priv_mode[1:0];

//decd info
// A vector beat's identity comes from the sequencer, not from the slot.  FVLS
// (bit 11) tells the DC the access is a vector one -- vlsu_create_wdata_en
// (:1526) and the whole vector reply path are gated on it -- and bit 0 is the
// direction.  Both are stale in the slot for a replayed beat, so a vse32.v
// reached the DC as neither a store nor a vector access and its data was never
// taken.  Everything else, in particular the size bits, stays as captured.
assign ag_dc_func[`FUNC_WIDTH-1:0] = ag_pipe_vls
                                   ? {ag_pipe_func[`FUNC_WIDTH-1:12],
                                      1'b1,
                                      1'b0,
                                      ag_pipe_func[9:1],
                                      vlsu_beat_store}
                                   : ag_pipe_func[`FUNC_WIDTH-1:0];
assign ag_dc_dest_reg[5:0] = ag_pipe_dst0_reg[5:0];
assign ag_dc_src2_reg[5:0] = ag_pipe_src2_reg[5:0];
assign ag_dc_st_data[63:0] = ag_pipe_src2_data[63:0];

assign ag_dc_data_shift[3:0] = ag_addr[3:0];

//-----------------vector--------------------------------------- 
assign ag_dc_sew[1:0] = ag_pipe_sew[1:0];
assign ag_dc_vec_nop  = vector_nop || ag_pipe_expt_vld_ori || ag_req_buffer_expt_ff;

assign ag_dc_vlsu_wdata_shift[3:0] = wdata_shift_for_vlsu[3:0];

//for fof or expt
// &Force("output", "ag_dc_expt_vld"); @1071
assign ag_dc_expt_vld  = ag_pipe_vls 
                            && !ag_req_buffer_expt_ff 
                            && ag_pipe_expt_vld
                         || ag_pipe_unalign_last
                            && ag_pipe_inst_ld
                            && ag_pipe_expt_vld;
// M4 (2e3): the faulting address/cause of the beat reaching the DC stage.
assign ag_dc_expt_tval[39:0] = ag_pipe_expt_tval[39:0];
assign ag_dc_expt_vec[4:0]   = ag_pipe_expt_vec[4:0];
assign ag_dc_vlsu_vl_update = ag_pipe_expt_vld_ori
                              && !ag_req_buffer_expt_ff 
                              && ag_pipe_fof_not_first
                              && !vector_nop;

assign ag_dc_vlsu_vl_upval[6:0] = first_no_mask_cnt[6:0];

assign ag_dc_vlsu_split_last = vsplit_last;

//for check vlsu buffer
assign ag_dc_vlsu_split_cnt[9:0] = {vsplit_round_bit[1:0],vsplit_ele_next_align[7:0]}; 


//for zvamo
assign ag_dc_amo_func[4:0] = ag_pipe_src1_imm[4:0];

//-----------------------------------------------
// output to rtu
//-----------------------------------------------
//----------fast cmplt to rtu----------
assign lsu_rtu_ex1_cmplt         = ag_pipe_cmplt_req;
// 2dj: a bridge-owned vector access ticks the pcgen counter exactly once, at
// the handover -- the same event that releases the dp slot.  The natural
// dt_fsm_idle-gated pulse misses the handover when the dt pipe is still
// draining a previous access (dr_2's vse8: no entry pulse at 19695000) and
// refires at the post-walk pop, so the pulses inside the vec_acc_vld window
// are dropped and a handover-anchored pulse is added.  It is anchored on
// ag_pipe_cmplt_dp because that is the reliable handover event, and guarded
// by !ag_req_buffer_vld so it cannot refire while the walk's entry exists
// (the entry is created at ag_vsplit_start, never in place).  The expt and
// fast-cmplt paths are untouched.
wire vec_pcgen_window = vec_acc_vld && !vec_acc_scalar_now;
assign lsu_rtu_ex1_cmplt_for_pcgen = ag_pipe_cmplt_normal && !vec_pcgen_window
                                     || ag_pipe_cmplt_dp && vlsu_owns_ex1
                                        && !ag_req_buffer_vld;
assign lsu_rtu_ex1_cmplt_dp      = ag_pipe_cmplt_dp;
assign lsu_rtu_ex1_inst_split    = ag_pipe_id_split;
assign lsu_rtu_ex1_inst_len      = ag_pipe_inst_len;

assign lsu_rtu_ex1_expt_vld      = ag_pipe_expt_vld;
assign lsu_rtu_ex1_expt_vec[4:0] = ag_pipe_expt_vec[4:0];

//assign lsu_rtu_ex1_inst_ld                  = ag_pipe_inst_ld;
assign lsu_rtu_ex1_expt_tval[`PA_WIDTH-1:0] = ag_pipe_expt_tval[`PA_WIDTH-1:0];

//for timing,t1 mtval will select in ex2
assign lsu_rtu_ex1_tval2_vld            = !ag_pipe_expt_vld;
assign lsu_rtu_ex2_tval2[`PA_WIDTH-1:0] = ag_req_buffer_tval2[`PA_WIDTH-1:0]; 

//for fence
assign lsu_rtu_ex1_buffer_vld    = ag_req_buffer_vld;

//vector
assign lsu_rtu_ex1_vstart_vld  = ag_pipe_dp_sel && ag_pipe_vls;
assign lsu_rtu_ex1_vstart[6:0] = first_no_mask_cnt[6:0];

//bkpt
assign lsu_rtu_ex1_halt_info[`TDT_HINFO_WIDTH-1:0] = ag_pipe_halt_info[`TDT_HINFO_WIDTH-1:0];

//fs/vs
assign lsu_rtu_ex1_fs_dirty = ag_pipe_func[10]
                              && !ag_pipe_func[0];

assign lsu_rtu_ex1_vs_dirty = ag_pipe_func[11]
                              && (ag_pipe_amo
                                     && !ag_pipe_func[15] //zvamo with wd=1
                                  || !ag_pipe_func[0]);

//-----------------------------------------------
// feed back to idu
//-----------------------------------------------
//id stall
assign lsu_idu_full = lsu_full_stall; 

//global stall,when not commit
assign lsu_idu_global_full = ag_req_buffer_vld
                             && vsplit_no_op;
//-----------------------------------------------
//  lsi iu control
//-----------------------------------------------
assign lsu_iu_ex1_lsi_sel = ag_pipe_inst_vld
                            && !ag_req_buffer_expt_ff
                            && !ag_stall
                            && (!ag_pipe_unalign
                                || ag_pipe_unalign_last)
                            && ag_pipe_inst_lsi;

assign lsu_iu_ex1_lsi_dp  = ag_pipe_dp_sel
                            && !ag_req_buffer_expt_ff
                            && ag_pipe_inst_lsi;

assign lsu_iu_ex1_lsi_src0[63:0]   = ag_pipe_src0_data[63:0];
assign lsu_iu_ex1_lsi_imm[63:0]    = {{56{ag_pipe_src1_imm_aft_mask[7]}},ag_pipe_src1_imm_aft_mask[7:0]};
assign lsu_iu_ex1_lsi_dst_reg[5:0] = ag_pipe_dst1_reg[5:0];

//for timing,add another adder for lsi
assign lsu_rtu_ex1_wb_dp         = lsu_iu_ex1_lsi_dp;
assign lsu_rtu_ex1_wb_vld        = lsu_iu_ex1_lsi_sel && !ag_pipe_expt_vld_ori;
assign lsu_rtu_ex1_dest_reg[5:0] = lsu_iu_ex1_lsi_dst_reg[5:0];
assign lsu_rtu_ex1_data[63:0]    = lsu_iu_ex1_lsi_src0[63:0] + lsu_iu_ex1_lsi_imm[63:0];

//-----------------------------------------------
// Output to DT interface
//-----------------------------------------------
//req info
assign ag_dtu_req                 = ag_pipe_inst_vld
                                    && !vsplit_no_inst 
                                    && !ag_req_buffer_expt_ff 
                                    && !ag_pipe_inst_dca; 
assign ag_dtu_req_gate            = ag_pipe_sel
                                    && !vsplit_no_inst 
                                    && !ag_req_buffer_expt_ff 
                                    && !ag_pipe_inst_dca; 
assign ag_dtu_addr_ready          = !vsplit_stall;
assign ag_dtu_data_vld            = ag_pipe_inst_vld
                                    && ag_pipe_inst_st
                                    && !ag_pipe_amo
                                    && !(ag_pipe_vls || ag_pipe_fls)
                                    && !ag_pipe_src2_depd;
assign ag_dtu_addr[`PA_WIDTH-1:0] = ag_pipe_addr[`PA_WIDTH-1:0];
assign ag_dtu_bytes_vld[15:0]     = ag_pipe_access_bytes_vld[15:0];
assign ag_dtu_data[63:0]          = ag_pipe_src2_data[63:0];

assign ag_dtu_halt_info[`TDT_HINFO_WIDTH-1:0] = ag_pipe_halt_info[`TDT_HINFO_WIDTH-1:0];

//lsu inst info
assign ag_dtu_st_type              = ag_pipe_inst_st && !ag_pipe_amo;
assign ag_dtu_amo_type             = 1'b0;
assign ag_dtu_mem_access_size[2:0] = ag_pipe_vls
                                     ? 3'b100
                                     : {1'b0,ag_pipe_size[1:0]};
assign ag_dtu_split_last           = ag_pipe_last_inst;
assign ag_dtu_data_chk_mask        = ag_pipe_vls 
                                     || ag_pipe_unalign && ag_pipe_inst_ld && !ag_pipe_unalign_last
                                     || ag_pipe_unalign_last && ag_pipe_inst_st;
                                     
//cmplt and pipe info
assign ag_dtu_pipe_down  = ag_req_buffer_vld
                           && !ag_self_stall
                           && !dc_ag_stall;

//-----------------------------------------------
// Output to others
//-----------------------------------------------
//----------lsu top----------
//for vector split
assign ag_xx_no_op = !vsplit_on;
//----------pmu----------
assign ag_inst_store = ag_pipe_cmplt_normal && ag_pipe_inst_st;
//----------debug info----------
assign ag_dbginfo[7:0] = {ag_req_buffer_src2_depd,ag_pipe_func[3:0],vsplit_no_op,unalign_cur_state,ag_req_buffer_vld};


// &ModuleEnd; @1246
endmodule


