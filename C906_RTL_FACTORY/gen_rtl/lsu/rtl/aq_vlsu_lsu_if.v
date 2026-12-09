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

// &Depend("cpu_cfig.h"); @18

// &ModuleBeg; @20
module aq_vlsu_lsu_if(
  cp0_vpu_icg_en,
  cpurst_b,
  forever_cpuclk,
  if_vlsu_fls_data,
  if_vlsu_fls_reg,
  if_vlsu_fls_wb_vld,
  if_vlsu_fwd_done,
  if_vlsu_vl_update,
  if_vlsu_vl_upval,
  if_vlsu_vls_wb_abnormal,
  if_vlsu_vls_wb_bytes_vld,
  if_vlsu_vls_wb_data,
  if_vlsu_vls_wb_vld,
  lsu_vlsu_bytes_vld,
  lsu_vlsu_data,
  lsu_vlsu_data_grant,
  lsu_vlsu_data_vld,
  lsu_vlsu_dc_create_vld,
  lsu_vlsu_dc_fof,
  lsu_vlsu_dc_sew,
  lsu_vlsu_dc_split_cnt,
  lsu_vlsu_dc_stall,
  lsu_vlsu_dest_reg,
  lsu_vlsu_expt_vld,
  lsu_vlsu_func,
  lsu_vlsu_sew,
  lsu_vlsu_split_last,
  lsu_vlsu_st_expt,
  lsu_vlsu_st_offset,
  lsu_vlsu_st_sew,
  lsu_vlsu_st_size,
  lsu_vlsu_vl_update,
  lsu_vlsu_vl_upval,
  pad_yy_icg_scan_en,
  rtu_yy_xx_flush,
  vlsu_buf_stall,
  vlsu_dtu_data,
  vlsu_dtu_data_vld,
  vlsu_dtu_data_vld_gate,
  vlsu_fld_stall,
  vlsu_if_fof_vld,
  vlsu_if_fwd_vld,
  vlsu_if_nf,
  vlsu_if_reg_data,
  vlsu_if_reg_fls,
  vlsu_if_reg_seq_last,
  vlsu_if_reg_src2_reg,
  vlsu_if_reg_wdata_ready,
  vlsu_if_sew,
  vlsu_if_split_cnt0,
  vlsu_if_split_cnt0_vld,
  vlsu_if_split_cnt1,
  vlsu_if_split_cnt1_vld,
  vlsu_lsu_data_shift,
  vlsu_lsu_data_vld,
  vlsu_lsu_fwd_data,
  vlsu_lsu_fwd_dest_reg,
  vlsu_lsu_fwd_vld,
  vlsu_lsu_src2_depd,
  vlsu_lsu_src2_reg,
  vlsu_lsu_wdata,
  vlsu_warm_up,
  vpu_vlsu_fp_wb_data,
  vpu_vlsu_fp_wb_reg,
  vpu_vlsu_fp_wb_vld
);

// &Ports; @21
input           cp0_vpu_icg_en;          
input           cpurst_b;                
input           forever_cpuclk;          
input   [7 :0]  lsu_vlsu_bytes_vld;      
input   [63:0]  lsu_vlsu_data;           
input           lsu_vlsu_data_grant;     
input           lsu_vlsu_data_vld;       
input           lsu_vlsu_dc_create_vld;  
input           lsu_vlsu_dc_fof;         
input   [1 :0]  lsu_vlsu_dc_sew;         
input   [9 :0]  lsu_vlsu_dc_split_cnt;   
input           lsu_vlsu_dc_stall;       
input   [4 :0]  lsu_vlsu_dest_reg;       
input           lsu_vlsu_expt_vld;       
input   [19:0]  lsu_vlsu_func;           
input   [1 :0]  lsu_vlsu_sew;            
input           lsu_vlsu_split_last;     
input           lsu_vlsu_st_expt;        
input   [3 :0]  lsu_vlsu_st_offset;      
input   [1 :0]  lsu_vlsu_st_sew;         
input   [1 :0]  lsu_vlsu_st_size;        
input           lsu_vlsu_vl_update;      
input   [6 :0]  lsu_vlsu_vl_upval;       
input           pad_yy_icg_scan_en;      
input           rtu_yy_xx_flush;         
input           vlsu_fld_stall;          
input           vlsu_if_fof_vld;         
input           vlsu_if_fwd_vld;         
input   [2 :0]  vlsu_if_nf;              
input   [63:0]  vlsu_if_reg_data;        
input           vlsu_if_reg_fls;         
input           vlsu_if_reg_seq_last;    
input   [4 :0]  vlsu_if_reg_src2_reg;    
input           vlsu_if_reg_wdata_ready; 
input   [1 :0]  vlsu_if_sew;             
input   [9 :0]  vlsu_if_split_cnt0;      
input           vlsu_if_split_cnt0_vld;  
input   [9 :0]  vlsu_if_split_cnt1;      
input           vlsu_if_split_cnt1_vld;  
input           vlsu_warm_up;            
input   [63:0]  vpu_vlsu_fp_wb_data;     
input   [4 :0]  vpu_vlsu_fp_wb_reg;      
input           vpu_vlsu_fp_wb_vld;      
output  [63:0]  if_vlsu_fls_data;        
output  [4 :0]  if_vlsu_fls_reg;         
output          if_vlsu_fls_wb_vld;      
output          if_vlsu_fwd_done;        
output          if_vlsu_vl_update;       
output  [6 :0]  if_vlsu_vl_upval;        
output          if_vlsu_vls_wb_abnormal; 
output  [7 :0]  if_vlsu_vls_wb_bytes_vld; 
output  [63:0]  if_vlsu_vls_wb_data;     
output          if_vlsu_vls_wb_vld;      
output          vlsu_buf_stall;          
output  [63:0]  vlsu_dtu_data;           
output          vlsu_dtu_data_vld;       
output          vlsu_dtu_data_vld_gate;  
output  [3 :0]  vlsu_lsu_data_shift;     
output          vlsu_lsu_data_vld;       
output  [63:0]  vlsu_lsu_fwd_data;       
output  [4 :0]  vlsu_lsu_fwd_dest_reg;   
output          vlsu_lsu_fwd_vld;        
output          vlsu_lsu_src2_depd;      
output  [4 :0]  vlsu_lsu_src2_reg;       
output  [63:0]  vlsu_lsu_wdata;          

// &Regs; @22
reg             expt_ff;                 
reg             fof_mask_ff;             

// &Wires; @23
wire            ab_vld;                  
wire            abnormal_clk;            
wire            abnormal_clk_en;         
wire            abnormal_ff;             
wire            abnormal_vld;            
wire            cnt0_eq_dc;              
wire            cnt0_gt_dc;              
wire            cnt1_eq_dc;              
wire            cnt1_gt_dc;              
wire            cp0_vpu_icg_en;          
wire            cpurst_b;                
wire            forever_cpuclk;          
wire    [63:0]  fwd_data;                
wire            fwd_data_ready;          
wire    [3 :0]  fwd_data_shift;          
wire            fwd_next;                
wire    [63:0]  if_vlsu_fls_data;        
wire    [4 :0]  if_vlsu_fls_reg;         
wire            if_vlsu_fls_wb_vld;      
wire            if_vlsu_fwd_done;        
wire            if_vlsu_vl_update;       
wire    [6 :0]  if_vlsu_vl_upval;        
wire            if_vlsu_vls_wb_abnormal; 
wire    [7 :0]  if_vlsu_vls_wb_bytes_vld; 
wire    [63:0]  if_vlsu_vls_wb_data;     
wire            if_vlsu_vls_wb_vld;      
wire    [7 :0]  lsu_bytes_vld;           
wire    [63:0]  lsu_data;                
wire            lsu_data_vld;            
wire            lsu_dc_create;           
wire            lsu_dc_fof;              
wire    [1 :0]  lsu_dc_sew;              
wire    [9 :0]  lsu_dc_split_cnt;        
wire            lsu_dc_stall;            
wire    [4 :0]  lsu_dest_reg;            
wire            lsu_expt_vld;            
wire            lsu_fwd_done;            
wire            lsu_fwd_expt;            
wire    [1 :0]  lsu_fwd_inst_size;       
wire    [3 :0]  lsu_fwd_rot;             
wire    [1 :0]  lsu_fwd_sew;             
wire            lsu_fwd_vld;             
wire            lsu_inst_fls;            
wire            lsu_inst_vfls;           
wire    [1 :0]  lsu_sew;                 
wire            lsu_split_last;          
wire            lsu_vl_update;           
wire    [6 :0]  lsu_vl_upval;            
wire    [7 :0]  lsu_vlsu_bytes_vld;      
wire    [63:0]  lsu_vlsu_data;           
wire            lsu_vlsu_data_grant;     
wire            lsu_vlsu_data_vld;       
wire            lsu_vlsu_dc_create_vld;  
wire            lsu_vlsu_dc_fof;         
wire    [1 :0]  lsu_vlsu_dc_sew;         
wire    [9 :0]  lsu_vlsu_dc_split_cnt;   
wire            lsu_vlsu_dc_stall;       
wire    [4 :0]  lsu_vlsu_dest_reg;       
wire            lsu_vlsu_expt_vld;       
wire    [19:0]  lsu_vlsu_func;           
wire    [1 :0]  lsu_vlsu_sew;            
wire            lsu_vlsu_split_last;     
wire            lsu_vlsu_st_expt;        
wire    [3 :0]  lsu_vlsu_st_offset;      
wire    [1 :0]  lsu_vlsu_st_sew;         
wire    [1 :0]  lsu_vlsu_st_size;        
wire            lsu_vlsu_vl_update;      
wire    [6 :0]  lsu_vlsu_vl_upval;       
wire    [7 :0]  lsu_wb_bytes_vld;        
wire            lsu_wb_vld;              
wire    [63:0]  merge_data;              
wire            pad_yy_icg_scan_en;      
wire            rtu_yy_xx_flush;         
wire    [8 :0]  split_cnt_dis0;          
wire    [8 :0]  split_cnt_dis1;          
wire            vl_update;               
wire    [6 :0]  vl_upval;                
wire            vlsu_buf_stall;          
wire    [63:0]  vlsu_dtu_data;           
wire            vlsu_dtu_data_vld;       
wire            vlsu_dtu_data_vld_gate;  
wire            vlsu_fld_stall;          
wire            vlsu_fof_vld;            
wire            vlsu_fwd_vld;            
wire            vlsu_if_fof_vld;         
wire            vlsu_if_fwd_vld;         
wire    [2 :0]  vlsu_if_nf;              
wire    [63:0]  vlsu_if_reg_data;        
wire            vlsu_if_reg_fls;         
wire            vlsu_if_reg_seq_last;    
wire    [4 :0]  vlsu_if_reg_src2_reg;    
wire            vlsu_if_reg_wdata_ready; 
wire    [1 :0]  vlsu_if_sew;             
wire    [9 :0]  vlsu_if_split_cnt0;      
wire            vlsu_if_split_cnt0_vld;  
wire    [9 :0]  vlsu_if_split_cnt1;      
wire            vlsu_if_split_cnt1_vld;  
wire    [3 :0]  vlsu_lsu_data_shift;     
wire            vlsu_lsu_data_vld;       
wire    [63:0]  vlsu_lsu_fwd_data;       
wire    [4 :0]  vlsu_lsu_fwd_dest_reg;   
wire            vlsu_lsu_fwd_vld;        
wire            vlsu_lsu_src2_depd;      
wire    [4 :0]  vlsu_lsu_src2_reg;       
wire    [63:0]  vlsu_lsu_wdata;          
wire    [2 :0]  vlsu_nf;                 
wire    [63:0]  vlsu_reg_data;           
wire            vlsu_reg_fls;            
wire            vlsu_reg_seq_last;       
wire    [4 :0]  vlsu_reg_src2_reg;       
wire            vlsu_reg_wdata_ready;    
wire    [1 :0]  vlsu_sew;                
wire    [9 :0]  vlsu_split_cnt0;         
wire            vlsu_split_cnt0_vld;     
wire    [9 :0]  vlsu_split_cnt1;         
wire            vlsu_split_cnt1_vld;     
wire            vlsu_vtb_ready;          
wire            vlsu_warm_up;            
wire    [63:0]  vpu_vlsu_fp_wb_data;     
wire    [4 :0]  vpu_vlsu_fp_wb_reg;      
wire            vpu_vlsu_fp_wb_vld;      


parameter BYTE = 2'b00;
parameter HALF = 2'b01;
parameter WORD = 2'b10;
parameter DWORD= 2'b11;

//================================================
//        Instance
//================================================
// &Instance("aq_vlsu_ld_align_buffer","x_aq_vlsu_ld_align_buffer"); @33
aq_vlsu_ld_align_buffer  x_aq_vlsu_ld_align_buffer (
  .ab_vld               (ab_vld              ),
  .abnormal_ff          (abnormal_ff         ),
  .cp0_vpu_icg_en       (cp0_vpu_icg_en      ),
  .cpurst_b             (cpurst_b            ),
  .forever_cpuclk       (forever_cpuclk      ),
  .lsu_bytes_vld        (lsu_bytes_vld       ),
  .lsu_data             (lsu_data            ),
  .lsu_data_vld         (lsu_data_vld        ),
  .lsu_expt_vld         (lsu_expt_vld        ),
  .lsu_inst_fls         (lsu_inst_fls        ),
  .lsu_vl_update        (lsu_vl_update       ),
  .lsu_wb_bytes_vld     (lsu_wb_bytes_vld    ),
  .lsu_wb_vld           (lsu_wb_vld          ),
  .merge_data           (merge_data          ),
  .pad_yy_icg_scan_en   (pad_yy_icg_scan_en  ),
  .rtu_yy_xx_flush      (rtu_yy_xx_flush     ),
  .vlsu_warm_up         (vlsu_warm_up        )
);

// &Instance("aq_vlsu_st_align_buffer","x_aq_vlsu_st_align_buffer"); @34
aq_vlsu_st_align_buffer  x_aq_vlsu_st_align_buffer (
  .cp0_vpu_icg_en       (cp0_vpu_icg_en      ),
  .cpurst_b             (cpurst_b            ),
  .forever_cpuclk       (forever_cpuclk      ),
  .fwd_data             (fwd_data            ),
  .fwd_data_ready       (fwd_data_ready      ),
  .fwd_data_shift       (fwd_data_shift      ),
  .fwd_next             (fwd_next            ),
  .lsu_fwd_done         (lsu_fwd_done        ),
  .lsu_fwd_inst_size    (lsu_fwd_inst_size   ),
  .lsu_fwd_rot          (lsu_fwd_rot         ),
  .lsu_fwd_sew          (lsu_fwd_sew         ),
  .lsu_fwd_vld          (lsu_fwd_vld         ),
  .pad_yy_icg_scan_en   (pad_yy_icg_scan_en  ),
  .rtu_yy_xx_flush      (rtu_yy_xx_flush     ),
  .vlsu_fwd_vld         (vlsu_fwd_vld        ),
  .vlsu_reg_data        (vlsu_reg_data       ),
  .vlsu_reg_fls         (vlsu_reg_fls        ),
  .vlsu_reg_seq_last    (vlsu_reg_seq_last   ),
  .vlsu_reg_wdata_ready (vlsu_reg_wdata_ready),
  .vlsu_warm_up         (vlsu_warm_up        )
);


//================================================
//        input interface
//================================================
// &Force("bus","lsu_vlsu_func",19,0); @39
// &Force("nonport","lsu_sew"); @40
//----------------input from lsu------------------
//from dc create ahead
assign lsu_dc_create   = lsu_vlsu_dc_create_vld;
assign lsu_dc_sew[1:0] = lsu_vlsu_dc_sew[1:0]; 
assign lsu_dc_fof      = lsu_vlsu_dc_fof;
assign lsu_dc_stall    = lsu_vlsu_dc_stall;

assign lsu_dc_split_cnt[9:0] = lsu_vlsu_dc_split_cnt[9:0];

//from da merge
assign lsu_data_vld        = lsu_vlsu_data_vld; 
assign lsu_inst_fls        = lsu_vlsu_func[10]; 
assign lsu_inst_vfls       = |lsu_vlsu_func[11:10];
assign lsu_data[`LSU_DATAW-1:0] = {`LSU_DATAW{lsu_inst_vfls}} & lsu_vlsu_data[`LSU_DATAW-1:0];
assign lsu_bytes_vld[`LSU_BYTEW-1:0] = lsu_vlsu_bytes_vld[`LSU_BYTEW-1:0];
assign lsu_dest_reg[4:0]   = lsu_vlsu_dest_reg[4:0]; 
//assign lsu_nf[2:0]        = lsu_vlsu_func[18:16]; 
assign lsu_sew[1:0]        = lsu_vlsu_sew[1:0]; 

//expt fof signal
assign lsu_expt_vld      = lsu_vlsu_expt_vld;
assign lsu_vl_update     = lsu_vlsu_data_vld && !lsu_inst_fls && lsu_vlsu_vl_update && !fof_mask_ff;
assign lsu_vl_upval[6:0] = lsu_vlsu_vl_upval[6:0];

assign lsu_split_last    = lsu_vlsu_split_last;

//for st
assign lsu_fwd_done           = lsu_vlsu_data_grant;
assign lsu_fwd_rot[3:0]       = lsu_vlsu_st_offset[3:0];
assign lsu_fwd_inst_size[1:0] = lsu_vlsu_st_size[1:0];
assign lsu_fwd_sew[1:0]       = lsu_vlsu_st_sew[1:0];
assign lsu_fwd_expt           = lsu_vlsu_st_expt;
//----------------input from vec------------------
//from vtb
assign vlsu_fwd_vld             = vlsu_if_fwd_vld;
assign vlsu_reg_data[`LSU_DATAW-1:0]      = vlsu_if_reg_data[`LSU_DATAW-1:0];
assign vlsu_reg_seq_last        = vlsu_if_reg_seq_last;
assign vlsu_reg_fls             = vlsu_if_reg_fls;
assign vlsu_reg_wdata_ready     = vlsu_if_reg_wdata_ready;
assign vlsu_reg_src2_reg[4:0]   = vlsu_if_reg_src2_reg[4:0];

assign vlsu_split_cnt0_vld = vlsu_if_split_cnt0_vld; 
assign vlsu_split_cnt1_vld = vlsu_if_split_cnt1_vld; 
assign vlsu_split_cnt0[9:0]= vlsu_if_split_cnt0[9:0]; 
assign vlsu_split_cnt1[9:0]= vlsu_if_split_cnt1[9:0]; 
assign vlsu_fof_vld        = vlsu_if_fof_vld; 

//from vex1 create ahead
assign vlsu_sew[1:0] = vlsu_if_sew[1:0];
assign vlsu_nf[2:0]  = vlsu_if_nf[2:0];

//================================================
//        fof data mask
//================================================
assign abnormal_clk_en = abnormal_vld 
                         || abnormal_ff
                         || lsu_fwd_done 
                            && lsu_fwd_expt;

// &Instance("gated_clk_cell", "x_aq_lsu_fof_gated_clk"); @579
gated_clk_cell  x_aq_lsu_fof_gated_clk (
  .clk_in             (forever_cpuclk    ),
  .clk_out            (abnormal_clk      ),
  .external_en        (1'b0              ),
  .global_en          (1'b1              ),
  .local_en           (abnormal_clk_en   ),
  .module_en          (cp0_vpu_icg_en    ),
  .pad_yy_icg_scan_en (pad_yy_icg_scan_en)
);

// &Connect(.clk_in      (forever_cpuclk), @580
//          .external_en (1'b0), @581
//          .global_en   (1'b1), @582
//          .module_en   (cp0_vpu_icg_en), @583
//          .local_en    (abnormal_clk_en), @584
//          .clk_out     (abnormal_clk)); @585

always@(posedge abnormal_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    fof_mask_ff <= 1'b0;
  else if (lsu_vlsu_data_vld && !lsu_inst_fls && lsu_split_last)
    fof_mask_ff <= 1'b0;
  else if (lsu_vl_update)
    fof_mask_ff <= 1'b1;
end

//================================================
//        fof vl update
//================================================
//for wb bypass, vl can update imm
//for segment,vl update should wait until vtb valid
assign vl_update      = 1'b0;
assign vl_upval[6:0]  = 7'b0;
// &Force("nonport","lsu_vl_upval"); @633

//================================================
//        EXPT HANDLER
//================================================
//for expt,should hold mark until flush
//used to write back original value after expt

always@(posedge abnormal_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    expt_ff <= 1'b0;
  else if (rtu_yy_xx_flush)
    expt_ff <= 1'b0;
  else if (lsu_data_vld && !lsu_inst_fls && lsu_expt_vld)
    expt_ff <= 1'b1;
end

assign abnormal_vld = lsu_data_vld
                      && !lsu_inst_fls
                      && (lsu_vl_update || lsu_expt_vld);

assign abnormal_ff  = fof_mask_ff || expt_ff;
//================================================
//        vlsu full generate
//================================================
assign split_cnt_dis0[8:0] = {1'b0,vlsu_split_cnt0[7:0]} + {1'b0,~lsu_dc_split_cnt[7:0]};

assign cnt0_gt_dc = split_cnt_dis0[8]; 
assign cnt0_eq_dc = !split_cnt_dis0[8] && &split_cnt_dis0[7:0];

assign split_cnt_dis1[8:0] = {1'b0,vlsu_split_cnt1[7:0]} + {1'b0,~lsu_dc_split_cnt[7:0]};

assign cnt1_gt_dc = split_cnt_dis1[8]; 
assign cnt1_eq_dc = !split_cnt_dis1[8] && &split_cnt_dis1[7:0];  

//use split cnt to sync with lsu
//the highest bit of cnt is round bit, which distinguishing different inst
//lsu can pipe with all following condition
//1.lsu cnt <= vlsu cnt
//2.vlsu round bit == lsu_round bit
assign vlsu_vtb_ready = lsu_dc_create
                        && (vlsu_split_cnt0_vld
                               && (vlsu_split_cnt0[9:8] == lsu_dc_split_cnt[9:8])
                               && (cnt0_eq_dc || cnt0_gt_dc)
                            || vlsu_split_cnt1_vld
                               && (vlsu_split_cnt1[9:8] == lsu_dc_split_cnt[9:8])
                               && (cnt1_eq_dc || cnt1_gt_dc));
//================================================
//        output interface
//================================================
//for vtb
assign if_vlsu_vls_wb_vld             = lsu_wb_vld;
assign if_vlsu_vls_wb_abnormal        = (abnormal_vld || abnormal_ff);
assign if_vlsu_vls_wb_data[`LSU_DATAW-1:0] = merge_data[`LSU_DATAW-1:0];
assign if_vlsu_vls_wb_bytes_vld[`LSU_BYTEW-1:0]  = lsu_wb_bytes_vld[`LSU_BYTEW-1:0];

assign if_vlsu_fls_wb_vld       = lsu_vlsu_data_vld && lsu_inst_fls && !lsu_expt_vld;
assign if_vlsu_fls_reg[4:0]     = lsu_dest_reg[4:0];
assign if_vlsu_fls_data[63:0]   = lsu_data[63:0];

assign if_vlsu_fwd_done         = fwd_next;

//---------fof----------
assign if_vlsu_vl_update     = vl_update;
assign if_vlsu_vl_upval[6:0] = vl_upval[6:0];

//for lsu
assign vlsu_lsu_data_vld              = lsu_fwd_vld;
assign vlsu_lsu_data_shift[3:0]       = fwd_data_shift[3:0];
assign vlsu_lsu_wdata[`LSU_DATAW-1:0] = fwd_data[`LSU_DATAW-1:0];
assign vlsu_lsu_src2_depd             = !fwd_data_ready; 
assign vlsu_lsu_src2_reg[4:0]         = vlsu_reg_src2_reg[4:0]; 

assign vlsu_lsu_fwd_vld             = vpu_vlsu_fp_wb_vld;
assign vlsu_lsu_fwd_dest_reg[4:0]   = vpu_vlsu_fp_wb_reg[4:0];
assign vlsu_lsu_fwd_data[63:0]      = vpu_vlsu_fp_wb_data[63:0];


assign vlsu_buf_stall = lsu_dc_create
                        && !vlsu_vtb_ready
                        || vlsu_fld_stall;

//---------dtif-----------
assign vlsu_dtu_data_vld      = lsu_fwd_vld && fwd_data_ready && !lsu_fwd_done;
assign vlsu_dtu_data_vld_gate = lsu_fwd_vld; 
assign vlsu_dtu_data[63:0]    = fwd_data[63:0];
                        


// &ModuleEnd; @786
endmodule


