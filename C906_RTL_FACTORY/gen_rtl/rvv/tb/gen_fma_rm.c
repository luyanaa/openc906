// Golden FMA vector generator for aq_rvv_fp_fma_top (Lane U, A4).
// Uses the host C library fmaf/fma under each IEEE rounding mode and
// fetestexcept for flags.  Emits fma_rm_vectors.vh.
//
// flags bit order matches the RTL: {NV,DZ,OF,UF,NX} = bit4..bit0.
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <math.h>
#include <fenv.h>
#include <stdlib.h>

static uint32_t f2u(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static uint64_t d2u(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static float u2f(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static double u2d(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }

static unsigned flags32(uint32_t ua, uint32_t ub, uint32_t uc, int fma_en, int rm_mode, uint32_t *res) {
    feclearexcept(FE_ALL_EXCEPT);
    fesetround(rm_mode);
    volatile float a = u2f(ua), b = u2f(ub), c = u2f(uc);
    volatile float r = fma_en ? fmaf(a, b, c) : a * b;
    int e = fetestexcept(FE_ALL_EXCEPT);
    *res = f2u(r);
    if ((*res & 0x7f800000u) == 0x7f800000u && (*res & 0x007fffffu))
        *res = 0x7fc00000u;   // canonical positive qNaN (shared-unit behavior)
    // NV by IEEE rule: sNaN input (c only when fused) or arithmetic invalid.
    int nan_a = (ua & 0x7f800000u) == 0x7f800000u && (ua & 0x7fffffu);
    int nan_b = (ub & 0x7f800000u) == 0x7f800000u && (ub & 0x7fffffu);
    int nan_c = (uc & 0x7f800000u) == 0x7f800000u && (uc & 0x7fffffu);
    int snan_a = nan_a && !(ua & 0x00400000u);
    int snan_b = nan_b && !(ub & 0x00400000u);
    int snan_c = nan_c && !(uc & 0x00400000u);
    int inf_a = (ua & 0x7fffffffu) == 0x7f800000u;
    int inf_b = (ub & 0x7fffffffu) == 0x7f800000u;
    int inf_c = (uc & 0x7fffffffu) == 0x7f800000u;
    int zero_a = (ua & 0x7fffffffu) == 0;
    int zero_b = (ub & 0x7fffffffu) == 0;
    unsigned nv = snan_a | snan_b | (fma_en ? snan_c : 0)
        | ((inf_a & zero_b) | (inf_b & zero_a))
        | ((fma_en && inf_c && (inf_a || inf_b) &&
            (((ua ^ ub) >> 31) & 1) != ((uc >> 31) & 1)) ? 1 : 0);
    unsigned f = 0;
    if (nv) f |= 16;
    if (e & FE_DIVBYZERO) f |= 8;
    if (e & FE_OVERFLOW)  f |= 4;
    if ((e & FE_INEXACT) && (*res & 0x7f800000u) == 0) f |= 2;  // after-rounding tininess
    if (e & FE_INEXACT)   f |= 1;
    return f;
}
static unsigned flags64(uint64_t ua, uint64_t ub, uint64_t uc, int fma_en, int rm_mode, uint64_t *res) {
    feclearexcept(FE_ALL_EXCEPT);
    fesetround(rm_mode);
    volatile double a = u2d(ua), b = u2d(ub), c = u2d(uc);
    volatile double r = fma_en ? fma(a, b, c) : a * b;
    int e = fetestexcept(FE_ALL_EXCEPT);
    *res = d2u(r);
    if ((*res & 0x7ff0000000000000ULL) == 0x7ff0000000000000ULL && (*res & 0xfffffffffffffULL))
        *res = 0x7ff8000000000000ULL;
    int nan_a = (ua & 0x7ff0000000000000ULL) == 0x7ff0000000000000ULL && (ua & 0xfffffffffffffULL);
    int nan_b = (ub & 0x7ff0000000000000ULL) == 0x7ff0000000000000ULL && (ub & 0xfffffffffffffULL);
    int nan_c = (uc & 0x7ff0000000000000ULL) == 0x7ff0000000000000ULL && (uc & 0xfffffffffffffULL);
    int snan_a = nan_a && !(ua & 0x0008000000000000ULL);
    int snan_b = nan_b && !(ub & 0x0008000000000000ULL);
    int snan_c = nan_c && !(uc & 0x0008000000000000ULL);
    int inf_a = (ua & 0x7fffffffffffffffULL) == 0x7ff0000000000000ULL;
    int inf_b = (ub & 0x7fffffffffffffffULL) == 0x7ff0000000000000ULL;
    int inf_c = (uc & 0x7fffffffffffffffULL) == 0x7ff0000000000000ULL;
    int zero_a = (ua & 0x7fffffffffffffffULL) == 0;
    int zero_b = (ub & 0x7fffffffffffffffULL) == 0;
    unsigned nv = snan_a | snan_b | (fma_en ? snan_c : 0)
        | ((inf_a & zero_b) | (inf_b & zero_a))
        | ((fma_en && inf_c && (inf_a || inf_b) &&
            (((ua ^ ub) >> 63) & 1) != ((uc >> 63) & 1)) ? 1 : 0);
    unsigned f = 0;
    if (nv) f |= 16;
    if (e & FE_DIVBYZERO) f |= 8;
    if (e & FE_OVERFLOW)  f |= 4;
    if ((e & FE_INEXACT) && (*res & 0x7ff0000000000000ULL) == 0) f |= 2;
    if (e & FE_INEXACT)   f |= 1;
    return f;
}

static uint64_t rngstate = 0x243F6A8885A308D3ULL;
static uint64_t rnd(void) {
    rngstate ^= rngstate << 13; rngstate ^= rngstate >> 7; rngstate ^= rngstate << 17;
    return rngstate;
}

// interesting-biased random 32-bit pattern
static uint32_t gen32(void) {
    uint32_t u;
    switch (rnd() % 12) {
    case 0: u = 0x00000000; break;                          // +0
    case 1: u = 0x80000000; break;                          // -0
    case 2: u = 0x7f800000; break;                          // +inf
    case 3: u = 0xff800000; break;                          // -inf
    case 4: u = 0x7fc00000 | (uint32_t)(rnd() & 0x3fffff); break; // nan
    case 5: u = (uint32_t)(rnd() & 0x007fffff);             // subnormal
              if (rnd() & 1) u |= 0x80000000; break;
    case 6: u = 0x00800000 + (uint32_t)(rnd() % 0x100); break;    // near min normal
    case 7: u = 0x7f7fffff - (uint32_t)(rnd() % 0x100); break;    // near max
    default: {
        // random but exponent-biased toward small exponents differences
        uint32_t sign = (uint32_t)(rnd() & 1) << 31;
        uint32_t e;
        switch (rnd() % 6) {
        case 0: e = 0x00 + rnd() % 8; break;    // tiny
        case 1: e = 0x30 + rnd() % 0x20; break; // small
        case 2: e = 0x7a + rnd() % 0xa; break;  // around 1
        case 3: e = 0x60 + rnd() % 0x20; break;
        default: e = (uint32_t)(rnd() % 0xfe); break;
        }
        u = sign | (e << 23) | (uint32_t)(rnd() & 0x7fffff);
        if ((u & 0x7f800000) == 0x7f800000 && (u & 0x7fffff)) u &= 0xff800000; // avoid accidental nan->keep as inf
        break;
    }
    }
    return u;
}
static uint64_t gen64(void) {
    // same distribution but 64-bit
    uint64_t u;
    switch (rnd() % 12) {
    case 0: u = 0x0000000000000000ULL; break;
    case 1: u = 0x8000000000000000ULL; break;
    case 2: u = 0x7ff0000000000000ULL; break;
    case 3: u = 0xfff0000000000000ULL; break;
    case 4: u = 0x7ff8000000000000ULL | (rnd() & 0xfffffffffffffULL); break;
    case 5: u = rnd() & 0xfffffffffffffULL;
            if (rnd() & 1) u |= 0x8000000000000000ULL; break;
    case 6: u = 0x0010000000000000ULL + rnd() % 0x100; break;
    case 7: u = 0x7fefffffffffffffULL - rnd() % 0x100; break;
    default: {
        uint64_t sign = (rnd() & 1) << 31; sign <<= 32;
        uint64_t e;
        switch (rnd() % 6) {
        case 0: e = rnd() % 16; break;
        case 1: e = 0x300 + rnd() % 0x100; break;
        case 2: e = 0x3f5 + rnd() % 0x20; break;
        case 3: e = 0x200 + rnd() % 0x100; break;
        default: e = rnd() % 0x7fe; break;
        }
        u = sign | (e << 52) | (rnd() & 0xfffffffffffffULL);
        if ((u & 0x7ff0000000000000ULL) == 0x7ff0000000000000ULL && (u & 0xfffffffffffffULL))
            u &= 0xfff0000000000000ULL;
        break;
    }
    }
    return u;
}

#define NV 150
int main(void) {
    static const int rms[5] = {FE_TONEAREST, FE_TOWARDZERO, FE_DOWNWARD, FE_UPWARD, FE_TONEAREST};
    // rm encoding: 0 RNE, 1 RTZ, 2 RDN, 3 RUP, 4 RMM.
    // FE_TONEAREST used for both 0 and 4; RMM differs only at exact ties,
    // which essentially never occur with random inputs; directed tie
    // cases are covered by hand-written vectors in the TB.
    static const int rmenc[5] = {0, 1, 2, 3, 4};

    printf("reg [31:0] xa32 [0:%d];\n", NV*4-1);
    printf("reg [31:0] xb32 [0:%d];\n", NV*4-1);
    printf("reg [31:0] xc32 [0:%d];\n", NV*4-1);
    printf("reg [2:0]  xm32 [0:%d];\n", NV*4-1);
    printf("reg        xf32op [0:%d];\n", NV*4-1);
    printf("reg [31:0] xr32 [0:%d];\n", NV*4-1);
    printf("reg [4:0]  xfl32 [0:%d];\n", NV*4-1);
    printf("reg [63:0] xa64 [0:%d];\n", NV*4-1);
    printf("reg [63:0] xb64 [0:%d];\n", NV*4-1);
    printf("reg [63:0] xc64 [0:%d];\n", NV*4-1);
    printf("reg [2:0]  xm64 [0:%d];\n", NV*4-1);
    printf("reg        xf64op [0:%d];\n", NV*4-1);
    printf("reg [63:0] xr64 [0:%d];\n", NV*4-1);
    printf("reg [4:0]  xfl64 [0:%d];\n", NV*4-1);
    printf("initial begin\n");
    int idx = 0;
    for (int m = 0; m < 4; m++) {
        for (int i = 0; i < NV; i++, idx++) {
            uint32_t a = gen32(), b = gen32(), c = gen32();
            int fma_en = (rnd() % 5) != 0;  // 80% fma, 20% mul
            uint32_t r;
            unsigned f = flags32(a, b, c, fma_en, rms[m], &r);
            // quiet nan inputs before feeding the DUT the way hardware sees them:
            // (no transformation; the RTL treats any nan as nan)
            printf("xa32[%d]=32'h%08x; xb32[%d]=32'h%08x; xc32[%d]=32'h%08x; xm32[%d]=3'd%d; xf32op[%d]=1'b%d; xr32[%d]=32'h%08x; xfl32[%d]=5'd%d;\n",
                   idx, a, idx, b, idx, c, idx, rmenc[m], idx, fma_en, idx, r, idx, f);
        }
    }
    idx = 0;
    for (int m = 0; m < 4; m++) {
        for (int i = 0; i < NV; i++, idx++) {
            uint64_t a = gen64(), b = gen64(), c = gen64();
            int fma_en = (rnd() % 5) != 0;
            uint64_t r;
            unsigned f = flags64(a, b, c, fma_en, rms[m], &r);
            printf("xa64[%d]=64'h%016lx; xb64[%d]=64'h%016lx; xc64[%d]=64'h%016lx; xm64[%d]=3'd%d; xf64op[%d]=1'b%d; xr64[%d]=64'h%016lx; xfl64[%d]=5'd%d;\n",
                   idx, a, idx, b, idx, c, idx, rmenc[m], idx, fma_en, idx, r, idx, f);
        }
    }
    printf("end\n");
    return 0;
}
