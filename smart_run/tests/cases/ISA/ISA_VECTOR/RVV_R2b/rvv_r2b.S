# RVV R2b: one address space, one LSU.
#
# The source buffer is written by scalar stores only and read by a vector load;
# the destination is written by a vector store and read by scalar loads.  If the
# vector side still had its own memory, the scalar loads at the end would read
# zeros and this program would take the fail path, so the check is not "the
# vector unit agreed with itself".

.option norvc
.option norelax
.text
.globl _start
_start:
    li   t0, 0x200
    csrs mstatus, t0            # VS Initial

    lui  a0, 1                  # 0x1000 source
    lui  a1, 2                  # 0x2000 destination
    lui  a2, 3                  # 0x3000 signature

    # --- scalar stores are the only writer of the source ---
    li   t0, 0x11
    sw   t0, 0(a0)
    li   t0, 0x22
    sw   t0, 4(a0)
    li   t0, 0x33
    sw   t0, 8(a0)
    li   t0, 0x44
    sw   t0, 12(a0)

    # --- vector: load, add 1, store; 4 x e32 in one 128-bit register is
    #     two 64-bit beats out of the AG, so the beat/ack walk is exercised ---
    li   t0, 4
    vsetvli zero, t0, e32, m1, ta, ma
    vle32.v  v8, (a0)
    vadd.vi  v8, v8, 1
    vse32.v  v8, (a1)

    # --- scalar loads observe what the vector store wrote ---
    lw   t3, 0(a1)
    li   t4, 0x12
    bne  t3, t4, fail
    lw   t3, 4(a1)
    li   t4, 0x23
    bne  t3, t4, fail
    lw   t3, 8(a1)
    li   t4, 0x34
    bne  t3, t4, fail
    lw   t3, 12(a1)
    li   t4, 0x45
    bne  t3, t4, fail

    li   t4, 0x5a5a
    sw   t4, 0(a2)              # signature: every comparison above passed
pass:
    j pass
fail:
    li   t4, 0x0bad
    sw   t4, 0(a2)
    j fail
