//======================================================================
// aq_rvv_vec_scoreboard.v -- architectural vector scoreboard
//
// The P2u Math RF inside the vector unit is the architectural vector
// register file.  This scoreboard tracks the one in-flight vector
// instruction (the current engine is single-instruction) until its
// architectural VRF writeback/completion.  Vector issue is stalled while
// the entry is busy; vd/vlmul are retained for the future precise-trap
// and load/store scoreboard.
//======================================================================
module aq_rvv_vec_scoreboard (
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    input             issue_valid,
    input      [4:0]  issue_vd,
    input      [2:0]  issue_vlmul,
    input             complete_valid,
    output            issue_ok,
    output            busy,
    output     [4:0]  active_vd,
    output     [2:0]  active_vlmul
);
    reg       busy_r;
    reg [4:0] vd_r;
    reg [2:0] lm_r;
    assign issue_ok = !busy_r;
    assign busy = busy_r;
    assign active_vd = vd_r;
    assign active_vlmul = lm_r;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            busy_r <= 1'b0; vd_r <= 5'd0; lm_r <= 3'd0;
        end else if (flush) begin
            busy_r <= 1'b0;
        end else begin
            if (complete_valid)
                busy_r <= 1'b0;
            else if (issue_valid && issue_ok) begin
                busy_r <= 1'b1;
                vd_r <= issue_vd;
                lm_r <= issue_vlmul;
            end
        end
    end
endmodule
