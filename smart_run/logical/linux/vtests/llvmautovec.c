/* llvmautovec.c -- LLVM/clang autovectorized FP loops for the V Linux image.
 *
 * Freestanding (raw Linux syscalls, no libc).  The five kernels are compiled
 * with clang-19 (-march=rv64gcv -O2) and autovectorized by LLVM; the scalar
 * setup/reference/check code is marked optnone so only the kernels exercise
 * the RVV datapath.  LMUL is capped at 1 (-mllvm
 * -riscv-v-register-bit-width-lmul=1) because the core implements m1
 * whole-register loads/stores only; the resulting subset is audited by
 * check_vtest_isa.py against the committed ISA artifacts.
 *
 * Prints LLVMAUTOVEC_START, then LLVMAUTOVEC_OK or LLVMAUTOVEC_FAIL CODE=<n>.
 */
#include <stdint.h>

typedef int32_t i32;

static long sc3(long n, long a0, long a1, long a2)
{
    register long r0 asm("a0") = a0;
    register long r1 asm("a1") = a1;
    register long r2 asm("a2") = a2;
    register long r7 asm("a7") = n;
    asm volatile("ecall" : "+r"(r0) : "r"(r1), "r"(r2), "r"(r7) : "memory");
    return r0;
}
static long sys_write(long fd, const void *b, long n)
{
    return sc3(64, fd, (long)b, n);
}
static long slen(const char *s)
{
    long n = 0;
    while (s[n]) n++;
    return n;
}
static void puts_raw(const char *s) { sys_write(1, s, slen(s)); }
static void put_hex(unsigned v)
{
    char b[9];
    for (int i = 7; i >= 0; i--) {
        b[i] = "0123456789abcdef"[v & 15];
        v >>= 4;
    }
    b[8] = 0;
    puts_raw(b);
}

/* ------------------------------------------------------------------ */
/* Kernels: autovectorized by LLVM                                    */
/* ------------------------------------------------------------------ */
static void __attribute__((noinline)) vec_matmul8(const double *restrict a,
                                                  const double *restrict b,
                                                  double *restrict c, int k)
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

static void __attribute__((noinline)) vec_fir8(const double *restrict x,
                                               const double *restrict h,
                                               double *restrict y, int n,
                                               int taps)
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

static double __attribute__((noinline)) vec_sum(const double *restrict a,
                                                int n)
{
    double s = 0.0;
    for (int i = 0; i < n; i++)
        s += a[i];
    return s;
}

static void __attribute__((noinline)) vec_i2f(const i32 *restrict a,
                                              float *restrict b, int n)
{
    for (int i = 0; i < n; i++)
        b[i] = (float)a[i];
}

static void __attribute__((noinline)) vec_f2i(const float *restrict a,
                                              i32 *restrict b, int n)
{
    for (int i = 0; i < n; i++)
        b[i] = (i32)a[i];
}

/* ------------------------------------------------------------------ */
/* Scalar setup/reference/check (optnone: never vectorized)           */
/* ------------------------------------------------------------------ */
enum { K = 8, N = 64, TAPS = 8 };
static double g_a[K * K] __attribute__((aligned(16)));
static double g_b[K * K] __attribute__((aligned(16)));
static double g_c[K * K] __attribute__((aligned(16)));
static double g_ref[K * K] __attribute__((aligned(16)));
static double g_x[N + TAPS - 1] __attribute__((aligned(16)));
static double g_h[TAPS] __attribute__((aligned(16)));
static double g_y[N] __attribute__((aligned(16)));
static double g_yref[N] __attribute__((aligned(16)));
static double g_r[N] __attribute__((aligned(16)));
static i32 g_ci[N] __attribute__((aligned(16)));
static float g_cf[N] __attribute__((aligned(16)));
static float g_cfref[N] __attribute__((aligned(16)));
static float g_fi[N] __attribute__((aligned(16)));
static i32 g_co[N] __attribute__((aligned(16)));
static i32 g_coref[N] __attribute__((aligned(16)));

static unsigned fbits(float f)
{
    unsigned u;
    __builtin_memcpy(&u, &f, 4);
    return u;
}

static int __attribute__((noinline, optnone)) run_checks(void)
{
    for (int i = 0; i < K; i++)
        for (int j = 0; j < K; j++) {
            g_a[i * K + j] = (double)((i * 3 + j) & 7);
            g_b[i * K + j] = (double)((i + 2 * j) & 7);
            g_c[i * K + j] = 0.0;
            g_ref[i * K + j] = 0.0;
        }
    for (int i = 0; i < K; i++)
        for (int j = 0; j < K; j++) {
            double s = 0.0;
            for (int l = 0; l < K; l++)
                s += g_a[i * K + l] * g_b[l * K + j];
            g_ref[i * K + j] = s;
        }
    vec_matmul8(g_a, g_b, g_c, K);
    for (int i = 0; i < K * K; i++)
        if (g_c[i] != g_ref[i]) return 1;

    for (int i = 0; i < N + TAPS - 1; i++)
        g_x[i] = (double)((i % 5) - 2);
    for (int j = 0; j < TAPS; j++)
        g_h[j] = (double)(j + 1);
    for (int i = 0; i < N; i++) {
        double s = 0.0;
        for (int j = 0; j < TAPS; j++)
            s += g_h[j] * g_x[i + j];
        g_yref[i] = s;
    }
    vec_fir8(g_x, g_h, g_y, N, TAPS);
    for (int i = 0; i < N; i++)
        if (g_y[i] != g_yref[i]) return 2;

    for (int i = 0; i < N; i++)
        g_r[i] = (double)((i % 8) - 3);
    double sref = 0.0;
    for (int i = 0; i < N; i++)
        sref += g_r[i];
    if (vec_sum(g_r, N) != sref) return 3;

    for (int i = 0; i < N; i++) {
        g_ci[i] = i * 3 - 90;
        g_cfref[i] = (float)g_ci[i];
    }
    vec_i2f(g_ci, g_cf, N);
    for (int i = 0; i < N; i++)
        if (fbits(g_cf[i]) != fbits(g_cfref[i])) return 4;

    for (int i = 0; i < N; i++) {
        g_fi[i] = (float)(i * 4 - 100) + 0.5f;
        g_coref[i] = (i32)g_fi[i];
    }
    vec_f2i(g_fi, g_co, N);
    for (int i = 0; i < N; i++)
        if (g_co[i] != g_coref[i]) return 5;
    return 0;
}

long test_main(long argc, char **argv)
{
    (void)argc;
    (void)argv;
    puts_raw("LLVMAUTOVEC_START\n");
    int rc = run_checks();
    if (rc == 0) {
        puts_raw("LLVMAUTOVEC_OK\n");
    } else {
        puts_raw("LLVMAUTOVEC_FAIL CODE=");
        put_hex((unsigned)rc);
        puts_raw("\n");
    }
    return rc;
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
