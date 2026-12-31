/* libc_prog.c -- representative C-library FP user program for the C906
 * Linux bring-up.
 *
 * One source, two C libraries: build_fplibs.sh compiles it twice, once
 * against glibc (default, /bin/glibc_prog) and once against musl
 * (-DUSE_MUSL, /bin/musl_prog), so the two libc implementations of
 * printf/strtod/libm are exercised against the same expectations.
 *
 * Exercises the libc paths that depend heavily on the scalar FP unit:
 * printf %f/%.17g/%e (printf_fp), strtod/strtof, strtol/strtoul,
 * mem* / strlen, qsort, malloc/realloc/calloc/free, libm
 * (sqrt/pow/exp/sin/cos/log/fmod), and stdio file I/O.  Runtime is kept
 * small so it is usable inside RTL simulation.
 *
 * Prints <TAG>_OK / <TAG>_FAIL and exits 0 or a distinct non-zero code.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>

/* The log markers identify the C library the program was linked against.
 * One source, two libraries: build_fplibs.sh compiles this file twice,
 * once as is (glibc) and once with -DUSE_MUSL (musl). */
#ifdef USE_MUSL
#define TAG_FMT   "MUSL_FMT"
#define TAG_START "MUSL_START"
#define TAG_FAIL  "MUSL_FAIL"
#define TAG_OK    "MUSL_OK"
#else
#define TAG_FMT   "GCLIBC_FMT"
#define TAG_START "GCLIBC_START"
#define TAG_FAIL  "GCLIBC_FAIL"
#define TAG_OK    "GCLIBC_OK"
#endif

static uint64_t d_bits(double d)
{
    uint64_t u;
    memcpy(&u, &d, sizeof u);
    return u;
}
static uint32_t f_bits(float f)
{
    uint32_t u;
    memcpy(&u, &f, sizeof u);
    return u;
}

static int check_printf(void)
{
    char buf[128];
    const double pi = 3.141592653589793;

    if (snprintf(buf, sizeof buf, "%f", pi) < 0 || strcmp(buf, "3.141593") != 0)
        return 1;
    if (snprintf(buf, sizeof buf, "%.17g", 0.1) < 0 ||
        strcmp(buf, "0.10000000000000001") != 0)
        return 2;
    if (snprintf(buf, sizeof buf, "%e", -2.5) < 0 ||
        strcmp(buf, "-2.500000e+00") != 0)
        return 3;
    if (snprintf(buf, sizeof buf, "%.17g", pi) < 0 ||
        strcmp(buf, "3.1415926535897931") != 0)
        return 4;
    if (snprintf(buf, sizeof buf, "%f %d %s", 1.5, 42, "ok") < 0 ||
        strcmp(buf, "1.500000 42 ok") != 0)
        return 5;

    /* Also drive stdout's printf path directly (visible in the boot log). */
    printf(TAG_FMT " %f|%.17g|%e\n", pi, 0.1, -2.5);
    return 0;
}

static int check_strtod(void)
{
    char *end = NULL;
    double d;
    float f;

    d = strtod("3.14159265358979", &end);
    if (!end || *end != '\0' || d_bits(d) != 0x400921fb54442d11ULL)
        return 1;
    d = strtod("0.1", &end);
    if (!end || *end != '\0' || d_bits(d) != 0x3fb999999999999aULL)
        return 2;
    d = strtod("  -1.5e2xyz", &end);
    if (d != -150.0 || !end || strcmp(end, "xyz") != 0)
        return 3;
    f = strtof("3.1415927", &end);
    if (!end || *end != '\0' || f_bits(f) != 0x40490fdbu)
        return 4;
    f = strtof("0.1", &end);
    if (!end || *end != '\0' || f_bits(f) != 0x3dcccccdu)
        return 5;
    d = strtod("1e-320", &end);
    if (!end || *end != '\0' || d_bits(d) != 0x7e8ULL)
        return 6;
    return 0;
}

static int check_strtol(void)
{
    char *end = NULL;
    long l;
    unsigned long ul;

    l = strtol("12345", &end, 10);
    if (l != 12345 || !end || *end != '\0') return 1;
    l = strtol("-0x1f", &end, 0);
    if (l != -31 || !end || *end != '\0') return 2;
    l = strtol("  +77abc", &end, 10);
    if (l != 77 || !end || strcmp(end, "abc") != 0) return 3;
    ul = strtoul("4294967295", &end, 10);
    if (ul != 4294967295UL || !end || *end != '\0') return 4;
    ul = strtoul("ff", &end, 16);
    if (ul != 255UL || !end || *end != '\0') return 5;
    return 0;
}

static int check_mem(void)
{
    static unsigned char a[4096], b[4096];
    static char s[3001];

    memset(a, 0x5a, sizeof a);
    for (size_t i = 0; i < sizeof a; i++)
        if (a[i] != 0x5a) return 1;

    for (size_t i = 0; i < sizeof a; i++)
        a[i] = (unsigned char)((i * 7u + 3u) & 0xffu);
    memcpy(b, a, sizeof b);
    if (memcmp(b, a, sizeof b) != 0) return 2;

    /* Overlapping forward move: b[0..999] -> b[37..1036]. */
    memmove(b + 37, b, 1000);
    for (size_t i = 0; i < 1000; i++)
        if (b[37 + i] != a[i]) return 3;

    memset(s, 'A', 3000);
    s[3000] = '\0';
    if (strlen(s) != 3000) return 4;
    if (s[0] != 'A' || s[2999] != 'A') return 5;
    memset(s, 'B', 10);
    if (strlen(s) != 3000) return 6;
    if (strncmp(s, "BBBBBBBBBB", 10) != 0) return 7;
    return 0;
}

static int cmp_int(const void *pa, const void *pb)
{
    int a = *(const int *)pa;
    int b = *(const int *)pb;
    return (a > b) - (a < b);
}
static int cmp_double(const void *pa, const void *pb)
{
    double a = *(const double *)pa;
    double b = *(const double *)pb;
    return (a > b) - (a < b);
}

static int check_qsort(void)
{
    int vi[200];
    double vd[100];
    uint32_t x = 0x12345678u;

    for (int i = 0; i < 200; i++) {
        x = x * 1664525u + 1013904223u;
        vi[i] = (int)(x >> 4);
    }
    qsort(vi, 200, sizeof vi[0], cmp_int);
    for (int i = 1; i < 200; i++)
        if (vi[i - 1] > vi[i]) return 1;

    for (int i = 0; i < 100; i++) {
        x = x * 1664525u + 1013904223u;
        vd[i] = (double)(int)(x >> 8) / 1024.0 - 2000.0;
    }
    qsort(vd, 100, sizeof vd[0], cmp_double);
    for (int i = 1; i < 100; i++)
        if (vd[i - 1] > vd[i]) return 2;
    return 0;
}

static int check_malloc(void)
{
    for (int i = 0; i < 200; i++) {
        size_t sz = (size_t)(16 + (i * 37) % 300);
        unsigned char *p = (unsigned char *)malloc(sz);
        if (!p) return 1;
        for (size_t j = 0; j < sz; j++)
            p[j] = (unsigned char)(j ^ (size_t)i);
        unsigned char *q = (unsigned char *)realloc(p, sz + 64);
        if (!q) { free(p); return 2; }
        for (size_t j = 0; j < sz; j++)
            if (q[j] != (unsigned char)(j ^ (size_t)i)) { free(q); return 3; }
        for (size_t j = sz; j < sz + 64; j++)
            q[j] = (unsigned char)(j + (size_t)i);
        free(q);
    }
    {
        unsigned char *z = (unsigned char *)calloc(64, 8);
        if (!z) return 4;
        for (size_t j = 0; j < 512; j++)
            if (z[j] != 0) { free(z); return 5; }
        free(z);
    }
    return 0;
}

static int check_libm(void)
{
    if (sqrt(4.0) != 2.0) return 1;
    if (fabs(sqrt(2.0) * sqrt(2.0) - 2.0) > 2e-15) return 2;
    if (pow(2.0, 10.0) != 1024.0) return 3;
    if (pow(3.0, 0.0) != 1.0) return 4;
    if (fmod(10.5, 3.0) != 1.5) return 5;
    if (fmod(-10.5, 3.0) != -1.5) return 6;
    if (exp(0.0) != 1.0) return 7;
    if (log(1.0) != 0.0) return 8;
    if (sin(0.0) != 0.0) return 9;
    if (cos(0.0) != 1.0) return 10;
    if (fabs(sin(0.7) * sin(0.7) + cos(0.7) * cos(0.7) - 1.0) > 1e-12)
        return 11;
    if (fabs(exp(log(2.0)) - 2.0) > 1e-12) return 12;
    if (fabs(log(exp(1.0)) - 1.0) > 1e-12) return 13;
    return 0;
}

static int check_file(void)
{
    static unsigned char wbuf[512], rbuf[512];
    FILE *fp;
    int named = 0;

    for (size_t i = 0; i < sizeof wbuf; i++)
        wbuf[i] = (unsigned char)((i * 13u + 5u) & 0xffu);

    fp = fopen("gprog_tmp.bin", "w+b");
    if (fp) {
        named = 1;
    } else {
        fp = tmpfile();
        if (!fp)
            return 0; /* no writable fs: tolerate, internal checks still ran */
    }
    if (fwrite(wbuf, 1, sizeof wbuf, fp) != sizeof wbuf) {
        fclose(fp);
        if (named) remove("gprog_tmp.bin");
        return 1;
    }
    if (fflush(fp) != 0 || fseek(fp, 0, SEEK_SET) != 0) {
        fclose(fp);
        if (named) remove("gprog_tmp.bin");
        return 2;
    }
    if (fread(rbuf, 1, sizeof rbuf, fp) != sizeof rbuf) {
        fclose(fp);
        if (named) remove("gprog_tmp.bin");
        return 3;
    }
    if (memcmp(wbuf, rbuf, sizeof wbuf) != 0) {
        fclose(fp);
        if (named) remove("gprog_tmp.bin");
        return 4;
    }
    fclose(fp);
    if (named) remove("gprog_tmp.bin");
    return 0;
}

int main(void)
{
    int rc;

    printf(TAG_START "\n");

    if ((rc = check_printf()) != 0) { printf(TAG_FAIL " CODE=%d\n", 10 + rc); return 10 + rc; }
    if ((rc = check_strtod()) != 0) { printf(TAG_FAIL " CODE=%d\n", 20 + rc); return 20 + rc; }
    if ((rc = check_strtol()) != 0) { printf(TAG_FAIL " CODE=%d\n", 30 + rc); return 30 + rc; }
    if ((rc = check_mem()) != 0) { printf(TAG_FAIL " CODE=%d\n", 40 + rc); return 40 + rc; }
    if ((rc = check_qsort()) != 0) { printf(TAG_FAIL " CODE=%d\n", 50 + rc); return 50 + rc; }
    if ((rc = check_malloc()) != 0) { printf(TAG_FAIL " CODE=%d\n", 60 + rc); return 60 + rc; }
    if ((rc = check_libm()) != 0) { printf(TAG_FAIL " CODE=%d\n", 70 + rc); return 70 + rc; }
    if ((rc = check_file()) != 0) { printf(TAG_FAIL " CODE=%d\n", 80 + rc); return 80 + rc; }

    printf(TAG_OK "\n");
    return 0;
}
