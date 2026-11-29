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

//======================================================================
// aq_rtu_expt_mux.v -- RTU ex1 exception selection
//
// CP0 and LSU already present synchronous ex1 exceptions.  The RVV
// execution unit presents its trap on the same edge as its completion
// (vpu_rtu_ex1_cmplt_dp), so it uses the same precise ex1 capture point
// and the architectural PC held by the RTU.  Priority is CP0, VPU, LSU:
// a vector trap can only be consumed when the vector completion source is
// selected, which keeps it from leaking into an unrelated instruction.
//======================================================================
module aq_rtu_expt_mux(
  cp0_rtu_ex1_cmplt_dp,
  cp0_rtu_ex1_expt_tval,
  cp0_rtu_ex1_expt_vec,
  cp0_rtu_ex1_expt_vld,
  dp_ex1_expt_vec,
  dp_ex1_inst_expt,
  dp_ex1_tval,
  lsu_rtu_ex1_cmplt_dp,
  lsu_rtu_ex1_expt_tval,
  lsu_rtu_ex1_expt_vec,
  lsu_rtu_ex1_expt_vld,
  vpu_rtu_ex1_cmplt_dp,
  vpu_rtu_ex1_expt_tval,
  vpu_rtu_ex1_expt_vec,
  vpu_rtu_ex1_expt_vld
);

input           cp0_rtu_ex1_cmplt_dp;
input   [39:0]  cp0_rtu_ex1_expt_tval;
input   [4 :0]  cp0_rtu_ex1_expt_vec;
input           cp0_rtu_ex1_expt_vld;
input           lsu_rtu_ex1_cmplt_dp;
input   [39:0]  lsu_rtu_ex1_expt_tval;
input   [4 :0]  lsu_rtu_ex1_expt_vec;
input           lsu_rtu_ex1_expt_vld;
input           vpu_rtu_ex1_cmplt_dp;
input   [39:0]  vpu_rtu_ex1_expt_tval;
input   [4 :0]  vpu_rtu_ex1_expt_vec;
input           vpu_rtu_ex1_expt_vld;
output          dp_ex1_inst_expt;
output  [4 :0]  dp_ex1_expt_vec;
output  [39:0]  dp_ex1_tval;

wire            vpu_expt_sel;

assign vpu_expt_sel      = vpu_rtu_ex1_expt_vld && vpu_rtu_ex1_cmplt_dp;
assign dp_ex1_inst_expt  = cp0_rtu_ex1_expt_vld
                        || vpu_expt_sel
                        || lsu_rtu_ex1_expt_vld && lsu_rtu_ex1_cmplt_dp;
assign dp_ex1_expt_vec[4:0] = cp0_rtu_ex1_cmplt_dp ? cp0_rtu_ex1_expt_vec[4:0]
                            : vpu_expt_sel         ? vpu_rtu_ex1_expt_vec[4:0]
                                                   : lsu_rtu_ex1_expt_vec[4:0];
assign dp_ex1_tval[39:0] = cp0_rtu_ex1_cmplt_dp ? cp0_rtu_ex1_expt_tval[39:0]
                         : vpu_expt_sel         ? vpu_rtu_ex1_expt_tval[39:0]
                                                : lsu_rtu_ex1_expt_tval[39:0];

endmodule
