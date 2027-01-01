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

// &Depend("cpu_cfig.h"); @23

// Compile-time configuration switches.  The committed defaults are the
// release configuration; experiment builds override them with the tool's
// preprocessor defines (Verilator -DRVV_...=1) instead of editing this file.
// `b.sh` and smart_run/logical/linux/build_tb.sh expose the four switches.
`ifndef RVV_MEM_VIA_LSU
`define RVV_MEM_VIA_LSU 1
`endif
`ifndef RVV_SCALAR_FP_UFMA
`define RVV_SCALAR_FP_UFMA 0
`endif
`ifndef RVV_VECTOR_FP_UFMA
`define RVV_VECTOR_FP_UFMA 0
`endif
`ifndef RVV_MISA_VECTOR
`define RVV_MISA_VECTOR 0
`endif

// &ModuleBeg; @25
module aq_core(
  biu_cp0_coreid,
  biu_cp0_me_int,
  biu_cp0_ms_int,
  biu_cp0_mt_int,
  biu_cp0_rvba,
  biu_cp0_se_int,
  biu_cp0_ss_int,
  biu_cp0_st_int,
  biu_ifu_arready,
  biu_ifu_rdata,
  biu_ifu_rid,
  biu_ifu_rlast,
  biu_ifu_rresp,
  biu_ifu_rvalid,
  biu_lsu_arready,
  biu_lsu_no_op,
  biu_lsu_rdata,
  biu_lsu_rid,
  biu_lsu_rlast,
  biu_lsu_rresp,
  biu_lsu_rvalid,
  biu_lsu_stb_awready,
  biu_lsu_stb_wready,
  biu_lsu_vb_awready,
  biu_lsu_vb_wready,
  biu_lsu_wb_err_addr,
  biu_lsu_wb_err_vld,
  cp0_biu_icg_en,
  cp0_biu_lpmd_b,
  cp0_dtu_addr,
  cp0_dtu_debug_info,
  cp0_dtu_icg_en,
  cp0_dtu_mexpt_vld,
  cp0_dtu_pcfifo_frz,
  cp0_dtu_rreg,
  cp0_dtu_satp,
  cp0_dtu_wdata,
  cp0_dtu_wreg,
  cp0_hpcp_icg_en,
  cp0_hpcp_index,
  cp0_hpcp_int_off_vld,
  cp0_hpcp_mcntwen,
  cp0_hpcp_pmdm,
  cp0_hpcp_pmds,
  cp0_hpcp_pmdu,
  cp0_hpcp_sync_stall_vld,
  cp0_hpcp_wdata,
  cp0_hpcp_wreg,
  cp0_mmu_addr,
  cp0_mmu_icg_en,
  cp0_mmu_lpmd_req,
  cp0_mmu_maee,
  cp0_mmu_mxr,
  cp0_mmu_ptw_en,
  cp0_mmu_satp_data,
  cp0_mmu_satp_wen,
  cp0_mmu_sum,
  cp0_mmu_tlb_all_inv,
  cp0_mmu_tlb_asid,
  cp0_mmu_tlb_asid_all_inv,
  cp0_mmu_tlb_va,
  cp0_mmu_tlb_va_all_inv,
  cp0_mmu_tlb_va_asid_inv,
  cp0_mmu_wdata,
  cp0_mmu_wreg,
  cp0_pmp_addr,
  cp0_pmp_icg_en,
  cp0_pmp_wdata,
  cp0_pmp_wreg,
  cp0_yy_clk_en,
  cp0_yy_priv_mode,
  cpurst_b,
  dtu_cp0_dcsr_mprven,
  dtu_cp0_dcsr_prv,
  dtu_cp0_rdata,
  dtu_cp0_wake_up,
  dtu_ifu_debug_inst,
  dtu_ifu_debug_inst_vld,
  dtu_ifu_halt_info0,
  dtu_ifu_halt_info1,
  dtu_ifu_halt_info_vld,
  dtu_ifu_halt_on_reset,
  dtu_lsu_addr_trig_en,
  dtu_lsu_data_trig_en,
  dtu_lsu_halt_info,
  dtu_lsu_halt_info_vld,
  dtu_rtu_async_halt_req,
  dtu_rtu_dpc,
  dtu_rtu_ebreak_action,
  dtu_rtu_int_mask,
  dtu_rtu_pending_tval,
  dtu_rtu_resume_req,
  dtu_rtu_step_en,
  dtu_rtu_sync_flush,
  dtu_rtu_sync_halt_req,
  forever_cpuclk,
  hpcp_cp0_data,
  hpcp_cp0_int_vld,
  hpcp_cp0_sce,
  hpcp_idu_cnt_en,
  hpcp_ifu_cnt_en,
  hpcp_iu_cnt_en,
  hpcp_lsu_cnt_en,
  hpcp_rtu_cnt_en,
  idu_dtu_debug_info,
  idu_hpcp_backend_stall,
  idu_hpcp_frontend_stall,
  idu_hpcp_inst_type,
  ifu_biu_araddr,
  ifu_biu_arburst,
  ifu_biu_arcache,
  ifu_biu_arid,
  ifu_biu_arlen,
  ifu_biu_arprot,
  ifu_biu_arsize,
  ifu_biu_arvalid,
  ifu_dtu_addr_vld0,
  ifu_dtu_addr_vld1,
  ifu_dtu_data_vld0,
  ifu_dtu_data_vld1,
  ifu_dtu_debug_info,
  ifu_dtu_exe_addr0,
  ifu_dtu_exe_addr1,
  ifu_dtu_exe_data0,
  ifu_dtu_exe_data1,
  ifu_hpcp_icache_access,
  ifu_hpcp_icache_miss,
  ifu_mmu_abort,
  ifu_mmu_va,
  ifu_mmu_va_vld,
  iu_dtu_debug_info,
  iu_hpcp_inst_bht_mispred,
  iu_hpcp_inst_condbr,
  iu_hpcp_jump_8m,
  lsu_biu_araddr,
  lsu_biu_arburst,
  lsu_biu_arcache,
  lsu_biu_arid,
  lsu_biu_arlen,
  lsu_biu_arprot,
  lsu_biu_arsize,
  lsu_biu_aruser,
  lsu_biu_arvalid,
  lsu_biu_stb_awaddr,
  lsu_biu_stb_awburst,
  lsu_biu_stb_awcache,
  lsu_biu_stb_awid,
  lsu_biu_stb_awlen,
  lsu_biu_stb_awprot,
  lsu_biu_stb_awsize,
  lsu_biu_stb_awuser,
  lsu_biu_stb_awvalid,
  lsu_biu_stb_wdata,
  lsu_biu_stb_wlast,
  lsu_biu_stb_wstrb,
  lsu_biu_stb_wvalid,
  lsu_biu_vb_awaddr,
  lsu_biu_vb_awburst,
  lsu_biu_vb_awcache,
  lsu_biu_vb_awid,
  lsu_biu_vb_awlen,
  lsu_biu_vb_awprot,
  lsu_biu_vb_awsize,
  lsu_biu_vb_awvalid,
  lsu_biu_vb_wdata,
  lsu_biu_vb_wlast,
  lsu_biu_vb_wstrb,
  lsu_biu_vb_wvalid,
  lsu_dtu_debug_info,
  lsu_dtu_halt_info,
  lsu_dtu_last_check,
  lsu_dtu_ldst_addr,
  lsu_dtu_ldst_addr_vld,
  lsu_dtu_ldst_bytes_vld,
  lsu_dtu_ldst_data,
  lsu_dtu_ldst_data_vld,
  lsu_dtu_ldst_type,
  lsu_dtu_mem_access_size,
  lsu_hpcp_cache_read_access,
  lsu_hpcp_cache_read_miss,
  lsu_hpcp_cache_write_access,
  lsu_hpcp_cache_write_miss,
  lsu_hpcp_inst_store,
  lsu_hpcp_unalign_inst,
  lsu_mmu_abort,
  lsu_mmu_bus_error,
  lsu_mmu_data,
  lsu_mmu_data_vld,
  lsu_mmu_priv_mode,
  lsu_mmu_st_inst,
  lsu_mmu_va,
  lsu_mmu_va_vld,
  mmu_cp0_cmplt,
  mmu_cp0_data,
  mmu_cp0_tlb_inv_done,
  mmu_ifu_access_fault,
  mmu_ifu_pa,
  mmu_ifu_pa_vld,
  mmu_ifu_prot,
  mmu_lsu_access_fault,
  mmu_lsu_buf,
  mmu_lsu_ca,
  mmu_lsu_data_req,
  mmu_lsu_data_req_addr,
  mmu_lsu_data_req_size,
  mmu_lsu_pa,
  mmu_lsu_pa_vld,
  mmu_lsu_page_fault,
  mmu_lsu_sec,
  mmu_lsu_sh,
  mmu_lsu_so,
  mmu_xx_mmu_en,
  mmu_yy_xx_no_op,
  pad_yy_icg_scan_en,
  pad_yy_scan_mode,
  pmp_cp0_data,
  rtu_cpu_no_retire,
  rtu_dtu_debug_info,
  rtu_dtu_dpc,
  rtu_dtu_halt_ack,
  rtu_dtu_pending_ack,
  rtu_dtu_retire_chgflw,
  rtu_dtu_retire_debug_expt_vld,
  rtu_dtu_retire_halt_info,
  rtu_dtu_retire_mret,
  rtu_dtu_retire_next_pc,
  rtu_dtu_retire_sret,
  rtu_dtu_retire_vld,
  rtu_dtu_tval,
  rtu_hpcp_int_vld,
  rtu_hpcp_retire_inst_vld,
  rtu_hpcp_retire_pc,
  rtu_mmu_bad_vpn,
  rtu_mmu_expt_vld,
  rtu_pad_halted,
  rtu_pad_retire,
  rtu_pad_retire_pc,
  rtu_yy_xx_dbgon,
  rtu_yy_xx_expt_int,
  rtu_yy_xx_expt_vec,
  rtu_yy_xx_expt_vld,
  sysio_cp0_apb_base,
  vidu_dtu_debug_info,
  vpu_dtu_dbg_info,
  rvv_mem_ready,
  rvv_mem_rdata,
  rvv_mem_rvalid,
  rvv_mem_addr,
  rvv_mem_req,
  rvv_mem_we,
  rvv_mem_wdata,
  rvv_mem_wstrb
);

// &Ports; @26
input   [2  :0]  biu_cp0_coreid;                  
input            biu_cp0_me_int;                  
input            biu_cp0_ms_int;                  
input            biu_cp0_mt_int;                  
input   [39 :0]  biu_cp0_rvba;                    
input            biu_cp0_se_int;                  
input            biu_cp0_ss_int;                  
input            biu_cp0_st_int;                  
input            biu_ifu_arready;                 
input   [127:0]  biu_ifu_rdata;                   
input            biu_ifu_rid;                     
input            biu_ifu_rlast;                   
input   [1  :0]  biu_ifu_rresp;                   
input            biu_ifu_rvalid;                  
input            biu_lsu_arready;                 
input            biu_lsu_no_op;                   
input   [127:0]  biu_lsu_rdata;                   
input   [3  :0]  biu_lsu_rid;                     
input            biu_lsu_rlast;                   
input   [1  :0]  biu_lsu_rresp;                   
input            biu_lsu_rvalid;                  
input            biu_lsu_stb_awready;             
input            biu_lsu_stb_wready;              
input            biu_lsu_vb_awready;              
input            biu_lsu_vb_wready;               
input   [39 :0]  biu_lsu_wb_err_addr;             
input            biu_lsu_wb_err_vld;              
input            cpurst_b;                        
input            dtu_cp0_dcsr_mprven;             
input   [1  :0]  dtu_cp0_dcsr_prv;                
input   [63 :0]  dtu_cp0_rdata;                   
input            dtu_cp0_wake_up;                 
input   [31 :0]  dtu_ifu_debug_inst;              
input            dtu_ifu_debug_inst_vld;          
input   [21 :0]  dtu_ifu_halt_info0;              
input   [21 :0]  dtu_ifu_halt_info1;              
input            dtu_ifu_halt_info_vld;           
input            dtu_ifu_halt_on_reset;           
input            dtu_lsu_addr_trig_en;            
input            dtu_lsu_data_trig_en;            
input   [21 :0]  dtu_lsu_halt_info;               
input            dtu_lsu_halt_info_vld;           
input            dtu_rtu_async_halt_req;          
input   [63 :0]  dtu_rtu_dpc;                     
input            dtu_rtu_ebreak_action;           
input            dtu_rtu_int_mask;                
input   [63 :0]  dtu_rtu_pending_tval;            
input            dtu_rtu_resume_req;              
input            dtu_rtu_step_en;                 
input            dtu_rtu_sync_flush;              
input            dtu_rtu_sync_halt_req;           
input            forever_cpuclk;                  
input   [63 :0]  hpcp_cp0_data;                   
input            hpcp_cp0_int_vld;                
input            hpcp_cp0_sce;                    
input            hpcp_idu_cnt_en;                 
input            hpcp_ifu_cnt_en;                 
input            hpcp_iu_cnt_en;                  
input            hpcp_lsu_cnt_en;                 
input            hpcp_rtu_cnt_en;                 
input            mmu_cp0_cmplt;                   
input   [63 :0]  mmu_cp0_data;                    
input            mmu_cp0_tlb_inv_done;            
input            mmu_ifu_access_fault;            
input   [27 :0]  mmu_ifu_pa;                      
input            mmu_ifu_pa_vld;                  
input   [4  :0]  mmu_ifu_prot;                    
input            mmu_lsu_access_fault;            
input            mmu_lsu_buf;                     
input            mmu_lsu_ca;                      
input            mmu_lsu_data_req;                
input   [39 :0]  mmu_lsu_data_req_addr;           
input            mmu_lsu_data_req_size;           
input   [27 :0]  mmu_lsu_pa;                      
input            mmu_lsu_pa_vld;                  
input            mmu_lsu_page_fault;              
input            mmu_lsu_sec;                     
input            mmu_lsu_sh;                      
input            mmu_lsu_so;                      
input            mmu_xx_mmu_en;                   
input            mmu_yy_xx_no_op;                 
input            pad_yy_icg_scan_en;              
input            pad_yy_scan_mode;                
input   [63 :0]  pmp_cp0_data;                    
input   [39 :0]  sysio_cp0_apb_base;              
output           cp0_biu_icg_en;                  
output  [1  :0]  cp0_biu_lpmd_b;                  
output  [11 :0]  cp0_dtu_addr;                    
output  [5  :0]  cp0_dtu_debug_info;              
output           cp0_dtu_icg_en;                  
output           cp0_dtu_mexpt_vld;               
output           cp0_dtu_pcfifo_frz;              
output           cp0_dtu_rreg;                    
output  [63 :0]  cp0_dtu_satp;                    
output  [63 :0]  cp0_dtu_wdata;                   
output           cp0_dtu_wreg;                    
output           cp0_hpcp_icg_en;                 
output  [11 :0]  cp0_hpcp_index;                  
output           cp0_hpcp_int_off_vld;            
output  [31 :0]  cp0_hpcp_mcntwen;                
output           cp0_hpcp_pmdm;                   
output           cp0_hpcp_pmds;                   
output           cp0_hpcp_pmdu;                   
output           cp0_hpcp_sync_stall_vld;         
output  [63 :0]  cp0_hpcp_wdata;                  
output           cp0_hpcp_wreg;                   
output  [11 :0]  cp0_mmu_addr;                    
output           cp0_mmu_icg_en;                  
output           cp0_mmu_lpmd_req;                
output           cp0_mmu_maee;                    
output           cp0_mmu_mxr;                     
output           cp0_mmu_ptw_en;                  
output  [63 :0]  cp0_mmu_satp_data;               
output           cp0_mmu_satp_wen;                
output           cp0_mmu_sum;                     
output           cp0_mmu_tlb_all_inv;             
output  [15 :0]  cp0_mmu_tlb_asid;                
output           cp0_mmu_tlb_asid_all_inv;        
output  [26 :0]  cp0_mmu_tlb_va;                  
output           cp0_mmu_tlb_va_all_inv;          
output           cp0_mmu_tlb_va_asid_inv;         
output  [63 :0]  cp0_mmu_wdata;                   
output           cp0_mmu_wreg;                    
output  [11 :0]  cp0_pmp_addr;                    
output           cp0_pmp_icg_en;                  
output  [63 :0]  cp0_pmp_wdata;                   
output           cp0_pmp_wreg;                    
output           cp0_yy_clk_en;                   
output  [1  :0]  cp0_yy_priv_mode;                
output  [14 :0]  idu_dtu_debug_info;              
output           idu_hpcp_backend_stall;          
output           idu_hpcp_frontend_stall;         
output  [6  :0]  idu_hpcp_inst_type;              
input            rvv_mem_ready;                  
input   [63 :0]  rvv_mem_rdata;                  
input            rvv_mem_rvalid;                 
output  [39 :0]  rvv_mem_addr;                   
output           rvv_mem_req;                    
output           rvv_mem_we;                     
output  [63 :0]  rvv_mem_wdata;                  
output  [7  :0]  rvv_mem_wstrb;                  
output  [39 :0]  ifu_biu_araddr;                  
output  [1  :0]  ifu_biu_arburst;                 
output  [3  :0]  ifu_biu_arcache;                 
output           ifu_biu_arid;                    
output  [1  :0]  ifu_biu_arlen;                   
output  [2  :0]  ifu_biu_arprot;                  
output  [2  :0]  ifu_biu_arsize;                  
output           ifu_biu_arvalid;                 
output           ifu_dtu_addr_vld0;               
output           ifu_dtu_addr_vld1;               
output           ifu_dtu_data_vld0;               
output           ifu_dtu_data_vld1;               
output  [20 :0]  ifu_dtu_debug_info;              
output  [39 :0]  ifu_dtu_exe_addr0;               
output  [39 :0]  ifu_dtu_exe_addr1;               
output  [31 :0]  ifu_dtu_exe_data0;               
output  [31 :0]  ifu_dtu_exe_data1;               
output           ifu_hpcp_icache_access;          
output           ifu_hpcp_icache_miss;            
output           ifu_mmu_abort;                   
output  [51 :0]  ifu_mmu_va;                      
output           ifu_mmu_va_vld;                  
output  [8  :0]  iu_dtu_debug_info;               
output           iu_hpcp_inst_bht_mispred;        
output           iu_hpcp_inst_condbr;             
output           iu_hpcp_jump_8m;                 
output  [39 :0]  lsu_biu_araddr;                  
output  [1  :0]  lsu_biu_arburst;                 
output  [3  :0]  lsu_biu_arcache;                 
output  [3  :0]  lsu_biu_arid;                    
output  [1  :0]  lsu_biu_arlen;                   
output  [2  :0]  lsu_biu_arprot;                  
output  [2  :0]  lsu_biu_arsize;                  
output           lsu_biu_aruser;                  
output           lsu_biu_arvalid;                 
output  [39 :0]  lsu_biu_stb_awaddr;              
output  [1  :0]  lsu_biu_stb_awburst;             
output  [3  :0]  lsu_biu_stb_awcache;             
output  [1  :0]  lsu_biu_stb_awid;                
output  [1  :0]  lsu_biu_stb_awlen;               
output  [2  :0]  lsu_biu_stb_awprot;              
output  [2  :0]  lsu_biu_stb_awsize;              
output           lsu_biu_stb_awuser;              
output           lsu_biu_stb_awvalid;             
output  [127:0]  lsu_biu_stb_wdata;               
output           lsu_biu_stb_wlast;               
output  [15 :0]  lsu_biu_stb_wstrb;               
output           lsu_biu_stb_wvalid;              
output  [39 :0]  lsu_biu_vb_awaddr;               
output  [1  :0]  lsu_biu_vb_awburst;              
output  [3  :0]  lsu_biu_vb_awcache;              
output  [3  :0]  lsu_biu_vb_awid;                 
output  [1  :0]  lsu_biu_vb_awlen;                
output  [2  :0]  lsu_biu_vb_awprot;               
output  [2  :0]  lsu_biu_vb_awsize;               
output           lsu_biu_vb_awvalid;              
output  [127:0]  lsu_biu_vb_wdata;                
output           lsu_biu_vb_wlast;                
output  [15 :0]  lsu_biu_vb_wstrb;                
output           lsu_biu_vb_wvalid;               
output  [93 :0]  lsu_dtu_debug_info;              
output  [21 :0]  lsu_dtu_halt_info;               
output           lsu_dtu_last_check;              
output  [39 :0]  lsu_dtu_ldst_addr;               
output           lsu_dtu_ldst_addr_vld;           
output  [15 :0]  lsu_dtu_ldst_bytes_vld;          
output  [63 :0]  lsu_dtu_ldst_data;               
output           lsu_dtu_ldst_data_vld;           
output  [1  :0]  lsu_dtu_ldst_type;               
output  [2  :0]  lsu_dtu_mem_access_size;         
output           lsu_hpcp_cache_read_access;      
output           lsu_hpcp_cache_read_miss;        
output           lsu_hpcp_cache_write_access;     
output           lsu_hpcp_cache_write_miss;       
output           lsu_hpcp_inst_store;             
output           lsu_hpcp_unalign_inst;           
output           lsu_mmu_abort;                   
output           lsu_mmu_bus_error;               
output  [63 :0]  lsu_mmu_data;                    
output           lsu_mmu_data_vld;                
output  [1  :0]  lsu_mmu_priv_mode;               
output           lsu_mmu_st_inst;                 
output  [51 :0]  lsu_mmu_va;                      
output           lsu_mmu_va_vld;                  
output           rtu_cpu_no_retire;               
output  [14 :0]  rtu_dtu_debug_info;              
output  [63 :0]  rtu_dtu_dpc;                     
output           rtu_dtu_halt_ack;                
output           rtu_dtu_pending_ack;             
output           rtu_dtu_retire_chgflw;           
output           rtu_dtu_retire_debug_expt_vld;   
output  [21 :0]  rtu_dtu_retire_halt_info;        
output           rtu_dtu_retire_mret;             
output  [39 :0]  rtu_dtu_retire_next_pc;          
output           rtu_dtu_retire_sret;             
output           rtu_dtu_retire_vld;              
output  [63 :0]  rtu_dtu_tval;                    
output           rtu_hpcp_int_vld;                
output           rtu_hpcp_retire_inst_vld;        
output  [39 :0]  rtu_hpcp_retire_pc;              
output  [26 :0]  rtu_mmu_bad_vpn;                 
output           rtu_mmu_expt_vld;                
output           rtu_pad_halted;                  
output           rtu_pad_retire;                  
output  [39 :0]  rtu_pad_retire_pc;               
output           rtu_yy_xx_dbgon;                 
output           rtu_yy_xx_expt_int;              
output  [4  :0]  rtu_yy_xx_expt_vec;              
output           rtu_yy_xx_expt_vld;              
output  [7  :0]  vidu_dtu_debug_info;             
output  [28 :0]  vpu_dtu_dbg_info;                

// &Regs; @27

// &Wires; @28
wire    [2  :0]  biu_cp0_coreid;                  
wire             biu_cp0_me_int;                  
wire             biu_cp0_ms_int;                  
wire             biu_cp0_mt_int;                  
wire    [39 :0]  biu_cp0_rvba;                    
wire             biu_cp0_se_int;                  
wire             biu_cp0_ss_int;                  
wire             biu_cp0_st_int;                  
wire             biu_ifu_arready;                 
wire    [127:0]  biu_ifu_rdata;                   
wire             biu_ifu_rid;                     
wire             biu_ifu_rlast;                   
wire    [1  :0]  biu_ifu_rresp;                   
wire             biu_ifu_rvalid;                  
wire             biu_lsu_arready;                 
wire             biu_lsu_no_op;                   
wire    [127:0]  biu_lsu_rdata;                   
wire    [3  :0]  biu_lsu_rid;                     
wire             biu_lsu_rlast;                   
wire    [1  :0]  biu_lsu_rresp;                   
wire             biu_lsu_rvalid;                  
wire             biu_lsu_stb_awready;             
wire             biu_lsu_stb_wready;              
wire             biu_lsu_vb_awready;              
wire             biu_lsu_vb_wready;               
wire    [39 :0]  biu_lsu_wb_err_addr;             
wire             biu_lsu_wb_err_vld;              
wire             cp0_biu_icg_en;                  
wire    [1  :0]  cp0_biu_lpmd_b;                  
wire    [11 :0]  cp0_dtu_addr;                    
wire    [5  :0]  cp0_dtu_debug_info;              
wire             cp0_dtu_icg_en;                  
wire             cp0_dtu_mexpt_vld;               
wire             cp0_dtu_pcfifo_frz;              
wire             cp0_dtu_rreg;                    
wire    [63 :0]  cp0_dtu_satp;                    
wire    [63 :0]  cp0_dtu_wdata;                   
wire             cp0_dtu_wreg;                    
wire             cp0_hpcp_icg_en;                 
wire    [11 :0]  cp0_hpcp_index;                  
wire             cp0_hpcp_int_off_vld;            
wire    [31 :0]  cp0_hpcp_mcntwen;                
wire             cp0_hpcp_pmdm;                   
wire             cp0_hpcp_pmds;                   
wire             cp0_hpcp_pmdu;                   
wire             cp0_hpcp_sync_stall_vld;         
wire    [63 :0]  cp0_hpcp_wdata;                  
wire             cp0_hpcp_wreg;                   
wire             cp0_idu_cskyee;                  
wire             cp0_idu_dis_fence_in_dbg;        
wire    [2  :0]  cp0_idu_frm;                     
wire    [1  :0]  cp0_idu_fs;                      
wire             cp0_idu_icg_en;                  
wire             cp0_idu_issue_stall;             
wire             cp0_idu_ucme;                    
wire             cp0_idu_vill;                    
wire             cp0_idu_vl_zero;                 
wire    [7  :0]  cp0_idu_vl;                      
wire             idu_rvv_issue;                   
wire    [31 :0]  idu_rvv_inst;                    
wire    [7  :0]  idu_rvv_vl;                      
wire             idu_rvv_vill;                    
wire    [2  :0]  idu_rvv_vsew;                    
wire    [2  :0]  idu_rvv_vlmul;                   
wire    [6  :0]  idu_rvv_vstart;                  
wire             idu_rvv_ready;                   
wire    [31:0]  rvv_idu_ex1_inst;                
wire    [63:0]  rvv_idu_ex1_pc;                    
wire    [4:0]   rvv_idu_vd;                      
wire    [4:0]   rvv_idu_vs1;                     
wire    [4:0]   rvv_idu_vs2;                     
wire    [63:0]  rvv_idu_rs1_data;                
wire             rvv_idu_rs1_is_x0;              
wire             rvv_issue_fire;                 
wire             rvv_vec_score_ok;               
wire             rvv_vec_score_busy;             
wire    [4:0]   rvv_vec_active_vd;               
wire    [2:0]   rvv_vec_active_lm;               
wire    [2  :0]  cp0_idu_vlmul;                   
wire    [1  :0]  cp0_idu_vs;                      
wire             cp0_idu_vsetvl_dis_stall;        
wire    [2  :0]  cp0_idu_vsew;                    
wire    [6  :0]  cp0_idu_vstart;                  
wire    [1  :0]  cp0_idu_vxrm;                    
wire             cp0_ifu_bht_en;                  
wire             cp0_ifu_bht_inv;                 
wire             cp0_ifu_btb_clr;                 
wire             cp0_ifu_btb_en;                  
wire             cp0_ifu_icache_en;               
wire    [63 :0]  cp0_ifu_icache_inv_addr;         
wire             cp0_ifu_icache_inv_req;          
wire    [1  :0]  cp0_ifu_icache_inv_type;         
wire             cp0_ifu_icache_pref_en;          
wire    [13 :0]  cp0_ifu_icache_read_index;       
wire             cp0_ifu_icache_read_req;         
wire             cp0_ifu_icache_read_tag;         
wire             cp0_ifu_icache_read_way;         
wire             cp0_ifu_icg_en;                  
wire             cp0_ifu_in_lpmd;                 
wire             cp0_ifu_iwpe;                    
wire             cp0_ifu_lpmd_req;                
wire             cp0_ifu_ras_en;                  
wire             cp0_ifu_rst_inv_done;            
wire             cp0_iu_icg_en;                   
wire    [1  :0]  cp0_lsu_amr;                     
wire             cp0_lsu_dcache_en;               
wire    [1  :0]  cp0_lsu_dcache_pref_dist;        
wire             cp0_lsu_dcache_pref_en;          
wire    [16 :0]  cp0_lsu_dcache_read_idx;         
wire             cp0_lsu_dcache_read_req;         
wire             cp0_lsu_dcache_read_type;        
wire    [1  :0]  cp0_lsu_dcache_read_way;         
wire             cp0_lsu_dcache_wa;               
wire             cp0_lsu_dcache_wb;               
wire             cp0_lsu_fence_req;               
wire    [63 :0]  cp0_lsu_icc_addr;                
wire    [1  :0]  cp0_lsu_icc_op;                  
wire             cp0_lsu_icc_req;                 
wire    [1  :0]  cp0_lsu_icc_type;                
wire             cp0_lsu_icg_en;                  
wire             cp0_lsu_mm;                      
wire    [1  :0]  cp0_lsu_mpp;                     
wire             cp0_lsu_mprv;                    
wire             cp0_lsu_sync_req;                
wire             cp0_lsu_we_en;                   
wire    [11 :0]  cp0_mmu_addr;                    
wire             cp0_mmu_icg_en;                  
wire             cp0_mmu_lpmd_req;                
wire             cp0_mmu_maee;                    
wire             cp0_mmu_mxr;                     
wire             cp0_mmu_ptw_en;                  
wire    [63 :0]  cp0_mmu_satp_data;               
wire             cp0_mmu_satp_wen;                
wire             cp0_mmu_sum;                     
wire             cp0_mmu_tlb_all_inv;             
wire    [15 :0]  cp0_mmu_tlb_asid;                
wire             cp0_mmu_tlb_asid_all_inv;        
wire    [26 :0]  cp0_mmu_tlb_va;                  
wire             cp0_mmu_tlb_va_all_inv;          
wire             cp0_mmu_tlb_va_asid_inv;         
wire    [63 :0]  cp0_mmu_wdata;                   
wire             cp0_mmu_wreg;                    
wire    [11 :0]  cp0_pmp_addr;                    
wire             cp0_pmp_icg_en;                  
wire    [63 :0]  cp0_pmp_wdata;                   
wire             cp0_pmp_wreg;                    
wire             cp0_rtu_ex1_chgflw;              
wire    [39 :0]  cp0_rtu_ex1_chgflw_pc;           
wire             cp0_rtu_ex1_cmplt;               
wire             cp0_rtu_ex1_cmplt_dp;            
wire    [39 :0]  cp0_rtu_ex1_expt_tval;           
wire    [4  :0]  cp0_rtu_ex1_expt_vec;            
wire             cp0_rtu_ex1_expt_vld;            
wire             cp0_rtu_ex1_flush;               
wire    [21 :0]  cp0_rtu_ex1_halt_info;           
wire             cp0_rtu_ex1_inst_dret;           
wire             cp0_rtu_ex1_inst_ebreak;         
wire             cp0_rtu_ex1_inst_len;            
wire             cp0_rtu_ex1_inst_mret;           
wire             cp0_rtu_ex1_inst_split;          
wire             cp0_rtu_ex1_inst_sret;           
wire             cp0_rtu_ex1_vs_dirty;            
wire             cp0_rtu_ex1_vs_dirty_dp;         
wire    [63 :0]  cp0_rtu_ex1_wb_data;             
wire             cp0_rtu_ex1_wb_dp;               
wire    [5  :0]  cp0_rtu_ex1_wb_preg;             
wire             cp0_rtu_ex1_wb_vld;              
wire             cp0_rtu_fence_idle;              
wire             cp0_rtu_icg_en;                  
wire             cp0_rtu_in_lpmd;                 
wire    [14 :0]  cp0_rtu_int_vld;                 
wire    [39 :0]  cp0_rtu_trap_pc;                 
wire             cp0_rtu_vstart_eq_0;             
wire             cp0_vpu_icg_en;                  
wire             cp0_vpu_xx_bf16;                 
wire             cp0_vpu_xx_dqnan;                
wire    [2  :0]  cp0_vpu_xx_rm;                   
wire    [39 :0]  cp0_xx_mrvbr;                    
wire             cp0_yy_clk_en;                   
wire    [1  :0]  cp0_yy_priv_mode;                
wire             cpurst_b;                        
wire    [63 :0]  da_xx_fwd_data;                  
wire    [5  :0]  da_xx_fwd_dst_reg;               
wire             da_xx_fwd_vld;                   
wire             dtu_cp0_dcsr_mprven;             
wire    [1  :0]  dtu_cp0_dcsr_prv;                
wire    [63 :0]  dtu_cp0_rdata;                   
wire             dtu_cp0_wake_up;                 
wire    [31 :0]  dtu_ifu_debug_inst;              
wire             dtu_ifu_debug_inst_vld;          
wire    [21 :0]  dtu_ifu_halt_info0;              
wire    [21 :0]  dtu_ifu_halt_info1;              
wire             dtu_ifu_halt_info_vld;           
wire             dtu_ifu_halt_on_reset;           
wire             dtu_lsu_addr_trig_en;            
wire             dtu_lsu_data_trig_en;            
wire    [21 :0]  dtu_lsu_halt_info;               
wire             dtu_lsu_halt_info_vld;           
wire             dtu_rtu_async_halt_req;          
wire    [63 :0]  dtu_rtu_dpc;                     
wire             dtu_rtu_ebreak_action;           
wire             dtu_rtu_int_mask;                
wire    [63 :0]  dtu_rtu_pending_tval;            
wire             dtu_rtu_resume_req;              
wire             dtu_rtu_step_en;                 
wire             dtu_rtu_sync_flush;              
wire             dtu_rtu_sync_halt_req;           
wire             forever_cpuclk;                  
wire    [63 :0]  hpcp_cp0_data;                   
wire             hpcp_cp0_int_vld;                
wire             hpcp_cp0_sce;                    
wire             hpcp_idu_cnt_en;                 
wire             hpcp_ifu_cnt_en;                 
wire             hpcp_iu_cnt_en;                  
wire             hpcp_lsu_cnt_en;                 
wire             hpcp_rtu_cnt_en;                 
wire             idu_alu_ex1_gateclk_sel;         
wire             idu_bju_ex1_gateclk_sel;         
wire             idu_cp0_ex1_dp_sel;              
wire    [5  :0]  idu_cp0_ex1_dst0_reg;            
wire             idu_cp0_ex1_expt_acc_error;      
wire             idu_cp0_ex1_expt_high;           
wire             idu_cp0_ex1_expt_illegal;        
wire             idu_cp0_ex1_expt_page_fault;     
wire    [19 :0]  idu_cp0_ex1_func;                
wire             idu_cp0_ex1_gateclk_sel;         
wire    [21 :0]  idu_cp0_ex1_halt_info;           
wire             idu_cp0_ex1_length;              
wire    [31 :0]  idu_cp0_ex1_opcode;              
wire             idu_cp0_ex1_sel;                 
wire             idu_cp0_ex1_split;               
wire    [63 :0]  idu_cp0_ex1_src0_data;           
wire    [63 :0]  idu_cp0_ex1_src1_data;           
wire    [14 :0]  idu_dtu_debug_info;              
wire             idu_hpcp_backend_stall;          
wire             idu_hpcp_frontend_stall;         
wire    [6  :0]  idu_hpcp_inst_type;              
wire             idu_ifu_id_stall;                
wire             idu_iu_ex1_alu_dp_sel;           
wire             idu_iu_ex1_alu_sel;              
wire    [1  :0]  idu_iu_ex1_bht_pred;             
wire             idu_iu_ex1_bju_br_sel;           
wire             idu_iu_ex1_bju_dp_sel;           
wire             idu_iu_ex1_bju_sel;              
wire             idu_iu_ex1_div_dp_sel;           
wire             idu_iu_ex1_div_sel;              
wire    [5  :0]  idu_iu_ex1_dst0_reg;             
wire    [19 :0]  idu_iu_ex1_func;                 
wire             idu_iu_ex1_inst_vld;             
wire             idu_iu_ex1_length;               
wire             idu_iu_ex1_mult_dp_sel;          
wire             idu_iu_ex1_mult_sel;             
wire             idu_iu_ex1_pipedown_vld;         
wire             idu_iu_ex1_split;                
wire    [63 :0]  idu_iu_ex1_src0_data;            
wire             idu_iu_ex1_src0_ready;           
wire    [5  :0]  idu_iu_ex1_src0_reg;             
wire    [63 :0]  idu_iu_ex1_src1_data;            
wire             idu_iu_ex1_src1_ready;           
wire    [5  :0]  idu_iu_ex1_src1_reg;             
wire    [63 :0]  idu_iu_ex1_src2_data;            
wire             idu_lsu_ex1_dp_sel;              
wire    [5  :0]  idu_lsu_ex1_dst0_reg;            
wire    [5  :0]  idu_lsu_ex1_dst1_reg;            
wire    [19 :0]  idu_lsu_ex1_func;                
wire             idu_lsu_ex1_gateclk_sel;         
wire    [21 :0]  idu_lsu_ex1_halt_info;           
wire             idu_lsu_ex1_length;              
wire             idu_lsu_ex1_sel;
wire             idu_rvv_lsu_owns_ex1;                 
wire             idu_lsu_ex1_split;               
wire    [63 :0]  idu_lsu_ex1_src0_data;           
wire    [63 :0]  idu_lsu_ex1_src1_data;           
wire    [63 :0]  idu_lsu_ex1_src2_data;           
wire             idu_lsu_ex1_src2_ready;          
wire    [5  :0]  idu_lsu_ex1_src2_reg;            
wire    [1  :0]  idu_lsu_ex1_vlmul;               
wire    [1  :0]  idu_lsu_ex1_vsew;                
wire             idu_vidu_ex1_fp_dp_sel;          
wire             idu_vidu_ex1_fp_gateclk_sel;     
wire             idu_vidu_ex1_fp_sel;             
wire    [179:0]  idu_vidu_ex1_inst_data;          
wire    [31 :0]  idu_vidu_ex1_raw_inst;           
wire             idu_vidu_ex1_vec_dp_sel;         
wire             idu_vidu_ex1_vec_gateclk_sel;    
wire             idu_vidu_ex1_vec_sel;            
wire    [39 :0]  ifu_biu_araddr;                  
wire    [1  :0]  ifu_biu_arburst;                 
wire    [3  :0]  ifu_biu_arcache;                 
wire             ifu_biu_arid;                    
wire    [1  :0]  ifu_biu_arlen;                   
wire    [2  :0]  ifu_biu_arprot;                  
wire    [2  :0]  ifu_biu_arsize;                  
wire             ifu_biu_arvalid;                 
wire             ifu_cp0_bht_inv_done;            
wire             ifu_cp0_icache_inv_done;         
wire    [127:0]  ifu_cp0_icache_read_data;        
wire             ifu_cp0_icache_read_data_vld;    
wire             ifu_cp0_rst_inv_req;             
wire             ifu_cp0_warm_up;                 
wire             ifu_dtu_addr_vld0;               
wire             ifu_dtu_addr_vld1;               
wire             ifu_dtu_data_vld0;               
wire             ifu_dtu_data_vld1;               
wire    [20 :0]  ifu_dtu_debug_info;              
wire    [39 :0]  ifu_dtu_exe_addr0;               
wire    [39 :0]  ifu_dtu_exe_addr1;               
wire    [31 :0]  ifu_dtu_exe_data0;               
wire    [31 :0]  ifu_dtu_exe_data1;               
wire             ifu_hpcp_icache_access;          
wire             ifu_hpcp_icache_miss;            
wire    [1  :0]  ifu_idu_id_bht_pred;             
wire             ifu_idu_id_expt_acc_error;       
wire             ifu_idu_id_expt_high;            
wire             ifu_idu_id_expt_page_fault;      
wire    [21 :0]  ifu_idu_id_halt_info;            
wire    [31 :0]  ifu_idu_id_inst;                 
wire             ifu_idu_id_inst_vld;             
wire             ifu_idu_warm_up;                 
wire    [39 :0]  ifu_iu_chgflw_pc;                
wire             ifu_iu_chgflw_vld;               
wire    [39 :0]  ifu_iu_ex1_pc_pred;              
wire             ifu_iu_reset_vld;                
wire             ifu_iu_warm_up;                  
wire             ifu_lsu_warm_up;                 
wire             ifu_mmu_abort;                   
wire    [51 :0]  ifu_mmu_va;                      
wire             ifu_mmu_va_vld;                  
wire             ifu_rtu_reset_halt_req;          
wire             ifu_rtu_warm_up;                 
wire             ifu_vidu_warm_up;                
wire             ifu_vpu_warm_up;                 
wire             ifu_yy_xx_no_op;                 
wire    [39 :0]  iu_cp0_ex1_cur_pc;               
wire    [8  :0]  iu_dtu_debug_info;               
wire             iu_hpcp_inst_bht_mispred;        
wire             iu_hpcp_inst_condbr;             
wire             iu_hpcp_jump_8m;                 
wire             iu_idu_bju_full;                 
wire             iu_idu_bju_global_full;          
wire             iu_idu_div_full;                 
wire             iu_idu_mult_full;                
wire             iu_idu_mult_issue_stall;         
wire    [39 :0]  iu_ifu_bht_cur_pc;               
wire             iu_ifu_bht_mispred;              
wire             iu_ifu_bht_mispred_gate;         
wire    [1  :0]  iu_ifu_bht_pred;                 
wire             iu_ifu_bht_taken;                
wire             iu_ifu_br_vld;                   
wire             iu_ifu_br_vld_gate;              
wire             iu_ifu_link_vld;                 
wire             iu_ifu_link_vld_gate;            
wire             iu_ifu_pc_mispred;               
wire             iu_ifu_pc_mispred_gate;          
wire             iu_ifu_ret_vld;                  
wire             iu_ifu_ret_vld_gate;             
wire    [63 :0]  iu_ifu_tar_pc;                   
wire             iu_ifu_tar_pc_vld;               
wire             iu_ifu_tar_pc_vld_gate;          
wire    [15 :0]  iu_lsu_ex1_cur_pc;               
wire             iu_rtu_depd_lsu_chgflow_vld;     
wire    [39 :0]  iu_rtu_depd_lsu_next_pc;         
wire    [63 :0]  iu_rtu_div_data;                 
wire    [5  :0]  iu_rtu_div_preg;                 
wire             iu_rtu_div_wb_dp;                
wire             iu_rtu_div_wb_vld;               
wire             iu_rtu_ex1_alu_cmplt;            
wire             iu_rtu_ex1_alu_cmplt_dp;         
wire    [63 :0]  iu_rtu_ex1_alu_data;             
wire             iu_rtu_ex1_alu_inst_len;         
wire             iu_rtu_ex1_alu_inst_split;       
wire    [5  :0]  iu_rtu_ex1_alu_preg;             
wire             iu_rtu_ex1_alu_wb_dp;            
wire             iu_rtu_ex1_alu_wb_vld;           
wire             iu_rtu_ex1_bju_cmplt;            
wire             iu_rtu_ex1_bju_cmplt_dp;         
wire    [63 :0]  iu_rtu_ex1_bju_data;             
wire             iu_rtu_ex1_bju_inst_len;         
wire    [5  :0]  iu_rtu_ex1_bju_preg;             
wire             iu_rtu_ex1_bju_wb_dp;            
wire             iu_rtu_ex1_bju_wb_vld;           
wire             iu_rtu_ex1_branch_inst;          
wire    [39 :0]  iu_rtu_ex1_cur_pc;               
wire             iu_rtu_ex1_div_cmplt;            
wire             iu_rtu_ex1_div_cmplt_dp;         
wire             iu_rtu_ex1_mul_cmplt;            
wire             iu_rtu_ex1_mul_cmplt_dp;         
wire    [39 :0]  iu_rtu_ex1_next_pc;              
wire             iu_rtu_ex2_bju_ras_mispred;      
wire    [63 :0]  iu_rtu_ex3_mul_data;             
wire    [5  :0]  iu_rtu_ex3_mul_preg;             
wire             iu_rtu_ex3_mul_wb_vld;           
wire             iu_xx_no_op;                     
wire             iu_yy_xx_cancel;                 
wire    [39 :0]  lsu_biu_araddr;                  
wire    [1  :0]  lsu_biu_arburst;                 
wire    [3  :0]  lsu_biu_arcache;                 
wire    [3  :0]  lsu_biu_arid;                    
wire    [1  :0]  lsu_biu_arlen;                   
wire    [2  :0]  lsu_biu_arprot;                  
wire    [2  :0]  lsu_biu_arsize;                  
wire             lsu_biu_aruser;                  
wire             lsu_biu_arvalid;                 
wire    [39 :0]  lsu_biu_stb_awaddr;              
wire    [1  :0]  lsu_biu_stb_awburst;             
wire    [3  :0]  lsu_biu_stb_awcache;             
wire    [1  :0]  lsu_biu_stb_awid;                
wire    [1  :0]  lsu_biu_stb_awlen;               
wire    [2  :0]  lsu_biu_stb_awprot;              
wire    [2  :0]  lsu_biu_stb_awsize;              
wire             lsu_biu_stb_awuser;              
wire             lsu_biu_stb_awvalid;             
wire    [127:0]  lsu_biu_stb_wdata;               
wire             lsu_biu_stb_wlast;               
wire    [15 :0]  lsu_biu_stb_wstrb;               
wire             lsu_biu_stb_wvalid;              
wire    [39 :0]  lsu_biu_vb_awaddr;               
wire    [1  :0]  lsu_biu_vb_awburst;              
wire    [3  :0]  lsu_biu_vb_awcache;              
wire    [3  :0]  lsu_biu_vb_awid;                 
wire    [1  :0]  lsu_biu_vb_awlen;                
wire    [2  :0]  lsu_biu_vb_awprot;               
wire    [2  :0]  lsu_biu_vb_awsize;               
wire             lsu_biu_vb_awvalid;              
wire    [127:0]  lsu_biu_vb_wdata;                
wire             lsu_biu_vb_wlast;                
wire    [15 :0]  lsu_biu_vb_wstrb;                
wire             lsu_biu_vb_wvalid;               
wire    [127:0]  lsu_cp0_dcache_read_data;        
wire             lsu_cp0_dcache_read_data_vld;    
wire             lsu_cp0_fence_ack;               
wire             lsu_cp0_icc_done;                
wire             lsu_cp0_sync_ack;                
wire    [93 :0]  lsu_dtu_debug_info;              
wire    [21 :0]  lsu_dtu_halt_info;               
wire             lsu_dtu_last_check;              
wire    [39 :0]  lsu_dtu_ldst_addr;               
wire             lsu_dtu_ldst_addr_vld;           
wire    [15 :0]  lsu_dtu_ldst_bytes_vld;          
wire    [63 :0]  lsu_dtu_ldst_data;               
wire             lsu_dtu_ldst_data_vld;           
wire    [1  :0]  lsu_dtu_ldst_type;               
wire    [2  :0]  lsu_dtu_mem_access_size;         
wire             lsu_hpcp_cache_read_access;      
wire             lsu_hpcp_cache_read_miss;        
wire             lsu_hpcp_cache_write_access;     
wire             lsu_hpcp_cache_write_miss;       
wire             lsu_hpcp_inst_store;             
wire             lsu_hpcp_unalign_inst;           
wire             lsu_idu_full;                    
wire             lsu_idu_full_lsu;                // the LSU's own answer
// LOCAL EXPERIMENT: the vector sequencer is a second client of the same slot.
// It generates every beat of one access and cannot start a second one until the
// walk is done, but the IDU's accept (idu_lsu_ex1_sel, aq_idu_id_ctrl.v:650) is
// a one-cycle strobe qualified by lsu_idu_full -- and the LSU is empty at that
// moment because the walk has nothing to do with the slot.  Measured: the second
// consecutive vle32.v was selected for exactly one cycle while the first walk
// was still running, the sequencer's req (which includes !busy) was therefore
// false in that cycle, and no later cycle ever presented the access again.  Its
// v9 kept the value it had.  A vector access must not be accepted while the
// sequencer still owes beats, so the sequencer's busy stalls the slot the same
// way occupancy does.
// M4 (2e3): a vector access may not be accepted into the LSU while a
// previous vector arithmetic write is still in flight (the scoreboard is
// busy): rvv_lsu_seq_req is gated by rvv_vec_score_ok, so the one-cycle
// EX1 accept strobe would be consumed with no sequencer capture and the
// access silently dropped.  With the IDU frozen during the previous walk
// (rvv_lsu_freeze) the old accidental overlap that hid this is gone: the
// access arrives in EX1 with score_ok low and no walk busy to hold the
// slot.  Hold the vector-memory slot in EX1 until the scoreboard clears;
// scalar accesses and vector arithmetic are untouched.
assign lsu_idu_full = lsu_idu_full_lsu
                      | (rvv_mem_via_lsu & (rvv_lsu_seq_busy | rvv_lsu_seq_pend))
                      | (rvv_mem_via_lsu & idu_rvv_lsu_owns_ex1
                         && rvv_mem_inst && !rvv_vec_score_ok);
wire             lsu_idu_global_full;             
wire             rvv_arith_freeze;
wire    [63 :0]  lsu_iu_ex2_data;                 
wire             lsu_iu_ex2_data_vld;             
wire    [4  :0]  lsu_iu_ex2_dest_reg;             
wire             lsu_mmu_abort;                   
wire             lsu_mmu_bus_error;               
wire    [63 :0]  lsu_mmu_data;                    
wire             lsu_mmu_data_vld;                
wire    [1  :0]  lsu_mmu_priv_mode;               
wire             lsu_mmu_st_inst;                 
wire    [51 :0]  lsu_mmu_va;                      
wire             lsu_mmu_va_vld;                  
wire             lsu_rtu_async_expt_vld;          
wire             lsu_rtu_async_ld_inst;           
wire    [39 :0]  lsu_rtu_async_tval;              
wire             lsu_rtu_ex1_buffer_vld;          
wire             lsu_rtu_ex1_cmplt;               
wire             lsu_rtu_ex1_cmplt_dp;            
wire             lsu_rtu_ex1_cmplt_for_pcgen;     
wire    [63 :0]  lsu_rtu_ex1_data;                
wire    [5  :0]  lsu_rtu_ex1_dest_reg;            
wire    [39 :0]  lsu_rtu_ex1_expt_tval;           
wire    [4  :0]  lsu_rtu_ex1_expt_vec;            
wire             lsu_rtu_ex1_expt_vld;            
wire             lsu_rtu_ex1_fs_dirty;            
wire    [21 :0]  lsu_rtu_ex1_halt_info;           
wire             lsu_rtu_ex1_inst_len;            
wire             lsu_rtu_ex1_inst_split;          
wire             lsu_rtu_ex1_tval2_vld;           
wire             lsu_rtu_ex1_vs_dirty;            
wire    [6  :0]  lsu_rtu_ex1_vstart;              
wire             lsu_rtu_ex1_vstart_vld;          
wire             lsu_rtu_ex1_wb_dp;               
wire             lsu_rtu_ex1_wb_vld;              
wire    [63 :0]  lsu_rtu_ex2_data;                
wire             lsu_rtu_ex2_data_vld;            
wire    [5  :0]  lsu_rtu_ex2_dest_reg;            
wire    [39 :0]  lsu_rtu_ex2_tval2;               
wire             lsu_rtu_no_op;                   
wire    [63 :0]  lsu_rtu_wb_data;                 
wire    [5  :0]  lsu_rtu_wb_dest_reg;             
wire             lsu_rtu_wb_vld;                  
wire    [7  :0]  lsu_vlsu_bytes_vld;              
wire    [63 :0]  lsu_vlsu_data;                   
wire             lsu_vlsu_data_grant;             
wire    [10 :0]  lsu_vlsu_data_tag;               
wire             lsu_vlsu_data_vld;               
wire             lsu_vlsu_dc_create_vld;          
wire             lsu_vlsu_dc_fld_req;             
wire             lsu_vlsu_dc_fof;                 
wire    [1  :0]  lsu_vlsu_dc_sew;                 
wire    [9  :0]  lsu_vlsu_dc_split_cnt;           
wire             lsu_vlsu_dc_stall;               
wire    [4  :0]  lsu_vlsu_dest_reg;               
wire             lsu_vlsu_expt_vld;               
wire    [10 :0]  lsu_vlsu_expt_tag;               
wire             lsu_rvv_expt_vld;                
wire             lsu_fp_squash;                  
wire    [39 :0]  lsu_vlsu_expt_tval;              
wire    [4  :0]  lsu_vlsu_expt_vec;               
wire    [19 :0]  lsu_vlsu_func;                   
wire    [1  :0]  lsu_vlsu_sew;                    
wire             lsu_vlsu_split_last;             
wire             lsu_vlsu_st_expt;                
wire    [3  :0]  lsu_vlsu_st_offset;              
wire    [1  :0]  lsu_vlsu_st_sew;                 
wire    [1  :0]  lsu_vlsu_st_size;                
wire             rvv_seq_beat_req;                 
wire             rvv_seq_beat_store;               
wire    [10 :0]  rvv_seq_beat_tag;
wire    [10 :0]  rvv_seq_stage_tag;
wire             rvv_seq_beat_create;
wire             rvv_seq_data_taken;               
wire             rvv_seq_st_accepted;              
wire             rvv_seq_stage_busy;               
wire             lsu_vlsu_vl_update;              
wire    [6  :0]  lsu_vlsu_vl_upval;               
wire             mmu_cp0_cmplt;                   
wire    [63 :0]  mmu_cp0_data;                    
wire             mmu_cp0_tlb_inv_done;            
wire             mmu_ifu_access_fault;            
wire    [27 :0]  mmu_ifu_pa;                      
wire             mmu_ifu_pa_vld;                  
wire    [4  :0]  mmu_ifu_prot;                    
wire             mmu_lsu_access_fault;            
wire             mmu_lsu_buf;                     
wire             mmu_lsu_ca;                      
wire             mmu_lsu_data_req;                
wire    [39 :0]  mmu_lsu_data_req_addr;           
wire             mmu_lsu_data_req_size;           
wire    [27 :0]  mmu_lsu_pa;                      
wire             mmu_lsu_pa_vld;                  
wire             mmu_lsu_page_fault;              
wire             mmu_lsu_sec;                     
wire             mmu_lsu_sh;                      
wire             mmu_lsu_so;                      
wire             mmu_xx_mmu_en;                   
wire             mmu_yy_xx_no_op;                 
wire             pad_yy_icg_scan_en;              
wire    [63 :0]  pmp_cp0_data;                    
wire    [63 :0]  rtu_cp0_epc;                     
wire             rtu_cp0_exit_debug;              
wire    [4  :0]  rtu_cp0_fflags;                  
wire             rtu_cp0_fflags_updt;             
wire             rtu_cp0_fs_dirty_updt;           
wire             rtu_cp0_fs_dirty_updt_dp;        
wire    [63 :0]  rtu_cp0_tval;                    
wire    [7  :0]  rtu_cp0_vl;                      
wire             rtu_cp0_vl_vld;                  
wire             rtu_cp0_vs_dirty_updt;           
wire             rtu_cp0_vs_dirty_updt_dp;        
wire    [6  :0]  rtu_cp0_vstart;                  
wire             rtu_cp0_vstart_vld;              
wire             rtu_cp0_vxsat;                   
wire             rtu_cp0_vxsat_vld;               
wire             rtu_cpu_no_retire;               
wire    [14 :0]  rtu_dtu_debug_info;              
wire    [63 :0]  rtu_dtu_dpc;                     
wire             rtu_dtu_halt_ack;                
wire             rtu_dtu_pending_ack;             
wire             rtu_dtu_retire_chgflw;           
wire             rtu_dtu_retire_debug_expt_vld;   
wire    [21 :0]  rtu_dtu_retire_halt_info;        
wire             rtu_dtu_retire_mret;             
wire    [39 :0]  rtu_dtu_retire_next_pc;          
wire             rtu_dtu_retire_sret;             
wire             rtu_dtu_retire_vld;              
wire    [63 :0]  rtu_dtu_tval;                    
wire             rtu_hpcp_int_vld;                
wire             rtu_hpcp_retire_inst_vld;        
wire    [39 :0]  rtu_hpcp_retire_pc;              
wire             rtu_idu_commit;                  
wire             rtu_idu_commit_for_bju;          
wire             rtu_idu_flush_fe;                
wire             rtu_idu_flush_stall;             
wire             rtu_idu_flush_wbt;               
wire    [63 :0]  rtu_idu_fwd0_data;               
wire    [5  :0]  rtu_idu_fwd0_reg;                
wire             rtu_idu_fwd0_vld;                
wire    [63 :0]  rtu_idu_fwd1_data;               
wire    [5  :0]  rtu_idu_fwd1_reg;                
wire             rtu_idu_fwd1_vld;                
wire    [63 :0]  rtu_idu_fwd2_data;               
wire    [5  :0]  rtu_idu_fwd2_reg;                
wire             rtu_idu_fwd2_vld;                
wire             rtu_idu_pipeline_empty;          
wire    [63 :0]  rtu_idu_wb0_data;                
wire    [5  :0]  rtu_idu_wb0_reg;                 
wire             rtu_idu_wb0_vld;                 
wire    [63 :0]  rtu_idu_wb1_data;                
wire    [5  :0]  rtu_idu_wb1_reg;                 
wire             rtu_idu_wb1_vld;                 
wire    [39 :0]  rtu_ifu_chgflw_pc;               
wire             rtu_ifu_chgflw_vld;              
wire             rtu_ifu_dbg_mask;                
wire             rtu_ifu_flush_fe;                
wire             rtu_iu_div_wb_grant;             
wire             rtu_iu_ex1_cmplt;                
wire             rtu_iu_ex1_cmplt_dp;             
wire             rtu_iu_ex1_inst_len;             
wire             rtu_iu_ex1_inst_split;           
wire    [39 :0]  rtu_iu_ex2_cur_pc;               
wire    [39 :0]  rtu_iu_ex2_next_pc;              
wire             rtu_iu_mul_wb_grant;             
wire             rtu_lsu_async_expt_ack;          
wire             rtu_lsu_expt_ack;                
wire             rtu_lsu_expt_exit;               
wire    [26 :0]  rtu_mmu_bad_vpn;                 
wire             rtu_mmu_expt_vld;                
wire             rtu_pad_halted;                  
wire             rtu_pad_retire;                  
wire    [39 :0]  rtu_pad_retire_pc;               
wire             rtu_vidu_flush_wbt;              
wire             rtu_vpu_gpr_wb_grnt;             
wire             rtu_yy_xx_async_flush;           
wire             rtu_yy_xx_dbgon;                 
wire             rtu_yy_xx_expt_int;              
wire    [4  :0]  rtu_yy_xx_expt_vec;              
wire             rtu_yy_xx_expt_vld;              
wire             rtu_yy_xx_flush;                 
wire             rtu_yy_xx_flush_fe;              
wire    [39 :0]  sysio_cp0_apb_base;              
wire             vidu_cp0_vid_fof_vld;            
wire    [7  :0]  vidu_dtu_debug_info;             
// F2 (2dr): the dispatching FP store's operand presentation (vld/data/
// reg/rdy), exported by the vidu for F3's scalar FP LSU adapter
// (aq_fp_lsu_adapter.v).  Unconsumed until F3 lands; measured live by
// the transient +DBGF2 probe build (r2b_beat_delivery.md, step 2dr).
wire    [63 :0]  vidu_fp_st_operand_data;         
wire    [4  :0]  vidu_fp_st_operand_reg;          
wire             vidu_fp_st_operand_rdy;          
wire             vidu_fp_st_operand_vld;          
// F3 (2ds): the scalar FP LSU adapter's LSU-facing presentation -- the
// operand captured at the pipedown, held in dispatch order for the DC's
// fls capture.  F4 (2dt) wires the DC to these; until then they dangle
// and the legacy vpu_vlsu path keeps serving the stores.
wire             fp_lsu_data_vld;
wire    [63 :0]  fp_lsu_wdata;
wire    [4  :0]  fp_lsu_src2_reg;
// F4 (2dt): the DC's fp-capture grant back to the adapter, and the
// switch-gated vld into the LSU (the assign and the measured
// off-build story live at the adapter instance below).
wire             lsu_fp_data_grant;
wire             fp_lsu_data_vld_gated;
wire             fp_lsu_adapter_full;
wire             vidu_idu_fp_full;                
wire             vidu_idu_vec_full;               
wire             vidu_rtu_no_op;                  
wire             vidu_vpu_vid_fp_inst_dp_vld;     
wire    [5  :0]  vidu_vpu_vid_fp_inst_dst_reg;    
wire             vidu_vpu_vid_fp_inst_dst_vld;    
wire             vidu_vpu_vid_fp_inst_dste_vld;   
wire    [4  :0]  vidu_vpu_vid_fp_inst_dstf_reg;   
wire             vidu_vpu_vid_fp_inst_dstf_vld;   
wire    [9  :0]  vidu_vpu_vid_fp_inst_eu;         
wire    [19 :0]  vidu_vpu_vid_fp_inst_func;       
wire             vidu_vpu_vid_fp_inst_gateclk_vld; 
wire    [63 :0]  vidu_vpu_vid_fp_inst_src1_data;  
wire    [63 :0]  vidu_vpu_vid_fp_inst_srcf0_data; 
wire    [63 :0]  vidu_vpu_vid_fp_inst_srcf1_data; 
wire    [63 :0]  vidu_vpu_vid_fp_inst_srcf2_data; 
wire             vidu_vpu_vid_fp_inst_srcf2_rdy;  
wire             vidu_vpu_vid_fp_inst_srcf2_vld;  
wire             vidu_vpu_vid_fp_inst_vld;        
wire             vlsu_buf_stall;                  
wire             vlsu_buf_stall_vpu;              
wire    [63 :0]  vlsu_dtu_data;                   
wire             vlsu_dtu_data_vld;               
wire             vlsu_dtu_data_vld_gate;          
wire    [3  :0]  vlsu_lsu_data_shift;             
wire             vlsu_lsu_data_vld;               
wire    [63 :0]  vlsu_lsu_fwd_data;               
wire    [4  :0]  vlsu_lsu_fwd_dest_reg;           
wire             vlsu_lsu_fwd_vld;                
wire             vlsu_lsu_src2_depd;              
wire    [4  :0]  vlsu_lsu_src2_reg;               
wire    [1  :0]  vlsu_lsu_vsew;                   
wire             vlsu_elem_mode;
wire    [63 :0]  vlsu_elem_offset;
wire    [63 :0]  vlsu_lsu_wdata;                  
wire    [7  :0]  vlsu_rtu_vl_updt_data;           
wire             vlsu_rtu_vl_updt_vld;            
wire             vlsu_xx_no_op;                   
wire    [28 :0]  vpu_dtu_dbg_info;                
wire             vpu_rtu_ex1_cmplt;               
wire             vpu_rtu_ex1_cmplt_dp;            
wire    [39:0]   vpu_rtu_ex1_expt_tval;           
wire    [4 :0]   vpu_rtu_ex1_expt_vec;            
wire             vpu_rtu_ex1_expt_vld;            
wire    [39:0]   rvv_rtu_expt_tval;               
wire    [4 :0]   rvv_rtu_expt_vec;                
wire             rvv_rtu_expt_vld;                
wire             vpu_rtu_ex1_fp_dirty;            
wire             vpu_rtu_ex1_vec_dirty;           
wire    [5  :0]  vpu_rtu_fflag;                   
wire             vpu_rtu_fflag_vld;               
wire    [63 :0]  vpu_rtu_gpr_wb_data;             
wire    [5  :0]  vpu_rtu_gpr_wb_index;            
wire             vpu_rtu_gpr_wb_req;              
wire             vpu_rtu_no_op;                   
wire             legacy_fp_cmplt;                 
wire             legacy_fp_cmplt_dp;              
wire             legacy_fp_fp_dirty;              
wire             legacy_fp_vec_dirty;             
wire    [5 :0]   legacy_fp_fflag;                 
wire             legacy_fp_fflag_vld;             
wire    [63:0]   legacy_fp_gpr_wb_data;           
wire    [5 :0]   legacy_fp_gpr_wb_index;          
wire             legacy_fp_gpr_wb_req;            
wire             legacy_fp_no_op;                 
wire             rvv_rtu_cmplt;                   
wire             rvv_rtu_cmplt_dp;                
wire             rvv_rtu_fp_dirty;                
wire             rvv_rtu_vec_dirty;               
wire    [5 :0]   rvv_rtu_fflag;                   
wire             rvv_rtu_fflag_vld;               
// Vector-FP engine-completion fflags sideband from the P2g front end.
// Constant zero in P1 (p2g_top drives it 0); P2 drives it from the engine.
wire    [5 :0]   p2g_rtu_fflag;
wire             p2g_rtu_fflag_vld;
wire    [63:0]   rvv_rtu_gpr_wb_data;             
wire    [5 :0]   rvv_rtu_gpr_wb_index;            
wire             rvv_rtu_gpr_wb_req;              
wire             rvv_rtu_no_op;                   
wire    [63 :0]  vpu_vidu_fp_fwd_data;            
wire    [63 :0]  vidu_vec_fprd_data;
wire             vidu_vec_fp_wb_hazard;
wire    [4  :0]  vidu_dp_gpr_fp_src0_reg;
wire    [4  :0]  vidu_dp_gpr_fp_src1_reg;
wire    [4  :0]  vidu_dp_gpr_fp_src2_reg;
wire    [63 :0]  vidu_gpr_fp_dp_src0_data;
wire    [63 :0]  vidu_gpr_fp_dp_src1_data;
wire    [63 :0]  vidu_gpr_fp_dp_src2_data;
// A6 unified RF: vector engine/memory share one 4-bank port; scalar FPR
// access goes through the VIDU back-end on its own compatible port set.
wire    [3 :0]   rvv_rf_rd_en;
wire    [23:0]   rvv_rf_rd_row;
wire    [255:0]  rvv_rf_rd_data;
wire    [3 :0]   rvv_rf_we;
wire    [23:0]   rvv_rf_wr_row;
wire    [255:0]  rvv_rf_wr_data;
wire    [4  :0]  vpu_vidu_fp_fwd_reg;             
wire             vpu_vidu_fp_fwd_vld;             
wire    [63 :0]  vpu_vidu_fp_wb_data;             
wire    [4  :0]  vpu_vidu_fp_wb_reg;              
wire             vpu_vidu_fp_wb_vld;              
wire             vpu_vidu_vex1_fp_stall;          
wire    [4  :0]  vpu_vidu_wbt_fp_wb0_reg;         
wire             vpu_vidu_wbt_fp_wb0_vld;         
wire    [4  :0]  vpu_vidu_wbt_fp_wb1_reg;         
wire             vpu_vidu_wbt_fp_wb1_vld;
// F5 (2du): the VPU's presentation, renamed raw at the instance, and the
// FLD-response presenter's outputs, merged at x_aq_fp_ld_wb_arb
wire    [63 :0]  legacy_fp_fwd_data;
wire    [4  :0]  legacy_fp_fwd_reg;
wire             legacy_fp_fwd_vld;
wire    [63 :0]  legacy_fp_wb_data;
wire    [4  :0]  legacy_fp_wb_reg;
wire             legacy_fp_wb_vld;
wire             legacy_fp_vex1_stall;
wire    [4  :0]  legacy_fp_wb1_reg;
wire             legacy_fp_wb1_vld;
wire    [63 :0]  fp_ld_arb_fwd_data;
wire    [4  :0]  fp_ld_arb_fwd_reg;
wire             fp_ld_arb_fwd_vld;
wire    [63 :0]  fp_ld_arb_wb_data;
wire    [4  :0]  fp_ld_arb_wb_reg;
wire             fp_ld_arb_wb_vld;
wire             fp_ld_arb_hold_busy;         


// &Force("input", "pad_yy_scan_mode"); @30
// &Force("output","cp0_yy_priv_mode"); @31
// &Force("output","cp0_yy_clk_en"); @32
// &Force("output","rtu_yy_xx_dbgon"); @33
// &Force("output","rtu_yy_xx_expt_vld"); @34
// &Force("output","rtu_yy_xx_expt_int"); @35
// &Force("output","rtu_yy_xx_expt_vec"); @36

//==========================================================
//  Instance aq_ifu_top sub module 
//==========================================================
// &Instance("aq_ifu_top"); @41
aq_ifu_top  x_aq_ifu_top (
  .biu_ifu_arready              (biu_ifu_arready             ),
  .biu_ifu_rdata                (biu_ifu_rdata               ),
  .biu_ifu_rid                  (biu_ifu_rid                 ),
  .biu_ifu_rlast                (biu_ifu_rlast               ),
  .biu_ifu_rresp                (biu_ifu_rresp               ),
  .biu_ifu_rvalid               (biu_ifu_rvalid              ),
`ifdef R2_SIM
  .cp0_ifu_bht_en               (1'b0                        ),
`else
  .cp0_ifu_bht_en               (cp0_ifu_bht_en              ),
`endif
  .cp0_ifu_bht_inv              (cp0_ifu_bht_inv             ),
  .cp0_ifu_btb_clr              (cp0_ifu_btb_clr             ),
  .cp0_ifu_btb_en               (cp0_ifu_btb_en              ),
`ifdef R2_SIM
  .cp0_ifu_icache_en            (1'b0                        ),
`else
  .cp0_ifu_icache_en            (cp0_ifu_icache_en           ),
`endif
  .cp0_ifu_icache_inv_addr      (cp0_ifu_icache_inv_addr     ),
  .cp0_ifu_icache_inv_req       (cp0_ifu_icache_inv_req      ),
  .cp0_ifu_icache_inv_type      (cp0_ifu_icache_inv_type     ),
  .cp0_ifu_icache_pref_en       (cp0_ifu_icache_pref_en      ),
  .cp0_ifu_icache_read_index    (cp0_ifu_icache_read_index   ),
  .cp0_ifu_icache_read_req      (cp0_ifu_icache_read_req     ),
  .cp0_ifu_icache_read_tag      (cp0_ifu_icache_read_tag     ),
  .cp0_ifu_icache_read_way      (cp0_ifu_icache_read_way     ),
`ifdef R2_SIM
  .cp0_ifu_icg_en               (1'b1                        ),
`else
  .cp0_ifu_icg_en               (cp0_ifu_icg_en              ),
`endif
  .cp0_ifu_in_lpmd              (cp0_ifu_in_lpmd             ),
  .cp0_ifu_iwpe                 (cp0_ifu_iwpe                ),
  .cp0_ifu_lpmd_req             (cp0_ifu_lpmd_req            ),
  .cp0_ifu_ras_en               (cp0_ifu_ras_en              ),
`ifdef R2_SIM
  .cp0_ifu_rst_inv_done         (1'b1                        ),
`else
  .cp0_ifu_rst_inv_done         (cp0_ifu_rst_inv_done        ),
`endif
  .cp0_xx_mrvbr                 (cp0_xx_mrvbr                ),
`ifdef R2_SIM
  .cp0_yy_clk_en                (1'b1                        ),
`else
  .cp0_yy_clk_en                (cp0_yy_clk_en               ),
`endif
  .cpurst_b                     (cpurst_b                    ),
  .dtu_ifu_debug_inst           (dtu_ifu_debug_inst          ),
  .dtu_ifu_debug_inst_vld       (dtu_ifu_debug_inst_vld      ),
  .dtu_ifu_halt_info0           (dtu_ifu_halt_info0          ),
  .dtu_ifu_halt_info1           (dtu_ifu_halt_info1          ),
  .dtu_ifu_halt_info_vld        (dtu_ifu_halt_info_vld       ),
  .dtu_ifu_halt_on_reset        (dtu_ifu_halt_on_reset       ),
  .forever_cpuclk               (forever_cpuclk              ),
  .hpcp_ifu_cnt_en              (hpcp_ifu_cnt_en             ),
  .idu_ifu_id_stall             (idu_ifu_id_stall            ),
  .ifu_biu_araddr               (ifu_biu_araddr              ),
  .ifu_biu_arburst              (ifu_biu_arburst             ),
  .ifu_biu_arcache              (ifu_biu_arcache             ),
  .ifu_biu_arid                 (ifu_biu_arid                ),
  .ifu_biu_arlen                (ifu_biu_arlen               ),
  .ifu_biu_arprot               (ifu_biu_arprot              ),
  .ifu_biu_arsize               (ifu_biu_arsize              ),
  .ifu_biu_arvalid              (ifu_biu_arvalid             ),
  .ifu_cp0_bht_inv_done         (ifu_cp0_bht_inv_done        ),
  .ifu_cp0_icache_inv_done      (ifu_cp0_icache_inv_done     ),
  .ifu_cp0_icache_read_data     (ifu_cp0_icache_read_data    ),
  .ifu_cp0_icache_read_data_vld (ifu_cp0_icache_read_data_vld),
  .ifu_cp0_rst_inv_req          (ifu_cp0_rst_inv_req         ),
  .ifu_cp0_warm_up              (ifu_cp0_warm_up             ),
  .ifu_dtu_addr_vld0            (ifu_dtu_addr_vld0           ),
  .ifu_dtu_addr_vld1            (ifu_dtu_addr_vld1           ),
  .ifu_dtu_data_vld0            (ifu_dtu_data_vld0           ),
  .ifu_dtu_data_vld1            (ifu_dtu_data_vld1           ),
  .ifu_dtu_debug_info           (ifu_dtu_debug_info          ),
  .ifu_dtu_exe_addr0            (ifu_dtu_exe_addr0           ),
  .ifu_dtu_exe_addr1            (ifu_dtu_exe_addr1           ),
  .ifu_dtu_exe_data0            (ifu_dtu_exe_data0           ),
  .ifu_dtu_exe_data1            (ifu_dtu_exe_data1           ),
  .ifu_hpcp_icache_access       (ifu_hpcp_icache_access      ),
  .ifu_hpcp_icache_miss         (ifu_hpcp_icache_miss        ),
  .ifu_idu_id_bht_pred          (ifu_idu_id_bht_pred         ),
  .ifu_idu_id_expt_acc_error    (ifu_idu_id_expt_acc_error   ),
  .ifu_idu_id_expt_high         (ifu_idu_id_expt_high        ),
  .ifu_idu_id_expt_page_fault   (ifu_idu_id_expt_page_fault  ),
  .ifu_idu_id_halt_info         (ifu_idu_id_halt_info        ),
  .ifu_idu_id_inst              (ifu_idu_id_inst             ),
  .ifu_idu_id_inst_vld          (ifu_idu_id_inst_vld         ),
  .ifu_idu_warm_up              (ifu_idu_warm_up             ),
  .ifu_iu_chgflw_pc             (ifu_iu_chgflw_pc            ),
  .ifu_iu_chgflw_vld            (ifu_iu_chgflw_vld           ),
  .ifu_iu_ex1_pc_pred           (ifu_iu_ex1_pc_pred          ),
  .ifu_iu_reset_vld             (ifu_iu_reset_vld            ),
  .ifu_iu_warm_up               (ifu_iu_warm_up              ),
  .ifu_lsu_warm_up              (ifu_lsu_warm_up             ),
  .ifu_mmu_abort                (ifu_mmu_abort               ),
  .ifu_mmu_va                   (ifu_mmu_va                  ),
  .ifu_mmu_va_vld               (ifu_mmu_va_vld              ),
  .ifu_rtu_reset_halt_req       (ifu_rtu_reset_halt_req      ),
  .ifu_rtu_warm_up              (ifu_rtu_warm_up             ),
  .ifu_vidu_warm_up             (ifu_vidu_warm_up            ),
  .ifu_vpu_warm_up              (ifu_vpu_warm_up             ),
  .ifu_yy_xx_no_op              (ifu_yy_xx_no_op             ),
  .iu_ifu_bht_cur_pc            (iu_ifu_bht_cur_pc           ),
  .iu_ifu_bht_mispred           (iu_ifu_bht_mispred          ),
  .iu_ifu_bht_mispred_gate      (iu_ifu_bht_mispred_gate     ),
  .iu_ifu_bht_pred              (iu_ifu_bht_pred             ),
  .iu_ifu_bht_taken             (iu_ifu_bht_taken            ),
  .iu_ifu_br_vld                (iu_ifu_br_vld               ),
  .iu_ifu_br_vld_gate           (iu_ifu_br_vld_gate          ),
  .iu_ifu_link_vld              (iu_ifu_link_vld             ),
  .iu_ifu_link_vld_gate         (iu_ifu_link_vld_gate        ),
  .iu_ifu_pc_mispred            (iu_ifu_pc_mispred           ),
  .iu_ifu_pc_mispred_gate       (iu_ifu_pc_mispred_gate      ),
  .iu_ifu_ret_vld               (iu_ifu_ret_vld              ),
  .iu_ifu_ret_vld_gate          (iu_ifu_ret_vld_gate         ),
  .iu_ifu_tar_pc                (iu_ifu_tar_pc               ),
  .iu_ifu_tar_pc_vld            (iu_ifu_tar_pc_vld           ),
  .iu_ifu_tar_pc_vld_gate       (iu_ifu_tar_pc_vld_gate      ),
  .mmu_ifu_access_fault         (mmu_ifu_access_fault        ),
  .mmu_ifu_pa                   (mmu_ifu_pa                  ),
  .mmu_ifu_pa_vld               (mmu_ifu_pa_vld              ),
  .mmu_ifu_prot                 (mmu_ifu_prot                ),
  .pad_yy_icg_scan_en           (pad_yy_icg_scan_en          ),
  .rtu_ifu_chgflw_pc            (rtu_ifu_chgflw_pc           ),
  .rtu_ifu_chgflw_vld           (rtu_ifu_chgflw_vld          ),
  .rtu_ifu_dbg_mask             (rtu_ifu_dbg_mask            ),
  .rtu_ifu_flush_fe             (rtu_ifu_flush_fe            ),
  .rtu_yy_xx_dbgon              (rtu_yy_xx_dbgon             )
);


//==========================================================
//  Instance aq_idu_top sub module 
//==========================================================
// &Instance("aq_idu_top"); @46
aq_idu_top  x_aq_idu_top (
  .cp0_idu_cskyee               (cp0_idu_cskyee              ),
  .cp0_idu_dis_fence_in_dbg     (cp0_idu_dis_fence_in_dbg    ),
  .cp0_idu_frm                  (cp0_idu_frm                 ),
  .cp0_idu_fs                   (cp0_idu_fs                  ),
  .cp0_idu_icg_en               (cp0_idu_icg_en              ),
  .cp0_idu_issue_stall          (cp0_idu_issue_stall         ),
  .cp0_idu_ucme                 (cp0_idu_ucme                ),
  .cp0_idu_vill                 (cp0_idu_vill                ),
  .cp0_idu_vl_zero              (cp0_idu_vl_zero             ),
  .cp0_idu_vl                   (cp0_idu_vl                  ),
  .cp0_idu_vlmul                (cp0_idu_vlmul               ),
  .cp0_idu_vs                   (cp0_idu_vs                  ),
  .cp0_idu_vsetvl_dis_stall     (cp0_idu_vsetvl_dis_stall    ),
  .cp0_idu_vsew                 (cp0_idu_vsew                ),
  .cp0_idu_vstart               (cp0_idu_vstart              ),
  .cp0_yy_clk_en                (cp0_yy_clk_en               ),
  .cp0_yy_priv_mode             (cp0_yy_priv_mode            ),
  .cpurst_b                     (cpurst_b                    ),
  .forever_cpuclk               (forever_cpuclk              ),
  .hpcp_idu_cnt_en              (hpcp_idu_cnt_en             ),
  .idu_alu_ex1_gateclk_sel      (idu_alu_ex1_gateclk_sel     ),
  .idu_bju_ex1_gateclk_sel      (idu_bju_ex1_gateclk_sel     ),
  .idu_cp0_ex1_dp_sel           (idu_cp0_ex1_dp_sel          ),
  .idu_cp0_ex1_dst0_reg         (idu_cp0_ex1_dst0_reg        ),
  .idu_cp0_ex1_expt_acc_error   (idu_cp0_ex1_expt_acc_error  ),
  .idu_cp0_ex1_expt_high        (idu_cp0_ex1_expt_high       ),
  .idu_cp0_ex1_expt_illegal     (idu_cp0_ex1_expt_illegal    ),
  .idu_cp0_ex1_expt_page_fault  (idu_cp0_ex1_expt_page_fault ),
  .idu_cp0_ex1_func             (idu_cp0_ex1_func            ),
  .idu_cp0_ex1_gateclk_sel      (idu_cp0_ex1_gateclk_sel     ),
  .idu_cp0_ex1_halt_info        (idu_cp0_ex1_halt_info       ),
  .idu_cp0_ex1_length           (idu_cp0_ex1_length          ),
  .idu_cp0_ex1_opcode           (idu_cp0_ex1_opcode          ),
  .idu_cp0_ex1_sel              (idu_cp0_ex1_sel             ),
  .idu_cp0_ex1_split            (idu_cp0_ex1_split           ),
  .idu_cp0_ex1_src0_data        (idu_cp0_ex1_src0_data       ),
  .idu_cp0_ex1_src1_data        (idu_cp0_ex1_src1_data       ),
  .idu_dtu_debug_info           (idu_dtu_debug_info          ),
  .idu_hpcp_backend_stall       (idu_hpcp_backend_stall      ),
  .idu_hpcp_frontend_stall      (idu_hpcp_frontend_stall     ),
  .idu_hpcp_inst_type           (idu_hpcp_inst_type          ),
  .idu_ifu_id_stall             (idu_ifu_id_stall            ),
  .idu_iu_ex1_alu_dp_sel        (idu_iu_ex1_alu_dp_sel       ),
  .idu_iu_ex1_alu_sel           (idu_iu_ex1_alu_sel          ),
  .idu_iu_ex1_bht_pred          (idu_iu_ex1_bht_pred         ),
  .idu_iu_ex1_bju_br_sel        (idu_iu_ex1_bju_br_sel       ),
  .idu_iu_ex1_bju_dp_sel        (idu_iu_ex1_bju_dp_sel       ),
  .idu_iu_ex1_bju_sel           (idu_iu_ex1_bju_sel          ),
  .idu_iu_ex1_div_dp_sel        (idu_iu_ex1_div_dp_sel       ),
  .idu_iu_ex1_div_sel           (idu_iu_ex1_div_sel          ),
  .idu_iu_ex1_dst0_reg          (idu_iu_ex1_dst0_reg         ),
  .idu_iu_ex1_func              (idu_iu_ex1_func             ),
  .idu_iu_ex1_inst_vld          (idu_iu_ex1_inst_vld         ),
  .idu_iu_ex1_length            (idu_iu_ex1_length           ),
  .idu_iu_ex1_mult_dp_sel       (idu_iu_ex1_mult_dp_sel      ),
  .idu_iu_ex1_mult_sel          (idu_iu_ex1_mult_sel         ),
  .idu_iu_ex1_pipedown_vld      (idu_iu_ex1_pipedown_vld     ),
  .idu_iu_ex1_split             (idu_iu_ex1_split            ),
  .idu_iu_ex1_src0_data         (idu_iu_ex1_src0_data        ),
  .idu_iu_ex1_src0_ready        (idu_iu_ex1_src0_ready       ),
  .idu_iu_ex1_src0_reg          (idu_iu_ex1_src0_reg         ),
  .idu_iu_ex1_src1_data         (idu_iu_ex1_src1_data        ),
  .idu_iu_ex1_src1_ready        (idu_iu_ex1_src1_ready       ),
  .idu_iu_ex1_src1_reg          (idu_iu_ex1_src1_reg         ),
  .idu_iu_ex1_src2_data         (idu_iu_ex1_src2_data        ),
  .idu_lsu_ex1_dp_sel           (idu_lsu_ex1_dp_sel          ),
  .idu_lsu_ex1_dst0_reg         (idu_lsu_ex1_dst0_reg        ),
  .idu_lsu_ex1_dst1_reg         (idu_lsu_ex1_dst1_reg        ),
  .idu_lsu_ex1_func             (idu_lsu_ex1_func            ),
  .idu_lsu_ex1_gateclk_sel      (idu_lsu_ex1_gateclk_sel     ),
  .idu_lsu_ex1_halt_info        (idu_lsu_ex1_halt_info       ),
  .idu_lsu_ex1_length           (idu_lsu_ex1_length          ),
  .idu_lsu_ex1_sel              (idu_lsu_ex1_sel             ),
  .idu_lsu_ex1_split            (idu_lsu_ex1_split           ),
  .idu_lsu_ex1_src0_data        (idu_lsu_ex1_src0_data       ),
  .idu_lsu_ex1_src1_data        (idu_lsu_ex1_src1_data       ),
  .idu_lsu_ex1_src2_data        (idu_lsu_ex1_src2_data       ),
  .idu_lsu_ex1_src2_ready       (idu_lsu_ex1_src2_ready      ),
  .idu_lsu_ex1_src2_reg         (idu_lsu_ex1_src2_reg        ),
  .idu_lsu_ex1_vlmul            (idu_lsu_ex1_vlmul           ),
  .idu_lsu_ex1_vsew             (idu_lsu_ex1_vsew            ),
  .idu_vidu_ex1_fp_dp_sel       (idu_vidu_ex1_fp_dp_sel      ),
  .idu_vidu_ex1_fp_gateclk_sel  (idu_vidu_ex1_fp_gateclk_sel ),
  .idu_vidu_ex1_fp_sel          (idu_vidu_ex1_fp_sel         ),
  .idu_vidu_ex1_inst_data       (idu_vidu_ex1_inst_data      ),
  .idu_vidu_ex1_raw_inst        (idu_vidu_ex1_raw_inst       ),
  .idu_vidu_ex1_vec_dp_sel      (idu_vidu_ex1_vec_dp_sel     ),
  .idu_vidu_ex1_vec_gateclk_sel (idu_vidu_ex1_vec_gateclk_sel),
  .idu_vidu_ex1_vec_sel         (idu_vidu_ex1_vec_sel        ),
  .idu_rvv_issue                (idu_rvv_issue               ),
  .idu_rvv_ready                (idu_rvv_ready               ),
  .idu_rvv_score_ok             (rvv_issue_score_ok           ),
  .idu_rvv_inst                 (idu_rvv_inst                ),
  .idu_rvv_vl                   (idu_rvv_vl                  ),
  .idu_rvv_vill                 (idu_rvv_vill                ),
  .idu_rvv_vsew                 (idu_rvv_vsew                ),
  .idu_rvv_vlmul                (idu_rvv_vlmul               ),
  .idu_rvv_vstart               (idu_rvv_vstart              ),
  .ifu_idu_id_bht_pred          (ifu_idu_id_bht_pred         ),
  .ifu_idu_id_expt_acc_error    (ifu_idu_id_expt_acc_error   ),
  .ifu_idu_id_expt_high         (ifu_idu_id_expt_high        ),
  .ifu_idu_id_expt_page_fault   (ifu_idu_id_expt_page_fault  ),
  .ifu_idu_id_halt_info         (ifu_idu_id_halt_info        ),
  .ifu_idu_id_inst              (ifu_idu_id_inst             ),
  .ifu_idu_id_inst_vld          (ifu_idu_id_inst_vld         ),
  .ifu_idu_warm_up              (ifu_idu_warm_up             ),
  .iu_idu_bju_full              (iu_idu_bju_full             ),
  .iu_idu_bju_global_full       (iu_idu_bju_global_full      ),
  .iu_idu_div_full              (iu_idu_div_full             ),
  .iu_idu_mult_full             (iu_idu_mult_full            ),
  .iu_idu_mult_issue_stall      (iu_idu_mult_issue_stall     ),
  .iu_yy_xx_cancel              (iu_yy_xx_cancel             ),
  // R2b step 2: off until the vector-side store data and completion paths
  // exist.  With this low the IDU selects the vector unit for every RVV memory
  // op exactly as before; with it high the LSU takes the EX1 slot instead
  // (address, DTLB, PMP, cache, store buffer) and the vector unit is not issued.
  .rvv_mem_via_lsu              (rvv_mem_via_lsu             ),
  .rvv_misa_vector              (rvv_misa_vector             ),
  .idu_rvv_lsu_owns_ex1         (idu_rvv_lsu_owns_ex1        ),
  .lsu_idu_full                 (lsu_idu_full                ),
  .lsu_idu_global_full          (lsu_idu_global_full         ),
  .rvv_retire_hold              (rvv_retire_hold             ),
  .pad_yy_icg_scan_en           (pad_yy_icg_scan_en          ),
  .rtu_idu_commit               (rtu_idu_commit              ),
  .rtu_idu_commit_for_bju       (rtu_idu_commit_for_bju      ),
  .rtu_idu_flush_fe             (rtu_idu_flush_fe            ),
  .rtu_idu_flush_stall          (rtu_idu_flush_stall         ),
  .rtu_idu_flush_wbt            (rtu_idu_flush_wbt           ),
  .rtu_idu_fwd0_data            (rtu_idu_fwd0_data           ),
  .rtu_idu_fwd0_reg             (rtu_idu_fwd0_reg            ),
  .rtu_idu_fwd0_vld             (rtu_idu_fwd0_vld            ),
  .rtu_idu_fwd1_data            (rtu_idu_fwd1_data           ),
  .rtu_idu_fwd1_reg             (rtu_idu_fwd1_reg            ),
  .rtu_idu_fwd1_vld             (rtu_idu_fwd1_vld            ),
  .rtu_idu_fwd2_data            (rtu_idu_fwd2_data           ),
  .rtu_idu_fwd2_reg             (rtu_idu_fwd2_reg            ),
  .rtu_idu_fwd2_vld             (rtu_idu_fwd2_vld            ),
  .rtu_idu_pipeline_empty       (rtu_idu_pipeline_empty      ),
  .rtu_idu_wb0_data             (rtu_idu_wb0_data            ),
  .rtu_idu_wb0_reg              (rtu_idu_wb0_reg             ),
  .rtu_idu_wb0_vld              (rtu_idu_wb0_vld             ),
  .rtu_idu_wb1_data             (rtu_idu_wb1_data            ),
  .rtu_idu_wb1_reg              (rtu_idu_wb1_reg             ),
  .rtu_idu_wb1_vld              (rtu_idu_wb1_vld             ),
  .rtu_yy_xx_dbgon              (rtu_yy_xx_dbgon             ),
  .vidu_idu_fp_full             (vidu_idu_fp_full            ),
  .vidu_idu_vec_full            (vidu_idu_vec_full           )
);


//==========================================================
//  Instance aq_vidu_top sub module 
//==========================================================
// &Instance("aq_vidu_top"); @51
aq_vidu_top  x_aq_vidu_top (
  .cp0_idu_icg_en                   (cp0_idu_icg_en                  ),
  .cp0_yy_clk_en                    (cp0_yy_clk_en                   ),
  .cpurst_b                         (cpurst_b                        ),
  .forever_cpuclk                   (forever_cpuclk                  ),
  .idu_vidu_ex1_fp_dp_sel           (idu_vidu_ex1_fp_dp_sel          ),
  .idu_vidu_ex1_fp_gateclk_sel      (idu_vidu_ex1_fp_gateclk_sel     ),
  .idu_vidu_ex1_fp_sel              (idu_vidu_ex1_fp_sel             ),
  .idu_vidu_ex1_inst_data           (idu_vidu_ex1_inst_data          ),
  .idu_vidu_ex1_vec_dp_sel          (1'b0                            ),
  .idu_vidu_ex1_vec_gateclk_sel     (1'b0                            ),
  .idu_vidu_ex1_vec_sel             (1'b0                            ),
  .ifu_vidu_warm_up                 (ifu_vidu_warm_up                ),
  .pad_yy_icg_scan_en               (pad_yy_icg_scan_en              ),
  .rtu_vidu_flush_wbt               (rtu_vidu_flush_wbt              ),
  .rtu_yy_xx_async_flush            (rtu_yy_xx_async_flush           ),
  .vidu_cp0_vid_fof_vld             (vidu_cp0_vid_fof_vld            ),
  .vidu_dtu_debug_info              (vidu_dtu_debug_info             ),
  .vidu_fp_st_operand_data          (vidu_fp_st_operand_data         ),
  .vidu_fp_st_operand_reg           (vidu_fp_st_operand_reg          ),
  .vidu_fp_st_operand_rdy           (vidu_fp_st_operand_rdy          ),
  .vidu_fp_st_operand_vld           (vidu_fp_st_operand_vld          ),
  .vidu_idu_fp_full                 (vidu_idu_fp_full                ),
  .vidu_idu_vec_full                (vidu_idu_vec_full               ),
  .vidu_rtu_no_op                   (vidu_rtu_no_op                  ),
  .vidu_vec_fp_wb_hazard            (vidu_vec_fp_wb_hazard           ),
  .dp_gpr_fp_src0_reg               (vidu_dp_gpr_fp_src0_reg         ),
  .dp_gpr_fp_src1_reg               (vidu_dp_gpr_fp_src1_reg         ),
  .dp_gpr_fp_src2_reg               (vidu_dp_gpr_fp_src2_reg         ),
  .gpr_fp_dp_src0_data              (vidu_gpr_fp_dp_src0_data        ),
  .gpr_fp_dp_src1_data              (vidu_gpr_fp_dp_src1_data        ),
  .gpr_fp_dp_src2_data              (vidu_gpr_fp_dp_src2_data        ),
  .vidu_vpu_vid_fp_inst_dp_vld      (vidu_vpu_vid_fp_inst_dp_vld     ),
  .vidu_vpu_vid_fp_inst_dst_reg     (vidu_vpu_vid_fp_inst_dst_reg    ),
  .vidu_vpu_vid_fp_inst_dst_vld     (vidu_vpu_vid_fp_inst_dst_vld    ),
  .vidu_vpu_vid_fp_inst_dste_vld    (vidu_vpu_vid_fp_inst_dste_vld   ),
  .vidu_vpu_vid_fp_inst_dstf_reg    (vidu_vpu_vid_fp_inst_dstf_reg   ),
  .vidu_vpu_vid_fp_inst_dstf_vld    (vidu_vpu_vid_fp_inst_dstf_vld   ),
  .vidu_vpu_vid_fp_inst_eu          (vidu_vpu_vid_fp_inst_eu         ),
  .vidu_vpu_vid_fp_inst_func        (vidu_vpu_vid_fp_inst_func       ),
  .vidu_vpu_vid_fp_inst_gateclk_vld (vidu_vpu_vid_fp_inst_gateclk_vld),
  .vidu_vpu_vid_fp_inst_src1_data   (vidu_vpu_vid_fp_inst_src1_data  ),
  .vidu_vpu_vid_fp_inst_srcf0_data  (vidu_vpu_vid_fp_inst_srcf0_data ),
  .vidu_vpu_vid_fp_inst_srcf1_data  (vidu_vpu_vid_fp_inst_srcf1_data ),
  .vidu_vpu_vid_fp_inst_srcf2_data  (vidu_vpu_vid_fp_inst_srcf2_data ),
  .vidu_vpu_vid_fp_inst_srcf2_rdy   (vidu_vpu_vid_fp_inst_srcf2_rdy  ),
  .vidu_vpu_vid_fp_inst_srcf2_vld   (vidu_vpu_vid_fp_inst_srcf2_vld  ),
  .vidu_vpu_vid_fp_inst_vld         (vidu_vpu_vid_fp_inst_vld        ),
  .vpu_rtu_ex1_cmplt                (legacy_fp_cmplt                 ),
  .vpu_rtu_ex1_cmplt_dp             (legacy_fp_cmplt_dp              ),
  .vpu_rtu_ex1_fp_dirty             (legacy_fp_fp_dirty              ),
  .vpu_rtu_ex1_vec_dirty            (legacy_fp_vec_dirty             ),
  .vpu_vidu_fp_fwd_data             (vpu_vidu_fp_fwd_data            ),
  .vpu_vidu_fp_fwd_reg              (vpu_vidu_fp_fwd_reg             ),
  .vpu_vidu_fp_fwd_vld              (vpu_vidu_fp_fwd_vld             ),
  .vpu_vidu_vex1_fp_stall           (vpu_vidu_vex1_fp_stall          ),
  .vpu_vidu_wbt_fp_wb0_reg          (vpu_vidu_wbt_fp_wb0_reg         ),
  .vpu_vidu_wbt_fp_wb0_vld          (vpu_vidu_wbt_fp_wb0_vld         ),
  .vpu_vidu_wbt_fp_wb1_reg          (vpu_vidu_wbt_fp_wb1_reg         ),
  .vpu_vidu_wbt_fp_wb1_vld          (vpu_vidu_wbt_fp_wb1_vld         )
);

//==========================================================
//  A6 unified FPR/VRF back-end (was inside aq_vidu_top)
//==========================================================
aq_vidu_vid_rf_backend #(.VLEN(128), .NBEATS(2), .ROW_W(6))
  x_aq_vidu_vid_rf_backend (
  .cp0_idu_icg_en      (cp0_idu_icg_en       ),
  .cp0_yy_clk_en       (cp0_yy_clk_en        ),
  .dp_gpr_fp_src0_reg  (vidu_dp_gpr_fp_src0_reg),
  .dp_gpr_fp_src1_reg  (vidu_dp_gpr_fp_src1_reg),
  .dp_gpr_fp_src2_reg  (vidu_dp_gpr_fp_src2_reg),
  .forever_cpuclk      (forever_cpuclk       ),
  .gpr_fp_dp_src0_data (vidu_gpr_fp_dp_src0_data),
  .gpr_fp_dp_src1_data (vidu_gpr_fp_dp_src1_data),
  .gpr_fp_dp_src2_data (vidu_gpr_fp_dp_src2_data),
  .pad_yy_icg_scan_en  (pad_yy_icg_scan_en   ),
  .vpu_vidu_fp_wb_data (vpu_vidu_fp_wb_data  ),
  .vpu_vidu_fp_wb_reg  (vpu_vidu_fp_wb_reg   ),
  .vpu_vidu_fp_wb_vld  (vpu_vidu_fp_wb_vld   ),
  .vec_fprd_addr       (rvv_idu_ex1_inst[19:15]),
  .vec_fprd_data       (vidu_vec_fprd_data   ),
  .vec_rf_rd_en        (rvv_rf_rd_en         ),
  .vec_rf_rd_row       (rvv_rf_rd_row        ),
  .vec_rf_rd_data      (rvv_rf_rd_data       ),
  .vec_rf_we           (rvv_rf_we            ),
  .vec_rf_wr_row       (rvv_rf_wr_row        ),
  .vec_rf_wr_data      (rvv_rf_wr_data       )
);


//==========================================================
//  Instance aq_iu_top sub module 
//==========================================================
// &Instance("aq_iu_top"); @56
aq_iu_top  x_aq_iu_top (
  .cp0_iu_icg_en                (cp0_iu_icg_en               ),
  .cp0_xx_mrvbr                 (cp0_xx_mrvbr                ),
  .cp0_yy_clk_en                (cp0_yy_clk_en               ),
  .cpurst_b                     (cpurst_b                    ),
  .da_xx_fwd_data               (da_xx_fwd_data              ),
  .da_xx_fwd_dst_reg            (da_xx_fwd_dst_reg           ),
  .da_xx_fwd_vld                (da_xx_fwd_vld               ),
  .forever_cpuclk               (forever_cpuclk              ),
  .hpcp_iu_cnt_en               (hpcp_iu_cnt_en              ),
  .idu_alu_ex1_gateclk_sel      (idu_alu_ex1_gateclk_sel     ),
  .idu_bju_ex1_gateclk_sel      (idu_bju_ex1_gateclk_sel     ),
  .idu_iu_ex1_alu_dp_sel        (idu_iu_ex1_alu_dp_sel       ),
  .idu_iu_ex1_alu_sel           (idu_iu_ex1_alu_sel          ),
  .idu_iu_ex1_bht_pred          (idu_iu_ex1_bht_pred         ),
  .idu_iu_ex1_bju_br_sel        (idu_iu_ex1_bju_br_sel       ),
  .idu_iu_ex1_bju_dp_sel        (idu_iu_ex1_bju_dp_sel       ),
  .idu_iu_ex1_bju_sel           (idu_iu_ex1_bju_sel          ),
  .idu_iu_ex1_div_dp_sel        (idu_iu_ex1_div_dp_sel       ),
  .idu_iu_ex1_div_sel           (idu_iu_ex1_div_sel          ),
  .idu_iu_ex1_dst0_reg          (idu_iu_ex1_dst0_reg         ),
  .idu_iu_ex1_func              (idu_iu_ex1_func             ),
  .idu_iu_ex1_inst_vld          (idu_iu_ex1_inst_vld         ),
  .idu_iu_ex1_length            (idu_iu_ex1_length           ),
  .idu_iu_ex1_mult_dp_sel       (idu_iu_ex1_mult_dp_sel      ),
  .idu_iu_ex1_mult_sel          (idu_iu_ex1_mult_sel         ),
  .idu_iu_ex1_pipedown_vld      (idu_iu_ex1_pipedown_vld     ),
  .idu_iu_ex1_split             (idu_iu_ex1_split            ),
  .idu_iu_ex1_src0_data         (idu_iu_ex1_src0_data        ),
  .idu_iu_ex1_src0_ready        (idu_iu_ex1_src0_ready       ),
  .idu_iu_ex1_src0_reg          (idu_iu_ex1_src0_reg         ),
  .idu_iu_ex1_src1_data         (idu_iu_ex1_src1_data        ),
  .idu_iu_ex1_src1_ready        (idu_iu_ex1_src1_ready       ),
  .idu_iu_ex1_src1_reg          (idu_iu_ex1_src1_reg         ),
  .idu_iu_ex1_src2_data         (idu_iu_ex1_src2_data        ),
  .ifu_iu_chgflw_pc             (ifu_iu_chgflw_pc            ),
  .ifu_iu_chgflw_vld            (ifu_iu_chgflw_vld           ),
  .ifu_iu_ex1_pc_pred           (ifu_iu_ex1_pc_pred          ),
  .ifu_iu_reset_vld             (ifu_iu_reset_vld            ),
  .ifu_iu_warm_up               (ifu_iu_warm_up              ),
  .iu_cp0_ex1_cur_pc            (iu_cp0_ex1_cur_pc           ),
  .iu_dtu_debug_info            (iu_dtu_debug_info           ),
  .iu_hpcp_inst_bht_mispred     (iu_hpcp_inst_bht_mispred    ),
  .iu_hpcp_inst_condbr          (iu_hpcp_inst_condbr         ),
  .iu_hpcp_jump_8m              (iu_hpcp_jump_8m             ),
  .iu_idu_bju_full              (iu_idu_bju_full             ),
  .iu_idu_bju_global_full       (iu_idu_bju_global_full      ),
  .iu_idu_div_full              (iu_idu_div_full             ),
  .iu_idu_mult_full             (iu_idu_mult_full            ),
  .iu_idu_mult_issue_stall      (iu_idu_mult_issue_stall     ),
  .iu_ifu_bht_cur_pc            (iu_ifu_bht_cur_pc           ),
  .iu_ifu_bht_mispred           (iu_ifu_bht_mispred          ),
  .iu_ifu_bht_mispred_gate      (iu_ifu_bht_mispred_gate     ),
  .iu_ifu_bht_pred              (iu_ifu_bht_pred             ),
  .iu_ifu_bht_taken             (iu_ifu_bht_taken            ),
  .iu_ifu_br_vld                (iu_ifu_br_vld               ),
  .iu_ifu_br_vld_gate           (iu_ifu_br_vld_gate          ),
  .iu_ifu_link_vld              (iu_ifu_link_vld             ),
  .iu_ifu_link_vld_gate         (iu_ifu_link_vld_gate        ),
  .iu_ifu_pc_mispred            (iu_ifu_pc_mispred           ),
  .iu_ifu_pc_mispred_gate       (iu_ifu_pc_mispred_gate      ),
  .iu_ifu_ret_vld               (iu_ifu_ret_vld              ),
  .iu_ifu_ret_vld_gate          (iu_ifu_ret_vld_gate         ),
  .iu_ifu_tar_pc                (iu_ifu_tar_pc               ),
  .iu_ifu_tar_pc_vld            (iu_ifu_tar_pc_vld           ),
  .iu_ifu_tar_pc_vld_gate       (iu_ifu_tar_pc_vld_gate      ),
  .iu_lsu_ex1_cur_pc            (iu_lsu_ex1_cur_pc           ),
  .iu_rtu_depd_lsu_chgflow_vld  (iu_rtu_depd_lsu_chgflow_vld ),
  .iu_rtu_depd_lsu_next_pc      (iu_rtu_depd_lsu_next_pc     ),
  .iu_rtu_div_data              (iu_rtu_div_data             ),
  .iu_rtu_div_preg              (iu_rtu_div_preg             ),
  .iu_rtu_div_wb_dp             (iu_rtu_div_wb_dp            ),
  .iu_rtu_div_wb_vld            (iu_rtu_div_wb_vld           ),
  .iu_rtu_ex1_alu_cmplt         (iu_rtu_ex1_alu_cmplt        ),
  .iu_rtu_ex1_alu_cmplt_dp      (iu_rtu_ex1_alu_cmplt_dp     ),
  .iu_rtu_ex1_alu_data          (iu_rtu_ex1_alu_data         ),
  .iu_rtu_ex1_alu_inst_len      (iu_rtu_ex1_alu_inst_len     ),
  .iu_rtu_ex1_alu_inst_split    (iu_rtu_ex1_alu_inst_split   ),
  .iu_rtu_ex1_alu_preg          (iu_rtu_ex1_alu_preg         ),
  .iu_rtu_ex1_alu_wb_dp         (iu_rtu_ex1_alu_wb_dp        ),
  .iu_rtu_ex1_alu_wb_vld        (iu_rtu_ex1_alu_wb_vld       ),
  .iu_rtu_ex1_bju_cmplt         (iu_rtu_ex1_bju_cmplt        ),
  .iu_rtu_ex1_bju_cmplt_dp      (iu_rtu_ex1_bju_cmplt_dp     ),
  .iu_rtu_ex1_bju_data          (iu_rtu_ex1_bju_data         ),
  .iu_rtu_ex1_bju_inst_len      (iu_rtu_ex1_bju_inst_len     ),
  .iu_rtu_ex1_bju_preg          (iu_rtu_ex1_bju_preg         ),
  .iu_rtu_ex1_bju_wb_dp         (iu_rtu_ex1_bju_wb_dp        ),
  .iu_rtu_ex1_bju_wb_vld        (iu_rtu_ex1_bju_wb_vld       ),
  .iu_rtu_ex1_branch_inst       (iu_rtu_ex1_branch_inst      ),
  .iu_rtu_ex1_cur_pc            (iu_rtu_ex1_cur_pc           ),
  .iu_rtu_ex1_div_cmplt         (iu_rtu_ex1_div_cmplt        ),
  .iu_rtu_ex1_div_cmplt_dp      (iu_rtu_ex1_div_cmplt_dp     ),
  .iu_rtu_ex1_mul_cmplt         (iu_rtu_ex1_mul_cmplt        ),
  .iu_rtu_ex1_mul_cmplt_dp      (iu_rtu_ex1_mul_cmplt_dp     ),
  .iu_rtu_ex1_next_pc           (iu_rtu_ex1_next_pc          ),
  .iu_rtu_ex2_bju_ras_mispred   (iu_rtu_ex2_bju_ras_mispred  ),
  .iu_rtu_ex3_mul_data          (iu_rtu_ex3_mul_data         ),
  .iu_rtu_ex3_mul_preg          (iu_rtu_ex3_mul_preg         ),
  .iu_rtu_ex3_mul_wb_vld        (iu_rtu_ex3_mul_wb_vld       ),
  .iu_xx_no_op                  (iu_xx_no_op                 ),
  .iu_yy_xx_cancel              (iu_yy_xx_cancel             ),
  .lsu_iu_ex2_data              (lsu_iu_ex2_data             ),
  .lsu_iu_ex2_data_vld          (lsu_iu_ex2_data_vld         ),
  .lsu_iu_ex2_dest_reg          (lsu_iu_ex2_dest_reg         ),
  .mmu_xx_mmu_en                (mmu_xx_mmu_en               ),
  .pad_yy_icg_scan_en           (pad_yy_icg_scan_en          ),
  .rtu_iu_div_wb_grant          (rtu_iu_div_wb_grant         ),
  .rtu_iu_ex1_cmplt             (rtu_iu_ex1_cmplt            ),
  .rtu_iu_ex1_cmplt_dp          (rtu_iu_ex1_cmplt_dp         ),
  .rtu_iu_ex1_inst_len          (rtu_iu_ex1_inst_len         ),
  .rtu_iu_ex1_inst_split        (rtu_iu_ex1_inst_split       ),
  .rtu_iu_ex2_cur_pc            (rtu_iu_ex2_cur_pc           ),
  .rtu_iu_ex2_next_pc           (rtu_iu_ex2_next_pc          ),
  .rtu_iu_mul_wb_grant          (rtu_iu_mul_wb_grant         ),
  .rvv_lsu_ex1_arrival          (rvv_mem_via_lsu && rvv_lsu_seq_handover),
  .rvv_lsu_ex1_drift            (rvv_mem_via_lsu && rvv_lsu_seq_drift  ),
  .mdu_req_valid               (scalar_mdu_valid           ),
  .mdu_req_ready               (scalar_mdu_ready           ),
  .mdu_req_op                  (scalar_mdu_op              ),
  .mdu_req_sew                 (scalar_mdu_sew             ),
  .mdu_req_a                   (scalar_mdu_a               ),
  .mdu_req_b                   (scalar_mdu_b               ),
  .mdu_req_c                   (scalar_mdu_c               ),
  .mdu_resp_valid              (scalar_mdu_resp_valid      ),
  .mdu_resp_ready              (scalar_mdu_resp_ready      ),
  .mdu_resp_data               (scalar_mdu_resp_data       ),
  .rtu_yy_xx_flush_fe           (rtu_yy_xx_flush_fe          )
);


//==========================================================
//  Instance aq_vpu_top sub module 
//==========================================================
// &Instance("aq_vpu_top"); @61
aq_vpu_top  x_aq_vpu_top (
  .cp0_vpu_icg_en                   (cp0_vpu_icg_en                  ),
  .cp0_vpu_xx_bf16                  (cp0_vpu_xx_bf16                 ),
  .fp_req_ready                  (ufma_fp_req_ready             ),
  .fp_req_valid                   (ufma_fp_req_valid              ),
  .fp_req_mode                    (ufma_fp_req_mode               ),
  .fp_req_a                       (ufma_fp_req_a                  ),
  .fp_req_b                       (ufma_fp_req_b                  ),
  .fp_resp_valid                  (ufma_fp_resp_valid             ),
  .fp_resp_ready                  (ufma_fp_resp_ready             ),
  .fp_resp_prod                   (ufma_fp_resp_prod              ),
  .rvv_scalar_fp_ufma             (rvv_scalar_fp_ufma             ),
  .cp0_vpu_xx_dqnan                 (cp0_vpu_xx_dqnan                ),
  .cp0_vpu_xx_rm                    (cp0_vpu_xx_rm                   ),
  .cp0_yy_clk_en                    (cp0_yy_clk_en                   ),
  .cpurst_b                         (cpurst_b                        ),
  .forever_cpuclk                   (forever_cpuclk                  ),
  .ifu_vpu_warm_up                  (ifu_vpu_warm_up                 ),
  .lsu_vlsu_bytes_vld               (lsu_vlsu_bytes_vld              ),
  .lsu_vlsu_data                    (lsu_vlsu_data                   ),
  .lsu_vlsu_data_grant              (lsu_vlsu_data_grant             ),
  // F5 (2du): the scalar FP load's response pulse stays out of the legacy
  // chain under the switch -- the presenter at x_aq_fp_ld_wb_arb takes the
  // func[10] arm, and what is left here is what the VTB still drains: the
  // vector response.  With the switch off the gate is a pass-through.
  .lsu_vlsu_data_vld                (rvv_mem_via_lsu ? (lsu_vlsu_data_vld & ~lsu_vlsu_func[10]) : lsu_vlsu_data_vld),
  .lsu_vlsu_dc_create_vld           (lsu_vlsu_dc_create_vld          ),
  .lsu_vlsu_dc_fld_req              (lsu_vlsu_dc_fld_req             ),
  .lsu_vlsu_dc_fof                  (lsu_vlsu_dc_fof                 ),
  .lsu_vlsu_dc_sew                  (lsu_vlsu_dc_sew                 ),
  .lsu_vlsu_dc_split_cnt            (lsu_vlsu_dc_split_cnt           ),
  .lsu_vlsu_dc_stall                (lsu_vlsu_dc_stall               ),
  .lsu_vlsu_dest_reg                (lsu_vlsu_dest_reg               ),
  .lsu_vlsu_expt_vld                (lsu_vlsu_expt_vld               ),
  .lsu_vlsu_func                    (lsu_vlsu_func                   ),
  .lsu_vlsu_sew                     (lsu_vlsu_sew                    ),
  .lsu_vlsu_split_last              (lsu_vlsu_split_last             ),
  .lsu_vlsu_st_expt                 (lsu_vlsu_st_expt                ),
  .lsu_vlsu_st_offset               (lsu_vlsu_st_offset              ),
  .lsu_vlsu_st_sew                  (lsu_vlsu_st_sew                 ),
  .lsu_vlsu_st_size                 (lsu_vlsu_st_size                ),
  .lsu_vlsu_vl_update               (lsu_vlsu_vl_update              ),
  .lsu_vlsu_vl_upval                (lsu_vlsu_vl_upval               ),
  .pad_yy_icg_scan_en               (pad_yy_icg_scan_en              ),
  .rtu_vpu_gpr_wb_grnt              (rtu_vpu_gpr_wb_grnt             ),
  .rtu_yy_xx_async_flush            (rtu_yy_xx_async_flush           ),
  .rtu_yy_xx_flush                  (rtu_yy_xx_flush                 ),
  .vidu_vpu_vid_fp_inst_dp_vld      (vidu_vpu_vid_fp_inst_dp_vld     ),
  .vidu_vpu_vid_fp_inst_dst_reg     (vidu_vpu_vid_fp_inst_dst_reg    ),
  .vidu_vpu_vid_fp_inst_dst_vld     (vidu_vpu_vid_fp_inst_dst_vld    ),
  .vidu_vpu_vid_fp_inst_dste_vld    (vidu_vpu_vid_fp_inst_dste_vld   ),
  .vidu_vpu_vid_fp_inst_dstf_reg    (vidu_vpu_vid_fp_inst_dstf_reg   ),
  .vidu_vpu_vid_fp_inst_dstf_vld    (vidu_vpu_vid_fp_inst_dstf_vld   ),
  .vidu_vpu_vid_fp_inst_eu          (vidu_vpu_vid_fp_inst_eu         ),
  .vidu_vpu_vid_fp_inst_func        (vidu_vpu_vid_fp_inst_func       ),
  .vidu_vpu_vid_fp_inst_gateclk_vld (vidu_vpu_vid_fp_inst_gateclk_vld),
  .vidu_vpu_vid_fp_inst_src1_data   (vidu_vpu_vid_fp_inst_src1_data  ),
  .vidu_vpu_vid_fp_inst_srcf0_data  (vidu_vpu_vid_fp_inst_srcf0_data ),
  .vidu_vpu_vid_fp_inst_srcf1_data  (vidu_vpu_vid_fp_inst_srcf1_data ),
  .vidu_vpu_vid_fp_inst_srcf2_data  (vidu_vpu_vid_fp_inst_srcf2_data ),
  .vidu_vpu_vid_fp_inst_srcf2_rdy   (vidu_vpu_vid_fp_inst_srcf2_rdy  ),
  .vidu_vpu_vid_fp_inst_srcf2_vld   (vidu_vpu_vid_fp_inst_srcf2_vld  ),
  .vidu_vpu_vid_fp_inst_vld         (vidu_vpu_vid_fp_inst_vld        ),
  .vlsu_buf_stall                   (vlsu_buf_stall_vpu              ),
  .vlsu_dtu_data                    (vlsu_dtu_data                   ),
  .vlsu_dtu_data_vld                (vlsu_dtu_data_vld               ),
  .vlsu_dtu_data_vld_gate           (vlsu_dtu_data_vld_gate          ),
  .vlsu_lsu_data_shift              (vpu_vlsu_data_shift             ),
  .vlsu_lsu_data_vld                (vpu_vlsu_data_vld               ),
  .vlsu_lsu_fwd_data                (vpu_vlsu_fwd_data               ),
  .vlsu_lsu_fwd_dest_reg            (vpu_vlsu_fwd_dest_reg           ),
  .vlsu_lsu_fwd_vld                 (vpu_vlsu_fwd_vld                ),
  .vlsu_lsu_src2_depd               (vpu_vlsu_src2_depd              ),
  .vlsu_lsu_src2_reg                (vpu_vlsu_src2_reg               ),
  .vlsu_lsu_wdata                   (vpu_vlsu_wdata                  ),
  .vlsu_rtu_vl_updt_data            (vlsu_rtu_vl_updt_data           ),
  .vlsu_rtu_vl_updt_vld             (vlsu_rtu_vl_updt_vld            ),
  .vlsu_xx_no_op                    (vlsu_xx_no_op                   ),
  .vpu_dtu_dbg_info                 (vpu_dtu_dbg_info                ),
  .vpu_rtu_fflag                    (legacy_fp_fflag                 ),
  .vpu_rtu_fflag_vld                (legacy_fp_fflag_vld             ),
  .vpu_rtu_gpr_wb_data              (legacy_fp_gpr_wb_data           ),
  .vpu_rtu_gpr_wb_index             (legacy_fp_gpr_wb_index          ),
  .vpu_rtu_gpr_wb_req               (legacy_fp_gpr_wb_req            ),
  .vpu_rtu_no_op                    (legacy_fp_no_op                 ),
  // F5 (2du): the presentation ports renamed raw, like the rtu ports above;
  // the merge with the FLD-response presenter is at x_aq_fp_ld_wb_arb,
  // under the F1 forward mux
  .vpu_vidu_fp_fwd_data             (legacy_fp_fwd_data              ),
  .vpu_vidu_fp_fwd_reg              (legacy_fp_fwd_reg               ),
  .vpu_vidu_fp_fwd_vld              (legacy_fp_fwd_vld               ),
  .vpu_vidu_fp_wb_data              (legacy_fp_wb_data               ),
  .vpu_vidu_fp_wb_reg               (legacy_fp_wb_reg                ),
  .vpu_vidu_fp_wb_vld               (legacy_fp_wb_vld                ),
  .vpu_vidu_vex1_fp_stall           (legacy_fp_vex1_stall            ),
  .vpu_vidu_wbt_fp_wb0_reg          (vpu_vidu_wbt_fp_wb0_reg         ),
  .vpu_vidu_wbt_fp_wb0_vld          (vpu_vidu_wbt_fp_wb0_vld         ),
  .vpu_vidu_wbt_fp_wb1_reg          (legacy_fp_wb1_reg               ),
  .vpu_vidu_wbt_fp_wb1_vld          (legacy_fp_wb1_vld               )
);


//==========================================================
//  Instance aq_lsu_top sub module 
//==========================================================
// &Instance("aq_lsu_top"); @66
aq_lsu_top  x_aq_lsu_top (
  .biu_lsu_arready              (biu_lsu_arready             ),
  .biu_lsu_no_op                (biu_lsu_no_op               ),
  .biu_lsu_rdata                (biu_lsu_rdata               ),
  .biu_lsu_rid                  (biu_lsu_rid                 ),
  .biu_lsu_rlast                (biu_lsu_rlast               ),
  .biu_lsu_rresp                (biu_lsu_rresp               ),
  .biu_lsu_rvalid               (biu_lsu_rvalid              ),
  .biu_lsu_stb_awready          (biu_lsu_stb_awready         ),
  .biu_lsu_stb_wready           (biu_lsu_stb_wready          ),
  .biu_lsu_vb_awready           (biu_lsu_vb_awready          ),
  .biu_lsu_vb_wready            (biu_lsu_vb_wready           ),
  .biu_lsu_wb_err_addr          (biu_lsu_wb_err_addr         ),
  .biu_lsu_wb_err_vld           (biu_lsu_wb_err_vld          ),
  .cp0_lsu_amr                  (cp0_lsu_amr                 ),
  .cp0_lsu_dcache_en            (cp0_lsu_dcache_en           ),
  .cp0_lsu_dcache_pref_dist     (cp0_lsu_dcache_pref_dist    ),
  .cp0_lsu_dcache_pref_en       (cp0_lsu_dcache_pref_en      ),
  .cp0_lsu_dcache_read_idx      (cp0_lsu_dcache_read_idx     ),
  .cp0_lsu_dcache_read_req      (cp0_lsu_dcache_read_req     ),
  .cp0_lsu_dcache_read_type     (cp0_lsu_dcache_read_type    ),
  .cp0_lsu_dcache_read_way      (cp0_lsu_dcache_read_way     ),
  .cp0_lsu_dcache_wa            (cp0_lsu_dcache_wa           ),
  .cp0_lsu_dcache_wb            (cp0_lsu_dcache_wb           ),
  .cp0_lsu_fence_req            (cp0_lsu_fence_req           ),
  .cp0_lsu_icc_addr             (cp0_lsu_icc_addr            ),
  .cp0_lsu_icc_op               (cp0_lsu_icc_op              ),
  .cp0_lsu_icc_req              (cp0_lsu_icc_req             ),
  .cp0_lsu_icc_type             (cp0_lsu_icc_type            ),
  .cp0_lsu_icg_en               (cp0_lsu_icg_en              ),
  .cp0_lsu_mm                   (cp0_lsu_mm                  ),
  .cp0_lsu_mpp                  (cp0_lsu_mpp                 ),
  .cp0_lsu_mprv                 (cp0_lsu_mprv                ),
  .cp0_lsu_sync_req             (cp0_lsu_sync_req            ),
  .cp0_lsu_we_en                (cp0_lsu_we_en               ),
  .cp0_yy_priv_mode             (cp0_yy_priv_mode            ),
  .cpurst_b                     (cpurst_b                    ),
  .da_xx_fwd_data               (da_xx_fwd_data              ),
  .da_xx_fwd_dst_reg            (da_xx_fwd_dst_reg           ),
  .da_xx_fwd_vld                (da_xx_fwd_vld               ),
  .dtu_lsu_addr_trig_en         (dtu_lsu_addr_trig_en        ),
  .dtu_lsu_data_trig_en         (dtu_lsu_data_trig_en        ),
  .dtu_lsu_halt_info            (dtu_lsu_halt_info           ),
  .dtu_lsu_halt_info_vld        (dtu_lsu_halt_info_vld       ),
  .forever_cpuclk               (forever_cpuclk              ),
  .fp_lsu_data_vld              (fp_lsu_data_vld_gated       ),
  .fp_lsu_src2_reg              (fp_lsu_src2_reg             ),
  .fp_lsu_wdata                 (fp_lsu_wdata                ),
  .hpcp_lsu_cnt_en              (hpcp_lsu_cnt_en             ),
  .idu_lsu_ex1_dp_sel           (idu_lsu_ex1_dp_sel          ),
  .idu_lsu_ex1_dst0_reg         (idu_lsu_ex1_dst0_reg        ),
  .idu_lsu_ex1_dst1_reg         (idu_lsu_ex1_dst1_reg        ),
  .idu_lsu_ex1_func             (idu_lsu_ex1_func            ),
  .idu_lsu_ex1_gateclk_sel      (idu_lsu_ex1_gateclk_sel     ),
  .idu_lsu_ex1_halt_info        (idu_lsu_ex1_halt_info       ),
  .idu_lsu_ex1_length           (idu_lsu_ex1_length          ),
  .idu_lsu_ex1_sel              (idu_lsu_ex1_sel             ),
  .idu_lsu_ex1_split            (idu_lsu_ex1_split           ),
  .idu_lsu_ex1_src0_data        (idu_lsu_ex1_src0_data       ),
  .idu_lsu_ex1_src1_data        (idu_lsu_ex1_src1_data       ),
  .idu_lsu_ex1_src2_data        (idu_lsu_ex1_src2_data       ),
  .idu_lsu_ex1_src2_ready       (idu_lsu_ex1_src2_ready      ),
  .idu_lsu_ex1_src2_reg         (idu_lsu_ex1_src2_reg        ),
  .idu_lsu_ex1_vlmul            (idu_lsu_ex1_vlmul           ),
  .idu_lsu_ex1_vsew             (idu_lsu_ex1_vsew            ),
  .vlsu_beat_req                (rvv_seq_beat_req            ),
  .vlsu_beat_store              (rvv_seq_beat_store          ),
  .vlsu_vl                      (rvv_lsu_seq_vl              ),
  .vlsu_vs_ack                  (rvv_lsu_seq_ack             ),
  .vlsu_vs_start                (rvv_lsu_seq_start           ),
  .vlsu_vs_stall                (rvv_seq_stall               ),
  .vlsu_owns_ex1                (rvv_vlsu_owns_ex1           ),
  .vlsu_vstart                  (rvv_lsu_seq_vstart          ),
  .ifu_lsu_warm_up              (ifu_lsu_warm_up             ),
  .iu_lsu_ex1_cur_pc            (iu_lsu_ex1_cur_pc           ),
  .lsu_biu_araddr               (lsu_biu_araddr              ),
  .lsu_biu_arburst              (lsu_biu_arburst             ),
  .lsu_biu_arcache              (lsu_biu_arcache             ),
  .lsu_biu_arid                 (lsu_biu_arid                ),
  .lsu_biu_arlen                (lsu_biu_arlen               ),
  .lsu_biu_arprot               (lsu_biu_arprot              ),
  .lsu_biu_arsize               (lsu_biu_arsize              ),
  .lsu_biu_aruser               (lsu_biu_aruser              ),
  .lsu_biu_arvalid              (lsu_biu_arvalid             ),
  .lsu_biu_stb_awaddr           (lsu_biu_stb_awaddr          ),
  .lsu_biu_stb_awburst          (lsu_biu_stb_awburst         ),
  .lsu_biu_stb_awcache          (lsu_biu_stb_awcache         ),
  .lsu_biu_stb_awid             (lsu_biu_stb_awid            ),
  .lsu_biu_stb_awlen            (lsu_biu_stb_awlen           ),
  .lsu_biu_stb_awprot           (lsu_biu_stb_awprot          ),
  .lsu_biu_stb_awsize           (lsu_biu_stb_awsize          ),
  .lsu_biu_stb_awuser           (lsu_biu_stb_awuser          ),
  .lsu_biu_stb_awvalid          (lsu_biu_stb_awvalid         ),
  .lsu_biu_stb_wdata            (lsu_biu_stb_wdata           ),
  .lsu_biu_stb_wlast            (lsu_biu_stb_wlast           ),
  .lsu_biu_stb_wstrb            (lsu_biu_stb_wstrb           ),
  .lsu_biu_stb_wvalid           (lsu_biu_stb_wvalid          ),
  .lsu_biu_vb_awaddr            (lsu_biu_vb_awaddr           ),
  .lsu_biu_vb_awburst           (lsu_biu_vb_awburst          ),
  .lsu_biu_vb_awcache           (lsu_biu_vb_awcache          ),
  .lsu_biu_vb_awid              (lsu_biu_vb_awid             ),
  .lsu_biu_vb_awlen             (lsu_biu_vb_awlen            ),
  .lsu_biu_vb_awprot            (lsu_biu_vb_awprot           ),
  .lsu_biu_vb_awsize            (lsu_biu_vb_awsize           ),
  .lsu_biu_vb_awvalid           (lsu_biu_vb_awvalid          ),
  .lsu_biu_vb_wdata             (lsu_biu_vb_wdata            ),
  .lsu_biu_vb_wlast             (lsu_biu_vb_wlast            ),
  .lsu_biu_vb_wstrb             (lsu_biu_vb_wstrb            ),
  .lsu_biu_vb_wvalid            (lsu_biu_vb_wvalid           ),
  .lsu_cp0_dcache_read_data     (lsu_cp0_dcache_read_data    ),
  .lsu_cp0_dcache_read_data_vld (lsu_cp0_dcache_read_data_vld),
  .lsu_cp0_fence_ack            (lsu_cp0_fence_ack           ),
  .lsu_cp0_icc_done             (lsu_cp0_icc_done            ),
  .lsu_cp0_sync_ack             (lsu_cp0_sync_ack            ),
  .lsu_dtu_debug_info           (lsu_dtu_debug_info          ),
  .lsu_dtu_halt_info            (lsu_dtu_halt_info           ),
  .lsu_dtu_last_check           (lsu_dtu_last_check          ),
  .lsu_dtu_ldst_addr            (lsu_dtu_ldst_addr           ),
  .lsu_dtu_ldst_addr_vld        (lsu_dtu_ldst_addr_vld       ),
  .lsu_dtu_ldst_bytes_vld       (lsu_dtu_ldst_bytes_vld      ),
  .lsu_dtu_ldst_data            (lsu_dtu_ldst_data           ),
  .lsu_dtu_ldst_data_vld        (lsu_dtu_ldst_data_vld       ),
  .lsu_dtu_ldst_type            (lsu_dtu_ldst_type           ),
  .lsu_dtu_mem_access_size      (lsu_dtu_mem_access_size     ),
  .lsu_fp_data_grant            (lsu_fp_data_grant           ),
  .lsu_hpcp_cache_read_access   (lsu_hpcp_cache_read_access  ),
  .lsu_hpcp_cache_read_miss     (lsu_hpcp_cache_read_miss    ),
  .lsu_hpcp_cache_write_access  (lsu_hpcp_cache_write_access ),
  .lsu_hpcp_cache_write_miss    (lsu_hpcp_cache_write_miss   ),
  .lsu_hpcp_inst_store          (lsu_hpcp_inst_store         ),
  .lsu_hpcp_unalign_inst        (lsu_hpcp_unalign_inst       ),
  .vlsu_vs_idle                 (rvv_vs_idle                 ),
  .lsu_idu_full                 (lsu_idu_full_lsu            ),
  .lsu_idu_global_full          (lsu_idu_global_full         ),
  .lsu_iu_ex2_data              (lsu_iu_ex2_data             ),
  .lsu_iu_ex2_data_vld          (lsu_iu_ex2_data_vld         ),
  .lsu_iu_ex2_dest_reg          (lsu_iu_ex2_dest_reg         ),
  .lsu_mmu_abort                (lsu_mmu_abort               ),
  .lsu_mmu_bus_error            (lsu_mmu_bus_error           ),
  .lsu_mmu_data                 (lsu_mmu_data                ),
  .lsu_mmu_data_vld             (lsu_mmu_data_vld            ),
  .lsu_mmu_priv_mode            (lsu_mmu_priv_mode           ),
  .lsu_mmu_st_inst              (lsu_mmu_st_inst             ),
  .lsu_mmu_va                   (lsu_mmu_va                  ),
  .lsu_mmu_va_vld               (lsu_mmu_va_vld              ),
  .lsu_rtu_async_expt_vld       (lsu_rtu_async_expt_vld      ),
  .lsu_rtu_async_ld_inst        (lsu_rtu_async_ld_inst       ),
  .lsu_rtu_async_tval           (lsu_rtu_async_tval          ),
  .lsu_rtu_ex1_buffer_vld       (lsu_rtu_ex1_buffer_vld      ),
  .lsu_rtu_ex1_cmplt            (lsu_rtu_ex1_cmplt           ),
  .lsu_rtu_ex1_cmplt_dp         (lsu_rtu_ex1_cmplt_dp        ),
  .lsu_rtu_ex1_cmplt_for_pcgen  (lsu_rtu_ex1_cmplt_for_pcgen ),
  .lsu_rtu_ex1_data             (lsu_rtu_ex1_data            ),
  .lsu_rtu_ex1_dest_reg         (lsu_rtu_ex1_dest_reg        ),
  .lsu_rtu_ex1_expt_tval        (lsu_rtu_ex1_expt_tval       ),
  .lsu_rtu_ex1_expt_vec         (lsu_rtu_ex1_expt_vec        ),
  .lsu_rtu_ex1_expt_vld         (lsu_rtu_ex1_expt_vld        ),
  .lsu_rtu_ex1_fs_dirty         (lsu_rtu_ex1_fs_dirty        ),
  .lsu_rtu_ex1_halt_info        (lsu_rtu_ex1_halt_info       ),
  .lsu_rtu_ex1_inst_len         (lsu_rtu_ex1_inst_len        ),
  .lsu_rtu_ex1_inst_split       (lsu_rtu_ex1_inst_split      ),
  .lsu_rtu_ex1_tval2_vld        (lsu_rtu_ex1_tval2_vld       ),
  .lsu_rtu_ex1_vs_dirty         (lsu_rtu_ex1_vs_dirty        ),
  .lsu_rtu_ex1_vstart           (lsu_rtu_ex1_vstart          ),
  .lsu_rtu_ex1_vstart_vld       (lsu_rtu_ex1_vstart_vld      ),
  .lsu_rtu_ex1_wb_dp            (lsu_rtu_ex1_wb_dp           ),
  .lsu_rtu_ex1_wb_vld           (lsu_rtu_ex1_wb_vld          ),
  .lsu_fp_squash                (lsu_fp_squash                ),
  .lsu_rtu_ex2_data             (lsu_rtu_ex2_data            ),
  .lsu_rtu_ex2_data_vld         (lsu_rtu_ex2_data_vld        ),
  .lsu_rtu_ex2_dest_reg         (lsu_rtu_ex2_dest_reg        ),
  .lsu_rtu_ex2_tval2            (lsu_rtu_ex2_tval2           ),
  .lsu_rtu_no_op                (lsu_rtu_no_op               ),
  .lsu_rtu_wb_data              (lsu_rtu_wb_data             ),
  .lsu_rtu_wb_dest_reg          (lsu_rtu_wb_dest_reg         ),
  .lsu_rtu_wb_vld               (lsu_rtu_wb_vld              ),
  .lsu_vlsu_bytes_vld           (lsu_vlsu_bytes_vld          ),
  .lsu_vlsu_data                (lsu_vlsu_data               ),
  .lsu_vlsu_data_grant          (lsu_vlsu_data_grant         ),
  .lsu_vlsu_data_tag            (lsu_vlsu_data_tag           ),
  .lsu_vlsu_data_vld            (lsu_vlsu_data_vld           ),
  .lsu_vlsu_dc_create_vld       (lsu_vlsu_dc_create_vld      ),
  .lsu_vlsu_dc_fld_req          (lsu_vlsu_dc_fld_req         ),
  .lsu_vlsu_dc_fof              (lsu_vlsu_dc_fof             ),
  .lsu_vlsu_dc_sew              (lsu_vlsu_dc_sew             ),
  .lsu_vlsu_dc_split_cnt        (lsu_vlsu_dc_split_cnt       ),
  .lsu_vlsu_dc_stall            (lsu_vlsu_dc_stall           ),
  .lsu_vlsu_dest_reg            (lsu_vlsu_dest_reg           ),
  .lsu_vlsu_expt_vld            (lsu_vlsu_expt_vld           ),
  .lsu_vlsu_expt_tag            (lsu_vlsu_expt_tag           ),
  .lsu_rvv_expt_vld             (lsu_rvv_expt_vld            ),
  .lsu_vlsu_expt_tval           (lsu_vlsu_expt_tval          ),
  .lsu_vlsu_expt_vec            (lsu_vlsu_expt_vec           ),
  .lsu_vlsu_func                (lsu_vlsu_func               ),
  .lsu_vlsu_sew                 (lsu_vlsu_sew                ),
  .lsu_vlsu_split_last          (lsu_vlsu_split_last         ),
  .lsu_vlsu_st_expt             (lsu_vlsu_st_expt            ),
  .lsu_vlsu_st_offset           (lsu_vlsu_st_offset          ),
  .lsu_vlsu_st_sew              (lsu_vlsu_st_sew             ),
  .lsu_vlsu_st_size             (lsu_vlsu_st_size            ),
  .vlsu_abort                   (rvv_lsu_seq_abort           ),
  .vlsu_beat_tag                (rvv_seq_beat_tag            ),
  .vlsu_stage_tag               (rvv_seq_stage_tag           ),
  .vlsu_beat_create             (rvv_seq_beat_create         ),
  .lsu_vlsu_wdata_take          (rvv_seq_data_taken          ),
  .lsu_vlsu_st_accepted         (rvv_seq_st_accepted         ),
  .lsu_vlsu_stage_busy          (rvv_seq_stage_busy          ),
  .lsu_vlsu_vl_update           (lsu_vlsu_vl_update          ),
  .lsu_vlsu_vl_upval            (lsu_vlsu_vl_upval           ),
  .mmu_lsu_access_fault         (mmu_lsu_access_fault        ),
  .mmu_lsu_buf                  (mmu_lsu_buf                 ),
  .mmu_lsu_ca                   (mmu_lsu_ca                  ),
  .mmu_lsu_data_req             (mmu_lsu_data_req            ),
  .mmu_lsu_data_req_addr        (mmu_lsu_data_req_addr       ),
  .mmu_lsu_data_req_size        (mmu_lsu_data_req_size       ),
  .mmu_lsu_pa                   (mmu_lsu_pa                  ),
  .mmu_lsu_pa_vld               (mmu_lsu_pa_vld              ),
  .mmu_lsu_page_fault           (mmu_lsu_page_fault          ),
  .mmu_lsu_sec                  (mmu_lsu_sec                 ),
  .mmu_lsu_sh                   (mmu_lsu_sh                  ),
  .mmu_lsu_so                   (mmu_lsu_so                  ),
  .pad_yy_icg_scan_en           (pad_yy_icg_scan_en          ),
  .rtu_lsu_async_expt_ack       (rtu_lsu_async_expt_ack      ),
  .rtu_lsu_expt_ack             (rtu_lsu_expt_ack            ),
  .rtu_lsu_expt_exit            (rtu_lsu_expt_exit           ),
  .rtu_yy_xx_async_flush        (rtu_yy_xx_async_flush       ),
  .rtu_yy_xx_dbgon              (rtu_yy_xx_dbgon             ),
  .rtu_yy_xx_flush              (rtu_yy_xx_flush             ),
  .vlsu_buf_stall               (vlsu_buf_stall              ),
  .vlsu_dtu_data                (vlsu_dtu_data               ),
  .vlsu_dtu_data_vld            (vlsu_dtu_data_vld           ),
  .vlsu_dtu_data_vld_gate       (vlsu_dtu_data_vld_gate      ),
  .vlsu_lsu_data_shift          (vlsu_lsu_data_shift         ),
  .vlsu_lsu_data_vld            (vlsu_lsu_data_vld           ),
  .vlsu_lsu_fwd_data            (vlsu_lsu_fwd_data           ),
  .vlsu_lsu_fwd_dest_reg        (vlsu_lsu_fwd_dest_reg       ),
  .vlsu_lsu_fwd_vld             (vlsu_lsu_fwd_vld            ),
  .vlsu_lsu_src2_depd           (vlsu_lsu_src2_depd          ),
  .vlsu_lsu_src2_reg            (vlsu_lsu_src2_reg           ),
  .vlsu_lsu_vsew                (vlsu_lsu_vsew               ),
  .vlsu_elem_mode               (vlsu_elem_mode              ),
  .vlsu_elem_offset             (vlsu_elem_offset            ),
  .vlsu_lsu_wdata               (vlsu_lsu_wdata              ),
  .vlsu_xx_no_op                (vlsu_xx_no_op               )
);


//==========================================================
//  Instance aq_cp0_top sub module 
//==========================================================
// &Instance("aq_cp0_top"); @71
aq_cp0_top  x_aq_cp0_top (
  .biu_cp0_coreid               (biu_cp0_coreid              ),
  .biu_cp0_me_int               (biu_cp0_me_int              ),
  .biu_cp0_ms_int               (biu_cp0_ms_int              ),
  .biu_cp0_mt_int               (biu_cp0_mt_int              ),
  .biu_cp0_rvba                 (biu_cp0_rvba                ),
  .biu_cp0_se_int               (biu_cp0_se_int              ),
  .biu_cp0_ss_int               (biu_cp0_ss_int              ),
  .biu_cp0_st_int               (biu_cp0_st_int              ),
  .cp0_biu_icg_en               (cp0_biu_icg_en              ),
  .cp0_biu_lpmd_b               (cp0_biu_lpmd_b              ),
  .cp0_dtu_addr                 (cp0_dtu_addr                ),
  .cp0_dtu_debug_info           (cp0_dtu_debug_info          ),
  .cp0_dtu_icg_en               (cp0_dtu_icg_en              ),
  .cp0_dtu_mexpt_vld            (cp0_dtu_mexpt_vld           ),
  .cp0_dtu_pcfifo_frz           (cp0_dtu_pcfifo_frz          ),
  .cp0_dtu_rreg                 (cp0_dtu_rreg                ),
  .cp0_dtu_satp                 (cp0_dtu_satp                ),
  .cp0_dtu_wdata                (cp0_dtu_wdata               ),
  .cp0_dtu_wreg                 (cp0_dtu_wreg                ),
  .cp0_hpcp_icg_en              (cp0_hpcp_icg_en             ),
  .cp0_hpcp_index               (cp0_hpcp_index              ),
  .cp0_hpcp_int_off_vld         (cp0_hpcp_int_off_vld        ),
  .cp0_hpcp_mcntwen             (cp0_hpcp_mcntwen            ),
  .cp0_hpcp_pmdm                (cp0_hpcp_pmdm               ),
  .cp0_hpcp_pmds                (cp0_hpcp_pmds               ),
  .cp0_hpcp_pmdu                (cp0_hpcp_pmdu               ),
  .cp0_hpcp_sync_stall_vld      (cp0_hpcp_sync_stall_vld     ),
  .cp0_hpcp_wdata               (cp0_hpcp_wdata              ),
  .cp0_hpcp_wreg                (cp0_hpcp_wreg               ),
  .cp0_idu_cskyee               (cp0_idu_cskyee              ),
  .cp0_idu_dis_fence_in_dbg     (cp0_idu_dis_fence_in_dbg    ),
  .cp0_idu_frm                  (cp0_idu_frm                 ),
  .cp0_idu_fs                   (cp0_idu_fs                  ),
  .cp0_idu_icg_en               (cp0_idu_icg_en              ),
  .cp0_idu_issue_stall          (cp0_idu_issue_stall         ),
  .cp0_idu_ucme                 (cp0_idu_ucme                ),
  .cp0_idu_vill                 (cp0_idu_vill                ),
  .cp0_idu_vl_zero              (cp0_idu_vl_zero             ),
  .cp0_idu_vl                   (cp0_idu_vl                  ),
  .cp0_idu_vlmul                (cp0_idu_vlmul               ),
  .cp0_idu_vs                   (cp0_idu_vs                  ),
  .cp0_idu_vsetvl_dis_stall     (cp0_idu_vsetvl_dis_stall    ),
  .cp0_idu_vsew                 (cp0_idu_vsew                ),
  .cp0_idu_vstart               (cp0_idu_vstart              ),
  .cp0_idu_vxrm                 (cp0_idu_vxrm                ),
  .cp0_ifu_bht_en               (cp0_ifu_bht_en              ),
  .cp0_ifu_bht_inv              (cp0_ifu_bht_inv             ),
  .cp0_ifu_btb_clr              (cp0_ifu_btb_clr             ),
  .cp0_ifu_btb_en               (cp0_ifu_btb_en              ),
  .cp0_ifu_icache_en            (cp0_ifu_icache_en           ),
  .cp0_ifu_icache_inv_addr      (cp0_ifu_icache_inv_addr     ),
  .cp0_ifu_icache_inv_req       (cp0_ifu_icache_inv_req      ),
  .cp0_ifu_icache_inv_type      (cp0_ifu_icache_inv_type     ),
  .cp0_ifu_icache_pref_en       (cp0_ifu_icache_pref_en      ),
  .cp0_ifu_icache_read_index    (cp0_ifu_icache_read_index   ),
  .cp0_ifu_icache_read_req      (cp0_ifu_icache_read_req     ),
  .cp0_ifu_icache_read_tag      (cp0_ifu_icache_read_tag     ),
  .cp0_ifu_icache_read_way      (cp0_ifu_icache_read_way     ),
  .cp0_ifu_icg_en               (cp0_ifu_icg_en              ),
  .cp0_ifu_in_lpmd              (cp0_ifu_in_lpmd             ),
  .cp0_ifu_iwpe                 (cp0_ifu_iwpe                ),
  .cp0_ifu_lpmd_req             (cp0_ifu_lpmd_req            ),
  .cp0_ifu_ras_en               (cp0_ifu_ras_en              ),
  .cp0_ifu_rst_inv_done         (cp0_ifu_rst_inv_done        ),
  .cp0_iu_icg_en                (cp0_iu_icg_en               ),
  .cp0_lsu_amr                  (cp0_lsu_amr                 ),
  .cp0_lsu_dcache_en            (cp0_lsu_dcache_en           ),
  .cp0_lsu_dcache_pref_dist     (cp0_lsu_dcache_pref_dist    ),
  .cp0_lsu_dcache_pref_en       (cp0_lsu_dcache_pref_en      ),
  .cp0_lsu_dcache_read_idx      (cp0_lsu_dcache_read_idx     ),
  .cp0_lsu_dcache_read_req      (cp0_lsu_dcache_read_req     ),
  .cp0_lsu_dcache_read_type     (cp0_lsu_dcache_read_type    ),
  .cp0_lsu_dcache_read_way      (cp0_lsu_dcache_read_way     ),
  .cp0_lsu_dcache_wa            (cp0_lsu_dcache_wa           ),
  .cp0_lsu_dcache_wb            (cp0_lsu_dcache_wb           ),
  .cp0_lsu_fence_req            (cp0_lsu_fence_req           ),
  .cp0_lsu_icc_addr             (cp0_lsu_icc_addr            ),
  .cp0_lsu_icc_op               (cp0_lsu_icc_op              ),
  .cp0_lsu_icc_req              (cp0_lsu_icc_req             ),
  .cp0_lsu_icc_type             (cp0_lsu_icc_type            ),
  .cp0_lsu_icg_en               (cp0_lsu_icg_en              ),
  .cp0_lsu_mm                   (cp0_lsu_mm                  ),
  .cp0_lsu_mpp                  (cp0_lsu_mpp                 ),
  .cp0_lsu_mprv                 (cp0_lsu_mprv                ),
  .cp0_lsu_sync_req             (cp0_lsu_sync_req            ),
  .cp0_lsu_we_en                (cp0_lsu_we_en               ),
  .cp0_mmu_addr                 (cp0_mmu_addr                ),
  .cp0_mmu_icg_en               (cp0_mmu_icg_en              ),
  .cp0_mmu_lpmd_req             (cp0_mmu_lpmd_req            ),
  .cp0_mmu_maee                 (cp0_mmu_maee                ),
  .cp0_mmu_mxr                  (cp0_mmu_mxr                 ),
  .cp0_mmu_ptw_en               (cp0_mmu_ptw_en              ),
  .cp0_mmu_satp_data            (cp0_mmu_satp_data           ),
  .cp0_mmu_satp_wen             (cp0_mmu_satp_wen            ),
  .cp0_mmu_sum                  (cp0_mmu_sum                 ),
  .cp0_mmu_tlb_all_inv          (cp0_mmu_tlb_all_inv         ),
  .cp0_mmu_tlb_asid             (cp0_mmu_tlb_asid            ),
  .cp0_mmu_tlb_asid_all_inv     (cp0_mmu_tlb_asid_all_inv    ),
  .cp0_mmu_tlb_va               (cp0_mmu_tlb_va              ),
  .cp0_mmu_tlb_va_all_inv       (cp0_mmu_tlb_va_all_inv      ),
  .cp0_mmu_tlb_va_asid_inv      (cp0_mmu_tlb_va_asid_inv     ),
  .cp0_mmu_wdata                (cp0_mmu_wdata               ),
  .cp0_mmu_wreg                 (cp0_mmu_wreg                ),
  .cp0_pmp_addr                 (cp0_pmp_addr                ),
  .cp0_pmp_icg_en               (cp0_pmp_icg_en              ),
  .cp0_pmp_wdata                (cp0_pmp_wdata               ),
  .cp0_pmp_wreg                 (cp0_pmp_wreg                ),
  .cp0_rtu_ex1_chgflw           (cp0_rtu_ex1_chgflw          ),
  .cp0_rtu_ex1_chgflw_pc        (cp0_rtu_ex1_chgflw_pc       ),
  .cp0_rtu_ex1_cmplt            (cp0_rtu_ex1_cmplt           ),
  .cp0_rtu_ex1_cmplt_dp         (cp0_rtu_ex1_cmplt_dp        ),
  .cp0_rtu_ex1_expt_tval        (cp0_rtu_ex1_expt_tval       ),
  .cp0_rtu_ex1_expt_vec         (cp0_rtu_ex1_expt_vec        ),
  .cp0_rtu_ex1_expt_vld         (cp0_rtu_ex1_expt_vld        ),
  .cp0_rtu_ex1_flush            (cp0_rtu_ex1_flush           ),
  .cp0_rtu_ex1_halt_info        (cp0_rtu_ex1_halt_info       ),
  .cp0_rtu_ex1_inst_dret        (cp0_rtu_ex1_inst_dret       ),
  .cp0_rtu_ex1_inst_ebreak      (cp0_rtu_ex1_inst_ebreak     ),
  .cp0_rtu_ex1_inst_len         (cp0_rtu_ex1_inst_len        ),
  .cp0_rtu_ex1_inst_mret        (cp0_rtu_ex1_inst_mret       ),
  .cp0_rtu_ex1_inst_split       (cp0_rtu_ex1_inst_split      ),
  .cp0_rtu_ex1_inst_sret        (cp0_rtu_ex1_inst_sret       ),
  .cp0_rtu_ex1_vs_dirty         (cp0_rtu_ex1_vs_dirty        ),
  .cp0_rtu_ex1_vs_dirty_dp      (cp0_rtu_ex1_vs_dirty_dp     ),
  .cp0_rtu_ex1_wb_data          (cp0_rtu_ex1_wb_data         ),
  .cp0_rtu_ex1_wb_dp            (cp0_rtu_ex1_wb_dp           ),
  .cp0_rtu_ex1_wb_preg          (cp0_rtu_ex1_wb_preg         ),
  .cp0_rtu_ex1_wb_vld           (cp0_rtu_ex1_wb_vld          ),
  .cp0_rtu_fence_idle           (cp0_rtu_fence_idle          ),
  .cp0_rtu_icg_en               (cp0_rtu_icg_en              ),
  .cp0_rtu_in_lpmd              (cp0_rtu_in_lpmd             ),
  .cp0_rtu_int_vld              (cp0_rtu_int_vld             ),
  .cp0_rtu_trap_pc              (cp0_rtu_trap_pc             ),
  .cp0_rtu_vstart_eq_0          (cp0_rtu_vstart_eq_0         ),
  .cp0_vpu_icg_en               (cp0_vpu_icg_en              ),
  .cp0_vpu_xx_bf16              (cp0_vpu_xx_bf16             ),
  .cp0_vpu_xx_dqnan             (cp0_vpu_xx_dqnan            ),
  .cp0_vpu_xx_rm                (cp0_vpu_xx_rm               ),
  .cp0_xx_mrvbr                 (cp0_xx_mrvbr                ),
  .cp0_yy_clk_en                (cp0_yy_clk_en               ),
  .cp0_yy_priv_mode             (cp0_yy_priv_mode            ),
  .cpurst_b                     (cpurst_b                    ),
  .dtu_cp0_dcsr_mprven          (dtu_cp0_dcsr_mprven         ),
  .dtu_cp0_dcsr_prv             (dtu_cp0_dcsr_prv            ),
  .dtu_cp0_rdata                (dtu_cp0_rdata               ),
  .dtu_cp0_wake_up              (dtu_cp0_wake_up             ),
  .forever_cpuclk               (forever_cpuclk              ),
  .hpcp_cp0_data                (hpcp_cp0_data               ),
  .hpcp_cp0_int_vld             (hpcp_cp0_int_vld            ),
  .hpcp_cp0_sce                 (hpcp_cp0_sce                ),
  .idu_cp0_ex1_dp_sel           (idu_cp0_ex1_dp_sel          ),
  .idu_cp0_ex1_dst0_reg         (idu_cp0_ex1_dst0_reg        ),
  .idu_cp0_ex1_expt_acc_error   (idu_cp0_ex1_expt_acc_error  ),
  .idu_cp0_ex1_expt_high        (idu_cp0_ex1_expt_high       ),
  .idu_cp0_ex1_expt_illegal     (idu_cp0_ex1_expt_illegal    ),
  .idu_cp0_ex1_expt_page_fault  (idu_cp0_ex1_expt_page_fault ),
  .idu_cp0_ex1_func             (idu_cp0_ex1_func            ),
  .idu_cp0_ex1_gateclk_sel      (idu_cp0_ex1_gateclk_sel     ),
  .idu_cp0_ex1_halt_info        (idu_cp0_ex1_halt_info       ),
  .idu_cp0_ex1_length           (idu_cp0_ex1_length          ),
  .idu_cp0_ex1_opcode           (idu_cp0_ex1_opcode          ),
  .idu_cp0_ex1_sel              (idu_cp0_ex1_sel             ),
  .idu_cp0_ex1_split            (idu_cp0_ex1_split           ),
  .idu_cp0_ex1_src0_data        (idu_cp0_ex1_src0_data       ),
  .idu_cp0_ex1_src1_data        (idu_cp0_ex1_src1_data       ),
  .ifu_cp0_bht_inv_done         (ifu_cp0_bht_inv_done        ),
  .ifu_cp0_icache_inv_done      (ifu_cp0_icache_inv_done     ),
  .ifu_cp0_icache_read_data     (ifu_cp0_icache_read_data    ),
  .ifu_cp0_icache_read_data_vld (ifu_cp0_icache_read_data_vld),
  .ifu_cp0_rst_inv_req          (ifu_cp0_rst_inv_req         ),
  .ifu_cp0_warm_up              (ifu_cp0_warm_up             ),
  .ifu_yy_xx_no_op              (ifu_yy_xx_no_op             ),
  .iu_cp0_ex1_cur_pc            (iu_cp0_ex1_cur_pc           ),
  .lsu_cp0_dcache_read_data     (lsu_cp0_dcache_read_data    ),
  .lsu_cp0_dcache_read_data_vld (lsu_cp0_dcache_read_data_vld),
  .lsu_cp0_fence_ack            (lsu_cp0_fence_ack           ),
  .lsu_cp0_icc_done             (lsu_cp0_icc_done            ),
  .lsu_cp0_sync_ack             (lsu_cp0_sync_ack            ),
  .mmu_cp0_cmplt                (mmu_cp0_cmplt               ),
  .mmu_cp0_data                 (mmu_cp0_data                ),
  .mmu_cp0_tlb_inv_done         (mmu_cp0_tlb_inv_done        ),
  .mmu_yy_xx_no_op              (mmu_yy_xx_no_op             ),
  .pad_yy_icg_scan_en           (pad_yy_icg_scan_en          ),
  .pmp_cp0_data                 (pmp_cp0_data                ),
  .rtu_cp0_epc                  (rtu_cp0_epc                 ),
  .rtu_cp0_exit_debug           (rtu_cp0_exit_debug          ),
  .rtu_cp0_fflags               (rtu_cp0_fflags              ),
  .rtu_cp0_fflags_updt          (rtu_cp0_fflags_updt         ),
  .rtu_cp0_fs_dirty_updt        (rtu_cp0_fs_dirty_updt       ),
  .rtu_cp0_fs_dirty_updt_dp     (rtu_cp0_fs_dirty_updt_dp    ),
  .rtu_cp0_tval                 (rtu_cp0_tval                ),
  .rtu_cp0_vl                   (rtu_cp0_vl                  ),
  .rtu_cp0_vl_vld               (rtu_cp0_vl_vld              ),
  .rtu_cp0_vs_dirty_updt        (rtu_cp0_vs_dirty_updt       ),
  .rtu_cp0_vs_dirty_updt_dp     (rtu_cp0_vs_dirty_updt_dp    ),
  .rtu_cp0_vstart               (rtu_cp0_vstart              ),
  .rtu_cp0_vstart_vld           (rtu_cp0_vstart_vld          ),
  .rtu_cp0_vxsat                (rtu_cp0_vxsat               ),
  .rtu_cp0_vxsat_vld            (rtu_cp0_vxsat_vld           ),
  .rvv_vxsat_set                (rvv_unit_vxsat_set          ),
  .rvv_vstart_clear             (rvv_normal_complete         ),
  .rvv_lsu_vl_we                (rvv_lsu_seq_fof_vl_we && rvv_mem_via_lsu),
  .rvv_lsu_vl_data              (rvv_lsu_seq_fof_vl_data     ),
  .rtu_yy_xx_dbgon              (rtu_yy_xx_dbgon             ),
  .rtu_yy_xx_expt_int           (rtu_yy_xx_expt_int          ),
  .rtu_yy_xx_expt_vec           (rtu_yy_xx_expt_vec          ),
  .rtu_yy_xx_expt_vld           (rtu_yy_xx_expt_vld          ),
  .rtu_yy_xx_flush              (rtu_yy_xx_flush             ),
  .rvv_cp0_unit_wait            (rvv_cp0_unit_wait           ),
  .rvv_misa_vector              (rvv_misa_vector             ),
  .vector_fp_en                 (rvv_vector_fp_ufma          ),
  .sysio_cp0_apb_base           (sysio_cp0_apb_base          ),
  .vidu_cp0_vid_fof_vld         (vidu_cp0_vid_fof_vld        )
);


//==========================================================
//  Instance aq_rtu_top sub module 
//==========================================================
// &Instance("aq_rtu_top"); @76
aq_rtu_top  x_aq_rtu_top (
  .cp0_rtu_ex1_chgflw            (cp0_rtu_ex1_chgflw           ),
  .cp0_rtu_ex1_chgflw_pc         (cp0_rtu_ex1_chgflw_pc        ),
  .cp0_rtu_ex1_cmplt             (cp0_rtu_ex1_cmplt            ),
  .cp0_rtu_ex1_cmplt_dp          (cp0_rtu_ex1_cmplt_dp         ),
  .cp0_rtu_ex1_expt_tval         (cp0_rtu_ex1_expt_tval        ),
  .cp0_rtu_ex1_expt_vec          (cp0_rtu_ex1_expt_vec         ),
  .cp0_rtu_ex1_expt_vld          (cp0_rtu_ex1_expt_vld         ),
  .cp0_rtu_ex1_flush             (cp0_rtu_ex1_flush            ),
  .cp0_rtu_ex1_halt_info         (cp0_rtu_ex1_halt_info        ),
  .cp0_rtu_ex1_inst_dret         (cp0_rtu_ex1_inst_dret        ),
  .cp0_rtu_ex1_inst_ebreak       (cp0_rtu_ex1_inst_ebreak      ),
  .cp0_rtu_ex1_inst_len          (cp0_rtu_ex1_inst_len         ),
  .cp0_rtu_ex1_inst_mret         (cp0_rtu_ex1_inst_mret        ),
  .cp0_rtu_ex1_inst_split        (cp0_rtu_ex1_inst_split       ),
  .cp0_rtu_ex1_inst_sret         (cp0_rtu_ex1_inst_sret        ),
  .cp0_rtu_ex1_vs_dirty          (cp0_rtu_ex1_vs_dirty         ),
  .cp0_rtu_ex1_vs_dirty_dp       (cp0_rtu_ex1_vs_dirty_dp      ),
  .cp0_rtu_ex1_wb_data           (cp0_rtu_ex1_wb_data          ),
  .cp0_rtu_ex1_wb_dp             (cp0_rtu_ex1_wb_dp            ),
  .cp0_rtu_ex1_wb_preg           (cp0_rtu_ex1_wb_preg          ),
  .cp0_rtu_ex1_wb_vld            (cp0_rtu_ex1_wb_vld           ),
  .cp0_rtu_fence_idle            (cp0_rtu_fence_idle           ),
  .cp0_rtu_icg_en                (cp0_rtu_icg_en               ),
  .cp0_rtu_in_lpmd               (cp0_rtu_in_lpmd              ),
  .cp0_rtu_int_vld               (cp0_rtu_int_vld              ),
  .cp0_rtu_trap_pc               (cp0_rtu_trap_pc              ),
  .cp0_rtu_vstart_eq_0           (cp0_rtu_vstart_eq_0          ),
  .cp0_yy_clk_en                 (cp0_yy_clk_en                ),
  .cpurst_b                      (cpurst_b                     ),
  .dtu_rtu_async_halt_req        (dtu_rtu_async_halt_req       ),
  .dtu_rtu_dpc                   (dtu_rtu_dpc                  ),
  .dtu_rtu_ebreak_action         (dtu_rtu_ebreak_action        ),
  .dtu_rtu_int_mask              (dtu_rtu_int_mask             ),
  .dtu_rtu_pending_tval          (dtu_rtu_pending_tval         ),
  .dtu_rtu_resume_req            (dtu_rtu_resume_req           ),
  .dtu_rtu_step_en               (dtu_rtu_step_en              ),
  .dtu_rtu_sync_flush            (dtu_rtu_sync_flush           ),
  .dtu_rtu_sync_halt_req         (dtu_rtu_sync_halt_req        ),
  .forever_cpuclk                (forever_cpuclk               ),
  .hpcp_rtu_cnt_en               (hpcp_rtu_cnt_en              ),
  .ifu_rtu_reset_halt_req        (ifu_rtu_reset_halt_req       ),
  .ifu_rtu_warm_up               (ifu_rtu_warm_up              ),
  .iu_rtu_depd_lsu_chgflow_vld   (iu_rtu_depd_lsu_chgflow_vld  ),
  .iu_rtu_depd_lsu_next_pc       (iu_rtu_depd_lsu_next_pc      ),
  .iu_rtu_div_data               (iu_rtu_div_data              ),
  .iu_rtu_div_preg               (iu_rtu_div_preg              ),
  .iu_rtu_div_wb_dp              (iu_rtu_div_wb_dp             ),
  .iu_rtu_div_wb_vld             (iu_rtu_div_wb_vld            ),
  .iu_rtu_ex1_alu_cmplt          (iu_rtu_ex1_alu_cmplt         ),
  .iu_rtu_ex1_alu_cmplt_dp       (iu_rtu_ex1_alu_cmplt_dp      ),
  .iu_rtu_ex1_alu_data           (iu_rtu_ex1_alu_data          ),
  .iu_rtu_ex1_alu_inst_len       (iu_rtu_ex1_alu_inst_len      ),
  .iu_rtu_ex1_alu_inst_split     (iu_rtu_ex1_alu_inst_split    ),
  .iu_rtu_ex1_alu_preg           (iu_rtu_ex1_alu_preg          ),
  .iu_rtu_ex1_alu_wb_dp          (iu_rtu_ex1_alu_wb_dp         ),
  .iu_rtu_ex1_alu_wb_vld         (iu_rtu_ex1_alu_wb_vld        ),
  .iu_rtu_ex1_bju_cmplt          (iu_rtu_ex1_bju_cmplt         ),
  .iu_rtu_ex1_bju_cmplt_dp       (iu_rtu_ex1_bju_cmplt_dp      ),
  .iu_rtu_ex1_bju_data           (iu_rtu_ex1_bju_data          ),
  .iu_rtu_ex1_bju_inst_len       (iu_rtu_ex1_bju_inst_len      ),
  .iu_rtu_ex1_bju_preg           (iu_rtu_ex1_bju_preg          ),
  .iu_rtu_ex1_bju_wb_dp          (iu_rtu_ex1_bju_wb_dp         ),
  .iu_rtu_ex1_bju_wb_vld         (iu_rtu_ex1_bju_wb_vld        ),
  .iu_rtu_ex1_branch_inst        (iu_rtu_ex1_branch_inst       ),
  .iu_rtu_ex1_cur_pc             (iu_rtu_ex1_cur_pc_rtu       ),
  .iu_rtu_ex1_div_cmplt          (iu_rtu_ex1_div_cmplt         ),
  .iu_rtu_ex1_div_cmplt_dp       (iu_rtu_ex1_div_cmplt_dp      ),
  .iu_rtu_ex1_mul_cmplt          (iu_rtu_ex1_mul_cmplt         ),
  .iu_rtu_ex1_mul_cmplt_dp       (iu_rtu_ex1_mul_cmplt_dp      ),
  .iu_rtu_ex1_next_pc            (iu_rtu_ex1_next_pc           ),
  .iu_rtu_ex2_bju_ras_mispred    (iu_rtu_ex2_bju_ras_mispred   ),
  .iu_rtu_ex3_mul_data           (iu_rtu_ex3_mul_data          ),
  .iu_rtu_ex3_mul_preg           (iu_rtu_ex3_mul_preg          ),
  .iu_rtu_ex3_mul_wb_vld         (iu_rtu_ex3_mul_wb_vld        ),
  .iu_xx_no_op                   (iu_xx_no_op                  ),
  .lsu_rtu_async_expt_vld        (lsu_rtu_async_expt_vld       ),
  .lsu_rtu_async_ld_inst         (lsu_rtu_async_ld_inst        ),
  .lsu_rtu_async_tval            (lsu_rtu_async_tval           ),
  .lsu_rtu_ex1_buffer_vld        (lsu_rtu_ex1_buffer_vld       ),
  .lsu_rtu_ex1_cmplt             (lsu_rtu_ex1_cmplt_eff       ),
  .lsu_rtu_ex1_cmplt_dp          (lsu_rtu_ex1_cmplt_dp_eff    ),
  .lsu_rtu_ex1_cmplt_for_pcgen   (lsu_rtu_ex1_cmplt_for_pcgen_eff),
  .lsu_rtu_ex1_data              (lsu_rtu_ex1_data             ),
  .lsu_rtu_ex1_dest_reg          (lsu_rtu_ex1_dest_reg         ),
  .lsu_rtu_ex1_expt_tval         (lsu_rtu_ex1_expt_tval_eff   ),
  .lsu_rtu_ex1_expt_vec          (lsu_rtu_ex1_expt_vec_eff    ),
  .lsu_rtu_ex1_expt_vld          (lsu_rtu_ex1_expt_vld_eff    ),
  .lsu_rtu_ex1_fs_dirty          (lsu_rtu_ex1_fs_dirty_eff    ),
  .lsu_rtu_ex1_halt_info         (lsu_rtu_ex1_halt_info_eff   ),
  .lsu_rtu_ex1_inst_len          (lsu_rtu_ex1_inst_len_eff    ),
  .lsu_rtu_ex1_inst_split        (lsu_rtu_ex1_inst_split_eff  ),
  .lsu_rtu_ex1_tval2_vld         (lsu_rtu_ex1_tval2_vld_eff   ),
  .lsu_rtu_ex1_vs_dirty          (lsu_rtu_ex1_vs_dirty_eff    ),
  .lsu_rtu_ex1_vstart            (lsu_rtu_ex1_vstart_eff      ),
  .lsu_rtu_ex1_vstart_vld        (lsu_rtu_ex1_vstart_vld_eff  ),
  .lsu_rtu_ex1_wb_dp             (lsu_rtu_ex1_wb_dp            ),
  .lsu_rtu_ex1_wb_vld            (lsu_rtu_ex1_wb_vld           ),
  .lsu_rtu_ex2_data              (lsu_rtu_ex2_data             ),
  .lsu_rtu_ex2_data_vld          (lsu_rtu_ex2_data_vld         ),
  .lsu_rtu_ex2_dest_reg          (lsu_rtu_ex2_dest_reg         ),
  .lsu_rtu_ex2_tval2             (lsu_rtu_ex2_tval2            ),
  .lsu_rtu_no_op                 (lsu_rtu_no_op & !fp_ld_arb_hold_busy & !fp_ld_arb_wb_vld),
  .lsu_rtu_wb_data               (lsu_rtu_wb_data              ),
  .lsu_rtu_wb_dest_reg           (lsu_rtu_wb_dest_reg          ),
  .lsu_rtu_wb_vld                (lsu_rtu_wb_vld               ),
  .mmu_xx_mmu_en                 (mmu_xx_mmu_en                ),
  .pad_yy_icg_scan_en            (pad_yy_icg_scan_en           ),
  .rtu_cp0_epc                   (rtu_cp0_epc                  ),
  .rtu_cp0_exit_debug            (rtu_cp0_exit_debug           ),
  .rtu_cp0_fflags                (rtu_cp0_fflags               ),
  .rtu_cp0_fflags_updt           (rtu_cp0_fflags_updt          ),
  .rtu_cp0_fs_dirty_updt         (rtu_cp0_fs_dirty_updt        ),
  .rtu_cp0_fs_dirty_updt_dp      (rtu_cp0_fs_dirty_updt_dp     ),
  .rtu_cp0_tval                  (rtu_cp0_tval                 ),
  .rtu_cp0_vl                    (rtu_cp0_vl                   ),
  .rtu_cp0_vl_vld                (rtu_cp0_vl_vld               ),
  .rtu_cp0_vs_dirty_updt         (rtu_cp0_vs_dirty_updt        ),
  .rtu_cp0_vs_dirty_updt_dp      (rtu_cp0_vs_dirty_updt_dp     ),
  .rtu_cp0_vstart                (rtu_cp0_vstart               ),
  .rtu_cp0_vstart_vld            (rtu_cp0_vstart_vld           ),
  .rtu_cp0_vxsat                 (rtu_cp0_vxsat                ),
  .rtu_cp0_vxsat_vld             (rtu_cp0_vxsat_vld            ),
  .rtu_cpu_no_retire             (rtu_cpu_no_retire            ),
  .rtu_dtu_debug_info            (rtu_dtu_debug_info           ),
  .rtu_dtu_dpc                   (rtu_dtu_dpc                  ),
  .rtu_dtu_halt_ack              (rtu_dtu_halt_ack             ),
  .rtu_dtu_pending_ack           (rtu_dtu_pending_ack          ),
  .rtu_dtu_retire_chgflw         (rtu_dtu_retire_chgflw        ),
  .rtu_dtu_retire_debug_expt_vld (rtu_dtu_retire_debug_expt_vld),
  .rtu_dtu_retire_halt_info      (rtu_dtu_retire_halt_info     ),
  .rtu_dtu_retire_mret           (rtu_dtu_retire_mret          ),
  .rtu_dtu_retire_next_pc        (rtu_dtu_retire_next_pc       ),
  .rtu_dtu_retire_sret           (rtu_dtu_retire_sret          ),
  .rtu_dtu_retire_vld            (rtu_dtu_retire_vld           ),
  .rtu_dtu_tval                  (rtu_dtu_tval                 ),
  .rtu_hpcp_int_vld              (rtu_hpcp_int_vld             ),
  .rtu_hpcp_retire_inst_vld      (rtu_hpcp_retire_inst_vld     ),
  .rtu_hpcp_retire_pc            (rtu_hpcp_retire_pc           ),
  .rtu_idu_commit                (rtu_idu_commit               ),
  .rtu_idu_commit_for_bju        (rtu_idu_commit_for_bju       ),
  .rtu_idu_flush_fe              (rtu_idu_flush_fe             ),
  .rtu_idu_flush_stall           (rtu_idu_flush_stall          ),
  .rtu_idu_flush_wbt             (rtu_idu_flush_wbt            ),
  .rtu_idu_fwd0_data             (rtu_idu_fwd0_data            ),
  .rtu_idu_fwd0_reg              (rtu_idu_fwd0_reg             ),
  .rtu_idu_fwd0_vld              (rtu_idu_fwd0_vld             ),
  .rtu_idu_fwd1_data             (rtu_idu_fwd1_data            ),
  .rtu_idu_fwd1_reg              (rtu_idu_fwd1_reg             ),
  .rtu_idu_fwd1_vld              (rtu_idu_fwd1_vld             ),
  .rtu_idu_fwd2_data             (rtu_idu_fwd2_data            ),
  .rtu_idu_fwd2_reg              (rtu_idu_fwd2_reg             ),
  .rtu_idu_fwd2_vld              (rtu_idu_fwd2_vld             ),
  .rtu_idu_pipeline_empty        (rtu_idu_pipeline_empty       ),
  .rtu_idu_wb0_data              (rtu_idu_wb0_data             ),
  .rtu_idu_wb0_reg               (rtu_idu_wb0_reg              ),
  .rtu_idu_wb0_vld               (rtu_idu_wb0_vld              ),
  .rtu_idu_wb1_data              (rtu_idu_wb1_data             ),
  .rtu_idu_wb1_reg               (rtu_idu_wb1_reg              ),
  .rtu_idu_wb1_vld               (rtu_idu_wb1_vld              ),
  .rtu_ifu_chgflw_pc             (rtu_ifu_chgflw_pc            ),
  .rtu_ifu_chgflw_vld            (rtu_ifu_chgflw_vld           ),
  .rtu_ifu_dbg_mask              (rtu_ifu_dbg_mask             ),
  .rtu_ifu_flush_fe              (rtu_ifu_flush_fe             ),
  .rtu_iu_div_wb_grant           (rtu_iu_div_wb_grant          ),
  .rtu_iu_ex1_cmplt              (rtu_iu_ex1_cmplt             ),
  .rtu_iu_ex1_cmplt_dp           (rtu_iu_ex1_cmplt_dp          ),
  .rtu_iu_ex1_inst_len           (rtu_iu_ex1_inst_len          ),
  .rtu_iu_ex1_inst_split         (rtu_iu_ex1_inst_split        ),
  .rtu_iu_ex2_cur_pc             (rtu_iu_ex2_cur_pc            ),
  .rtu_iu_ex2_next_pc            (rtu_iu_ex2_next_pc           ),
  .rtu_iu_mul_wb_grant           (rtu_iu_mul_wb_grant          ),
  .rtu_lsu_async_expt_ack        (rtu_lsu_async_expt_ack       ),
  .rtu_lsu_expt_ack              (rtu_lsu_expt_ack             ),
  .rtu_lsu_expt_exit             (rtu_lsu_expt_exit            ),
  .rtu_mmu_bad_vpn               (rtu_mmu_bad_vpn              ),
  .rtu_mmu_expt_vld              (rtu_mmu_expt_vld             ),
  .rtu_pad_halted                (rtu_pad_halted               ),
  .rtu_pad_retire                (rtu_pad_retire               ),
  .rtu_pad_retire_pc             (rtu_pad_retire_pc            ),
  .rtu_vidu_flush_wbt            (rtu_vidu_flush_wbt           ),
  .rtu_vpu_gpr_wb_grnt           (rtu_vpu_gpr_wb_grnt          ),
  .rtu_yy_xx_async_flush         (rtu_yy_xx_async_flush        ),
  .rtu_yy_xx_dbgon               (rtu_yy_xx_dbgon              ),
  .rtu_yy_xx_expt_int            (rtu_yy_xx_expt_int           ),
  .rtu_yy_xx_expt_vec            (rtu_yy_xx_expt_vec           ),
  .rtu_yy_xx_expt_vld            (rtu_yy_xx_expt_vld           ),
  .rtu_yy_xx_flush               (rtu_yy_xx_flush              ),
  .rtu_yy_xx_flush_fe            (rtu_yy_xx_flush_fe           ),
  .vidu_rtu_no_op                (vidu_rtu_no_op               ),
  .vlsu_rtu_vl_updt_data         (vlsu_rtu_vl_updt_data        ),
  .vlsu_rtu_vl_updt_vld          (vlsu_rtu_vl_updt_vld         ),
  .vpu_rtu_ex1_cmplt             (vpu_rtu_ex1_cmplt            ),
  .vpu_rtu_ex1_cmplt_dp          (vpu_rtu_ex1_cmplt_dp         ),
  .vpu_rtu_ex1_expt_tval         (vpu_rtu_ex1_expt_tval        ),
  .vpu_rtu_ex1_expt_vec          (vpu_rtu_ex1_expt_vec         ),
  .vpu_rtu_ex1_expt_vld          (vpu_rtu_ex1_expt_vld         ),
  .vpu_rtu_ex1_fp_dirty          (vpu_rtu_ex1_fp_dirty         ),
  .vpu_rtu_ex1_vec_dirty         (vpu_rtu_ex1_vec_dirty        ),
  .vpu_rtu_fflag                 (vpu_rtu_fflag                ),
  .vpu_rtu_fflag_vld             (vpu_rtu_fflag_vld            ),
  .vpu_rtu_gpr_wb_data           (vpu_rtu_gpr_wb_data          ),
  .vpu_rtu_gpr_wb_index          (vpu_rtu_gpr_wb_index         ),
  .vpu_rtu_gpr_wb_req            (vpu_rtu_gpr_wb_req           ),
  .vpu_rtu_no_op                 (vpu_rtu_no_op                )
);

aq_rvv_vec_scoreboard x_aq_rvv_vec_scoreboard (
    .rvv_clk(forever_cpuclk), .cpurst_b(cpurst_b), .flush(rtu_yy_xx_flush),
    .issue_valid(rvv_issue_fire || rvv_mem_issue),
    .issue_vd(rvv_idu_vd), .issue_vlmul(cp0_idu_vlmul),
    .complete_valid(rvv_unit_inst_done || rvv_unit_trap_valid ||
                     rvv_mem_done || rvv_mem_trap),
    .issue_ok(rvv_vec_score_ok), .busy(rvv_vec_score_busy),
    .active_vd(rvv_vec_active_vd), .active_vlmul(rvv_vec_active_lm)
);

aq_rvv_idu_ex1_pack x_aq_rvv_idu_ex1_pack (
    .payload(idu_vidu_ex1_inst_data),
    .raw_inst(idu_vidu_ex1_raw_inst),
    .pc_pred(ifu_iu_ex1_pc_pred),
    .inst(rvv_idu_ex1_inst),
    .pc(rvv_idu_ex1_pc),
    .vd(rvv_idu_vd),
    .vs1(rvv_idu_vs1),
    .vs2(rvv_idu_vs2),
    .rs1_data(rvv_idu_rs1_data),
    .rs1_is_x0(rvv_idu_rs1_is_x0)
);

//==============================================================================
// P2g-3d-2b-1: vector-unit footprint
//
// The vector unit consumes the IDU ex1 issue (not an IFU side tap), the
// CP0 vset state and the vector scoreboard.  Completion and precise trap
// are mapped onto the legacy VPU->RTU interface below.
//==============================================================================
wire                 rvv_unit_inst_ready;
wire                 rvv_mem_inst;
wire                 rvv_mem_issue;
wire                 rvv_mem_busy;
wire                 rvv_mem_done;
// RVV 1.0: vstart is cleared by any vector instruction that completes
// normally, whether it executed in the arithmetic engine or the memory
// unit (including the vl = 0 / vstart >= vl no-op cases).
wire                 rvv_normal_complete = rvv_unit_inst_done || rvv_mem_done;
wire                 rvv_mem_trap;
wire                 rvv_issue_score_ok;
wire [3:0]           rvv_ext_we;
wire [23:0]          rvv_ext_wr_row;
wire [255:0]         rvv_ext_wr_data;
wire [3:0]           rvv_ext_rd_en;
wire [23:0]          rvv_ext_rd_row;
wire                 rvv_memu_v0_we;
wire [1:0]           rvv_memu_v0_beat;
wire [63:0]          rvv_memu_v0_data;
wire                 rvv_mem_v0_we;
wire [1:0]           rvv_mem_v0_beat;
wire [63:0]          rvv_mem_v0_data;
wire                 rvv_unit_inst_done;
wire                 rvv_unit_vxsat_set;   // sticky saturation from the engine
// R2b step 1: the vector access sequencer that will own the AG's vector side.
// Only wired up here; seq_start is held low so the AG stays idle.
wire                 rvv_lsu_seq_req;        // one pulse: take this access
wire                 rvv_lsu_seq_start;      // the sequencer's own AG start
wire                 rvv_lsu_seq_store;
wire [7:0]           rvv_lsu_seq_vl;
wire [6:0]           rvv_lsu_seq_vstart;
wire [1:0]           rvv_lsu_seq_sew;    // M0 (2dz): the descriptor's captured EEW
wire                 rvv_lsu_seq_elem_mode;    // M3 (2e2): element-walk mode
wire [63:0]          rvv_lsu_seq_elem_offset;  // M3: current element byte offset
wire                 rvv_lsu_seq_ack;
wire                 rvv_lsu_seq_busy;
wire                 rvv_lsu_seq_pend;
wire                 rvv_lsu_seq_handover;   // 2dn: the seq's handover window
wire                 rvv_lsu_seq_drift;     // 2do: the seq's deficit window
wire                 rvv_vs_idle;
wire                 rvv_lsu_seq_done;
wire                 rvv_lsu_seq_trap;
wire [7:0]           rvv_lsu_seq_vl_upval;
// M4 (2e3): the sequencer's fault packet and local walk abort.
wire [4:0]           rvv_lsu_seq_trap_cause;
wire [39:0]          rvv_lsu_seq_trap_tval;
wire [39:0]          rvv_lsu_seq_pc;
wire                 rvv_lsu_seq_abort;
wire                 rvv_lsu_seq_fof_vl_we;
wire [7:0]           rvv_lsu_seq_fof_vl_data;
wire                 rvv_lsu_trap_pkt;
wire                 rvv_lsu_freeze;
wire                 rvv_retire_hold;
reg                  rvv_lsu_trap_hold;
wire [39:0]          iu_rtu_ex1_cur_pc_rtu;
wire                 lsu_rtu_ex1_cmplt_eff;
wire                 lsu_rtu_ex1_cmplt_dp_eff;
wire                 lsu_rtu_ex1_cmplt_for_pcgen_eff;
wire                 lsu_rtu_ex1_expt_vld_eff;
wire [4:0]           lsu_rtu_ex1_expt_vec_eff;
wire [39:0]          lsu_rtu_ex1_expt_tval_eff;
wire [6:0]           lsu_rtu_ex1_vstart_eff;
wire                 lsu_rtu_ex1_vstart_vld_eff;
wire                 lsu_rtu_ex1_inst_len_eff;
wire                 lsu_rtu_ex1_inst_split_eff;
wire                 lsu_rtu_ex1_tval2_vld_eff;
wire                 lsu_rtu_ex1_fs_dirty_eff;
wire                 lsu_rtu_ex1_vs_dirty_eff;
wire [21:0]          lsu_rtu_ex1_halt_info_eff;
wire                 rvv_unit_trap_valid;
wire [63:0]          rvv_unit_mcause;
wire [63:0]          rvv_unit_mepc;
wire [63:0]          rvv_unit_mtval;
wire                 rvv_unit_busy;
wire                 rvv_cp0_unit_wait;   // 2dn: iui's wait for a VPU straggler
wire [255:0]         rvv_unit_ext_rd_data;
// Scalar-destination vector moves (vmv.x.s/vfmv.f.s): p2g holds the result
// request until the integer or FP writeback port accepts it.
wire                 rvv_swb_req, rvv_swb_fp;
wire [4:0]           rvv_swb_reg;
wire [63:0]          rvv_swb_data;
wire                 rvv_swb_ready;
wire                 rvv_swb_gpr_active, rvv_swb_fp_active;
wire scalar_mdu_valid, scalar_mdu_ready;
wire [3:0] scalar_mdu_op;
wire [2:0] scalar_mdu_sew;
wire [63:0] scalar_mdu_a, scalar_mdu_b, scalar_mdu_c;
wire scalar_mdu_resp_valid, scalar_mdu_resp_ready;
wire [63:0] scalar_mdu_resp_data;
wire vec_mdu_valid, vec_mdu_ready;
wire [3:0] vec_mdu_op;
wire [2:0] vec_mdu_sew;
wire [63:0] vec_mdu_a, vec_mdu_b, vec_mdu_c;
wire vec_mdu_resp_valid, vec_mdu_resp_ready;
wire [63:0] vec_mdu_resp_data;
wire vec_vf_req_valid, vec_vf_req_ready;
wire [2:0] vec_vf_req_mode;
wire [63:0] vec_vf_req_a, vec_vf_req_b;
wire vec_vf_resp_valid, vec_vf_resp_ready;
wire [127:0] vec_vf_resp_prod;

aq_rvv_shared_mdu x_aq_rvv_shared_mdu (
    .rvv_clk(forever_cpuclk), .cpurst_b(cpurst_b), .flush(rtu_yy_xx_flush),
    .scalar_valid(scalar_mdu_valid), .scalar_ready(scalar_mdu_ready),
    .scalar_op(scalar_mdu_op), .scalar_sew(scalar_mdu_sew),
    .scalar_a(scalar_mdu_a), .scalar_b(scalar_mdu_b), .scalar_c(scalar_mdu_c),
    .scalar_resp_valid(scalar_mdu_resp_valid), .scalar_resp_ready(scalar_mdu_resp_ready),
    .scalar_resp_data(scalar_mdu_resp_data),
    .vec_valid(vec_mdu_valid), .vec_ready(vec_mdu_ready),
    .vec_op(vec_mdu_op), .vec_sew(vec_mdu_sew),
    .vec_a(vec_mdu_a), .vec_b(vec_mdu_b), .vec_c(vec_mdu_c),
    .vec_resp_valid(vec_mdu_resp_valid), .vec_resp_ready(vec_mdu_resp_ready),
    .vec_resp_data(vec_mdu_resp_data),
    // A4 scalar FP client (aq_rvv_scalar_fma inside x_aq_vpu_top)
    .fp_req_valid(ufma_fp_req_valid), .fp_req_ready(ufma_fp_req_ready),
    .fp_req_mode(ufma_fp_req_mode), .fp_req_a(ufma_fp_req_a), .fp_req_b(ufma_fp_req_b),
    .fp_resp_valid(ufma_fp_resp_valid), .fp_resp_ready(ufma_fp_resp_ready), .fp_resp_prod(ufma_fp_resp_prod),
    // vector FP client (kernel c2)
    .vf_req_valid(vec_vf_req_valid), .vf_req_ready(vec_vf_req_ready),
    .vf_req_mode(vec_vf_req_mode), .vf_req_a(vec_vf_req_a), .vf_req_b(vec_vf_req_b),
    .vf_resp_valid(vec_vf_resp_valid), .vf_resp_ready(vec_vf_resp_ready), .vf_resp_prod(vec_vf_resp_prod)
);
// One VRF port owner at a time; IDU holds EX1 until this accept condition.
// The sequencer's captured-but-not-yet-walking access is in flight too: its
// walk fires only when the AG is free, so capture and start are not the same
// cycle, and rvv_lsu_seq_busy is low for that whole window.  Measured: vadd
// read v2 while the second vle32.v's walk was still waiting for the AG, so
// v3 = v1+0 and the R2 store signature read out0 = {1,2} (r2b_beat_delivery
// 2dm).  The 0.7.1 memory unit has no such window -- it is busy the cycle it
// is issued -- so this term is the switch-ON path's equivalent of the busy
// term above it.  The LSU slot's own gate (lsu_idu_full) already carries both
// terms; only the vector dispatch path needed the pend half.
//----------------------------------------------------------
// A5 vector .vf scalar FP operand (P4)
//----------------------------------------------------------
// The architectural FPR readout is combinational out of the VIDU
// file (write-through for same-cycle writes).  The one hazard the
// readout cannot cover is the writeback presentation cycle of a
// scalar FP load or F5 result: the WBT entry already reads clean
// while the value only exists on the forward bus, exactly as in
// the scalar dispatch datapath.  The mux and the stall replicate
// that contract:
//   * forward hit this cycle   -> forward data, no stall
//   * any FP writeback entry outstanding, or an FP instruction
//     dispatching into VIDU this cycle (its WBT entry only exists
//     from the next cycle on)  -> hold the vector in EX1
//   * otherwise                -> the readout is architectural
// OPFVF (vector-scalar FP, .vf) funct3 is 3'b101 per the OP-V encoding;
// 3'b001 is OPFVV (.vv).  Getting this wrong leaves .vf scalar reads
// completely unordered -- the hazard never engages and the readout sees
// the register's old value.
wire        rvv_opfvf      = rvv_idu_ex1_inst[6:0] == 7'b1010111
                             && rvv_idu_ex1_inst[14:12] == 3'b101;
wire        rvv_fp_fwd_hit = vpu_vidu_fp_fwd_vld
                             && vpu_vidu_fp_fwd_reg == rvv_idu_ex1_inst[19:15];
wire        rvv_vf_fp_stall = rvv_vector_fp_ufma && rvv_opfvf
                              && vidu_vec_fp_wb_hazard && !rvv_fp_fwd_hit;
wire [63:0] rvv_vf_fp_rs1   = rvv_fp_fwd_hit ? vpu_vidu_fp_fwd_data
                                             : vidu_vec_fprd_data;

assign idu_rvv_ready = !rvv_mem_busy && !rvv_unit_busy && rvv_unit_inst_ready
                    && !(rvv_mem_via_lsu && rvv_lsu_seq_pend)
                    && !rvv_vf_fp_stall;
assign rvv_mem_inst = (rvv_idu_ex1_inst[6:0] == 7'b0000111) ||
                      (rvv_idu_ex1_inst[6:0] == 7'b0100111);
assign rvv_issue_score_ok = rvv_vec_score_ok;
assign rvv_issue_fire = idu_rvv_issue && idu_rvv_ready
                     && rvv_vec_score_ok && !rvv_mem_inst;
// A vector access is issued to exactly one of the two engines: the LSU's own
// EX1 slot takes it when the switch is on, the 0.7.1 memory unit when it is not.
assign rvv_mem_issue  = idu_rvv_issue && idu_rvv_ready
                     && rvv_vec_score_ok && rvv_mem_inst && !rvv_mem_via_lsu;

aq_rvv_p2g_core_if #(.VLEN(128), .NBEATS(2), .ROW_W(6), .TAG_W(8),
                     .EXTERNAL_MDU(1))
  x_aq_rvv_p2g_core_if (
    .rvv_clk              (forever_cpuclk      ),
    .cpurst_b             (cpurst_b            ),
    .mdu_req_valid        (vec_mdu_valid       ),
    .mdu_req_ready        (vec_mdu_ready       ),
    .mdu_req_op           (vec_mdu_op          ),
    .mdu_req_sew          (vec_mdu_sew         ),
    .mdu_req_a            (vec_mdu_a           ),
    .mdu_req_b            (vec_mdu_b           ),
    .mdu_req_c            (vec_mdu_c           ),
    .mdu_resp_valid       (vec_mdu_resp_valid  ),
    .mdu_resp_ready       (vec_mdu_resp_ready  ),
    .mdu_resp_data        (vec_mdu_resp_data   ),
    .vf_req_valid         (vec_vf_req_valid    ),
    .vf_req_ready         (vec_vf_req_ready    ),
    .vf_req_mode          (vec_vf_req_mode     ),
    .vf_req_a             (vec_vf_req_a        ),
    .vf_req_b             (vec_vf_req_b        ),
    .vf_resp_valid        (vec_vf_resp_valid   ),
    .vf_resp_ready        (vec_vf_resp_ready   ),
    .vf_resp_prod         (vec_vf_resp_prod    ),
    .flush                (rtu_yy_xx_flush     ),
    .inst_valid           (rvv_issue_fire      ),
    .inst_ready           (rvv_unit_inst_ready ),
    .inst                 (rvv_idu_ex1_inst     ),
    // Actual EX1 architectural PC, not aq_rvv_idu_ex1_pack's pc_pred port:
    // that port is IFU RAS predicted PC (only updated on predicts), so
    // p2g trap EPCs would otherwise carry 0 for ordinary vector instructions.
    .pc                   ({24'b0, iu_rtu_ex1_cur_pc}),
    .rs1_data             (rvv_idu_rs1_data     ),
    .fp_rs1_data          (rvv_vf_fp_rs1       ),
    .rs1_is_x0            (rvv_idu_rs1_is_x0   ),
    .uimm                 (5'b0                ),
    .use_cp0_state        (1'b1                ),
    .cp0_vill             (cp0_idu_vill        ),
    .cp0_vsew             (cp0_idu_vsew        ),
    .cp0_vlmul            (cp0_idu_vlmul       ),
    .cp0_vstart           (cp0_idu_vstart      ),
    .cp0_vxrm             (cp0_idu_vxrm        ),
    .cp0_frm              (cp0_idu_frm         ),
    .cp0_fs               (cp0_idu_fs          ),
    .vector_fp_en         (rvv_vector_fp_ufma  ),
    .cp0_vl               (cp0_idu_vl          ),
    .inst_done            (rvv_unit_inst_done  ),
    .vxsat_set            (rvv_unit_vxsat_set  ),
    .p2g_frm              (                    ),
    .p2g_rtu_fflag_vld    (p2g_rtu_fflag_vld   ),
    .p2g_rtu_fflag        (p2g_rtu_fflag       ),
    .scalar_wb_req        (rvv_swb_req         ),
    .scalar_wb_fp         (rvv_swb_fp          ),
    .scalar_wb_reg        (rvv_swb_reg         ),
    .scalar_wb_data       (rvv_swb_data        ),
    .scalar_wb_ready      (rvv_swb_ready       ),
    .trap_valid           (rvv_unit_trap_valid ),
    .mcause               (rvv_unit_mcause     ),
    .mepc                 (rvv_unit_mepc       ),
    .mtval                (rvv_unit_mtval      ),
    .busy                 (rvv_unit_busy       ),
    .ext_we               (rvv_ext_we          ),
    .ext_wr_row           (rvv_ext_wr_row      ),
    .ext_wr_data          (rvv_ext_wr_data     ),
    .ext_rd_en            (rvv_ext_rd_en       ),
    .ext_rd_row           (rvv_ext_rd_row      ),
    .ext_rd_data          (rvv_unit_ext_rd_data),
    .rf_rd_en             (rvv_rf_rd_en        ),
    .rf_rd_row            (rvv_rf_rd_row       ),
    .rf_rd_data           (rvv_rf_rd_data      ),
    .rf_we                (rvv_rf_we           ),
    .rf_wr_row            (rvv_rf_wr_row       ),
    .rf_wr_data           (rvv_rf_wr_data      ),
    .ext_v0_we            (rvv_mem_v0_we       ),
    .ext_v0_beat          (rvv_mem_v0_beat     ),
    .ext_v0_data          (rvv_mem_v0_data     )
  );

aq_rvv_mem_unit x_aq_rvv_mem_unit (
    .rvv_clk              (forever_cpuclk      ),
    .cpurst_b             (cpurst_b            ),
    .flush                (rtu_yy_xx_flush     ),
    .issue                (rvv_mem_issue       ),
    .inst                 (rvv_idu_ex1_inst    ),
    .base                 (rvv_idu_rs1_data    ),
    .vl                   (cp0_idu_vl          ),
    .vstart               (cp0_idu_vstart      ),
    .sew                  (cp0_idu_vsew        ),
    .vlmul                (cp0_idu_vlmul       ),
    .busy                 (rvv_memu_busy       ),
    .done                 (rvv_memu_done       ),
    .trap                 (rvv_mem_trap        ),
    .rf_we                (rvv_memu_ext_we     ),
    .rf_wr_row            (rvv_memu_ext_wr_row ),
    .rf_wr_data           (rvv_memu_ext_wr_data),
    .rf_rd_en             (rvv_memu_ext_rd_en  ),
    .rf_rd_row            (rvv_memu_ext_rd_row ),
    .rf_rd_data           (rvv_unit_ext_rd_data),
    .rf_v0_we             (rvv_memu_v0_we      ),
    .rf_v0_beat           (rvv_memu_v0_beat    ),
    .rf_v0_data           (rvv_memu_v0_data    ),
    .mem_req              (rvv_mem_req         ),
    .mem_we               (rvv_mem_we          ),
    .mem_addr             (rvv_mem_addr        ),
    .mem_wdata            (rvv_mem_wdata       ),
    .mem_wstrb            (rvv_mem_wstrb       ),
    .mem_ready            (rvv_mem_ready       ),
    .mem_rdata            (rvv_mem_rdata       ),
    .mem_rvalid           (rvv_mem_rvalid      )
);

//==============================================================================
//==============================================================================
// R2b -- the sequencer owns the RF port, its store data and the AG handshake.
//
// There used to be two walkers (aq_rvv_lsu_seq and aq_rvv_lsu_beat) and they
// could not be kept in step: whichever one an ack advanced, the other still
// counted.  The sequencer is the only one now.  It speaks the RF port in
// (register, beat) terms and the port wants one bank word:
//
//   bank = vreg[1:0] ^ vreg[3:2] ^ {1'b0,vreg[4]} ^ beat   (aq_rvv_math_rf_map.v:16-17)
//   row  = 8 + vreg[4:2]*NBEATS + beat
//   rf_rd_en  = 4'b0001 << bank                            (aq_rvv_mem_unit.v:109-110)
//   rf_rd_row = {18'b0, row} << (bank*6)
//
// aq_rvv_math_rf_map is the very instance aq_rvv_mem_unit uses, so handing down a
// raw register number and a beat and getting back the word some other client
// would have read is not a convention this file invents -- it is the only way to
// reach the same storage.  Read and write get their own map because a store reads
// and writes through different banks.
//
// With rvv_mem_via_lsu at 0 the sequencer is never started, so every mux below
// takes the 0.7.1 mem_unit side and the core is what it was.
//==============================================================================
// The R2b switch.  At 0 a vector access is the 0.7.1 memory unit's and the
// legacy VPU drives the LSU's vector side; at 1 both belong to the sequencer.
// Worth a net and not a literal because three separate decisions read it (the
// issue gate, the RF port, the store-data port) and they have to agree.
wire                 rvv_mem_via_lsu;
assign rvv_mem_via_lsu = (`RVV_MEM_VIA_LSU != 0);

// A4 scalar FP cutover switch: 1 routes scalar single/double
// FMUL/FMA through the shared-kernel aq_rvv_scalar_fma unit,
// 0 keeps everything on the legacy vfmau pipe.  Build with
// -DRVV_SCALAR_FP_UFMA=1 for the ON/OFF equivalence runs.
wire                 rvv_scalar_fp_ufma;
assign rvv_scalar_fp_ufma = (`RVV_SCALAR_FP_UFMA != 0);

// A5 vector FP enable switch: 1 lets vector FMUL/FMA uops enter the
// math engine, 0 keeps the pre-A5 behavior where they trap illegal.
// Build with -DRVV_VECTOR_FP_UFMA=1 for experiment builds.
wire                 rvv_vector_fp_ufma;
assign rvv_vector_fp_ufma = (`RVV_VECTOR_FP_UFMA != 0);

// p2g_rtu_fflag_vld pulses one cycle before p2g inst_done (and several cycles
// before a scalar-writeback S_WB completion), while the RTU's FS-dirty update
// is gated by that completion pulse.  Hold the FP-in-flight indication from
// the fflag pulse through the instruction's done pulse so the architectural
// FS state still goes Dirty for A5/vfmv scalar FP moves.
reg                  rvv_fp_dirty_hold;
always @(posedge forever_cpuclk or negedge cpurst_b) begin
    if (!cpurst_b)
        rvv_fp_dirty_hold <= 1'b0;
    else if (rtu_yy_xx_flush || rvv_unit_inst_done)
        rvv_fp_dirty_hold <= 1'b0;
    else if (p2g_rtu_fflag_vld && rvv_vector_fp_ufma)
        rvv_fp_dirty_hold <= 1'b1;
end

// ISA capability switch: 0 makes misa.V read 0, traps every vector opcode
// and every vector CSR, and keeps mstatus/sstatus.VS read-only Off so the
// advertised ISA matches the scalar core.  1 enables the experimental RVV
// subset and advertises misa.V for V-enabled bring-up builds.
wire                 rvv_misa_vector;
assign rvv_misa_vector = (`RVV_MISA_VECTOR != 0);

// kernel client-1 handshake between the shared product kernel
// (aq_rvv_shared_mdu) and the scalar FP unit inside the VPU
wire         ufma_fp_req_valid;
wire         ufma_fp_req_ready;
wire [2:0]   ufma_fp_req_mode;
wire [63:0]  ufma_fp_req_a;
wire [63:0]  ufma_fp_req_b;
wire         ufma_fp_resp_valid;
wire         ufma_fp_resp_ready;
wire [127:0] ufma_fp_resp_prod;

// The 0.7.1 VPU still owns the vector-access handshake nets, and it reports
// vlsu_buf_stall whenever its own VLSU buffer has something outstanding.  With
// the switch on it is no longer the one that services the access, so its buffer
// never drains and it holds the DC in reply (`dc_ld_reply`'s last term is
// dc_vfls & vlsu_buf_stall) -- one element is accepted, replied, re-presented,
// forever.  At 1 the stall is the sequencer's business, not the VPU's.
assign vlsu_buf_stall = rvv_mem_via_lsu ? 1'b0 : vlsu_buf_stall_vpu;

// the 0.7.1 memory unit's own RF port
wire [3:0]           rvv_memu_ext_we;
wire [23:0]          rvv_memu_ext_wr_row;
wire [255:0]         rvv_memu_ext_wr_data;
wire [3:0]           rvv_memu_ext_rd_en;
wire [23:0]          rvv_memu_ext_rd_row;
wire                 rvv_memu_busy;
wire                 rvv_memu_done;

// the sequencer's element port
wire                 rvv_seq_rd_en;
wire [4:0]           rvv_seq_rd_reg;
wire                 rvv_seq_rd_beat;
wire [63:0]          rvv_seq_rd_dw;
wire                 rvv_seq_we;
wire [4:0]           rvv_seq_wr_reg;
wire                 rvv_seq_wr_beat;
wire [63:0]          rvv_seq_wr_dw;
wire [7:0]           rvv_seq_wr_bytes;
wire [1:0]           rvv_seq_rd_bank;
wire [5:0]           rvv_seq_rd_row;
wire [1:0]           rvv_seq_wr_bank;
wire [5:0]           rvv_seq_wr_row;

// the sequencer's store-data port and its stall back to the AG
wire                 rvv_seq_st_vld;
wire [63:0]          rvv_seq_st_wdata;
wire [3:0]           rvv_seq_st_shift;
wire [4:0]           rvv_seq_st_reg;
wire [7:0]           rvv_seq_st_bytes;
wire                 rvv_seq_stall;
// The bridge owns the EX1 slot only when the RVV memory path is on and the slot holds a
// vector access.  Deriving this inside the AG from the function bits was wrong: every
// scalar float load and store (FUNC_FLW/FLD/FSW/FSD/FLH/FSH, and the C.* forms) has the
// same bit 10 set, so they were held to a vector beat request that never comes.
wire                 rvv_vlsu_owns_ex1;
assign rvv_vlsu_owns_ex1 = rvv_mem_via_lsu && rvv_lsu_ex1_vec;

// what the legacy VPU drives when the sequencer does not own the port
wire                 vpu_vlsu_data_vld;
wire [63:0]          vpu_vlsu_wdata;
wire [3:0]           vpu_vlsu_data_shift;
wire [4:0]           vpu_vlsu_src2_reg;
wire                 vpu_vlsu_src2_depd;
wire                 vpu_vlsu_fwd_vld;
wire [63:0]          vpu_vlsu_fwd_data;
wire [4:0]           vpu_vlsu_fwd_dest_reg;

aq_rvv_math_rf_map #(.VLEN(128), .NBEATS(2), .ROW_W(6)) x_rvv_seq_rd_map (
    .is_fp                (1'b0                  ),
    .reg_id               (rvv_seq_rd_reg        ),
    .beat                 ({1'b0, rvv_seq_rd_beat}),
    .bank                 (rvv_seq_rd_bank       ),
    .row                  (rvv_seq_rd_row        )
);

aq_rvv_math_rf_map #(.VLEN(128), .NBEATS(2), .ROW_W(6)) x_rvv_seq_wr_map (
    .is_fp                (1'b0                  ),
    .reg_id               (rvv_seq_wr_reg        ),
    .beat                 ({1'b0, rvv_seq_wr_beat}),
    .bank                 (rvv_seq_wr_bank       ),
    .row                  (rvv_seq_wr_row        )
);

// The port is one bank word wide, so the doubleword the sequencer asked for is
// the quarter of it the map selected.
assign rvv_seq_rd_dw = rvv_unit_ext_rd_data[rvv_seq_rd_bank*64 +: 64];

assign rvv_ext_rd_en   = rvv_mem_via_lsu
                       ? (rvv_seq_rd_en ? (4'b0001 << rvv_seq_rd_bank) : 4'b0)
                       : rvv_memu_ext_rd_en;
assign rvv_ext_rd_row  = rvv_mem_via_lsu
                       ? ({{18{1'b0}}, rvv_seq_rd_row} << (rvv_seq_rd_bank*6))
                       : rvv_memu_ext_rd_row;
assign rvv_ext_we      = rvv_mem_via_lsu
                       ? (rvv_seq_we ? (4'b0001 << rvv_seq_wr_bank) : 4'b0)
                       : rvv_memu_ext_we;
assign rvv_ext_wr_row  = rvv_mem_via_lsu
                       ? ({{18{1'b0}}, rvv_seq_wr_row} << (rvv_seq_wr_bank*6))
                       : rvv_memu_ext_wr_row;
assign rvv_ext_wr_data = rvv_mem_via_lsu
                       ? ({{192{1'b0}}, rvv_seq_wr_dw} << (rvv_seq_wr_bank*64))
                       : rvv_memu_ext_wr_data;

// The sequencer owns the instruction: one element finishing is not a vector
// access finishing.
assign rvv_mem_busy    = rvv_mem_via_lsu ? rvv_lsu_seq_busy : rvv_memu_busy;
assign rvv_mem_done    = rvv_mem_via_lsu ? rvv_lsu_seq_done : rvv_memu_done;

// 2dn: the unit op (vadd-class) outlives the vec-mem handover that released
// the scalar stream; the CP0's EX1 packet -- trap tick, csrw flush, any csr
// op -- is younger, so its completion waits for the straggler to fold first.
// The pcgen counter is then caught up when the packet completes and the
// packet's own raw stamp is correct (epc d0v2: the tick one cycle after the
// vadd's fold stamped 0xc4 from the counter, no window override needed).
assign rvv_cp0_unit_wait = rvv_mem_via_lsu
                        && (rvv_unit_busy || rvv_unit_inst_done);

// The v0 mask shadow follows every architectural write of v0.  The engine's
// own writeback reaches it inside aq_rvv_math_engine; the memory side reaches
// it only through ext_v0_* here.  Under the switch the sequencer's load RMW
// is that writer: the beat's merge writes the VRF through the ext port above,
// and the mask unit reads the shadow, not the VRF -- a vle32.v into v0 left
// the shadow stale and the following v0.t op ran with an all-inactive mask
// (measured: R3 beat 16, the masked vmul kept the old v3; 2dm).  Same
// per-beat shape as the memory unit's rf_v0_* drive, and the write is the
// RMW's merged doubleword, so unwritten lanes keep what the shadow holds.
assign rvv_mem_v0_we   = rvv_mem_via_lsu
                       ? (rvv_seq_we && (rvv_seq_wr_reg == 5'd0))
                       : rvv_memu_v0_we;
assign rvv_mem_v0_beat = rvv_mem_via_lsu
                       ? {1'b0, rvv_seq_wr_beat}
                       : rvv_memu_v0_beat;
assign rvv_mem_v0_data = rvv_mem_via_lsu ? rvv_seq_wr_dw : rvv_memu_v0_data;

// The LSU's vector store-data side.  A sequencer element is presented on wdata
// whole and already shifted (aq_rvv_lsu_wdata owns both), so the VPU-side source
// read, the dependency flag and the VPU-side forwarding all go away while the
// sequencer owns the port: there is no VPU register file to read from here and no
// later VPU instruction to forward from.
// ... and only for the accesses the sequencer actually owns.  Keying these on the
// mode alone took the store-data source away from every other user of the port,
// and the port's other user is the *scalar float store*: a real `fsd` decodes to
// FUNC_FSD (measured: idu_lsu_ex1_func = 0x709 for fsw), so the DC routes it down
// its vfls store path and asks vlsu_lsu_* for the data -- which with the switch on
// was the sequencer's, not busy for that access, so the data never came and the
// store never retired.  Measured with the switch on: fmv.w.x -> fsw, a delayed
// fld+fsd, and fld+fld+fadd.d+fsd all stall, while with the switch off the first
// two complete.  Ownership for the slot is idu_rvv_lsu_owns_ex1; the sequencer's
// own busy keeps its data source for the rest of a walk, after EX1 has moved on.
wire rvv_owns_lsu_wdata = rvv_mem_via_lsu & (idu_rvv_lsu_owns_ex1 | rvv_lsu_seq_busy);

// M4 (2e3): the sequencer's walk owns the architectural pipeline while it is
// running.  The vector memory instruction itself still completes at its AG
// handover (2dj/2dn) and the next instruction is already in IDU EX1 one cycle
// later; freezing the IDU dispatch from that cycle until the walk finishes
// (or its trap is flushed) means the walk is the only transaction in flight,
// so a later beat's fault can retire as a precise exception for the vector
// instruction itself.  trap_hold carries the freeze from the trap packet
// until flush_fe clears the held EX1 instruction.
assign rvv_lsu_freeze = rvv_mem_via_lsu && (rvv_lsu_seq_pend || rvv_lsu_seq_busy
                         || rvv_lsu_seq_trap || rvv_lsu_trap_hold
                         || rvv_lsu_seq_fof_vl_we);
// Experimental RVV arithmetic/vector-CSR ops complete asynchronously from the
// p2g engine, while the scalar RTU retires one instruction per EX1 completion
// pulse and advances the BJU PC counter using that pulse's instruction length.
// Letting the next scalar issue while p2g is busy makes its early completion
// pulse steal the vector op's retire slot/PC and mixes 16/32-bit lengths on a
// trap; on an interrupt the vector op is also flushed at the wrong EPC.
// Hold the younger EX1 instruction (and hence dispatch) until the p2g
// completion or trap pulse has retired the vector instruction.  The pulse
// cycle itself is included so the scalar cannot collide with it.  Gated by
// rvv_misa_vector so the committed OFF build is unchanged.
assign rvv_arith_freeze = rvv_misa_vector &&
                         (rvv_unit_busy || rvv_unit_inst_done
                          || rvv_unit_trap_valid);
// Dedicated retirement hold port on the IDU: vector walks and asynchronous
// p2g ops both borrow the scalar EX1 slot while they own retirement, but they
// are not LSU capacity.  Keep that contract on its own explicit interface
// instead of folding it into lsu_idu_global_full.
assign rvv_retire_hold = rvv_lsu_freeze || rvv_arith_freeze;
always @(posedge forever_cpuclk or negedge cpurst_b)
begin
    if (!cpurst_b)
        rvv_lsu_trap_hold <= 1'b0;
    else if (rvv_lsu_seq_trap)
        rvv_lsu_trap_hold <= 1'b1;
    else if (rtu_yy_xx_flush_fe || rtu_yy_xx_flush)
        rvv_lsu_trap_hold <= 1'b0;
end
// The fault packet rides the LSU ex1 exception road: one completion pulse,
// the latched cause/address, the captured vector instruction PC (EPC), and
// vl_upval as the resume vstart.  The effective-bus muxes below sit in front
// of the RTU instance only; the raw LSU outputs keep feeding the rest of the
// core unchanged.
// P0 FP/response safety: a scalar FP access is issued with a squash tag.
// The window is clear in normal operation and set from the cycle a
// trap/exception is detected until the architectural BE flush completes
// (generic CSR/branch/mret flush FE does not open it: the correct-path
// instruction after such a flush must execute, not be dropped; only trap
// squashing is tagged here).  An
// older committed access was tagged 0 at issue and still writes FPR; an
// access accepted in the window is tagged 1 and the DC drops it without
// LFB/STB/DA/FPR side effects.  rtu_yy_xx_flush (BE) clears the window so
// the handler's own FP accesses run normally.  The current LSU exception
// pulse is left out of the combinational term so a faulting unaligned
// access still reaches the DA exception path with tag 0; the register
// catches every instruction issued later.  Only the architectural trap
// pulses are terms: the raw IDU/CP0 decode-exception flags are levels that
// can stay asserted on non-trapping instructions, and the vector DA pulse
// also fires for fault-only-first partial completion.  The trap retire and
// the sequencer/unit trap pulses name real traps; the scalar pipeline's
// commit-clear and the vector freeze keep younger instructions from being
// issued before the registered window rises.
wire lsu_fp_squash_set = rtu_yy_xx_expt_vld
                       | rvv_unit_trap_valid
                       | (rvv_mem_via_lsu && rvv_lsu_seq_trap);
reg lsu_fp_squash_window;
always @(posedge forever_cpuclk or negedge cpurst_b)
begin
    if (!cpurst_b)
        lsu_fp_squash_window <= 1'b0;
    else if (rtu_yy_xx_flush)
        lsu_fp_squash_window <= 1'b0;
    else if (lsu_fp_squash_set)
        lsu_fp_squash_window <= 1'b1;
end
assign lsu_fp_squash = lsu_fp_squash_window
                     | rtu_yy_xx_expt_vld
                     | rvv_unit_trap_valid
                     | (rvv_mem_via_lsu && rvv_lsu_seq_trap);

assign rvv_lsu_trap_pkt = rvv_mem_via_lsu && rvv_lsu_seq_trap;
assign iu_rtu_ex1_cur_pc_rtu = rvv_lsu_trap_pkt ? rvv_lsu_seq_pc : iu_rtu_ex1_cur_pc;
assign lsu_rtu_ex1_cmplt_eff = lsu_rtu_ex1_cmplt | rvv_lsu_trap_pkt;
assign lsu_rtu_ex1_cmplt_dp_eff = lsu_rtu_ex1_cmplt_dp | rvv_lsu_trap_pkt;
assign lsu_rtu_ex1_cmplt_for_pcgen_eff = rvv_lsu_trap_pkt ? 1'b0
                                                          : lsu_rtu_ex1_cmplt_for_pcgen;
assign lsu_rtu_ex1_expt_vld_eff = rvv_lsu_trap_pkt ? 1'b1
                                                   : lsu_rtu_ex1_expt_vld;
assign lsu_rtu_ex1_expt_vec_eff = rvv_lsu_trap_pkt ? rvv_lsu_seq_trap_cause
                                                   : lsu_rtu_ex1_expt_vec;
assign lsu_rtu_ex1_expt_tval_eff = rvv_lsu_trap_pkt ? rvv_lsu_seq_trap_tval
                                                    : lsu_rtu_ex1_expt_tval;
assign lsu_rtu_ex1_vstart_vld_eff = rvv_lsu_trap_pkt ? 1'b1
                                                     : lsu_rtu_ex1_vstart_vld;
assign lsu_rtu_ex1_vstart_eff = rvv_lsu_trap_pkt ? rvv_lsu_seq_vl_upval[6:0]
                                                 : lsu_rtu_ex1_vstart;
assign lsu_rtu_ex1_inst_len_eff = rvv_lsu_trap_pkt ? 1'b1
                                                   : lsu_rtu_ex1_inst_len;
assign lsu_rtu_ex1_inst_split_eff = rvv_lsu_trap_pkt ? 1'b0
                                                     : lsu_rtu_ex1_inst_split;
assign lsu_rtu_ex1_tval2_vld_eff = rvv_lsu_trap_pkt ? 1'b0
                                                    : lsu_rtu_ex1_tval2_vld;
assign lsu_rtu_ex1_fs_dirty_eff = rvv_lsu_trap_pkt ? 1'b0
                                                   : lsu_rtu_ex1_fs_dirty;
assign lsu_rtu_ex1_vs_dirty_eff = rvv_lsu_trap_pkt ? 1'b0
                                                   : lsu_rtu_ex1_vs_dirty;
assign lsu_rtu_ex1_halt_info_eff = rvv_lsu_trap_pkt ? 22'b0
                                                    : lsu_rtu_ex1_halt_info;

assign vlsu_lsu_data_vld     = rvv_owns_lsu_wdata ? rvv_seq_st_vld   : vpu_vlsu_data_vld;
assign vlsu_lsu_wdata        = rvv_owns_lsu_wdata ? rvv_seq_st_wdata : vpu_vlsu_wdata;
// The vector element size the AG must lay its walk out in.  M0 (2dz): the
// sequencer's captured EEW, not live vtype.  The AG's only reader of this wire
// is the request-buffer create's ag_sew vector arm (aq_lsu_ag.v:756, latched
// :1001), strobed by the seq's own fire -- at which cycle pend_sew holds this
// access, captured at the IDU handover and held through the walk -- so the
// split, the lane mask and the DC all run at the captured size for the whole
// access, and the last live cp0 read in the vector memory path closes.  The
// old source was cp0_idu_vsew, correct only while every legal form's EEW
// equals vtype's SEW -- the one-line reason the whole-form trap exists
// (aq_rvv_decd.v:795; M1 deletes it).  Zero behavior change on the pins: the
// trap holds EEW==SEW for the whole forms, and the normal forms capture
// cp0's vsew at the same strobe the old wire read it.  M2 (2e1): the sew the
// capture holds is now the instruction's own EEW for every memory form, not
// just the whole ones -- rvv_lsu_seq_sew_in below.
assign vlsu_lsu_vsew         = rvv_lsu_seq_sew;
// M3 (2e2): the element-walk descriptor the AG follows: mode + per-element
// byte offset from the instruction base.
assign vlsu_elem_mode        = rvv_lsu_seq_elem_mode;
assign vlsu_elem_offset      = rvv_lsu_seq_elem_offset;
assign vlsu_lsu_data_shift   = rvv_owns_lsu_wdata ? rvv_seq_st_shift : vpu_vlsu_data_shift;
assign vlsu_lsu_src2_reg     = rvv_owns_lsu_wdata ? rvv_seq_st_reg   : vpu_vlsu_src2_reg;
assign vlsu_lsu_src2_depd    = rvv_owns_lsu_wdata ? 1'b0             : vpu_vlsu_src2_depd;
// F1 (2dq): the VPU-side store-data forwarding, under the same ownership key
// as the five muxes above.  Keying these on the mode alone left the forward
// dead, with the switch on, for the port's other user -- the scalar float
// store: the issue side still lets a store go when its producer sits on the
// FP forward port (ctrl_dis_srcf2_raw_except term 1, kept by F0), and the
// capture for that store is exactly this port -- dc_fwd_fpu in aq_lsu_dc.v
// and the STB entry's stb_fwd_vld -- so with the forward zeroed the only
// data source left was the mover's FPR read after the write.  Ownership, not
// mode: while the sequencer owns the port there is no VPU register file to
// forward from, and for every other access the forward is the stock path's.
// F5 (2du): the FLD presenter's registered write joins this forward under
// the same ownership key -- its T+1 is exclusive with the rbus's mirror by
// construction, and the scalar float store's operand capture
// (dc_fwd_fpu, stb_fwd_vld) reads the FLD result here, not from the VPU
assign vlsu_lsu_fwd_vld      = rvv_owns_lsu_wdata ? 1'b0
                                : (fp_ld_arb_wb_vld | vpu_vlsu_fwd_vld);
assign vlsu_lsu_fwd_data     = rvv_owns_lsu_wdata ? 64'b0
                                : (fp_ld_arb_wb_vld ? fp_ld_arb_wb_data : vpu_vlsu_fwd_data);
assign vlsu_lsu_fwd_dest_reg = rvv_owns_lsu_wdata ? 5'b0
                                : (fp_ld_arb_wb_vld ? fp_ld_arb_wb_reg : vpu_vlsu_fwd_dest_reg);

//==============================================================================
// F5 (2du) -- the scalar FP load's response, presented on the fork's side.
//
// The legacy chain that used to present it -- the lsu_if's combinational
// pass of the LSU's response bundle (if_vlsu_fls_wb_vld,
// aq_vlsu_lsu_if.v:1122) through the VTB's sel[5] bridge (aq_vlsu_vtb.v:1631)
// into the rbus -- no longer sees the pulse: the func[10] arm is gated out
// of the VPU's lsu_vlsu_data_vld at the instance above.  The presenter
// below carries the whole response instead: fwd and the WBT's wb1 in the
// DA cycle, the registered FPR write and this forward's mirror one cycle
// later -- the rbus's own timing (aq_vpu_fwd_wb_rbus.v:459-517).  It holds
// only under the legacy forward -- the VPU's registered write is
// unretractable once its forward has fired, and the LSU's pulse has no
// ready, so the load side is the only one that can wait.  Past four held
// responses it trips $fatal, the same tripwire aq_rvv_vpu_rtu_arb took
// for its protocol exclusions, and hold_busy freezes FP dispatch through
// the same vpu_vidu_vex1_fp_stall the rbus stalls on.
//==============================================================================
wire fp_ld_resp_vld = rvv_mem_via_lsu
                      && lsu_vlsu_data_vld
                      && lsu_vlsu_func[10]
                      && !lsu_vlsu_expt_vld;

aq_fp_ld_wb_arb x_aq_fp_ld_wb_arb (
    .forever_cpuclk (forever_cpuclk     ),
    .cpurst_b       (cpurst_b           ),
    .resp_vld       (fp_ld_resp_vld     ),
    .resp_data      (lsu_vlsu_data      ),
    .resp_reg       (lsu_vlsu_dest_reg  ),
    .vpu_fwd_vld    (legacy_fp_fwd_vld  ),
    .fwd_vld        (fp_ld_arb_fwd_vld  ),
    .fwd_data       (fp_ld_arb_fwd_data ),
    .fwd_reg        (fp_ld_arb_fwd_reg  ),
    .wb_vld         (fp_ld_arb_wb_vld   ),
    .wb_data        (fp_ld_arb_wb_data  ),
    .wb_reg         (fp_ld_arb_wb_reg   ),
    .hold_busy      (fp_ld_arb_hold_busy)
);

// the merge onto the presentation nets: exclusive by construction -- the
// presenter fires only in cycles the rbus presents nothing, so at most one
// registered write is live in any cycle after
assign vpu_vidu_fp_fwd_data    = fp_ld_arb_fwd_vld ? fp_ld_arb_fwd_data : legacy_fp_fwd_data;
assign vpu_vidu_fp_fwd_reg     = fp_ld_arb_fwd_vld ? fp_ld_arb_fwd_reg  : legacy_fp_fwd_reg;
assign vpu_vidu_fp_fwd_vld     = legacy_fp_fwd_vld | fp_ld_arb_fwd_vld;
// RVV scalar-FPR destinations (vfmv.f.s) join the single FPR write port only
// when no scalar FP presentation/write or pending FP WBT entry can collide.
assign rvv_swb_gpr_active      = rvv_swb_req && !rvv_swb_fp &&
                                 !legacy_fp_gpr_wb_req && rtu_vpu_gpr_wb_grnt;
assign rvv_swb_fp_active       = rvv_swb_req && rvv_swb_fp &&
                                 !legacy_fp_wb_vld && !fp_ld_arb_wb_vld &&
                                 !vpu_vidu_fp_fwd_vld && !vidu_vec_fp_wb_hazard;
assign rvv_swb_ready           = rvv_swb_fp ? (rvv_swb_req && rvv_swb_fp_active)
                                            : (rvv_swb_req && rvv_swb_gpr_active);
assign vpu_vidu_fp_wb_data     = rvv_swb_fp_active ? rvv_swb_data :
                                 fp_ld_arb_wb_vld  ? fp_ld_arb_wb_data  : legacy_fp_wb_data;
assign vpu_vidu_fp_wb_reg      = rvv_swb_fp_active ? rvv_swb_reg :
                                 fp_ld_arb_wb_vld  ? fp_ld_arb_wb_reg   : legacy_fp_wb_reg;
assign vpu_vidu_fp_wb_vld      = legacy_fp_wb_vld  | fp_ld_arb_wb_vld |
                                 rvv_swb_fp_active;
// the WBT's VLSU slot clears on the presentation cycle, on the presented
// register -- the wb1 the rbus used to derive from its own forward
assign vpu_vidu_wbt_fp_wb1_reg = fp_ld_arb_fwd_vld ? fp_ld_arb_fwd_reg  : legacy_fp_wb1_reg;
assign vpu_vidu_wbt_fp_wb1_vld = legacy_fp_wb1_vld | fp_ld_arb_fwd_vld;
// a held response freezes FP dispatch until it presents
assign vpu_vidu_vex1_fp_stall  = legacy_fp_vex1_stall | fp_ld_arb_hold_busy
                               | fp_lsu_adapter_full;

//==============================================================================
// R2b step 1 -- vector element sequencer wiring.
//
// The AG no longer has a vector peer inside the LSU, so the block that used to
// drive its vector side (vlsu_vl / vs_start / vs_ack / vstart) is gone.  This
// sequencer takes that place.  Right now seq_start is tied low, i.e. the AG's
// vector side is a no-op and the operator sees exactly the pre-R2b behaviour;
// what this step buys is that the whole path is compiled, elaborated and lint
// clean before any vector instruction is allowed onto it.
//==============================================================================
// The EX1 op is a vector access exactly when the LSU's own func says so:
// func[11] is FVLS and func[0] the store bit (aq_lsu_dc.v:1436), and
// idu_lsu_ex1_sel is the cycle the LSU takes that op.  Taking the sequencer's
// idea of what it is executing from the LSU instead of from the opcode of an
// instruction that may already have moved on means the two cannot disagree.
// A second start while the sequencer is busy would restart a half-done access,
// so the pulse is edge-qualified here rather than inside it.
// func[11] alone is not enough.  It is FVLS in the func the RVV decoder builds
// for a vector access, and it is some other field of a scalar micro-op, so
// qualifying on it started this sequencer on a plain `sw`: the AG's vector flag
// went up, ag_req_buffer_vld never popped, lsu_idu_full stuck at 1, and the
// vector access itself was therefore never accepted.  idu_rvv_lsu_owns_ex1 is the
// IDU's own answer to "is this EX1 op a vector access".
wire rvv_lsu_ex1_vec  = idu_lsu_ex1_sel && idu_lsu_ex1_func[11]
                        && idu_rvv_lsu_owns_ex1;
// ... and only once the register it reads has no pending writer.  This access
// reads the VRF from the LSU's EX1 slot, so nothing else orders that read against
// the vector engine's writes (measured without it: vse32.v read element 0 before
// vadd.vi had written it, and memory got 0x11 instead of 0x12).  rvv_unit_busy is
// not usable as a dispatch gate -- the access then never reaches the LSU slot at
// all (req=0 iss=0 ready=1 for 200us), because the wait has to be inside the
// sequencer, which takes the instruction and then holds its first RF read until
// the engine is idle (eng_idle).
// ... and it is a one-cycle strobe, so it must not also carry the "can start
// now" condition: the sequencer captures it and starts the walk when the AG's
// vector pipe is free (ag_idle).  Measured with the busy term here: the second
// consecutive vle32.v's strobe arrived while the first walk was running and was
// dropped, taking the access with it.
assign rvv_lsu_seq_req = rvv_lsu_ex1_vec && rvv_vec_score_ok;
// The direction is the vector instruction's own.  func[0] in this slot is the
// last *scalar* instruction's store bit -- measured: vse32.v reached the
// sequencer as a load, so no store data was ever presented and every element
// merged into v8 instead of being written out.
wire rvv_mem_is_store = (rvv_idu_ex1_inst[6:0] == 7'b0100111);
assign rvv_lsu_seq_store = rvv_mem_is_store;

// F8 (2dx): the whole-register forms (mop 00, lumop/sumop 01000, both
// directions) walk (nf+1) registers of VLEN/8 bytes at the form's own EEW,
// not at vtype's vl/sew.  The two views disagree on `vl2r.v v8` after
// `vsetvli x0, 16, e8 m1`: cp0's vl is 16, the walk stops at v8's last byte,
// and v9 keeps its reset zeros (segwhole's 2dw row).  The sequencer captures
// its inputs on the start strobe, so the same live re-decode that names
// `store` above names the walk bound here: the whole form's bound is its own
// byte count ((nf+1) * 16, VLEN=128) expressed in EEW elements.  Nothing
// else in the path knows a register count -- the merge already crosses
// registers (vreg = vd + off/16, aq_rvv_lsu_merge.v), the beat handshake is
// register-blind, and the AG's splitter steps the sequencer's captured
// vl/vstart (aq_lsu_ag.v:1636-1637) -- so the bound is the whole fix.
// M1 (2e0): vstart is vtype's own for every form.  The whole forms honor it
// -- EVL = NFIELDS x VLEN/EEW elements from vstart to EVL-1, nothing at
// vstart >= EVL -- and the seq retires the empty walk without a beat
// (aq_rvv_lsu_seq.v:368).  The 2dx zero is gone together with the trap it
// paired with: after 2dz the AG runs at the captured EEW, so an EEW != SEW
// walk is consistent end to end and no longer hangs on the splitter.
// mop 00 is part of the re-decode: on the strided and indexed forms
// inst[24:20] is rs2/vs2, and a stride register x8 would otherwise read as
// lumop 01000 here.
wire        rvv_mem_whole   = rvv_lsu_ex1_vec
                              && (rvv_idu_ex1_inst[27:26] == 2'b00)
                              && (rvv_idu_ex1_inst[24:20] == 5'b01000)
                              && ((rvv_idu_ex1_inst[6:0] == 7'b0000111)
                                  || (rvv_idu_ex1_inst[6:0] == 7'b0100111));
wire [2:0]  rvv_mem_nf      = rvv_idu_ex1_inst[31:29];
// M2 (2e1): the instruction's own width for the memory forms.  The legal
// width encodings (000/101/110/111 -> e8/e16/e32/e64) are injective in
// their low two bits, so inst[13:12] is the EEW code itself; a reserved
// width traps in decode before it reaches the LSU.  The unit/strided forms
// size their memory elements (and the destination register group) at this
// EEW regardless of vtype: `vle8.v` at e32 with vl = 4 reads four bytes
// packed into the destination's low lanes, not four 32-bit slots of sixteen
// bytes.  The one sew the walk carries is then consistent end to end: the
// RF slot arithmetic, the splitter's element stepping, the lane masks and
// the DC's element-size tables all see the same width (element_size == sew
// for every vector access, so the 0.7.1 re-spacing tables at
// aq_lsu_dc.v:2244/:2302 pass the packed bytes untouched).
//
// M3 (2e2) makes the per-form split explicit, per the ISA: indexed forms
// size their DATA at vtype's SEW (EMUL=LMUL) and their INDEX vector at the
// instruction's width; unit/strided size data at the instruction's width.
// So the seq's sew (data element width) is cp0 SEW for indexed and the
// instruction width otherwise, while the index EEW (rvv_mem_eew) is passed
// to the seq separately.  vl/vlmax/vstart stay cp0's element counts, except
// for the mask-memory forms (vlm.v/vsm.v), whose effective vector length is
// ceil(vl/8) bytes at EEW=8 (their vstart is already in bytes).
wire [1:0]  rvv_mem_eew     = rvv_idu_ex1_inst[13:12];
wire [1:0]  rvv_mem_mop     = rvv_idu_ex1_inst[27:26];
wire        rvv_mem_masked  = ~rvv_idu_ex1_inst[25];
wire        rvv_mem_strided = (rvv_mem_mop == 2'b10);
wire        rvv_mem_indexed = (rvv_mem_mop == 2'b01) || (rvv_mem_mop == 2'b11);
wire        rvv_mem_maskmem = rvv_lsu_ex1_vec
                              && (rvv_mem_mop == 2'b00)
                              && (rvv_idu_ex1_inst[24:20] == 5'b01011)
                              && ((rvv_idu_ex1_inst[6:0] == 7'b0000111)
                                  || (rvv_idu_ex1_inst[6:0] == 7'b0100111));
// M5 (2e4): a segment form -- nf>0 outside the whole-register and mask-memory
// families (where the same bits are the register count and the constant 0).
// Handles legal unit/strided/indexed and fault-only-first segment loads.
wire        rvv_mem_seg = rvv_lsu_ex1_vec
                          && !rvv_mem_whole && !rvv_mem_maskmem
                          && (rvv_mem_nf != 3'd0);
// M4 (2e3): fault-only-first unit-stride load -- mop 00 with lumop 10000 on
// the load opcode.  It keeps the unit-stride beat walk; a fault at element
// index > 0 reduces vl to that index and completes without a trap.
wire        rvv_mem_fof = rvv_lsu_ex1_vec
                          && (rvv_idu_ex1_inst[6:0] == 7'b0000111)
                          && (rvv_mem_mop == 2'b00)
                          && (rvv_idu_ex1_inst[24:20] == 5'b10000);
wire [7:0]  rvv_whole_bytes = {{1'b0, rvv_mem_nf} + 4'd1, 4'b0};
wire [7:0]  rvv_maskm_bytes = (cp0_idu_vl + 8'd7) >> 3;
wire [7:0]  rvv_lsu_seq_vl_in     = rvv_mem_whole
                                    ? (rvv_whole_bytes >> rvv_mem_eew)
                                    : rvv_mem_maskmem
                                      ? rvv_maskm_bytes
                                      : cp0_idu_vl;
wire [1:0]  rvv_lsu_seq_sew_in    = rvv_mem_indexed ? cp0_idu_vsew[1:0]
                                                    : rvv_mem_eew;
wire [6:0]  rvv_lsu_seq_vstart_in = cp0_idu_vstart;
// M5 (2e4): the committed vtype's VLMAX for the sequencer's segment RF field
// stride (same formula as aq_rvv_csr's cur_vlmax, over cp0's vtype state).
wire [4:0]  rvv_idu_elems_per_reg = 5'd16 >> cp0_idu_vsew[1:0];
wire [3:0]  rvv_idu_lmul_lshift   = {2'b0, cp0_idu_vlmul[1:0]};
wire [3:0]  rvv_idu_lmul_rshift   = 4'd8 - {1'b0, cp0_idu_vlmul};
wire [7:0]  rvv_lsu_vlmax_in      = cp0_idu_vlmul[2]
                                    ? ({3'b0, rvv_idu_elems_per_reg} >> rvv_idu_lmul_rshift)
                                    : ({3'b0, rvv_idu_elems_per_reg} << rvv_idu_lmul_lshift);
// Strided: x[rs2] is the byte stride; the IDU routes rs2 through the scalar
// src1 read for strided vector memory ops (aq_idu_id_decd.v).
wire [63:0] rvv_lsu_seq_stride_in = idu_lsu_ex1_src1_data;

aq_rvv_lsu_seq x_aq_rvv_lsu_seq (
    .rvv_clk              (forever_cpuclk      ),
    .cpurst_b             (cpurst_b            ),
    .flush                (rtu_yy_xx_flush     ),
    .start                (rvv_lsu_seq_req     ),
    .ag_idle              (rvv_vs_idle         ),
    .eng_idle             (!rvv_unit_busy      ),
    .store                (rvv_lsu_seq_store   ),
    .base_low             (idu_lsu_ex1_src0_data[2:0]),
    .sew                  (rvv_lsu_seq_sew_in ),
    .vl                   (rvv_lsu_seq_vl_in  ),
    .vstart               (rvv_lsu_seq_vstart_in),
    .vd                   (rvv_idu_ex1_inst[11:7]),
    .masked               (rvv_mem_masked     ),
    .strided              (rvv_mem_strided    ),
    .indexed              (rvv_mem_indexed    ),
    .idx_sew              (rvv_mem_eew        ),
    .idx_vs2              (rvv_idu_ex1_inst[24:20]),
    .stride               (rvv_lsu_seq_stride_in),
    .seg                  (rvv_mem_seg        ),
    .nf                   (rvv_mem_nf         ),
    .vlmax                (rvv_lsu_vlmax_in   ),
    .fof                  (rvv_mem_fof        ),
    .inst_pc              (iu_rtu_ex1_cur_pc   ),
    .expt_cause           (lsu_vlsu_expt_vec  ),
    .expt_tval            (lsu_vlsu_expt_tval ),
    .int_pending          (|cp0_rtu_int_vld   ),
    .seq_start            (rvv_lsu_seq_start   ),
    .seq_vl               (rvv_lsu_seq_vl      ),
    .seq_vstart           (rvv_lsu_seq_vstart  ),
    .seq_sew              (rvv_lsu_seq_sew     ),
    .seq_elem_mode        (rvv_lsu_seq_elem_mode),
    .seq_elem_offset      (rvv_lsu_seq_elem_offset),
    .beat_req             (rvv_seq_beat_req    ),
    .beat_store           (rvv_seq_beat_store  ),
    .beat_tag             (rvv_seq_beat_tag    ),
    .stage_tag            (rvv_seq_stage_tag   ),
    .beat_create          (rvv_seq_beat_create  ),
    .stage_busy           (rvv_seq_stage_busy  ),
    .seq_ack              (rvv_lsu_seq_ack     ),
    .lsu_data             (lsu_vlsu_data       ),
    .lsu_bytes_vld        (lsu_vlsu_bytes_vld  ),
    .lsu_data_vld         (lsu_vlsu_data_vld   ),
    .lsu_data_tag         (lsu_vlsu_data_tag   ),
    .lsu_expt_vld         (lsu_rvv_expt_vld    ),
    .expt_tag             (lsu_vlsu_expt_tag   ),
    .lsu_stall            (rvv_seq_stall       ),
    .rd_en                (rvv_seq_rd_en       ),
    .rd_reg               (rvv_seq_rd_reg      ),
    .rd_bank              (rvv_seq_rd_beat     ),
    .rd_dw                (rvv_seq_rd_dw       ),
    .we                   (rvv_seq_we          ),
    .wr_reg               (rvv_seq_wr_reg      ),
    .wr_bank              (rvv_seq_wr_beat     ),
    .wr_dw                (rvv_seq_wr_dw       ),
    .wr_bytes             (rvv_seq_wr_bytes    ),
    .st_vld               (rvv_seq_st_vld      ),
    .st_wdata             (rvv_seq_st_wdata    ),
    .st_shift             (rvv_seq_st_shift    ),
    .st_reg               (rvv_seq_st_reg      ),
    .st_bytes             (rvv_seq_st_bytes    ),
    .st_accepted          (rvv_seq_st_accepted ),
    .req_pend             (rvv_lsu_seq_pend    ),
    .busy                 (rvv_lsu_seq_busy    ),
    .done                 (rvv_lsu_seq_done    ),
    .trap                 (rvv_lsu_seq_trap    ),
    .handover             (rvv_lsu_seq_handover),
    .drift                (rvv_lsu_seq_drift    ),
    .vl_upval             (rvv_lsu_seq_vl_upval),
    .trap_cause           (rvv_lsu_seq_trap_cause),
    .trap_tval            (rvv_lsu_seq_trap_tval ),
    .inst_pc_out          (rvv_lsu_seq_pc      ),
    .seq_abort            (rvv_lsu_seq_abort   ),
    .fof_vl_we            (rvv_lsu_seq_fof_vl_we),
    .fof_vl_data          (rvv_lsu_seq_fof_vl_data)
);


// F3 (2ds): the scalar FP store's operand, captured at the vidu dp's
// pipedown (the F2 export's vld/reg/rdy above) and held in dispatch
// order for the DC's fls capture.  The payload input stayed tied off
// in that step: the dp presents the operand bits through one
// combinational expression that the FP-inst srcf2 bus and the
// export's data port both mirror, and its only architectural reader
// -- the VIQ0 ex1 capture -- gets it inlined; a second reader, this
// adapter on either mirror, makes the elaborator materialize the
// expression as a model field with a random-reset instead, which
// shifts the binary (measured in step 2ds; see the adapter's header).
//
// F4 (2dt): the payload, the outputs and the grant all go live now.
// The on build takes the expected fresh pin (the materialization
// above, plus the adapter's own state).  The off build re-pins too,
// and the move is structural, not a fold miss: once the adapter's
// outputs are read here -- the gate below and the lsu_top port
// connections -- a switch-off build can no longer drop the cell the
// way 2ds's unread-output instantiation did, whatever the switch's
// value.  The logic still folds exactly as designed (measured on the
// 2dt off model): the gated vld is constant 0, the DC's fp capture
// (fp_create_wdata_en in aq_lsu_dc.v) folds away with its grant, and
// every fp arm is dead; but the elaborator keeps the queue's
// registers and the materialized payload field as reset-only
// allocations, so the off image moves once (999073e9 -> 42e46c58)
// and is re-proven on the full fresh gate set -- the same remedy 2dn
// used the last time structure moved the off image (28108820 ->
// 999073e9).  The raw switch never enters the LSU: no lsu/rtl module
// holds it, and the AG only sees per-transaction derivatives.
assign fp_lsu_data_vld_gated = rvv_mem_via_lsu & fp_lsu_data_vld;
aq_fp_lsu_adapter x_aq_fp_lsu_adapter (
    .forever_cpuclk         (forever_cpuclk        ),
    .cpurst_b               (cpurst_b              ),
    .flush                  (rtu_yy_xx_flush       ),
    // P0: the adapter serves the shared-LSU scalar FP store path only; the
    // OFF build's legacy VLSU delivers its own operand, so the FIFO must not
    // capture (and fill to full) there.
    .vidu_fp_st_operand_vld (vidu_fp_st_operand_vld & rvv_mem_via_lsu),
    .vidu_fp_st_operand_data(vidu_fp_st_operand_data),
    .vidu_fp_st_operand_reg (vidu_fp_st_operand_reg ),
    .vidu_fp_st_operand_rdy (vidu_fp_st_operand_rdy ),
    .fp_lsu_data_vld        (fp_lsu_data_vld       ),
    .fp_lsu_wdata           (fp_lsu_wdata          ),
    .fp_lsu_src2_reg        (fp_lsu_src2_reg       ),
    .fp_lsu_data_grant      (lsu_fp_data_grant     ),
    .fp_lsu_full            (fp_lsu_adapter_full   )
);


aq_rvv_vpu_rtu_bridge x_aq_rvv_vpu_rtu_bridge (
    // 2dj: in switch-ON builds the mem op's RTU completion is the AG handover
    // pulse on the LSU bus; a walk-done tick here would double-count the
    // instruction and, landing after scalar issue moved on, skew the pcgen
    // counter (dr_2).  The native (switch-OFF) mem path keeps its completion.
    .inst_done            (rvv_unit_inst_done
                           || (rvv_mem_via_lsu ? 1'b0 : rvv_mem_done)),
    // M4 (2e3): rvv_mem_trap is the dead 0.7.1 memory unit's illegal-instruction
    // trap; under the shared LSU the vector access is issued there and its
    // faults ride the LSU ex1 exception road (rvv_lsu_trap_pkt), so the bridge
    // takes only the arithmetic engine's trap on the ON build.
    .trap_valid           (rvv_unit_trap_valid ||
                           (rvv_mem_via_lsu ? 1'b0 : rvv_mem_trap)),
    .trap_cause           ((rvv_mem_trap && !rvv_mem_via_lsu) ? 4'd2
                                                               : rvv_unit_mcause[3:0]),
    .trap_tval            ((rvv_mem_trap && !rvv_mem_via_lsu)
                           ? {32'b0, rvv_idu_ex1_inst} : rvv_unit_mtval),
    .busy                 (rvv_unit_busy || rvv_mem_busy),
    .vec_dirty            (rvv_unit_inst_done || rvv_mem_done),
    // A5: vector FP uops write fflags and the destination arch state
    // exactly like scalar FP; mstatus.FS must go dirty on completion.
    // The bit is a function of the completed instruction, so it rides
    // the same completion pulse as vec_dirty.  Gated by the switch so
    // the OFF state is bit-identical.
    .fp_dirty             (rvv_vector_fp_ufma &&
                           (p2g_rtu_fflag_vld || rvv_fp_dirty_hold)),
    .fflag_vld            (p2g_rtu_fflag_vld   ),
    .fflag                (p2g_rtu_fflag       ),
    .gpr_wb_req           (rvv_swb_gpr_active  ),
    .gpr_wb_index         ({1'b0, rvv_swb_reg} ),
    .gpr_wb_data          (rvv_swb_data        ),
    .no_op                (!(rvv_unit_busy || rvv_mem_busy)),
    .vpu_rtu_ex1_cmplt    (rvv_rtu_cmplt       ),
    .vpu_rtu_ex1_cmplt_dp (rvv_rtu_cmplt_dp    ),
    .vpu_rtu_ex1_expt_tval(rvv_rtu_expt_tval   ),
    .vpu_rtu_ex1_expt_vec (rvv_rtu_expt_vec    ),
    .vpu_rtu_ex1_expt_vld (rvv_rtu_expt_vld    ),
    .vpu_rtu_ex1_fp_dirty (rvv_rtu_fp_dirty    ),
    .vpu_rtu_ex1_vec_dirty(rvv_rtu_vec_dirty   ),
    .vpu_rtu_fflag_vld    (rvv_rtu_fflag_vld   ),
    .vpu_rtu_fflag        (rvv_rtu_fflag       ),
    .vpu_rtu_gpr_wb_req   (rvv_rtu_gpr_wb_req  ),
    .vpu_rtu_gpr_wb_index (rvv_rtu_gpr_wb_index),
    .vpu_rtu_gpr_wb_data  (rvv_rtu_gpr_wb_data ),
    .vpu_rtu_no_op        (rvv_rtu_no_op       )
  );

aq_rvv_vpu_rtu_arb x_aq_rvv_vpu_rtu_arb (
    .cpurst_b             (cpurst_b            ),
    .rvv_clk              (forever_cpuclk      ),
    .flush                (rtu_yy_xx_flush     ),
    .issue_fp             (idu_vidu_ex1_fp_sel ),
    .issue_vec            (rvv_issue_fire || rvv_mem_issue),
    .legacy_fp_cmplt      (legacy_fp_cmplt     ),
    .legacy_fp_cmplt_dp   (legacy_fp_cmplt_dp  ),
    .legacy_fp_dirty      (legacy_fp_fp_dirty  ),
    .legacy_fp_vec_dirty  (legacy_fp_vec_dirty ),
    .legacy_fp_fflag      (legacy_fp_fflag     ),
    .legacy_fp_fflag_vld  (legacy_fp_fflag_vld ),
    .legacy_fp_gpr_wb_data(legacy_fp_gpr_wb_data),
    .legacy_fp_gpr_wb_index(legacy_fp_gpr_wb_index),
    .legacy_fp_gpr_wb_req (legacy_fp_gpr_wb_req ),
    .legacy_fp_no_op      (legacy_fp_no_op     ),
    .rvv_cmplt            (rvv_rtu_cmplt       ),
    .rvv_cmplt_dp         (rvv_rtu_cmplt_dp    ),
    .rvv_fp_dirty         (rvv_rtu_fp_dirty    ),
    .rvv_vec_dirty        (rvv_rtu_vec_dirty   ),
    .rvv_expt_vld         (rvv_rtu_expt_vld    ),
    .rvv_expt_vec         (rvv_rtu_expt_vec    ),
    .rvv_expt_tval        (rvv_rtu_expt_tval   ),
    .rvv_fflag            (rvv_rtu_fflag       ),
    .rvv_fflag_vld        (rvv_rtu_fflag_vld   ),
    .rvv_gpr_wb_data      (rvv_rtu_gpr_wb_data ),
    .rvv_gpr_wb_index     (rvv_rtu_gpr_wb_index),
    .rvv_gpr_wb_req       (rvv_rtu_gpr_wb_req  ),
    .rvv_no_op            (rvv_rtu_no_op       ),
    .vpu_rtu_ex1_cmplt    (vpu_rtu_ex1_cmplt   ),
    .vpu_rtu_ex1_cmplt_dp (vpu_rtu_ex1_cmplt_dp),
    .vpu_rtu_ex1_expt_vld (vpu_rtu_ex1_expt_vld),
    .vpu_rtu_ex1_expt_vec (vpu_rtu_ex1_expt_vec),
    .vpu_rtu_ex1_expt_tval(vpu_rtu_ex1_expt_tval),
    .vpu_rtu_ex1_fp_dirty (vpu_rtu_ex1_fp_dirty),
    .vpu_rtu_ex1_vec_dirty(vpu_rtu_ex1_vec_dirty),
    .vpu_rtu_fflag        (vpu_rtu_fflag       ),
    .vpu_rtu_fflag_vld    (vpu_rtu_fflag_vld   ),
    .vpu_rtu_gpr_wb_data  (vpu_rtu_gpr_wb_data ),
    .vpu_rtu_gpr_wb_index (vpu_rtu_gpr_wb_index),
    .vpu_rtu_gpr_wb_req   (vpu_rtu_gpr_wb_req  ),
    .vpu_rtu_no_op        (vpu_rtu_no_op       )
  );

// &ModuleEnd; @78
endmodule


