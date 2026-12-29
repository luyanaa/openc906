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
        "sigframe", "forkexec", "crosspage"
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
