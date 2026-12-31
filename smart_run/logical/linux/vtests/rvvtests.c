/* rvvtests.c -- freestanding compiler-generated RVV kernel validation suite.
 *
 * Built with riscv64-linux-gnu-gcc -march=rv64gcv -mabi=lp64d -O2 -static
 * -nostdlib.  Uses raw Linux syscalls and GCC <riscv_vector.h> intrinsics;
 * every vector instruction is emitted by the compiler from intrinsics.
 *
 * Linux RISC-V ABI note: syscalls discard user vector state, so tests that
 * check preservation of live vector registers across context switches must
 * remain in user mode (no syscalls) between register setup and readback.
 * Timer preemption, async signal delivery, and fault restart satisfy that.
 */
#include <riscv_vector.h>
#include <stdint.h>

typedef uint32_t u32;
typedef uint64_t u64;
typedef int32_t i32;
typedef int64_t i64;

/* ------------------------------------------------------------------ */
/* Raw syscalls (RISC-V Linux, lp64d)                                  */
/* ------------------------------------------------------------------ */
static inline long sc6(long n, long a0, long a1, long a2, long a3, long a4, long a5)
{
    register long r0 asm("a0") = a0;
    register long r1 asm("a1") = a1;
    register long r2 asm("a2") = a2;
    register long r3 asm("a3") = a3;
    register long r4 asm("a4") = a4;
    register long r5 asm("a5") = a5;
    register long r7 asm("a7") = n;
    asm volatile("ecall"
                 : "+r"(r0)
                 : "r"(r1), "r"(r2), "r"(r3), "r"(r4), "r"(r5), "r"(r7)
                 : "memory");
    return r0;
}

static void sys_exit_group(long code) __attribute__((noreturn));
static void sys_exit_group(long code)
{
    sc6(94, code, 0, 0, 0, 0, 0);
    for (;;) { }
}
static void sys_exit(long code) __attribute__((noreturn));
static void sys_exit(long code)
{
    sc6(93, code, 0, 0, 0, 0, 0);
    for (;;) { }
}

static long sys_write(long fd, const void *buf, long len)
{
    return sc6(64, fd, (long)buf, len, 0, 0, 0);
}
static long sys_getpid(void) { return sc6(172, 0, 0, 0, 0, 0, 0); }
static long sys_sched_yield(void) { return sc6(124, 0, 0, 0, 0, 0, 0); }
static long sys_clone(long flags, long newsp, long ptid, long tls, long ctid)
{
    return sc6(220, flags, newsp, ptid, tls, ctid, 0);
}
static long sys_wait4(long pid, int *status, long options, void *rusage)
{
    return sc6(260, pid, (long)status, options, (long)rusage, 0, 0);
}
static long sys_mmap(void *addr, long len, long prot, long flags, long fd, long off)
{
    return sc6(222, (long)addr, len, prot, flags, fd, off);
}
static long sys_munmap(void *addr, long len)
{
    return sc6(215, (long)addr, len, 0, 0, 0, 0);
}
static long sys_rt_sigaction(int sig, const void *act, void *oact, long sigsetsize)
{
    return sc6(134, sig, (long)act, (long)oact, sigsetsize, 0, 0);
}
static long sys_kill(long pid, int sig)
{
    return sc6(129, pid, sig, 0, 0, 0, 0);
}
static long sys_execve(const char *path, char *const argv[], char *const envp[])
{
    return sc6(221, (long)path, (long)argv, (long)envp, 0, 0, 0);
}

#define SYS_EXIT_GROUP 94
#define SIGCHLD_LINUX 17
#define SIGUSR1_LINUX 10
#define PROT_RW 3
#define MAP_PRIVATE_ANON 0x22
#define MAP_SHARED_ANON 0x21
#define PAGE_SIZE 4096UL
#define SPIN_LIMIT 2000000UL

static long slen(const char *s)
{
    long n = 0;
    while (s[n]) n++;
    return n;
}
static void puts_raw(const char *s)
{
    sys_write(1, s, slen(s));
}
static int str_eq(const char *a, const char *b)
{
    while (*a && *b && *a == *b) { a++; b++; }
    return *a == *b;
}
static void put_hex32(u32 v)
{
    char b[11];
    static const char hx[] = "0123456789abcdef";
    b[0] = '0'; b[1] = 'x';
    for (int i = 0; i < 8; i++)
        b[2 + i] = hx[(v >> (28 - 4 * i)) & 0xf];
    b[10] = '\n';
    sys_write(1, b, 11);
}
static void put_dec32(u32 v)
{
    char b[16];
    int i = 15;
    b[i--] = '\n';
    do {
        b[i--] = (char)('0' + (v % 10u));
        v /= 10u;
    } while (v);
    sys_write(1, &b[i + 1], 15 - i);
}

/* ------------------------------------------------------------------ */
/* Shared synchronization block                                        */
/* ------------------------------------------------------------------ */
struct shared {
    volatile int ready;
    volatile int left;
    volatile int done;
    volatile int live;
    volatile int go;
    volatile int stop;
    volatile unsigned long ticks;
    volatile int sig_done;
};

/* ------------------------------------------------------------------ */
/* 32 vector register macros (compiler-generated vmv.v.x / vse32.v)     */
/* ------------------------------------------------------------------ */
#define VL_E32 4

#define VDECL(N) register vint32m1_t rv##N asm("v" #N);
#define VINIT(N, base) rv##N = __riscv_vmv_v_x_i32m1((i32)((base) + (unsigned)(N)), VL_E32);
#define VSTORE(N, out) __riscv_vse32_v_i32m1(&(out)[(N) * 4], rv##N, VL_E32);

#define VDECL_ALL \
    VDECL(0)  VDECL(1)  VDECL(2)  VDECL(3)  VDECL(4)  VDECL(5)  VDECL(6)  VDECL(7) \
    VDECL(8)  VDECL(9)  VDECL(10) VDECL(11) VDECL(12) VDECL(13) VDECL(14) VDECL(15) \
    VDECL(16) VDECL(17) VDECL(18) VDECL(19) VDECL(20) VDECL(21) VDECL(22) VDECL(23) \
    VDECL(24) VDECL(25) VDECL(26) VDECL(27) VDECL(28) VDECL(29) VDECL(30) VDECL(31)

#define VINIT_ALL(base) \
    VINIT(0,base)  VINIT(1,base)  VINIT(2,base)  VINIT(3,base)  VINIT(4,base)  VINIT(5,base)  VINIT(6,base)  VINIT(7,base) \
    VINIT(8,base)  VINIT(9,base)  VINIT(10,base) VINIT(11,base) VINIT(12,base) VINIT(13,base) VINIT(14,base) VINIT(15,base) \
    VINIT(16,base) VINIT(17,base) VINIT(18,base) VINIT(19,base) VINIT(20,base) VINIT(21,base) VINIT(22,base) VINIT(23,base) \
    VINIT(24,base) VINIT(25,base) VINIT(26,base) VINIT(27,base) VINIT(28,base) VINIT(29,base) VINIT(30,base) VINIT(31,base)

#define VSTORE_ALL(out) \
    VSTORE(0,out)  VSTORE(1,out)  VSTORE(2,out)  VSTORE(3,out)  VSTORE(4,out)  VSTORE(5,out)  VSTORE(6,out)  VSTORE(7,out) \
    VSTORE(8,out)  VSTORE(9,out)  VSTORE(10,out) VSTORE(11,out) VSTORE(12,out) VSTORE(13,out) VSTORE(14,out) VSTORE(15,out) \
    VSTORE(16,out) VSTORE(17,out) VSTORE(18,out) VSTORE(19,out) VSTORE(20,out) VSTORE(21,out) VSTORE(22,out) VSTORE(23,out) \
    VSTORE(24,out) VSTORE(25,out) VSTORE(26,out) VSTORE(27,out) VSTORE(28,out) VSTORE(29,out) VSTORE(30,out) VSTORE(31,out)

#define VBAR8(N) asm volatile("" : "+vr"(rv##N), "+vr"(rv##N##1), "+vr"(rv##N##2), "+vr"(rv##N##3), \
                                 "+vr"(rv##N##4), "+vr"(rv##N##5), "+vr"(rv##N##6), "+vr"(rv##N##7));
#define VBAR_ALL \
    asm volatile("" : "+vr"(rv0), "+vr"(rv1), "+vr"(rv2), "+vr"(rv3), "+vr"(rv4), "+vr"(rv5), "+vr"(rv6), "+vr"(rv7)); \
    asm volatile("" : "+vr"(rv8), "+vr"(rv9), "+vr"(rv10), "+vr"(rv11), "+vr"(rv12), "+vr"(rv13), "+vr"(rv14), "+vr"(rv15)); \
    asm volatile("" : "+vr"(rv16), "+vr"(rv17), "+vr"(rv18), "+vr"(rv19), "+vr"(rv20), "+vr"(rv21), "+vr"(rv22), "+vr"(rv23)); \
    asm volatile("" : "+vr"(rv24), "+vr"(rv25), "+vr"(rv26), "+vr"(rv27), "+vr"(rv28), "+vr"(rv29), "+vr"(rv30), "+vr"(rv31) :: "memory");
#define VKEEP_ALL \
    asm volatile("" : "+vr"(rv0), "+vr"(rv1), "+vr"(rv2), "+vr"(rv3), "+vr"(rv4), "+vr"(rv5), "+vr"(rv6), "+vr"(rv7)); \
    asm volatile("" : "+vr"(rv8), "+vr"(rv9), "+vr"(rv10), "+vr"(rv11), "+vr"(rv12), "+vr"(rv13), "+vr"(rv14), "+vr"(rv15)); \
    asm volatile("" : "+vr"(rv16), "+vr"(rv17), "+vr"(rv18), "+vr"(rv19), "+vr"(rv20), "+vr"(rv21), "+vr"(rv22), "+vr"(rv23)); \
    asm volatile("" : "+vr"(rv24), "+vr"(rv25), "+vr"(rv26), "+vr"(rv27), "+vr"(rv28), "+vr"(rv29), "+vr"(rv30), "+vr"(rv31) :: "memory");

static int check_v32(const u32 *out, u32 base)
{
    for (int n = 0; n < 32; n++)
        for (int l = 0; l < 4; l++)
            if (out[n * 4 + l] != base + (u32)n)
                return 1;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 32 scalar FP register macros (compiler-generated fld/fsd)            */
/* ------------------------------------------------------------------ */
#define FDECL(N) register double fd##N asm("f" #N) = fpv[N];
#define FBAR_ALL \
    asm volatile("" : "+f"(fd0), "+f"(fd1), "+f"(fd2), "+f"(fd3), "+f"(fd4), "+f"(fd5), "+f"(fd6), "+f"(fd7)); \
    asm volatile("" : "+f"(fd8), "+f"(fd9), "+f"(fd10), "+f"(fd11), "+f"(fd12), "+f"(fd13), "+f"(fd14), "+f"(fd15)); \
    asm volatile("" : "+f"(fd16), "+f"(fd17), "+f"(fd18), "+f"(fd19), "+f"(fd20), "+f"(fd21), "+f"(fd22), "+f"(fd23)); \
    asm volatile("" : "+f"(fd24), "+f"(fd25), "+f"(fd26), "+f"(fd27), "+f"(fd28), "+f"(fd29), "+f"(fd30), "+f"(fd31) :: "memory");
#define FKEEP_ALL \
    asm volatile("" : "+f"(fd0), "+f"(fd1), "+f"(fd2), "+f"(fd3), "+f"(fd4), "+f"(fd5), "+f"(fd6), "+f"(fd7)); \
    asm volatile("" : "+f"(fd8), "+f"(fd9), "+f"(fd10), "+f"(fd11), "+f"(fd12), "+f"(fd13), "+f"(fd14), "+f"(fd15)); \
    asm volatile("" : "+f"(fd16), "+f"(fd17), "+f"(fd18), "+f"(fd19), "+f"(fd20), "+f"(fd21), "+f"(fd22), "+f"(fd23)); \
    asm volatile("" : "+f"(fd24), "+f"(fd25), "+f"(fd26), "+f"(fd27), "+f"(fd28), "+f"(fd29), "+f"(fd30), "+f"(fd31) :: "memory");
#define FSTORE_ALL(fout) \
    (fout)[0]=fd0; (fout)[1]=fd1; (fout)[2]=fd2; (fout)[3]=fd3; (fout)[4]=fd4; (fout)[5]=fd5; (fout)[6]=fd6; (fout)[7]=fd7; \
    (fout)[8]=fd8; (fout)[9]=fd9; (fout)[10]=fd10; (fout)[11]=fd11; (fout)[12]=fd12; (fout)[13]=fd13; (fout)[14]=fd14; (fout)[15]=fd15; \
    (fout)[16]=fd16; (fout)[17]=fd17; (fout)[18]=fd18; (fout)[19]=fd19; (fout)[20]=fd20; (fout)[21]=fd21; (fout)[22]=fd22; (fout)[23]=fd23; \
    (fout)[24]=fd24; (fout)[25]=fd25; (fout)[26]=fd26; (fout)[27]=fd27; (fout)[28]=fd28; (fout)[29]=fd29; (fout)[30]=fd30; (fout)[31]=fd31;
#define FDECL_ALL \
    FDECL(0)  FDECL(1)  FDECL(2)  FDECL(3)  FDECL(4)  FDECL(5)  FDECL(6)  FDECL(7) \
    FDECL(8)  FDECL(9)  FDECL(10) FDECL(11) FDECL(12) FDECL(13) FDECL(14) FDECL(15) \
    FDECL(16) FDECL(17) FDECL(18) FDECL(19) FDECL(20) FDECL(21) FDECL(22) FDECL(23) \
    FDECL(24) FDECL(25) FDECL(26) FDECL(27) FDECL(28) FDECL(29) FDECL(30) FDECL(31)

/* ------------------------------------------------------------------ */
/* Process clone (fork-like) + thread clone trampoline                 */
/* ------------------------------------------------------------------ */
static long raw_fork(void)
{
    return sys_clone(SIGCHLD_LINUX, 0, 0, 0, 0);
}

extern long clone_thread_asm(void (*fn)(void *), void *arg, void *stack_top);
__asm__(
".text\n"
".globl clone_thread_asm\n"
".type clone_thread_asm, @function\n"
"clone_thread_asm:\n"
"  addi sp, sp, -32\n"
"  sd ra, 24(sp)\n"
"  sd s0, 16(sp)\n"
"  sd s1, 8(sp)\n"
"  sd s2, 0(sp)\n"
"  mv s0, a0\n"
"  mv s1, a1\n"
"  mv s2, a2\n"
"  li a0, 0x50f00\n"          /* VM|FS|FILES|SIGHAND|THREAD|SYSVSEM */
"  mv a1, s2\n"
"  li a2, 0\n"
"  li a3, 0\n"
"  li a4, 0\n"
"  li a7, 220\n"
"  ecall\n"
"  beqz a0, 2f\n"
"  ld ra, 24(sp)\n"
"  ld s0, 16(sp)\n"
"  ld s1, 8(sp)\n"
"  ld s2, 0(sp)\n"
"  addi sp, sp, 32\n"
"  ret\n"
"2:\n"
"  mv a0, s1\n"
"  jalr ra, s0, 0\n"
"  li a0, 0\n"
"  li a7, 93\n"
"  ecall\n"
"3: j 3b\n"
".size clone_thread_asm, .-clone_thread_asm\n"
);

static void wait_child(long pid, int *ok)
{
    int st = -1;
    long r;
    do { r = sys_wait4(pid, &st, 0, 0); } while (r != pid && r != -1);
    *ok = (r == pid && st == 0);
}

/* ------------------------------------------------------------------ */
/* 1. multi-process isolation of all 32 vector register contexts       */
/* ------------------------------------------------------------------ */
static int live_vec_barrier(int ctx, struct shared *sh, u32 *out)
{
    const u32 base = 0x10000000u * (u32)(ctx + 1);
    VDECL_ALL
    VINIT_ALL(base)
    VBAR_ALL

    __atomic_fetch_add(&sh->ready, 1, __ATOMIC_SEQ_CST);
    unsigned long guard = 0;
    while (__atomic_load_n(&sh->ready, __ATOMIC_SEQ_CST) < 2) {
        if (++guard > SPIN_LIMIT) return 10;
    }
    __atomic_fetch_add(&sh->left, 1, __ATOMIC_SEQ_CST);
    guard = 0;
    while (__atomic_load_n(&sh->left, __ATOMIC_SEQ_CST) < 2) {
        if (++guard > SPIN_LIMIT) return 11;
    }
    VKEEP_ALL
    VSTORE_ALL(out)
    if (check_v32(out, base)) return 12;
    return 0;
}

static int test_proc32(void)
{
    struct shared *sh = (struct shared *)sys_mmap(0, PAGE_SIZE, PROT_RW,
                                                  MAP_SHARED_ANON, -1, 0);
    if ((unsigned long)sh >= (unsigned long)-4096) return 1;
    sh->ready = 0; sh->left = 0;
    long pid = raw_fork();
    if (pid < 0) return 2;
    if (pid == 0) {
        u32 out[128];
        int rc = live_vec_barrier(1, sh, out);
        sys_exit_group(rc);
    }
    u32 out[128];
    int rc = live_vec_barrier(0, sh, out);
    int ok = 0;
    wait_child(pid, &ok);
    if (!ok) rc = 20;
    sys_munmap(sh, PAGE_SIZE);
    return rc;
}

/* ------------------------------------------------------------------ */
/* 2. multi-thread isolation of all 32 V regs + FP/RVV mixed context   */
/* ------------------------------------------------------------------ */
static const u64 fp_bits[2][32] = {
    {
        0x3ff0000000000000ULL, 0x3ff0000000000001ULL, 0x3ff0000000000002ULL, 0x3ff0000000000003ULL,
        0x3ff0000000000004ULL, 0x3ff0000000000005ULL, 0x3ff0000000000006ULL, 0x3ff0000000000007ULL,
        0x3ff0000000000008ULL, 0x3ff0000000000009ULL, 0x3ff000000000000aULL, 0x3ff000000000000bULL,
        0x3ff000000000000cULL, 0x3ff000000000000dULL, 0x3ff000000000000eULL, 0x3ff000000000000fULL,
        0x3ff0000000000010ULL, 0x3ff0000000000011ULL, 0x3ff0000000000012ULL, 0x3ff0000000000013ULL,
        0x3ff0000000000014ULL, 0x3ff0000000000015ULL, 0x3ff0000000000016ULL, 0x3ff0000000000017ULL,
        0x3ff0000000000018ULL, 0x3ff0000000000019ULL, 0x3ff000000000001aULL, 0x3ff000000000001bULL,
        0x3ff000000000001cULL, 0x3ff000000000001dULL, 0x3ff000000000001eULL, 0x3ff000000000001fULL
    },
    {
        0x4000000000000000ULL, 0x4000000000000001ULL, 0x4000000000000002ULL, 0x4000000000000003ULL,
        0x4000000000000004ULL, 0x4000000000000005ULL, 0x4000000000000006ULL, 0x4000000000000007ULL,
        0x4000000000000008ULL, 0x4000000000000009ULL, 0x400000000000000aULL, 0x400000000000000bULL,
        0x400000000000000cULL, 0x400000000000000dULL, 0x400000000000000eULL, 0x400000000000000fULL,
        0x4000000000000010ULL, 0x4000000000000011ULL, 0x4000000000000012ULL, 0x4000000000000013ULL,
        0x4000000000000014ULL, 0x4000000000000015ULL, 0x4000000000000016ULL, 0x4000000000000017ULL,
        0x4000000000000018ULL, 0x4000000000000019ULL, 0x400000000000001aULL, 0x400000000000001bULL,
        0x400000000000001cULL, 0x400000000000001dULL, 0x400000000000001eULL, 0x400000000000001fULL
    }
};

static struct shared g_thr;
static volatile int g_worker_rc = -1;
static volatile int g_worker_done;
static unsigned char g_tstack[16384] __attribute__((aligned(16)));

static int live_vec_fp_barrier(int ctx, struct shared *sh, u32 *out, volatile double *fout)
{
    const u32 base = 0x20000000u * (u32)(ctx + 1);
    const double *fpv = (const double *)fp_bits[ctx];
    VDECL_ALL
    FDECL_ALL
    VINIT_ALL(base)
    VBAR_ALL
    FBAR_ALL

    __atomic_fetch_add(&sh->ready, 1, __ATOMIC_SEQ_CST);
    unsigned long guard = 0;
    while (__atomic_load_n(&sh->ready, __ATOMIC_SEQ_CST) < 2) {
        if (++guard > SPIN_LIMIT) return 20;
    }
    __atomic_fetch_add(&sh->left, 1, __ATOMIC_SEQ_CST);
    guard = 0;
    while (__atomic_load_n(&sh->left, __ATOMIC_SEQ_CST) < 2) {
        if (++guard > SPIN_LIMIT) return 21;
    }
    VKEEP_ALL
    FKEEP_ALL
    VSTORE_ALL(out)
    FSTORE_ALL(fout)
    if (check_v32(out, base)) return 22;
    {
        const volatile u64 *fb = (const volatile u64 *)fout;
        for (int n = 0; n < 32; n++)
            if (fb[n] != fp_bits[ctx][n]) return 23;
    }
    return 0;
}

static void thread_worker_entry(void *arg)
{
    (void)arg;
    u32 out[128];
    volatile double fout[32];
    int rc = live_vec_fp_barrier(1, &g_thr, out, fout);
    g_worker_rc = rc;
    g_worker_done = 1;
}

static int test_thread32mix(void)
{
    g_thr.ready = 0; g_thr.left = 0;
    g_worker_rc = -1; g_worker_done = 0;
    long tid = clone_thread_asm(thread_worker_entry, 0, &g_tstack[sizeof(g_tstack)]);
    if (tid < 0) return 1;
    u32 out[128];
    volatile double fout[32];
    int rc = live_vec_fp_barrier(0, &g_thr, out, fout);
    unsigned long guard = 0;
    while (!g_worker_done) {
        if (++guard > SPIN_LIMIT) return 2;
    }
    if (g_worker_rc != 0) return 3;
    if (rc != 0) return rc;
    return 0;
}

/* Compiler-generated vector FP multiply (A5 path) under Linux. */
static int test_vfmul(void)
{
    static const u64 a_bits[2] __attribute__((aligned(16))) = { 0x3ff8000000000000ULL, 0x4004000000000000ULL }; /* 1.5, 2.5 */
    static const u64 b_bits[2] __attribute__((aligned(16))) = { 0x4000000000000000ULL, 0x4010000000000000ULL }; /* 2.0, 4.0 */
    u64 c_bits[2] __attribute__((aligned(16))) = { 0, 0 };
    vfloat64m1_t va = __riscv_vle64_v_f64m1((const double *)a_bits, 2);
    vfloat64m1_t vb = __riscv_vle64_v_f64m1((const double *)b_bits, 2);
    vfloat64m1_t vc = __riscv_vfmul_vv_f64m1(va, vb, 2);
    __riscv_vse64_v_f64m1((double *)c_bits, vc, 2);
    if (c_bits[0] != 0x4008000000000000ULL) return 1; /* 3.0 */
    if (c_bits[1] != 0x4024000000000000ULL) return 2; /* 10.0 */
    return 0;
}

/* ------------------------------------------------------------------ */
/* 3. explicit timer preemption during a live vector loop              */
/* ------------------------------------------------------------------ */
static volatile unsigned long tp_ticks, tp_stop, tp_done, tp_go;
static unsigned char tp_stack[16384] __attribute__((aligned(16)));

static void tp_worker_entry(void *arg)
{
    (void)arg;
    while (!tp_go) { }
    while (!tp_stop) {
        tp_ticks++;
    }
    tp_done = 1;
}

static int test_timer(void)
{
    tp_ticks = 0; tp_stop = 0; tp_done = 0; tp_go = 0;
    long tid = clone_thread_asm(tp_worker_entry, 0, &tp_stack[sizeof(tp_stack)]);
    if (tid < 0) return 1;
    tp_go = 1;

    vint32m1_t acc = __riscv_vmv_v_x_i32m1(0, 4);
    u32 iters = 0;
    const u32 max_iters = 200000u;
    while (iters < max_iters && tp_ticks == 0) {
        acc = __riscv_vadd_vx_i32m1(acc, 1, 4);
        asm volatile("" : "+vr"(acc));
        iters++;
    }
    int preempted = (tp_ticks != 0);
    u32 out[4] __attribute__((aligned(16)));
    __riscv_vse32_v_i32m1(out, acc, 4);
    tp_stop = 1;

    int lanes_ok = (out[0] == iters && out[1] == iters &&
                    out[2] == iters && out[3] == iters);
    unsigned long guard = 0;
    while (!tp_done) {
        if (++guard > SPIN_LIMIT) return 2;
    }
    if (!preempted) return 3;
    if (!lanes_ok) return 4;
    if (iters == 0) return 5;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 3b. timer preemption during reduction/gather/compress loop          */
/* ------------------------------------------------------------------ */
static int test_intmix_preempt(void)
{
    tp_ticks = 0; tp_stop = 0; tp_done = 0; tp_go = 0;
    long tid = clone_thread_asm(tp_worker_entry, 0, &tp_stack[sizeof(tp_stack)]);
    if (tid < 0) return 1;
    tp_go = 1;

    static const u32 idx[4] __attribute__((aligned(16))) = { 3, 1, 0, 2 };
    static const u32 idx0[4] __attribute__((aligned(16))) = { 0, 0, 0, 0 };
    vuint32m1_t vi = __riscv_vle32_v_u32m1(idx, 4);
    vuint32m1_t vi0 = __riscv_vle32_v_u32m1(idx0, 4);
    vuint32m1_t v = __riscv_vmv_v_x_u32m1(0, 4);
    vuint32m1_t acc = __riscv_vmv_v_x_u32m1(0, 4);
    u32 iters = 0;
    const u32 max_iters = 200000u;
    while (iters < max_iters && tp_ticks == 0) {
        v = __riscv_vadd_vx_u32m1(v, 1, 4);
        vuint32m1_t g = __riscv_vrgather_vv_u32m1(v, vi, 4);
        vuint32m1_t z = __riscv_vmv_v_x_u32m1(0, 4);
        vuint32m1_t r = __riscv_vredsum_vs_u32m1_u32m1(g, z, 4);
        vuint32m1_t vid = __riscv_vid_v_u32m1(4);
        vbool32_t m = __riscv_vmseq_vx_u32m1_b32(vid, 0, 4);
        vuint32m1_t c = __riscv_vcompress_vm_u32m1(g, m, 4);
        vuint32m1_t rb = __riscv_vrgather_vv_u32m1(r, vi0, 4);
        vuint32m1_t cb = __riscv_vrgather_vv_u32m1(c, vi0, 4);
        acc = __riscv_vadd_vv_u32m1(acc, rb, 4);
        acc = __riscv_vadd_vv_u32m1(acc, cb, 4);
        asm volatile("" : "+vr"(acc));
        iters++;
    }
    int preempted = (tp_ticks != 0);
    u32 out[4] __attribute__((aligned(16)));
    __riscv_vse32_v_u32m1(out, acc, 4);
    tp_stop = 1;
    unsigned long guard = 0;
    while (!tp_done) {
        if (++guard > SPIN_LIMIT) return 2;
    }
    if (!preempted) return 3;
    if (iters == 0) return 4;
    /* Each iteration adds 4*k (reduction broadcast) + k (compress lane0),
     * k = 1..iters, so the per-lane total is 5*iters*(iters+1)/2 modulo
     * 2^32. */
    u32 exp = (u32)(((u64)5 * (u64)iters * (u64)(iters + 1)) >> 1);
    for (int i = 0; i < 4; i++)
        if (out[i] != exp) return 10 + i;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 3c. autovectorized scalar loop (build with -ftree-vectorize)        */
/* ------------------------------------------------------------------ */
static void __attribute__((noinline))
add_arrays(const u32 *a, const u32 *b, u32 *c, unsigned n)
{
    for (unsigned i = 0; i < n; i++)
        c[i] = a[i] + b[i];
}

static int test_autovec(void)
{
    enum { N = 64 };
    u32 a[N] __attribute__((aligned(16)));
    u32 b[N] __attribute__((aligned(16)));
    u32 c[N] __attribute__((aligned(16)));
    for (unsigned i = 0; i < N; i++) {
        a[i] = i * 3u + 1u;
        b[i] = i * 5u + 2u;
        c[i] = 0;
    }
    add_arrays(a, b, c, N);
    for (unsigned i = 0; i < N; i++)
        if (c[i] != i * 8u + 3u) return 1 + (int)i;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 4. signal frame / sigreturn preserving all 32 vector registers      */
/* ------------------------------------------------------------------ */
struct ksigaction {
    void (*handler)(int);
    unsigned long flags;
    unsigned long mask;
};

static volatile int sg_done;
static volatile int sg_seen;
static u32 sg_handler_sink[128];

static void sg_handler(int sig)
{
    sg_seen = sig;
    VDECL_ALL
    VINIT_ALL(0xdead0000u)
    VBAR_ALL
    VSTORE_ALL(sg_handler_sink)
    sg_done = 1;
}

static int sg_child(struct shared *sh)
{
    struct ksigaction sa;
    sa.handler = sg_handler;
    sa.flags = 0;
    sa.mask = 0;
    long r = sys_rt_sigaction(SIGUSR1_LINUX, &sa, 0, 8);
    if (r != 0) return 1;
    sg_done = 0; sg_seen = 0;
    const u32 base = 0x55000000u;
    VDECL_ALL
    VINIT_ALL(base)
    VBAR_ALL
    sh->live = 1;               /* after vector init, no syscall from here */
    unsigned long guard = 0;
    while (!sg_done) {
        if (++guard > SPIN_LIMIT) return 2;
    }
    VKEEP_ALL
    u32 out[128];
    VSTORE_ALL(out)
    if (check_v32(out, base)) return 3;
    if (sg_seen != SIGUSR1_LINUX) return 4;
    if (sg_handler_sink[0] != 0xdead0000u) return 5;
    return 0;
}

static int test_sigframe(void)
{
    struct shared *sh = (struct shared *)sys_mmap(0, PAGE_SIZE, PROT_RW,
                                                  MAP_SHARED_ANON, -1, 0);
    if ((unsigned long)sh >= (unsigned long)-4096) return 1;
    sh->live = 0;
    long pid = raw_fork();
    if (pid < 0) return 2;
    if (pid == 0) {
        int rc = sg_child(sh);
        sys_exit_group(rc);
    }
    unsigned long guard = 0;
    while (!sh->live) {
        sys_sched_yield();
        if (++guard > 2000000UL) return 3;
    }
    if (sys_kill(pid, SIGUSR1_LINUX) != 0) return 4;
    int ok = 0;
    wait_child(pid, &ok);
    sys_munmap(sh, PAGE_SIZE);
    return ok ? 0 : 5;
}

/* ------------------------------------------------------------------ */
/* 5. fork fresh V context + exec fresh V context + fresh vector dump  */
/* ------------------------------------------------------------------ */
static int check_vec_zero(void)
{
    u32 out[128];
    VDECL_ALL
    VBAR_ALL
    VSTORE_ALL(out)
    for (int n = 0; n < 128; n++)
        if (out[n] != 0)
            return 10 + n;
    return 0;
}

static int dirty_vec_regs(void)
{
    u32 out[128];
    VDECL_ALL
    VINIT_ALL(0x77000000u)
    VBAR_ALL
    VSTORE_ALL(out)
    return check_v32(out, 0x77000000u);
}

static int test_forkexec(const char *self_path)
{
    /* fork: child starts from fresh zeroed V context */
    if (dirty_vec_regs() != 0) return 1;
    long pid = raw_fork();
    if (pid < 0) return 2;
    if (pid == 0) {
        int rc = check_vec_zero();
        sys_exit_group(rc);
    }
    int ok = 0;
    wait_child(pid, &ok);
    if (!ok) return 3;

    /* exec: new program starts from fresh zeroed V context */
    pid = raw_fork();
    if (pid < 0) return 4;
    if (pid == 0) {
        dirty_vec_regs();
        char *argv_exec[3];
        char *envp[1];
        argv_exec[0] = (char *)self_path;
        argv_exec[1] = (char *)"exec-child";
        argv_exec[2] = 0;
        envp[0] = 0;
        sys_execve(self_path, argv_exec, envp);
        sys_exit_group(50);
    }
    wait_child(pid, &ok);
    if (!ok) return 5;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 6. cross-page vector memory access / page fault restart             */
/* ------------------------------------------------------------------ */
static void *map_two_pages(void)
{
    long p = sys_mmap(0, 2 * PAGE_SIZE, PROT_RW, MAP_PRIVATE_ANON, -1, 0);
    if ((unsigned long)p >= (unsigned long)-4096) return 0;
    return (void *)p;
}

/* Keep the page-crossing probes in their hand-written intrinsic form; the
 * rest of the suite is built with -ftree-vectorize. */
static int __attribute__((optimize("no-tree-vectorize"))) test_crosspage(void)
{
    /* E32 vector store crosses from mapped page0 into untouched page1. */
    {
        u32 *p = (u32 *)map_two_pages();
        if (!p) return 1;
        p[1022] = 0xa0a0a0a0u;
        p[1023] = 0xb0b0b0b0u;
        u32 src[4] __attribute__((aligned(16))) = {
            0x11111111u, 0x22222222u, 0x33333333u, 0x44444444u
        };
        vint32m1_t v = __riscv_vle32_v_i32m1(src, 4);
        __riscv_vse32_v_i32m1((u32 *)((volatile u32 *)p + 1022), v, 4);
        if (p[1022] != 0x11111111u || p[1023] != 0x22222222u ||
            p[1024] != 0x33333333u || p[1025] != 0x44444444u ||
            p[1026] != 0u) return 2;
        sys_munmap(p, 2 * PAGE_SIZE);
    }

    /* E32 vector load crosses from mapped page0 into untouched page1. */
    {
        u32 *p = (u32 *)map_two_pages();
        if (!p) return 3;
        p[1022] = 0x12345678u;
        p[1023] = 0x9abcdef0u;
        u32 dst[4] __attribute__((aligned(16)));
        vint32m1_t v = __riscv_vle32_v_i32m1((u32 *)((volatile u32 *)p + 1022), 4);
        __riscv_vse32_v_i32m1(dst, v, 4);
        if (dst[0] != 0x12345678u || dst[1] != 0x9abcdef0u ||
            dst[2] != 0u || dst[3] != 0u) return 4;
        sys_munmap(p, 2 * PAGE_SIZE);
    }

    /* E64 vector store crosses page boundary (one element per page). */
    {
        u64 *p = (u64 *)map_two_pages();
        if (!p) return 5;
        p[511] = 0x0102030405060708ULL;
        u64 src[2] __attribute__((aligned(16))) = {
            0x1111222233334444ULL, 0x5555666677778888ULL
        };
        vint64m1_t v = __riscv_vle64_v_i64m1((const i64 *)src, 2);
        __riscv_vse64_v_i64m1((i64 *)((volatile u64 *)p + 511), v, 2);
        if (p[511] != 0x1111222233334444ULL ||
            p[512] != 0x5555666677778888ULL ||
            p[513] != 0ULL) return 6;
        sys_munmap(p, 2 * PAGE_SIZE);
    }

    /* E64 vector load crosses page boundary into untouched page1. */
    {
        u64 *p = (u64 *)map_two_pages();
        if (!p) return 7;
        p[511] = 0xaaaa5555bbbb6666ULL;
        u64 dst[2] __attribute__((aligned(16)));
        vint64m1_t v = __riscv_vle64_v_i64m1((const i64 *)((volatile u64 *)p + 511), 2);
        __riscv_vse64_v_i64m1((i64 *)dst, v, 2);
        if (dst[0] != 0xaaaa5555bbbb6666ULL || dst[1] != 0ULL) return 8;
        sys_munmap(p, 2 * PAGE_SIZE);
    }
    return 0;
}

/* ------------------------------------------------------------------ */
/* 7. scalar FP32/FP64 coverage (F/D/Zicsr)                            */
/* ------------------------------------------------------------------ */
#define CSR_RD(csr) ({ u64 v_; asm volatile("csrr %0, " #csr : "=r"(v_)); v_; })
#define CSR_WR(csr, val) do { u64 v_ = (u64)(val); \
    asm volatile("csrw " #csr ", %0" :: "r"(v_) : "memory"); } while (0)

static inline u64 fp_dbits(double d)
{
    union { double d; u64 u; } x;
    x.d = d;
    return x.u;
}
static inline double fp_bitsd(u64 u)
{
    union { double d; u64 u; } x;
    x.u = u;
    return x.d;
}
static inline u32 fp_fbits(float f)
{
    union { float f; u32 u; } x;
    x.f = f;
    return x.u;
}
static inline float fp_bitsf(u32 u)
{
    union { float f; u32 u; } x;
    x.u = u;
    return x.f;
}

static double fp_add_d(double a, double b)
{
    double r;
    asm volatile("fadd.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static double fp_sub_d(double a, double b)
{
    double r;
    asm volatile("fsub.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static double fp_mul_d(double a, double b)
{
    double r;
    asm volatile("fmul.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static double fp_div_d(double a, double b)
{
    double r;
    asm volatile("fdiv.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static double fp_sqrt_d(double a)
{
    double r;
    asm volatile("fsqrt.d %0, %1" : "=f"(r) : "f"(a));
    return r;
}
static double fp_fma_d(double a, double b, double c)
{
    double r;
    asm volatile("fmadd.d %0, %1, %2, %3"
                 : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static float fp_fma_s(float a, float b, float c)
{
    float r;
    asm volatile("fmadd.s %0, %1, %2, %3"
                 : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static float fp_cvt_s_d(double a)
{
    float r;
    asm volatile("fcvt.s.d %0, %1" : "=f"(r) : "f"(a));
    return r;
}
static double fp_cvt_d_s(float a)
{
    double r;
    asm volatile("fcvt.d.s %0, %1" : "=f"(r) : "f"(a));
    return r;
}
static i32 fp_cvt_w_d(double a)
{
    i32 r;
    asm volatile("fcvt.w.d %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static u32 fp_cvt_wu_d(double a)
{
    u32 r;
    asm volatile("fcvt.wu.d %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static i64 fp_cvt_l_d(double a)
{
    i64 r;
    asm volatile("fcvt.l.d %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static double fp_cvt_d_w(i32 a)
{
    double r;
    asm volatile("fcvt.d.w %0, %1" : "=f"(r) : "r"(a));
    return r;
}
static double fp_cvt_d_wu(u32 a)
{
    double r;
    asm volatile("fcvt.d.wu %0, %1" : "=f"(r) : "r"(a));
    return r;
}
static double fp_cvt_d_l(i64 a)
{
    double r;
    asm volatile("fcvt.d.l %0, %1" : "=f"(r) : "r"(a));
    return r;
}

static int __attribute__((noinline)) test_fpcov(void)
{
    int rc = 0;
    u64 flags;
    CSR_WR(0x002, 0);                    /* frm = RNE */
    CSR_WR(0x001, 0);                    /* clear fflags */

    /* FP64 FMA: 1.5*2.0 + 3.25 = 6.25, all dyadic => exact. */
    if (fp_dbits(fp_fma_d(1.5, 2.0, 3.25)) != 0x4019000000000000ULL) {
        rc = 1; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 2; goto done; }

    /* FP32 FMA: 1.5f*2.0f + 3.25f = 6.25f exact. */
    CSR_WR(0x001, 0);
    if (fp_fbits(fp_fma_s(1.5f, 2.0f, 3.25f)) != 0x40c80000u) {
        rc = 3; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 4; goto done; }

    /* Exact fdiv: 8.0 / 2.0 = 4.0. */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_div_d(8.0, 2.0)) != 0x4010000000000000ULL) {
        rc = 5; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 6; goto done; }

    /* Exact fsqrt: sqrt(16.0) = 4.0. */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_sqrt_d(16.0)) != 0x4010000000000000ULL) {
        rc = 7; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 8; goto done; }

    /* Inexact fdiv: 1.0/3.0.  Correctly-rounded RNE double bits computed
     * on the host compiler: 0x3fd5555555555555; sets NX only. */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_div_d(1.0, 3.0)) != 0x3fd5555555555555ULL) {
        rc = 9; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0x1) { rc = 10; goto done; }

    /* fcvt.s.d exact: 1.5 double -> 1.5f. */
    CSR_WR(0x001, 0);
    if (fp_fbits(fp_cvt_s_d(1.5)) != 0x3fc00000u) { rc = 11; goto done; }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 12; goto done; }

    /* fcvt.s.d inexact: double 1/3 -> float 0x3eaaaaab, NX set. */
    CSR_WR(0x001, 0);
    if (fp_fbits(fp_cvt_s_d(fp_bitsd(0x3fd5555555555555ULL))) != 0x3eaaaaabu) {
        rc = 13; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0x1) { rc = 14; goto done; }

    /* fcvt.s.d overflow: double 2^128 -> +inf, OF|NX (0x5) set. */
    CSR_WR(0x001, 0);
    if (fp_fbits(fp_cvt_s_d(fp_bitsd(0x47f0000000000000ULL))) != 0x7f800000u) {
        rc = 15; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0x5) { rc = 16; goto done; }

    /* fcvt.s.d underflow: double 2^-150 -> +0.0f, UF|NX (0x3) set. */
    CSR_WR(0x001, 0);
    if (fp_fbits(fp_cvt_s_d(fp_bitsd(0x3690000000000000ULL))) != 0x00000000u) {
        rc = 17; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0x3) { rc = 18; goto done; }

    /* fcvt.d.s exact: 1.5f -> 1.5 double. */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_cvt_d_s(fp_bitsf(0x3fc00000u))) != 0x3ff8000000000000ULL) {
        rc = 19; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 20; goto done; }

    /* fcvt.w.d exact: 3.0 -> 3. */
    CSR_WR(0x001, 0);
    if (fp_cvt_w_d(3.0) != 3) { rc = 21; goto done; }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 22; goto done; }

    /* fcvt.w.d inexact RNE: 3.75 -> 4, NX set. */
    CSR_WR(0x001, 0);
    if (fp_cvt_w_d(3.75) != 4) { rc = 23; goto done; }
    if ((flags = CSR_RD(0x001)) != 0x1) { rc = 24; goto done; }

    /* fcvt.wu.d inexact RNE: 3.75 -> 4, NX set. */
    CSR_WR(0x001, 0);
    if (fp_cvt_wu_d(3.75) != 4u) { rc = 25; goto done; }
    if ((flags = CSR_RD(0x001)) != 0x1) { rc = 26; goto done; }

    /* fcvt.w.d out of range: 2^40 -> 0x7fffffff, NV set. */
    CSR_WR(0x001, 0);
    if (fp_cvt_w_d(fp_bitsd(0x4270000000000000ULL)) != 0x7fffffff) {
        rc = 27; goto done;
    }
    if (!((flags = CSR_RD(0x001)) & 0x10u)) { rc = 28; goto done; }

    /* fcvt.d.w signed source: -5 -> -5.0 (0xc014000000000000). */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_cvt_d_w(-5)) != 0xc014000000000000ULL) {
        rc = 29; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 30; goto done; }

    /* fcvt.d.wu unsigned source: 0xffffffff -> 4294967295.0
     * (bits 0x41efffffffe00000), exact. */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_cvt_d_wu(0xffffffffu)) != 0x41efffffffe00000ULL) {
        rc = 31; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 32; goto done; }

    /* fcvt.l.d exact: 1234567890123456.0 (bits 0x43118b54f22aeb00). */
    CSR_WR(0x001, 0);
    if (fp_cvt_l_d(fp_bitsd(0x43118b54f22aeb00ULL)) != 1234567890123456LL) {
        rc = 33; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 34; goto done; }

    /* fcvt.d.l exact: -1234567890123456 -> bits 0xc3118b54f22aeb00. */
    CSR_WR(0x001, 0);
    if (fp_dbits(fp_cvt_d_l(-1234567890123456LL)) != 0xc3118b54f22aeb00ULL) {
        rc = 35; goto done;
    }
    if ((flags = CSR_RD(0x001)) != 0) { rc = 36; goto done; }

    /* Rounding-mode sensitivity on halfway value 0.5 -> integer.
     * RNE(0):0 RTZ(1):0 RDN(2):0 RUP(3):1 RMM(4):1 */
    {
        static const i32 exp[5] = { 0, 0, 0, 1, 1 };
        for (u32 mode = 0; mode < 5; mode++) {
            CSR_WR(0x002, mode);
            if (fp_cvt_w_d(0.5) != exp[mode]) {
                rc = 40 + (int)mode;
                goto done;
            }
        }
    }
    /* Halfway negative check for RTZ/RUP/RDN: -0.5 */
    CSR_WR(0x002, 1);                   /* RTZ: -0.5 -> 0 */
    if (fp_cvt_w_d(-0.5) != 0) { rc = 45; goto done; }
    CSR_WR(0x002, 3);                   /* RUP: -0.5 -> 0 */
    if (fp_cvt_w_d(-0.5) != 0) { rc = 46; goto done; }
    CSR_WR(0x002, 2);                   /* RDN: -0.5 -> -1 */
    if (fp_cvt_w_d(-0.5) != -1) { rc = 47; goto done; }

done:
    CSR_WR(0x002, 0);                   /* restore frm = RNE */
    return rc;
}

/* ------------------------------------------------------------------ */
/* 8. scalar FP and vector FP interleaved (shared FPU datapath)        */
/* ------------------------------------------------------------------ */
static int __attribute__((noinline)) test_fpvec(void)
{
    const u64 e_scalar[8] = {
        0x400c000000000000ULL, /* 3.5 */
        0x401c000000000000ULL, /* 7.0 */
        0x4019000000000000ULL, /* 6.25 */
        0x4016000000000000ULL, /* 5.5 */
        0x3fc0000000000000ULL, /* 0.125 */
        0x4022000000000000ULL, /* 9.0 */
        0xbffc000000000000ULL, /* -1.75 */
        0x4004000000000000ULL  /* 2.5 */
    };
    const u64 e_vec[8][2] = {
        { 0x4010000000000000ULL, 0x4028000000000000ULL }, /* 4, 12 */
        { 0x4010000000000000ULL, 0x4018000000000000ULL }, /* 4, 6 */
        { 0x3ff8000000000000ULL, 0x4002000000000000ULL }, /* 1.5, 2.25 */
        { 0x3fc0000000000000ULL, 0x3fb0000000000000ULL }, /* .125, .0625 */
        { 0x4020000000000000ULL, 0x4030000000000000ULL }, /* 8, 16 */
        { 0x3ff8000000000000ULL, 0x3fd0000000000000ULL }, /* 1.5, .25 */
        { 0x3fe8000000000000ULL, 0xbff0000000000000ULL }, /* .75, -1 */
        { 0xbfe0000000000000ULL, 0x401c000000000000ULL }  /* -.5, 7 */
    };

    static const double vd0_bits[2] __attribute__((aligned(16))) =
        { 1.0, 2.0 };
    static const double a0_bits[2] __attribute__((aligned(16))) =
        { 1.5, 2.5 };
    static const double b0_bits[2] __attribute__((aligned(16))) =
        { 2.0, 4.0 };
    static const double a1_bits[2] __attribute__((aligned(16))) =
        { 1.0, 2.0 };
    static const double b1_bits[2] __attribute__((aligned(16))) =
        { 3.0, 4.0 };
    static const float fa2_bits[2] __attribute__((aligned(8))) =
        { 1.0f, 2.0f };
    static const float fb2_bits[2] __attribute__((aligned(8))) =
        { 0.5f, 0.25f };
    static const float fc3_bits[2] __attribute__((aligned(8))) =
        { 0.125f, 0.0625f };
    static const double vd4_bits[2] __attribute__((aligned(16))) =
        { 0.0, 1.0 };
    static const double a4_bits[2] __attribute__((aligned(16))) =
        { 2.0, 3.0 };
    static const double b4_bits[2] __attribute__((aligned(16))) =
        { 4.0, 5.0 };
    static const double a5_bits[2] __attribute__((aligned(16))) =
        { -1.0, 0.5 };
    static const double b5_bits[2] __attribute__((aligned(16))) =
        { 2.5, -0.25 };
    static const float fa6_bits[2] __attribute__((aligned(8))) =
        { 0.5f, -1.5f };
    static const float fb6_bits[2] __attribute__((aligned(8))) =
        { 0.25f, 0.5f };
    static const float fc7_bits[2] __attribute__((aligned(8))) =
        { -0.5f, 7.0f };

    double sres[8] __attribute__((aligned(16)));
    double vres[8][2] __attribute__((aligned(16)));

    /* Pair 0: scalar add.d, vector vfmacc.vv (f64). */
    sres[0] = fp_add_d(1.5, 2.0);
    {
        vfloat64m1_t vd = __riscv_vle64_v_f64m1(vd0_bits, 2);
        vfloat64m1_t va = __riscv_vle64_v_f64m1(a0_bits, 2);
        vfloat64m1_t vb = __riscv_vle64_v_f64m1(b0_bits, 2);
        vfloat64m1_t r = __riscv_vfmacc_vv_f64m1(vd, va, vb, 2);
        __riscv_vse64_v_f64m1(vres[0], r, 2);
    }
    /* Pair 1: scalar mul.d, vector vfadd.vv (f64). */
    sres[1] = fp_mul_d(2.0, 3.5);
    {
        vfloat64m1_t va = __riscv_vle64_v_f64m1(a1_bits, 2);
        vfloat64m1_t vb = __riscv_vle64_v_f64m1(b1_bits, 2);
        vfloat64m1_t r = __riscv_vfadd_vv_f64m1(va, vb, 2);
        __riscv_vse64_v_f64m1(vres[1], r, 2);
    }
    /* Pair 2: scalar fmadd.d, vector vfwadd.vv (f32 -> f64). */
    sres[2] = fp_fma_d(1.5, 2.0, 3.25);
    {
        vfloat32m1_t va = __riscv_vle32_v_f32m1(fa2_bits, 2);
        vfloat32m1_t vb = __riscv_vle32_v_f32m1(fb2_bits, 2);
        vfloat64m2_t r = __riscv_vfwadd_vv_f64m2(va, vb, 2);
        __riscv_vse64_v_f64m2(vres[2], r, 2);
    }
    /* Pair 3: scalar add.d, vector vfwcvt.f.f.v (f32 -> f64). */
    sres[3] = fp_add_d(10.0, -4.5);
    {
        vfloat32m1_t vc = __riscv_vle32_v_f32m1(fc3_bits, 2);
        vfloat64m2_t r = __riscv_vfwcvt_f_f_v_f64m2(vc, 2);
        __riscv_vse64_v_f64m2(vres[3], r, 2);
    }
    /* Pair 4: scalar mul.d, vector vfmacc.vv (f64). */
    sres[4] = fp_mul_d(0.5, 0.25);
    {
        vfloat64m1_t vd = __riscv_vle64_v_f64m1(vd4_bits, 2);
        vfloat64m1_t va = __riscv_vle64_v_f64m1(a4_bits, 2);
        vfloat64m1_t vb = __riscv_vle64_v_f64m1(b4_bits, 2);
        vfloat64m1_t r = __riscv_vfmacc_vv_f64m1(vd, va, vb, 2);
        __riscv_vse64_v_f64m1(vres[4], r, 2);
    }
    /* Pair 5: scalar fmadd.d, vector vfadd.vv (f64). */
    sres[5] = fp_fma_d(2.0, 4.0, 1.0);
    {
        vfloat64m1_t va = __riscv_vle64_v_f64m1(a5_bits, 2);
        vfloat64m1_t vb = __riscv_vle64_v_f64m1(b5_bits, 2);
        vfloat64m1_t r = __riscv_vfadd_vv_f64m1(va, vb, 2);
        __riscv_vse64_v_f64m1(vres[5], r, 2);
    }
    /* Pair 6: scalar add.d, vector vfwadd.vv (f32 -> f64). */
    sres[6] = fp_add_d(-3.0, 1.25);
    {
        vfloat32m1_t va = __riscv_vle32_v_f32m1(fa6_bits, 2);
        vfloat32m1_t vb = __riscv_vle32_v_f32m1(fb6_bits, 2);
        vfloat64m2_t r = __riscv_vfwadd_vv_f64m2(va, vb, 2);
        __riscv_vse64_v_f64m2(vres[6], r, 2);
    }
    /* Pair 7: scalar mul.d, vector vfwcvt.f.f.v (f32 -> f64). */
    sres[7] = fp_mul_d(1.25, 2.0);
    {
        vfloat32m1_t vc = __riscv_vle32_v_f32m1(fc7_bits, 2);
        vfloat64m2_t r = __riscv_vfwcvt_f_f_v_f64m2(vc, 2);
        __riscv_vse64_v_f64m2(vres[7], r, 2);
    }

    for (int i = 0; i < 8; i++)
        if (fp_dbits(sres[i]) != e_scalar[i]) return 1 + i;
    for (int i = 0; i < 8; i++)
        for (int l = 0; l < 2; l++)
            if (fp_dbits(vres[i][l]) != e_vec[i][l]) return 20 + i * 2 + l;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 9. FP/vector CSR context preservation across switch and signal      */
/* ------------------------------------------------------------------ */
static volatile int fps_thr_seen;
static unsigned char fps_stack[16384] __attribute__((aligned(16)));
static volatile int fps_sig_seen;

static void fps_worker_entry(void *arg)
{
    (void)arg;
    /* Deliberately dirty this thread's own FP/vector CSR context. */
    CSR_WR(0x002, 3);                   /* RUP */
    CSR_WR(0x001, 0x1f);                /* all fflags */
    CSR_WR(0x00f, 0x4);                 /* vxrm=2, vxsat=0 */
    (void)fp_div_d(1.0, 3.0);
    vint32m1_t v = __riscv_vmv_v_x_i32m1(7, 4);
    v = __riscv_vadd_vx_i32m1(v, 1, 4);
    asm volatile("" : "+vr"(v));
    fps_thr_seen = 1;
}

static void fps_sig_handler(int sig)
{
    u64 fflags_s = CSR_RD(0x001);
    u64 frm_s = CSR_RD(0x002);
    u64 vcsr_s = CSR_RD(0x00f);
    u64 vxsat_s = CSR_RD(0x009);

    /* Exercise FPU and vector unit with a different CSR context. */
    CSR_WR(0x002, 3);
    CSR_WR(0x001, 0);
    CSR_WR(0x00f, 0x4);
    CSR_WR(0x009, 0);
    (void)fp_div_d(1.0, 3.0);            /* raises NX */
    vint32m1_t v = __riscv_vmv_v_x_i32m1(3, 4);
    v = __riscv_vadd_vx_i32m1(v, 4, 4);
    asm volatile("" : "+vr"(v));

    CSR_WR(0x001, fflags_s);
    CSR_WR(0x002, frm_s);
    CSR_WR(0x00f, vcsr_s);
    CSR_WR(0x009, vxsat_s);
    fps_sig_seen = sig;
}

static int __attribute__((noinline)) test_fpcsr(void)
{
    /* Thread context switch case. */
    fps_thr_seen = 0;
    long tid = clone_thread_asm(fps_worker_entry, 0,
                                &fps_stack[sizeof(fps_stack)]);
    if (tid < 0) return 1;

    /* Set state in the main thread before the switch. */
    CSR_WR(0x002, 1);                   /* RTZ */
    CSR_WR(0x001, 0);
    (void)fp_div_d(1.0, 3.0);           /* sticky NX (0x1) under RTZ */
    CSR_WR(0x00f, 0x7);                 /* vxrm=3, vxsat=1 */
    if (CSR_RD(0x002) != 1) return 2;
    if (CSR_RD(0x001) != 1) return 3;
    if (CSR_RD(0x00f) != 7) return 4;
    if (CSR_RD(0x009) != 1) return 5;

    unsigned long guard = 0;
    while (!fps_thr_seen) {
        sys_sched_yield();
        if (++guard > SPIN_LIMIT) return 6;
    }
    if (CSR_RD(0x002) != 1) return 7;
    if (CSR_RD(0x001) != 1) return 8;
    if (CSR_RD(0x00f) != 7) return 9;
    if (CSR_RD(0x009) != 1) return 10;

    /* Signal return case. */
    struct ksigaction sa;
    sa.handler = fps_sig_handler;
    sa.flags = 0;
    sa.mask = 0;
    if (sys_rt_sigaction(SIGUSR1_LINUX, &sa, 0, 8) != 0) return 20;
    fps_sig_seen = 0;

    CSR_WR(0x002, 1);
    CSR_WR(0x001, 0);
    (void)fp_div_d(1.0, 3.0);
    CSR_WR(0x00f, 0x7);
    if (CSR_RD(0x002) != 1) return 21;
    if (CSR_RD(0x001) != 1) return 22;
    if (CSR_RD(0x00f) != 7) return 23;
    if (CSR_RD(0x009) != 1) return 24;

    if (sys_kill(sys_getpid(), SIGUSR1_LINUX) != 0) return 25;
    if (fps_sig_seen != SIGUSR1_LINUX) return 26;
    if (CSR_RD(0x002) != 1) return 27;
    if (CSR_RD(0x001) != 1) return 28;
    if (CSR_RD(0x00f) != 7) return 29;
    if (CSR_RD(0x009) != 1) return 30;
    return 0;
}

/* ------------------------------------------------------------------ */
/* 10. preemption during FP reduction and widening FP ops              */
/* ------------------------------------------------------------------ */
static int fpreempt_start_worker(long *tid_out)
{
    tp_ticks = 0; tp_stop = 0; tp_done = 0; tp_go = 0;
    long tid = clone_thread_asm(tp_worker_entry, 0,
                                &tp_stack[sizeof(tp_stack)]);
    if (tid < 0) return -1;
    tp_go = 1;
    *tid_out = tid;
    return 0;
}

static int fpreempt_stop_worker(void)
{
    tp_stop = 1;
    unsigned long guard = 0;
    while (!tp_done) {
        if (++guard > SPIN_LIMIT) return -1;
    }
    return 0;
}

static int __attribute__((noinline)) test_fpreempt(void)
{
    /* Loop A: FP64 ordered reduction in flight. */
    long tid = 0;
    if (fpreempt_start_worker(&tid) != 0) return 1;
    {
        static const double vin[2] __attribute__((aligned(16))) =
            { 1.0, 2.0 };                /* reduction = 3.0 */
        vfloat64m1_t va = __riscv_vle64_v_f64m1(vin, 2);
        vfloat64m1_t seed = __riscv_vfmv_v_f_f64m1(0.0, 2);
        double acc = 0.0;
        u32 iters = 0;
        const u32 max_iters = 200000u;
        double tmp[2] __attribute__((aligned(16)));
        unsigned long base = tp_ticks;
        while (iters < max_iters && tp_ticks == base) {
            vfloat64m1_t r =
                __riscv_vfredosum_vs_f64m1_f64m1(va, seed, 2);
            asm volatile("" : "+vr"(r));
            __riscv_vse64_v_f64m1(tmp, r, 2);
            acc += tmp[0];
            iters++;
        }
        int preempted = (tp_ticks != base);
        if (fpreempt_stop_worker() != 0) return 2;
        if (!preempted) return 3;
        if (iters == 0) return 4;
        /* Every iteration adds exactly 3.0; sum remains exact. */
        if (fp_dbits(acc) != fp_dbits(3.0 * (double)iters)) return 5;
    }

    /* Loop B: widening FP add and f32->f64 conversion in flight. */
    if (fpreempt_start_worker(&tid) != 0) return 10;
    {
        static const float fa[2] __attribute__((aligned(8))) =
            { 1.0f, 2.0f };
        static const float fb[2] __attribute__((aligned(8))) =
            { 0.5f, 0.25f };
        static const float fc[2] __attribute__((aligned(8))) =
            { 0.125f, 0.0625f };
        vfloat32m1_t va = __riscv_vle32_v_f32m1(fa, 2);
        vfloat32m1_t vb = __riscv_vle32_v_f32m1(fb, 2);
        vfloat32m1_t vc = __riscv_vle32_v_f32m1(fc, 2);
        double acc = 0.0;
        u32 iters = 0;
        const u32 max_iters = 200000u;
        double t0[2] __attribute__((aligned(16)));
        double t1[2] __attribute__((aligned(16)));
        unsigned long base = tp_ticks;
        while (iters < max_iters && tp_ticks == base) {
            vfloat64m2_t ws = __riscv_vfwadd_vv_f64m2(va, vb, 2);
            vfloat64m2_t wc = __riscv_vfwcvt_f_f_v_f64m2(vc, 2);
            asm volatile("" : "+vr"(ws), "+vr"(wc));
            __riscv_vse64_v_f64m2(t0, ws, 2);
            __riscv_vse64_v_f64m2(t1, wc, 2);
            acc += t0[0] + t0[1] + t1[0] + t1[1];
            iters++;
        }
        int preempted = (tp_ticks != base);
        if (fpreempt_stop_worker() != 0) return 11;
        if (!preempted) return 12;
        if (iters == 0) return 13;
        /* Each iteration adds 1.5+2.25+0.125+0.0625 = 3.9375 = 63/16,
         * an exact binary fraction; the sum stays exact. */
        if (fp_dbits(acc) != fp_dbits(3.9375 * (double)iters)) return 14;
    }
    return 0;
}

/* ------------------------------------------------------------------ */
/* 11. GCC-autovectorized FP loops with scalar references              */
/* ------------------------------------------------------------------ */
static void __attribute__((noinline, optimize("no-tree-vectorize")))
ref_matmul8(const double *a, const double *b, double *c, int k)
{
    for (int i = 0; i < k; i++)
        for (int j = 0; j < k; j++) {
            double s = 0.0;
            for (int l = 0; l < k; l++)
                s += a[i * k + l] * b[l * k + j];
            c[i * k + j] = s;
        }
}
static void __attribute__((noinline))
vec_matmul8(const double *a, const double *b, double *c, int k)
{
    for (int i = 0; i < k; i++) {
        double ai0 = a[i * k];
        for (int j = 0; j < k; j++)
            c[i * k + j] = ai0 * b[j];
        for (int l = 1; l < k; l++) {
            double ail = a[i * k + l];
            for (int j = 0; j < k; j++)
                c[i * k + j] += ail * b[l * k + j];
        }
    }
}

static void __attribute__((noinline, optimize("no-tree-vectorize")))
ref_fir8(const double *x, const double *h, double *y, int n, int taps)
{
    for (int i = 0; i < n; i++) {
        double s = 0.0;
        for (int j = 0; j < taps; j++)
            s += h[j] * x[i + j];
        y[i] = s;
    }
}
static void __attribute__((noinline))
vec_fir8(const double *x, const double *h, double *y, int n, int taps)
{
    double h0 = h[0];
    for (int i = 0; i < n; i++)
        y[i] = h0 * x[i];
    for (int j = 1; j < taps; j++) {
        double hj = h[j];
        for (int i = 0; i < n; i++)
            y[i] += hj * x[i + j];
    }
}

static double __attribute__((noinline, optimize("no-tree-vectorize")))
ref_sum(const double *a, int n)
{
    double s = 0.0;
    for (int i = 0; i < n; i++)
        s += a[i];
    return s;
}
static double __attribute__((noinline, optimize("fast-math")))
vec_sum(const double *a, int n)
{
    double s = 0.0;
    for (int i = 0; i < n; i++)
        s += a[i];
    return s;
}

static void __attribute__((noinline, optimize("no-tree-vectorize")))
ref_i2f(const i32 *a, float *b, int n)
{
    for (int i = 0; i < n; i++)
        b[i] = (float)a[i];
}
static void __attribute__((noinline))
vec_i2f(const i32 *a, float *b, int n)
{
    for (int i = 0; i < n; i++)
        b[i] = (float)a[i];
}

static void __attribute__((noinline, optimize("no-tree-vectorize")))
ref_f2i(const float *a, i32 *b, int n)
{
    for (int i = 0; i < n; i++)
        b[i] = (i32)a[i];
}
static void __attribute__((noinline))
vec_f2i(const float *a, i32 *b, int n)
{
    for (int i = 0; i < n; i++)
        b[i] = (i32)a[i];
}

static int __attribute__((noinline)) test_fpautovec(void)
{
    enum { K = 8, N = 64, TAPS = 8 };
    double ma[K * K] __attribute__((aligned(16)));
    double mb[K * K] __attribute__((aligned(16)));
    double mc[K * K] __attribute__((aligned(16)));
    double mref[K * K] __attribute__((aligned(16)));
    for (int i = 0; i < K; i++)
        for (int j = 0; j < K; j++) {
            ma[i * K + j] = (double)((i * 3 + j) & 7);
            mb[i * K + j] = (double)((i + 2 * j) & 7);
            mc[i * K + j] = 0.0;
            mref[i * K + j] = 0.0;
        }
    vec_matmul8(ma, mb, mc, K);
    ref_matmul8(ma, mb, mref, K);
    for (int i = 0; i < K * K; i++)
        if (mc[i] != mref[i]) return 1;

    double fx[N + TAPS - 1] __attribute__((aligned(16)));
    double fh[TAPS] __attribute__((aligned(16)));
    double fy[N] __attribute__((aligned(16)));
    double fref[N] __attribute__((aligned(16)));
    for (int i = 0; i < N + TAPS - 1; i++)
        fx[i] = (double)((i % 5) - 2);
    for (int j = 0; j < TAPS; j++)
        fh[j] = (double)(j + 1);
    vec_fir8(fx, fh, fy, N, TAPS);
    ref_fir8(fx, fh, fref, N, TAPS);
    for (int i = 0; i < N; i++)
        if (fy[i] != fref[i]) return 2;

    double ra[N] __attribute__((aligned(16)));
    for (int i = 0; i < N; i++)
        ra[i] = (double)((i % 8) - 3);
    double vs = vec_sum(ra, N);
    double rs = ref_sum(ra, N);
    if (vs != rs) return 3;

    i32 ci[N] __attribute__((aligned(16)));
    float cf[N] __attribute__((aligned(16)));
    float cfref[N] __attribute__((aligned(16)));
    for (int i = 0; i < N; i++)
        ci[i] = i * 3 - 90;
    vec_i2f(ci, cf, N);
    ref_i2f(ci, cfref, N);
    for (int i = 0; i < N; i++)
        if (fp_fbits(cf[i]) != fp_fbits(cfref[i])) return 4;

    float fi[N] __attribute__((aligned(16)));
    i32 co[N] __attribute__((aligned(16)));
    i32 coref[N] __attribute__((aligned(16)));
    for (int i = 0; i < N; i++)
        fi[i] = (float)(i * 4 - 100) + 0.5f;
    vec_f2i(fi, co, N);
    ref_f2i(fi, coref, N);
    for (int i = 0; i < N; i++)
        if (co[i] != coref[i]) return 5;
    return 0;
}

/* ------------------------------------------------------------------ */
/* Entry                                                               */
/* ------------------------------------------------------------------ */
static int run_named(const char *name, const char *self_path)
{
    int rc;
    if (str_eq(name, "proc32")) {
        rc = test_proc32();
        puts_raw(rc == 0 ? "PROC32_OK\n" : "PROC32_FAIL\n");
        return rc;
    }
    if (str_eq(name, "thread32mix")) {
        rc = test_thread32mix();
        puts_raw(rc == 0 ? "THREAD32_OK\n" : "THREAD32_FAIL\n");
        if (rc != 0) return rc;
        rc = test_vfmul();
        puts_raw(rc == 0 ? "VFMUL_OK\n" : "VFMUL_FAIL\n");
        return rc;
    }
    if (str_eq(name, "timer")) {
        rc = test_timer();
        puts_raw(rc == 0 ? "TIMER_OK\n" : "TIMER_FAIL\n");
        return rc;
    }
    if (str_eq(name, "intmix")) {
        rc = test_intmix_preempt();
        puts_raw(rc == 0 ? "INTMIX_OK\n" : "INTMIX_FAIL\n");
        return rc;
    }
    if (str_eq(name, "autovec")) {
        rc = test_autovec();
        puts_raw(rc == 0 ? "AUTOVEC_OK\n" : "AUTOVEC_FAIL\n");
        return rc;
    }
    if (str_eq(name, "sigframe")) {
        rc = test_sigframe();
        puts_raw(rc == 0 ? "SIGFRAME_OK\n" : "SIGFRAME_FAIL\n");
        return rc;
    }
    if (str_eq(name, "forkexec")) {
        rc = test_forkexec(self_path);
        puts_raw(rc == 0 ? "FORKEXEC_OK\n" : "FORKEXEC_FAIL\n");
        return rc;
    }
    if (str_eq(name, "crosspage")) {
        rc = test_crosspage();
        puts_raw(rc == 0 ? "CROSSPAGE_OK\n" : "CROSSPAGE_FAIL\n");
        return rc;
    }
    if (str_eq(name, "fpcov")) {
        rc = test_fpcov();
        puts_raw(rc == 0 ? "FPCOV_OK\n" : "FPCOV_FAIL\n");
        return rc;
    }
    if (str_eq(name, "fpvec")) {
        rc = test_fpvec();
        puts_raw(rc == 0 ? "FPVEC_OK\n" : "FPVEC_FAIL\n");
        return rc;
    }
    if (str_eq(name, "fpcsr")) {
        rc = test_fpcsr();
        puts_raw(rc == 0 ? "FPCSR_OK\n" : "FPCSR_FAIL\n");
        return rc;
    }
    if (str_eq(name, "fpreempt")) {
        rc = test_fpreempt();
        puts_raw(rc == 0 ? "FPREEMPT_OK\n" : "FPREEMPT_FAIL\n");
        return rc;
    }
    if (str_eq(name, "fpautovec")) {
        rc = test_fpautovec();
        puts_raw(rc == 0 ? "FPAUTOVEC_OK\n" : "FPAUTOVEC_FAIL\n");
        return rc;
    }
    puts_raw("UNKNOWN_TEST\n");
    return 99;
}

long test_main(long argc, char **argv) __attribute__((used));
long test_main(long argc, char **argv)
{
    const char *self_path = (argc > 0) ? argv[0] : "/bin/rvvtests";
    if (argc > 1 && str_eq(argv[1], "exec-child")) {
        return check_vec_zero();
    }
    puts_raw("RVV_TESTS_START\n");
    if (argc > 1) {
        return run_named(argv[1], self_path);
    }
    static const char *const tests[] = {
        "proc32", "thread32mix", "timer", "intmix", "autovec",
        "sigframe", "forkexec", "crosspage",
        "fpcov", "fpvec", "fpcsr", "fpreempt", "fpautovec"
    };
    int fail = 0;
    for (unsigned i = 0; i < sizeof(tests) / sizeof(tests[0]); i++) {
        int rc = run_named(tests[i], self_path);
        if (rc != 0) {
            puts_raw("TEST_FAIL_CODE=");
            put_hex32((u32)rc);
            fail = 1;
        }
    }
    puts_raw(fail ? "RVV_TESTS_FAIL\n" : "RVV_TESTS_ALL_OK\n");
    return fail;
}

__asm__(
".text\n"
".globl _start\n"
".type _start, @function\n"
"_start:\n"
"  ld a0, 0(sp)\n"
"  addi a1, sp, 8\n"
"  call test_main\n"
"  li a7, 94\n"
"  ecall\n"
"1: j 1b\n"
".size _start, .-_start\n"
);
