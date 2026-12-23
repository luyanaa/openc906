// Cycle harness for tb_linux: no --timing, drives clk_i directly.
#include "Vtb_linux.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::threadContextp()->threads(1);
    long max_cycles = 40000000;
    long progress = 1000000;
    for (int i = 1; i < argc; ++i) {
        if (!strncmp(argv[i], "+MAX_CYCLES=", 12))
            max_cycles = atol(argv[i] + 12);
        if (!strncmp(argv[i], "+PROGRESS=", 10))
            progress = atol(argv[i] + 10);
    }
    Vtb_linux* top = new Vtb_linux;
    top->clk_i = 0;
    top->eval();
    long cyc = 0;
    while (cyc < max_cycles && !top->pass_o) {
        top->clk_i = 0;
        top->eval();
        top->clk_i = 1;
        top->eval();
        ++cyc;
        if (progress > 0 && (cyc % progress) == 0) {
            fprintf(stderr, "SIM_LINUX: cyc=%ld pass=%d\n", cyc, (int)top->pass_o);
            fflush(stderr);
        }
    }
    if (top->pass_o) {
        for (int i = 0; i < 200; ++i) {
            top->clk_i = 0; top->eval();
            top->clk_i = 1; top->eval();
        }
        fprintf(stderr, "SIM_LINUX: PASS at cyc=%ld\n", cyc);
    } else {
        fprintf(stderr, "SIM_LINUX: timeout at cyc=%ld\n", cyc);
    }
    int pass = (int)top->pass_o;
    top->final();
    delete top;
    fflush(stdout);
    return pass ? 0 : 1;
}
