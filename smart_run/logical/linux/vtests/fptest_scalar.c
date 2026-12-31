/* fptest_scalar.c -- freestanding scalar FP validation for the C906 Linux image.
 *
 * Built with riscv64-linux-gnu-gcc -march=rv64gc -mabi=lp64d -O2 -static
 * -nostdlib.  Deliberately restricted to rv64gc (no V) so the binary is safe
 * on the scalar Linux image where misa.V is 0.  Raw Linux syscalls only; no
 * libc, no compiler runtime helpers.  Every instruction form under test
 * (fmadd/fmsub/fnmadd/fnmsub, fdiv, fsqrt, fcvt.*, min/max, sgnj, compare) is
 * emitted with explicit inline asm so the exact opcode and rounding mode are
 * part of the test rather than a compiler choice.
 */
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
static long sys_sched_yield(void) { return sc6(124, 0, 0, 0, 0, 0, 0); }
static long sys_write(long fd, const void *buf, long len)
{
    return sc6(64, fd, (long)buf, len, 0, 0, 0);
}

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

/* ------------------------------------------------------------------ */
/* Bit cast helpers                                                    */
/* ------------------------------------------------------------------ */
static inline u64 d2u(double d)
{
    union { double d; u64 u; } x;
    x.d = d;
    return x.u;
}
static inline double u2d(u64 u)
{
    union { double d; u64 u; } x;
    x.u = u;
    return x.d;
}
static inline u32 f2u(float f)
{
    union { float f; u32 u; } x;
    x.f = f;
    return x.u;
}
static inline float u2f(u32 u)
{
    union { float f; u32 u; } x;
    x.u = u;
    return x.f;
}

/* ------------------------------------------------------------------ */
/* CSR helpers: frm = 0x002, fflags = 0x001                            */
/* ------------------------------------------------------------------ */
static inline u64 get_frm(void)
{
    u64 v;
    asm volatile("csrr %0, frm" : "=r"(v));
    return v;
}
static inline void set_frm(u64 v)
{
    asm volatile("csrw frm, %0" :: "r"(v));
}
static inline u64 get_fflags(void)
{
    u64 v;
    asm volatile("csrr %0, fflags" : "=r"(v));
    return v;
}
static inline void clear_fflags(void)
{
    asm volatile("csrw fflags, zero");
}

/* ------------------------------------------------------------------ */
/* Explicit scalar FP instruction wrappers (dynamic rounding = frm)     */
/* ------------------------------------------------------------------ */
static inline double fmadd_d(double a, double b, double c)
{
    double r;
    asm volatile("fmadd.d %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline double fmsub_d(double a, double b, double c)
{
    double r;
    asm volatile("fmsub.d %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline double fnmsub_d(double a, double b, double c)
{
    double r;
    asm volatile("fnmsub.d %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline double fnmadd_d(double a, double b, double c)
{
    double r;
    asm volatile("fnmadd.d %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline float fmadd_s(float a, float b, float c)
{
    float r;
    asm volatile("fmadd.s %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline float fmsub_s(float a, float b, float c)
{
    float r;
    asm volatile("fmsub.s %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline float fnmsub_s(float a, float b, float c)
{
    float r;
    asm volatile("fnmsub.s %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline float fnmadd_s(float a, float b, float c)
{
    float r;
    asm volatile("fnmadd.s %0, %1, %2, %3" : "=f"(r) : "f"(a), "f"(b), "f"(c));
    return r;
}
static inline double fadd_d(double a, double b)
{
    double r;
    asm volatile("fadd.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline double fdiv_d(double a, double b)
{
    double r;
    asm volatile("fdiv.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline float fdiv_s(float a, float b)
{
    float r;
    asm volatile("fdiv.s %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline double fsqrt_d(double a)
{
    double r;
    asm volatile("fsqrt.d %0, %1" : "=f"(r) : "f"(a));
    return r;
}
static inline float fsqrt_s(float a)
{
    float r;
    asm volatile("fsqrt.s %0, %1" : "=f"(r) : "f"(a));
    return r;
}

/* Conversions */
static inline float fcvt_s_d(double a)
{
    float r;
    asm volatile("fcvt.s.d %0, %1" : "=f"(r) : "f"(a));
    return r;
}
static inline double fcvt_d_s(float a)
{
    double r;
    asm volatile("fcvt.d.s %0, %1" : "=f"(r) : "f"(a));
    return r;
}
static inline i32 fcvt_w_d(double a)
{
    i32 r;
    asm volatile("fcvt.w.d %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static inline u32 fcvt_wu_d(double a)
{
    u32 r;
    asm volatile("fcvt.wu.d %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static inline double fcvt_d_w(i32 a)
{
    double r;
    asm volatile("fcvt.d.w %0, %1" : "=f"(r) : "r"(a));
    return r;
}
static inline double fcvt_d_wu(u32 a)
{
    double r;
    asm volatile("fcvt.d.wu %0, %1" : "=f"(r) : "r"(a));
    return r;
}
static inline i64 fcvt_l_d(double a)
{
    i64 r;
    asm volatile("fcvt.l.d %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static inline double fcvt_d_l(i64 a)
{
    double r;
    asm volatile("fcvt.d.l %0, %1" : "=f"(r) : "r"(a));
    return r;
}
static inline i32 fcvt_w_s(float a)
{
    i32 r;
    asm volatile("fcvt.w.s %0, %1" : "=r"(r) : "f"(a));
    return r;
}
static inline float fcvt_s_w(i32 a)
{
    float r;
    asm volatile("fcvt.s.w %0, %1" : "=f"(r) : "r"(a));
    return r;
}

/* Min / max / sign injection / compares */
static inline double fmin_d(double a, double b)
{
    double r;
    asm volatile("fmin.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline double fmax_d(double a, double b)
{
    double r;
    asm volatile("fmax.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline float fmin_s(float a, float b)
{
    float r;
    asm volatile("fmin.s %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline float fmax_s(float a, float b)
{
    float r;
    asm volatile("fmax.s %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline double fsgnj_d(double a, double b)
{
    double r;
    asm volatile("fsgnj.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline double fsgnjn_d(double a, double b)
{
    double r;
    asm volatile("fsgnjn.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline double fsgnjx_d(double a, double b)
{
    double r;
    asm volatile("fsgnjx.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
    return r;
}
static inline int feq_d(double a, double b)
{
    long r;
    asm volatile("feq.d %0, %1, %2" : "=r"(r) : "f"(a), "f"(b));
    return (int)r;
}
static inline int flt_d(double a, double b)
{
    long r;
    asm volatile("flt.d %0, %1, %2" : "=r"(r) : "f"(a), "f"(b));
    return (int)r;
}
static inline int fle_d(double a, double b)
{
    long r;
    asm volatile("fle.d %0, %1, %2" : "=r"(r) : "f"(a), "f"(b));
    return (int)r;
}
static inline int feq_s(float a, float b)
{
    long r;
    asm volatile("feq.s %0, %1, %2" : "=r"(r) : "f"(a), "f"(b));
    return (int)r;
}
static inline int flt_s(float a, float b)
{
    long r;
    asm volatile("flt.s %0, %1, %2" : "=r"(r) : "f"(a), "f"(b));
    return (int)r;
}
static inline int fle_s(float a, float b)
{
    long r;
    asm volatile("fle.s %0, %1, %2" : "=r"(r) : "f"(a), "f"(b));
    return (int)r;
}

/* ------------------------------------------------------------------ */
/* Error codes (distinct per test group)                               */
/* ------------------------------------------------------------------ */
#define E_FMA_D   0x01u
#define E_FMA_S   0x02u
#define E_DIV     0x03u
#define E_SQRT    0x04u
#define E_CVT     0x05u
#define E_MINMAX  0x06u
#define E_SGNJ    0x07u
#define E_CMP     0x08u
#define E_RM      0x09u
#define E_FLAGS   0x0au
#define E_CTX     0x0bu

/* ------------------------------------------------------------------ */
/* Tests                                                               */
/* ------------------------------------------------------------------ */
static u32 test_fma_d(void)
{
    /* Exact-representable operands; expected bit patterns are exact. */
    if (d2u(fmadd_d(1.5, 2.0, 3.0)) != 0x4018000000000000ULL) return 1; /* 6.0 */
    if (d2u(fmsub_d(5.0, 2.0, 3.0)) != 0x401c000000000000ULL) return 2; /* 7.0 */
    if (d2u(fnmsub_d(2.0, 3.0, 10.0)) != 0x4010000000000000ULL) return 3; /* 4.0 */
    if (d2u(fnmadd_d(2.0, 3.0, 10.0)) != 0xc030000000000000ULL) return 4; /* -16.0 */
    return 0;
}

static u32 test_fma_s(void)
{
    if (f2u(fmadd_s(1.5f, 2.0f, 3.0f)) != 0x40c00000u) return 1; /* 6.0f */
    if (f2u(fmsub_s(5.0f, 2.0f, 3.0f)) != 0x40e00000u) return 2; /* 7.0f */
    if (f2u(fnmsub_s(2.0f, 3.0f, 10.0f)) != 0x40800000u) return 3; /* 4.0f */
    if (f2u(fnmadd_s(2.0f, 3.0f, 10.0f)) != 0xc1800000u) return 4; /* -16.0f */
    return 0;
}

static u32 test_div_sqrt(void)
{
    set_frm(0); /* RNE */
    /* Exact quotient. */
    if (d2u(fdiv_d(1.0, 8.0)) != 0x3fc0000000000000ULL) return 1; /* 0.125 */
    /* 1/3: repeating 0.010101... ; 53rd bit is 0 so RNE == truncation. */
    if (d2u(fdiv_d(1.0, 3.0)) != 0x3fd5555555555555ULL) return 2;
    /* Float 1/3: truncation ...010 next bit 1 (> half) rounds up. */
    if (f2u(fdiv_s(1.0f, 3.0f)) != 0x3eaaaaabu) return 3;
    /* 1/10 double nearest: 0x3fb999999999999a. */
    if (d2u(fdiv_d(1.0, 10.0)) != 0x3fb999999999999aULL) return 4;
    /* Exact square roots. */
    if (d2u(fsqrt_d(4.0)) != 0x4000000000000000ULL) return 5; /* 2.0 */
    /* sqrt(2) correctly rounded to nearest double. */
    if (d2u(fsqrt_d(2.0)) != 0x3ff6a09e667f3bcdULL) return 6;
    /* sqrt(2) correctly rounded to nearest float. */
    if (f2u(fsqrt_s(2.0f)) != 0x3fb504f3u) return 7;
    return 0;
}

static u32 test_cvt(void)
{
    set_frm(0);
    if (f2u(fcvt_s_d(u2d(0x3ff8000000000000ULL))) != 0x3fc00000u) return 1; /* 1.5 */
    if (d2u(fcvt_d_s(u2f(0x3fc00000u))) != 0x3ff8000000000000ULL) return 2;
    if (fcvt_w_d(123.0) != 123) return 3;
    if (fcvt_w_d(-123.0) != -123) return 4;
    if (fcvt_wu_d(4000000000.0) != 4000000000u) return 5;
    if (d2u(fcvt_d_w(-123)) != 0xc05ec00000000000ULL) return 6; /* -123.0 */
    if (d2u(fcvt_d_wu(4000000000u)) != 0x41edcd6500000000ULL) return 7;
    if (fcvt_l_d(123456789.0) != 123456789LL) return 8;
    if (d2u(fcvt_d_l(-123456789LL)) != 0xc19d6f3454000000ULL) return 9;
    if (fcvt_w_s(u2f(0x42f60000u)) != 123) return 10;      /* 123.0f */
    if (f2u(fcvt_s_w(-123)) != 0xc2f60000u) return 11;     /* -123.0f */
    /* Inexact narrowing: double 0.1 -> nearest float 0x3dcccccd. */
    if (f2u(fcvt_s_d(u2d(0x3fb999999999999aULL))) != 0x3dcccccdU) return 12;
    return 0;
}

static u32 test_minmax_sgnj_cmp(void)
{
    const double nan_d = u2d(0x7ff8000000000000ULL);
    const float nan_s = u2f(0x7fc00000u);

    /* fmin/fmax: ordered values, signed zeros, NaN propagation. */
    if (d2u(fmin_d(2.0, 3.0)) != d2u(2.0)) return 1;
    if (d2u(fmax_d(-1.0, 4.0)) != d2u(4.0)) return 2;
    if (d2u(fmin_d(nan_d, 5.0)) != d2u(5.0)) return 3;
    if (d2u(fmax_d(5.0, nan_d)) != d2u(5.0)) return 4;
    if (d2u(fmin_d(-0.0, 0.0)) != 0x8000000000000000ULL) return 5; /* -0.0 */
    if (d2u(fmax_d(-0.0, 0.0)) != 0x0000000000000000ULL) return 6; /* +0.0 */
    if (f2u(fmin_s(2.0f, 3.0f)) != f2u(2.0f)) return 7;
    if (f2u(fmax_s(nan_s, -7.0f)) != f2u(-7.0f)) return 8;

    /* Sign injection: x = -3.0, y = -1.0 (magnitudes differ to prove sign
     * move does not borrow bits from y). */
    const double x = -3.0, y = -1.0;
    if (d2u(fsgnj_d(x, y)) != d2u(-3.0)) return 9;
    if (d2u(fsgnjn_d(x, y)) != d2u(3.0)) return 10;
    if (d2u(fsgnjx_d(x, y)) != d2u(3.0)) return 11;
    const double xp = 3.0, yn = -1.0;
    if (d2u(fsgnj_d(xp, yn)) != d2u(-3.0)) return 12;
    if (d2u(fsgnjn_d(xp, yn)) != d2u(3.0)) return 13;
    if (d2u(fsgnjx_d(xp, yn)) != d2u(-3.0)) return 14;

    /* Comparisons. */
    if (feq_d(1.0, 1.0) != 1) return 15;
    if (feq_d(1.0, 2.0) != 0) return 16;
    if (flt_d(1.0, 2.0) != 1) return 17;
    if (flt_d(2.0, 2.0) != 0) return 18;
    if (fle_d(2.0, 2.0) != 1) return 19;
    if (fle_d(3.0, 2.0) != 0) return 20;
    if (feq_d(nan_d, nan_d) != 0) return 21;
    if (flt_d(nan_d, 1.0) != 0) return 22;
    if (fle_d(1.0, nan_d) != 0) return 23;
    if (feq_s(1.0f, 1.0f) != 1) return 24;
    if (flt_s(-2.0f, 1.0f) != 1) return 25;
    if (fle_s(2.0f, 1.0f) != 0) return 26;
    if (feq_s(nan_s, nan_s) != 0) return 27;
    return 0;
}

static u32 test_rounding_modes(void)
{
    const u64 saved_frm = get_frm();
    const u64 tie_in = 0x3ca0000000000000ULL; /* 2^-53 */
    const double one = 1.0;
    const double tie = u2d(tie_in);
    u32 rc = 0;

    clear_fflags();

    /* 1.0 / 10.0 = 0.1: truncation ...9999, nearest/up ...999a */
    static const u64 div10_expect[5] = {
        0x3fb999999999999aULL, /* RNE */
        0x3fb9999999999999ULL, /* RTZ */
        0x3fb9999999999999ULL, /* RDN (positive: down) */
        0x3fb999999999999aULL, /* RUP (positive: up) */
        0x3fb999999999999aULL, /* RMM (not a tie; same as RNE) */
    };
    /* 1.0 + 2^-53 is an exact tie between 1.0 and 1.0+2^-52. */
    static const u64 tie_expect[5] = {
        0x3ff0000000000000ULL, /* RNE: round to even mantissa */
        0x3ff0000000000000ULL, /* RTZ: truncate */
        0x3ff0000000000000ULL, /* RDN: toward -inf */
        0x3ff0000000000001ULL, /* RUP: toward +inf */
        0x3ff0000000000001ULL, /* RMM: ties away from zero */
    };

    for (u64 mode = 0; mode <= 4 && rc == 0; mode++) {
        set_frm(mode);
        clear_fflags();
        if (d2u(fdiv_d(1.0, 10.0)) != div10_expect[mode]) rc = (u32)(mode * 2 + 1);
        if (rc == 0 && d2u(fadd_d(one, tie)) != tie_expect[mode]) rc = (u32)(mode * 2 + 2);
        if (rc == 0 && get_fflags() == 0) rc = 0x100u + (u32)mode; /* inexact was set */
    }

    set_frm(saved_frm);
    clear_fflags();
    return rc;
}

static u32 test_fflags(void)
{
    const u64 saved_frm = get_frm();
    set_frm(0); /* RNE */
    u32 rc = 0;

    /* NX only: 1/3 inexact, no overflow/underflow/invalid/divzero. */
    clear_fflags();
    (void)fdiv_d(1.0, 3.0);
    if (get_fflags() != 0x01u) rc = 1;

    /* DZ only: 1/0 = +inf. */
    clear_fflags();
    if (d2u(fdiv_d(1.0, 0.0)) != 0x7ff0000000000000ULL) rc = 2;
    if (rc == 0 && get_fflags() != 0x08u) rc = 3;

    /* NV only: sqrt(-1) = default NaN. */
    clear_fflags();
    (void)fsqrt_d(-1.0);
    if (get_fflags() != 0x10u) rc = 4;

    /* OF + NX: 1e308 / 0.5 overflows to +inf. */
    clear_fflags();
    if (d2u(fdiv_d(u2d(0x7fe1ccf385ebc8a0ULL), 0.5)) != 0x7ff0000000000000ULL) {
        if (rc == 0) rc = 5;
    }
    if (rc == 0 && (get_fflags() & 0x05u) != 0x05u) rc = 6;

    /* UF + NX: 1e-308 * 1e-10 underflows to subnormal. */
    clear_fflags();
    {
        double r;
        double a = u2d(0x0730d67819e8d2aULL); /* ~1e-308 */
        double b = u2d(0x3ddb7cdfd9d7bdbbULL); /* ~1e-10 */
        asm volatile("fmul.d %0, %1, %2" : "=f"(r) : "f"(a), "f"(b));
        (void)r;
    }
    if (rc == 0 && (get_fflags() & 0x03u) != 0x03u) rc = 7;

    /* Sticky: NX followed by DZ keeps both bits. */
    clear_fflags();
    (void)fdiv_d(1.0, 3.0);
    (void)fdiv_d(1.0, 0.0);
    if (rc == 0 && get_fflags() != 0x09u) rc = 8;

    set_frm(saved_frm);
    clear_fflags();
    return rc;
}

/* Keep a live accumulator in a caller-saved FPR (f10) across a raw syscall
 * that only clobbers a0/a7/memory; the compiler therefore keeps the value in
 * f10 and the kernel must preserve it across the sched_yield syscall. */
static u32 test_ctx_switch(void)
{
    register double acc asm("f10") = 1.0;
    asm volatile("" : "+f"(acc));

    for (int i = 0; i < 50; i++)
        asm volatile("fadd.d %0, %0, %1" : "+f"(acc) : "f"(1.0));

    asm volatile("li a7, 124\n\t"
                 "ecall"
                 : "+f"(acc)
                 :
                 : "a0", "a7", "memory");

    for (int i = 0; i < 50; i++)
        asm volatile("fadd.d %0, %0, %1" : "+f"(acc) : "f"(0.5));

    /* 1 + 50*1 + 50*0.5 = 76.0 */
    if (d2u(acc) != d2u(76.0)) return 1;

    /* Also exercise the C-callable sched_yield path after a syscall. */
    (void)sys_sched_yield();
    return 0;
}

long test_main(void) __attribute__((used));
long test_main(void)
{
    u32 rc;

    puts_raw("FP_SCALAR_START\n");

    rc = test_fma_d();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_FMA_D); sys_exit_group(E_FMA_D); }

    rc = test_fma_s();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_FMA_S | (rc << 8)); sys_exit_group(E_FMA_S); }

    rc = test_div_sqrt();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_DIV | (rc << 8)); sys_exit_group(E_DIV); }

    rc = test_cvt();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_CVT | (rc << 8)); sys_exit_group(E_CVT); }

    rc = test_minmax_sgnj_cmp();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_MINMAX | (rc << 8)); sys_exit_group(E_MINMAX); }

    rc = test_rounding_modes();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_RM | (rc << 8)); sys_exit_group(E_RM); }

    rc = test_fflags();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_FLAGS | (rc << 8)); sys_exit_group(E_FLAGS); }

    rc = test_ctx_switch();
    if (rc) { puts_raw("FP_SCALAR_FAIL\n"); puts_raw("FP_SCALAR_FAIL_CODE="); put_hex32(E_CTX | (rc << 8)); sys_exit_group(E_CTX); }

    puts_raw("FP_SCALAR_OK\n");
    return 0;
}

__asm__(
".text\n"
".globl _start\n"
".type _start, @function\n"
"_start:\n"
"  call test_main\n"
"  li a7, 94\n"
"  ecall\n"
"1: j 1b\n"
".size _start, .-_start\n"
);
