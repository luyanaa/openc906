.option norvc
.option norelax
.text
.globl _start
_start:
    lui a0, 1
    lui a1, 2
    addi a2, a0, 16
    addi a3, a0, 32
    li t0, 0x200
    csrs mstatus, t0
    li t0, 4
    vsetvli zero, t0, e32, m1, tu, mu
    vle32.v v1, (a0)
    vle32.v v2, (a2)
    vle32.v v3, (a3)

    # Vector request and following scalar M request share one backend.
    vmulhsu.vv v4, v1, v2
    li t0, -21
    li t1, 4
    mul t2, t0, t1
    li t3, -84
    bne t2, t3, fail
    vmacc.vv v3, v1, v2
    mulh t2, t0, t1
    li t3, -1
    bne t2, t3, fail
    mulhsu t2, t0, t1
    bne t2, t3, fail
    mulhu t2, t0, t1
    li t3, 3
    bne t2, t3, fail
    vse32.v v3, (a1)
    addi a1, a1, 16
    vse32.v v4, (a1)
    addi a1, a1, 16

    li t2, -3
    vmul.vx v5, v1, t2
    div t2, t0, t1
    li t3, -5
    bne t2, t3, fail
    divu t2, t0, t1
    li t3, 0x3ffffffffffffffa
    bne t2, t3, fail
    rem t2, t0, t1
    li t3, -1
    bne t2, t3, fail
    remu t2, t0, t1
    li t3, 3
    bne t2, t3, fail
    vse32.v v5, (a1)
    addi a1, a1, 16
    vdiv.vv v6, v1, v2
    li t0, 0x7fffffff
    li t1, 2
    mulw t2, t0, t1
    li t3, -2
    bne t2, t3, fail
    vse32.v v6, (a1)
    addi a1, a1, 16
    li t2, -3
    vrem.vx v7, v1, t2
    li t0, 0x80000000
    li t1, -1
    divw t2, t0, t1
    li t3, -2147483648
    bne t2, t3, fail
    li t1, 1
    divuw t2, t0, t1
    bne t2, t3, fail
    li t1, -1
    remw t2, t0, t1
    bnez t2, fail
    li t0, -1
    remuw t2, t0, zero
    bne t2, t0, fail
    divuw t2, t0, t1
    li t3, 1
    bne t2, t3, fail
    li t1, 1
    divuw t2, t0, t1
    bne t2, t0, fail
    divu t2, t0, zero
    bne t2, t0, fail
    vse32.v v7, (a1)
    addi a1, a1, 16

    vmadd.vv v3, v2, v1
    li t0, 0x8000000000000000
    li t1, -1
    div t2, t0, t1
    bne t2, t0, fail
    rem t2, t0, t1
    bnez t2, fail
    vse32.v v3, (a1)
    addi a1, a1, 16
    vnmsac.vv v3, v1, v2
    vse32.v v3, (a1)
    addi a1, a1, 16
    vnmsub.vv v3, v2, v1
    vse32.v v3, (a1)
    addi a1, a1, 16
    # A mask loaded through memory must update the arithmetic v0 shadow.
    addi a4, a0, 48
    vle32.v v0, (a4)
    vmul.vv v3, v1, v2, v0.t
    vse32.v v3, (a1)
    addi a1, a1, 16

    # Signature is stored only after all scalar comparisons have succeeded.
    vse32.v v1, (a1)
pass:
    j pass
fail:
    j fail
