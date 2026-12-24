#!/usr/bin/env python3
"""A4 ON/OFF bit-equivalence: run each a4 mode on two RTL binaries
(legacy-path OFF build and unified-kernel ON build) and compare the
16-byte signatures, plus the qemu reference where both complete.

usage: cmp_a4_onoff.py <off_bin> <on_bin> [modes...]
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run_a4_qemu as q

MODES = ("a4muls", "a4muld", "a4fmas", "a4fmad", "a4rms", "a4chains", "a4chaind")

def main():
    off_bin, on_bin = sys.argv[1], sys.argv[2]
    modes = sys.argv[3:] or list(MODES)
    failures = []
    for mode in modes:
        try:
            exp = q.qemu_signature(mode, "/tmp/opencode/a4q_%s" % mode).hex()
        except Exception as e:
            exp = "qemu-err"
        try:
            off = q.rtl_signature(mode, off_bin).hex()
        except Exception:
            off = "RTL-ERR"
        try:
            on = q.rtl_signature(mode, on_bin).hex()
        except Exception:
            on = "RTL-ERR"
        eq = "SAME" if off == on and off != "RTL-ERR" else ("BOTH-ERR" if off == on else "DIFF")
        print("%-8s off=%s on=%s qemu=%s -> %s" % (mode, off, on, exp, eq))
        if eq != "SAME":
            failures.append(mode)
    if failures:
        print("FAIL cmp_a4_onoff: %s" % ",".join(failures))
        return 1
    print("PASS cmp_a4_onoff: %d modes bit-identical" % len(modes))
    return 0

if __name__ == "__main__":
    sys.exit(main())
