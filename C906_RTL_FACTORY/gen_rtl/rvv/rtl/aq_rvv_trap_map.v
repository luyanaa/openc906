//======================================================================
// aq_rvv_trap_map.v -- P2g-3d architectural trap packet mapper
//
// Converts an engine/dispatch exception into the architectural packet a
// CP0/RTU handoff consumes.  The current engine exception classes are:
//   code 1 : unsupported/undefined vector encoding
//   code 2 : start while busy (protocol error; should be prevented by
//            start_ready)
//   code 3 : start rejected by the resource interlock (dispatch should
//            wait for start_ready; retained for debug)
// Any of these reaching the architectural trap boundary is reported as an
// illegal instruction with the exact instruction bits and accepting PC.
// A core-specific refinement can map protocol/resource failures to a
// dedicated debug cause later.
//======================================================================
module aq_rvv_trap_map (
    input             exc_valid,
    input      [1:0]  exc_code,
    input      [31:0] inst,
    input      [63:0] pc,
    output            trap_valid,
    output     [3:0]  trap_cause,
    output     [63:0] trap_tval,
    output     [63:0] trap_epc
);
    assign trap_valid = exc_valid;
    assign trap_cause = 4'd2;                    // illegal instruction
    assign trap_tval  = {32'b0, inst};
    assign trap_epc   = pc;
endmodule
