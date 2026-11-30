# RVV R2 smoke

Hand-assembled RVV 1.0 program used by smart_run/logical/tb/tb.v:

    csrs mstatus, 0x200    # VS Initial; vector retirement must make it Dirty
    csrr t1, vlenb         # P0-1: unprivileged vector CSR, must not trap
    li t2, 16
    li t0, 4
    vsetvli x0, t0, e32, m1
    vle32.v v1, 0(a0)      # 0x1000: 1,2,3,4
    vle32.v v2, 0(a2)      # 0x1010: 10,20,30,40
    vadd.vv v3, v1, v2
    bne t1, t2, skip       # vlenb must be 16
    vse32.v v3, 0(a1)      # 0x2000: 11,22,33,44
skip:

Run `C906_RTL_FACTORY/gen_rtl/rvv/regress/run_core_smoke.sh` from the repo
root. It builds the smart SoC testbench with `RVV_R2_SMOKE`, copies this
image into an isolated working directory, and requires `RVV_R2_PASS`.
The test initializes the vector simulation memory at 0x1000/0x1010 and
checks the actual stored data at 0x2000/0x2008 for 11,22,33,44.
It also proves the vector CSRs are reachable: the program compares vlenb
against 16 and skips the vector store on mismatch, so a trapped CSR read
(which left vlenb = 0 before the fix) fails the signature check instead of
passing silently.

`inst.pat` words are byte-swapped for the smart_run byte-lane loader; they
are not a list of native instruction integers. The smoke uses the core's
real IFU/IDU/CP0/RTU and a simulation-only vector memory port, not the
scalar LSU/MMU/cache path. No instruction padding is needed to avoid
vector dependencies: IDU holds EX1 until the vector unit accepts it.
