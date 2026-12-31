#!/usr/bin/env python3
"""Measure the scalar/vector FP64 sharing prototype (see README.md).

Two structures, both built from the real RTL modules, same recipe:

  proto_dup    today's structure:
                 aq_rvv_scalar_fma (owns ufma32 + ufma64)
               + the vector engine's own FP64 aq_rvv_fp_fma_top

  proto_shared the 4-layer split candidate (layer 3 shared):
                 aq_rvv_scalar_fma_nocore64 (owns ufma32 only; the FP64
                   core is an external port)
               + ONE shared aq_rvv_fp_fma_top serving both clients
               + a registered grant (the real arbitration would be a flop
                   output, so the grant logic is not on the shared path)

Reported per structure:
  * LUT / DFF / MUX2 cell counts
  * the arrival at the *scalar* writeback flop D pin (the scalar FP64
    critical path: capture flop -> core -> legacy NaN layer -> wb flop)
  * the arrival at the *vector* result net

Usage:
    python3 measure_fma_share.py            # synthesise and measure
    python3 measure_fma_share.py --reuse    # reuse the cached netlists
"""
import argparse, json, os, re, subprocess, sys
from collections import defaultdict, deque

HERE = os.path.dirname(os.path.abspath(__file__))
RTL = os.path.normpath(os.path.join(HERE, '..', '..', 'rtl'))
YOSYS = os.environ.get('YOSYS', '/opt/oss-cad-suite/bin/yosys')
COMMON = ['aq_rvv_fp_unpack.v', 'aq_rvv_fp_special.v', 'aq_rvv_fp_pack_grad.v',
          'aq_rvv_norm_wide.v', 'aq_rvv_round_inc.v', 'aq_rvv_align_wide.v',
          'aq_rvv_lzc_wide.v', 'aq_rvv_adder64.v', 'aq_rvv_prefix4.v',
          'aq_rvv_prefix8.v', 'aq_rvv_add_wide.v', 'aq_rvv_fma_wide.v',
          'aq_rvv_fp_fma_top.v', 'aq_rvv_scalar_fma.v']

# Gowin cells_sim.v specify delays (max value), same model as
# regress/core_ppa_report.py
COMB_CELLS = {
    'LUT1':   ('F', {'I0': 902}),
    'LUT2':   ('F', {'I0': 1184, 'I1': 902}),
    'LUT3':   ('F', {'I0': 1486, 'I1': 1184, 'I2': 902}),
    'LUT4':   ('F', {'I0': 1486, 'I1': 1583, 'I2': 1184, 'I3': 902}),
    'MUX2_LUT5': ('O', {'I0': 160, 'I1': 160, 'S0': 680}),
    'MUX2_LUT6': ('O', {'I0': 255, 'I1': 255, 'S0': 723}),
    'MUX2_LUT7': ('O', {'I0': 255, 'I1': 255, 'S0': 723}),
    'MUX2_LUT8': ('O', {'I0': 255, 'I1': 255, 'S0': 723}),
    'OBUF': ('O', {'I': 0}),
}


def build_graph(jsonpath, top):
    d = json.load(open(jsonpath))
    mod = d['modules'][top]
    comb_in = defaultdict(list)
    node_name = {}
    ffq = set()
    port_bits = defaultdict(list)
    for name, c in mod['cells'].items():
        typ = c['type']
        con = c.get('connections', {})
        if typ in COMB_CELLS:
            opin, delays = COMB_CELLS[typ]
            ob = con.get(opin, [])
            if len(ob) != 1 or not isinstance(ob[0], int):
                continue
            ins = []
            for pin, dl in delays.items():
                for b in con.get(pin, []):
                    if isinstance(b, int):
                        ins.append((b, dl))
            comb_in[ob[0]] = ins
            node_name[ob[0]] = name
        elif typ.startswith('DFF'):
            for b in con.get('Q', []):
                if isinstance(b, int):
                    ffq.add(b)
    for pname, p in mod['ports'].items():
        for b in p.get('bits', []):
            if isinstance(b, int):
                port_bits[pname].append(b)
    return comb_in, node_name, ffq, port_bits


def arrivals(jsonpath, top):
    """Arrival time (ps) per node, and the topological order."""
    comb_in, node_name, ffq, port_bits = build_graph(jsonpath, top)
    nodes = list(comb_in)
    nidx = {b: i for i, b in enumerate(nodes)}
    n = len(nodes)
    adj = [[] for _ in range(n)]
    radj = [[] for _ in range(n)]
    for i, b in enumerate(nodes):
        for ib, _ in comb_in[b]:
            j = nidx.get(ib)
            if j is not None:
                adj[i].append(j)
                radj[j].append(i)
    # Kosaraju SCC
    vis = bytearray(n)
    order = []
    for s in range(n):
        if vis[s]:
            continue
        st = [(s, 0)]
        vis[s] = 1
        while st:
            u, pos = st[-1]
            if pos < len(adj[u]):
                v = adj[u][pos]
                st[-1] = (u, pos + 1)
                if not vis[v]:
                    vis[v] = 1
                    st.append((v, 0))
            else:
                order.append(u)
                st.pop()
    comp = [-1] * n
    comps = []
    for s in reversed(order):
        if comp[s] != -1:
            continue
        cid = len(comps)
        mem = []
        st = [(s, 0)]
        comp[s] = cid
        while st:
            u, _ = st.pop()
            mem.append(u)
            for v in radj[u]:
                if comp[v] == -1:
                    comp[v] = cid
                    st.append((v, 0))
        comps.append(mem)
    cyclic = set()
    for mem in comps:
        if len(mem) > 1 or (len(mem) == 1 and mem[0] in adj[mem[0]]):
            for u in mem:
                cyclic.add(nodes[u])
    dag = [b for b in nodes if b not in cyclic]
    cons = defaultdict(list)
    for b in dag:
        for ib, dl in comb_in[b]:
            if ib in dag:
                cons[ib].append((b, dl))
    indeg = {b: sum(1 for ib, _ in comb_in[b] if ib in dag) for b in dag}
    q = deque(b for b in dag if indeg[b] == 0)
    topo = []
    while q:
        b = q.popleft()
        topo.append(b)
        for cb, _ in cons[b]:
            indeg[cb] -= 1
            if indeg[cb] == 0:
                q.append(cb)
    if len(topo) != len(dag):
        raise RuntimeError('DAG topo mismatch %d != %d' % (len(topo), len(dag)))
    arr = {}
    for b in ffq:
        arr[b] = 660
    for b in cyclic:
        arr[b] = 0
    for b in topo:
        best = 0
        for ib, dl in comb_in[b]:
            best = max(best, arr.get(ib, 0) + dl)
        arr[b] = best
    return arr, len(cyclic)


def synth(top, extra):
    files = [os.path.join(HERE, f) for f in extra] + \
            [os.path.join(RTL, f) for f in COMMON]
    jsonpath = os.path.join(HERE, top + '.json')
    script = (f"read_verilog -I {RTL} -I {HERE} {' '.join(files)}; "
              f"hierarchy -check -top {top}; flatten; "
              f"synth_gowin -noalu -top {top}; write_json {jsonpath}; stat")
    r = subprocess.run([YOSYS, '-p', script], capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout[-3000:], r.stderr[-3000:])
        raise SystemExit(1)
    lines = r.stdout.splitlines()
    idx = max(i for i, l in enumerate(lines) if 'Printing statistics' in l)
    counts = {}
    for l in lines[idx:]:
        m = re.match(r'^\s+(\d+)\s+(\S+)\s*$', l)
        if m:
            counts[m.group(2)] = counts.get(m.group(2), 0) + int(m.group(1))
    luts = sum(counts.get('LUT%d' % i, 0) for i in range(1, 5))
    dffs = sum(v for k, v in counts.items() if k.startswith('DFF'))
    mux = counts.get('MUX2_LUT5', 0) + counts.get('MUX2_LUT6', 0) + \
        counts.get('MUX2_LUT7', 0) + counts.get('MUX2_LUT8', 0)
    return dict(luts=luts, dffs=dffs, mux=mux, json=jsonpath)


def port_arrivals(jsonpath, top):
    """Arrival at the D pin of the flop that drives each output port."""
    d = json.load(open(jsonpath))
    mod = d['modules'][top]
    comb_in, node_name, ffq, port_bits = build_graph(jsonpath, top)
    arr, _ = arrivals(jsonpath, top)
    drv = {}
    obufs = {}
    for name, c in mod['cells'].items():
        con = c.get('connections', {})
        if c['type'].startswith('DFF'):
            for q in con.get('Q', []):
                if isinstance(q, int):
                    drv[q] = con.get('D', [])
        elif c['type'] == 'OBUF':
            for o in con.get('O', []):
                if isinstance(o, int):
                    obufs[o] = con.get('I', [])
    out = {}
    for port, bits in port_bits.items():
        flop_d = None
        comb = None
        for b in bits:
            ins = obufs.get(b)
            if not ins:
                continue
            comb = max(comb or 0, arr.get(ins[0], 0))
            dn = drv.get(ins[0])
            if dn:
                flop_d = max(flop_d or 0, arr.get(dn[0], 0))
        if comb is None:
            continue
        out[port] = dict(comb=comb, flop_d=flop_d)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--reuse', action='store_true',
                    help='reuse the cached netlists instead of synthesising')
    a = ap.parse_args()

    subprocess.run([sys.executable, os.path.join(HERE, 'make_nocore.py')],
                   check=True)
    res = {}
    for top, extra in (('proto_dup', ['proto_real.v']),
                       ('proto_shared', ['proto_real.v',
                                         'aq_rvv_scalar_fma_nocore64.v'])):
        if a.reuse and os.path.exists(os.path.join(HERE, top + '.json')):
            d = json.load(open(os.path.join(HERE, top + '.json')))
            m = d['modules'][top]
            counts = defaultdict(int)
            for c in m['cells'].values():
                counts[c['type']] += 1
            luts = sum(counts['LUT%d' % i] for i in range(1, 5))
            dffs = sum(v for k, v in counts.items() if k.startswith('DFF'))
            mux = sum(counts['MUX2_LUT%d' % i] for i in range(5, 9))
            s = dict(luts=luts, dffs=dffs, mux=mux,
                     json=os.path.join(HERE, top + '.json'))
        else:
            s = synth(top, extra)
        pa = port_arrivals(s['json'], top)
        res[top] = (s, pa)
        print("%-13s LUT=%6d DFF=%5d mux=%5d | scalar wb flop-D=%6s ps | "
              "vector result net=%6s ps"
              % (top, s['luts'], s['dffs'], s['mux'],
                 pa.get('scalar_wb_data', {}).get('flop_d'),
                 pa.get('vector_result', {}).get('comb')))

    a_, b_ = res['proto_dup'], res['proto_shared']
    sa = a_[1].get('scalar_wb_data', {}).get('flop_d') or 0
    sb = b_[1].get('scalar_wb_data', {}).get('flop_d') or 0
    va = a_[1].get('vector_result', {}).get('comb') or 0
    vb = b_[1].get('vector_result', {}).get('comb') or 0
    print("shared - duplicated: LUT=%+6d DFF=%+5d mux=%+5d | "
          "scalar path %+d ps (%+.1f%%) | vector path %+d ps"
          % (b_[0]['luts'] - a_[0]['luts'], b_[0]['dffs'] - a_[0]['dffs'],
             b_[0]['mux'] - a_[0]['mux'], sb - sa,
             100.0 * (sb - sa) / max(sa, 1), vb - va))


if __name__ == '__main__':
    main()
