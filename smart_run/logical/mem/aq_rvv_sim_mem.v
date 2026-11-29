// Simulation-only vector data memory for the R2 core program.
module aq_rvv_sim_mem(
    input             clk,
    input             req,
    input             we,
    input      [39:0] addr,
    input      [63:0] wdata,
    input      [7:0]  wstrb,
    output            ready,
    output     [63:0] rdata,
    output            rvalid
);
    reg [63:0] mem [0:65535];
    reg [63:0] rdata_r;
    reg        rvalid_r;
    integer i;

    assign ready  = req;
    assign rdata  = rdata_r;
    assign rvalid = rvalid_r;

    initial begin
        for (i = 0; i < 65536; i = i + 1)
            mem[i] = 64'b0;
    end

    always @(posedge clk)
    begin
        rvalid_r <= 1'b0;
        if (req) begin
            if (we) begin
                for (i = 0; i < 8; i = i + 1)
                    if (wstrb[i]) mem[addr[18:3]][i*8 +: 8] <= wdata[i*8 +: 8];
            end
            else begin
                rdata_r  <= mem[addr[18:3]];
                rvalid_r <= 1'b1;
            end
        end
    end
endmodule
