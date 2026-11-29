# RVV R2 smoke

Hand-assembled RVV 1.0 program used by smart_run/logical/tb/tb.v:

    mstatus.VS=On
    vsetivli x0, 4, e32, m1
    vle32.v v1, 0(a0)      # 0x1000: 1,2,3,4
    vle32.v v2, 0(a2)      # 0x1010: 10,20,30,40
    vadd.vv v3, v1, v2
    vse32.v v3, 0(a1)      # 0x2000: 11,22,33,44

Copy inst.pat/data.pat into smart_run/work and run the existing tb.  The
tb initializes the RVV simulation memory at 0x1000/0x1010 and checks
0x2000/0x2008 for 11,22,33,44.  This program is retained as the R2
acceptance artifact; the core bring-up is still under debug.
