#!/usr/bin/env python3
"""Parse core PPA evidence from run_core_ppa.sh logs / flat JSON.

Prints:
  - flat mapped totals (LUT sites, DFF registers, primitives, SRAM macros/bits)
  - a pre-placement timing proxy on the flat JSON using Gowin cells_sim.v max
    arc delays.  Combinational SCCs are detected and cut; the longest acyclic
    path is reported (not a place-and-route Fmax).
  - hierarchical (no-flatten) recursive module totals for aq_rvv_* blocks.
"""
import argparse, json, re, sys, time
from collections import defaultdict, deque

LUT_DELAY = {
    'LUT1': {'I0': 902},
    'LUT2': {'I0': 1184, 'I1': 902},
    'LUT3': {'I0': 1486, 'I1': 1184, 'I2': 902},
    'LUT4': {'I0': 1486, 'I1': 1583, 'I2': 1184, 'I3': 902},
}
DFF_SETUP = {
    'DFF': {'D':576}, 'DFFE': {'D':576,'CE':63},
    'DFFS': {'D':576,'SET':63}, 'DFFSE': {'D':576,'CE':63,'SET':63},
    'DFFR': {'D':576,'RESET':63}, 'DFFRE': {'D':576,'CE':63,'RESET':63},
    'DFFP': {'D':980,'PRESET':63}, 'DFFPE': {'D':576,'CE':63,'PRESET':63},
    'DFFC': {'D':576,'CLEAR':63}, 'DFFCE': {'D':576,'CE':63,'CLEAR':63},
}
STAT_SKIP = {'wires','wire bits','public wires','public wire bits','ports','port bits',
             'cells','memories','memory bits','processes','submodules','local','bits'}

def parse_stat_blocks(txt):
    """Return {module_name: (local_cells, sub_cells)} from a Printing statistics section."""
    blocks = {}
    parts = re.split(r'^=== (.+?) ===\s*$', txt, flags=re.M)
    for i in range(1, len(parts), 2):
        name = parts[i].strip(); body = parts[i+1]
        lines = body.splitlines()
        boundary = None
        for j, l in enumerate(lines):
            if re.match(r'^\s+\d+\s+submodules\s*$', l):
                boundary = j; break
        local = {}; sub = {}
        limit = boundary if boundary is not None else len(lines)
        for line in lines[:limit]:
            m = re.match(r'^\s+(\d+)\s+(\S+)\s*$', line)
            if not m: continue
            typ = m.group(2)
            if typ in STAT_SKIP: continue
            local[typ] = local.get(typ, 0) + int(m.group(1))
        if boundary is not None and name != 'design hierarchy':
            for line in lines[boundary+1:]:
                m = re.match(r'^\s+(\d+)\s+(\S+)\s*$', line)
                if not m: continue
                typ = m.group(2)
                if typ in STAT_SKIP: continue
                sub[typ] = sub.get(typ, 0) + int(m.group(1))
        blocks[name] = (local, sub)
    return blocks

def flat_counts_from_log(path, top='openC906'):
    txt = open(path, errors='ignore').read()
    # the final stat before optional JSON backend is the post-flatten flat view
    idx = txt.rfind('Printing statistics.')
    body = txt[idx:] if idx >= 0 else txt
    end = body.find('=== design hierarchy ===')
    blocks = parse_stat_blocks(body[:end] if end >= 0 else body)
    local, sub = blocks.get(top, ({}, {}))
    luts = {k:v for k,v in local.items() if re.fullmatch(r'LUT[1-8]', k)}
    dffs = dict(sub)
    dffs = {k:v for k,v in dffs.items() if k.startswith('DFF')}
    macros = {k:v for k,v in local.items() if k.startswith('aq_f_spsram_')}
    bits = 0
    for k,v in macros.items():
        m = re.search(r'_(\d+)x(\d+)$', k)
        if m: bits += int(m.group(1))*int(m.group(2))*v
    mult = {k:v for k,v in local.items() if k.startswith('MULT')}
    ram = {k:v for k,v in local.items() if k.startswith('RAM')}
    return dict(luts=luts, lut_sites=sum(luts.values()), dffs=dffs, dff_total=sum(dffs.values()),
                mult=mult, ram=ram, macros=macros, sram_bits=bits,
                total_cells=sum(local.values()) + sum(dffs.values()))

def hier_totals_from_log(path, top='openC906'):
    txt = open(path, errors='ignore').read()
    idx = txt.find('Printing statistics.')
    end = txt.find('=== design hierarchy ===', idx)
    if idx < 0: raise RuntimeError('no hierarchical stat in ' + path)
    blocks = parse_stat_blocks(txt[idx:end if end > 0 else len(txt)])
    memo = {}
    def tot(name):
        if name in memo: return memo[name]
        if name not in blocks: return {name: 1}
        local, sub = blocks[name]
        out = dict(local)
        for child, n in sub.items():
            ct = tot(child) if child in blocks else {child: 1}
            for k, v in ct.items(): out[k] = out.get(k, 0) + n*v
        memo[name] = out
        return out
    return blocks, tot

def timing(path, top='openC906', topn=1):
    d = json.load(open(path)); mod = d['modules'][top]
    cells = mod['cells']; ports = mod['ports']
    comb_in = {}; node_name = None
    node_name = {}
    ffq = set(); q_owner = {}
    ram_q = set(); endpoints = []
    unknown = defaultdict(int); lut_types = defaultdict(int); dff_types = defaultdict(int)
    for name, c in cells.items():
        typ = c['type']; con = c.get('connections', {})
        if typ in LUT_DELAY:
            lut_types[typ] += 1
            f = con.get('F', [])
            if len(f) != 1 or not isinstance(f[0], int): continue
            ins = []
            for pin, dl in LUT_DELAY[typ].items():
                for b in con.get(pin, []):
                    if isinstance(b, int): ins.append((b, dl))
            comb_in[f[0]] = ins; node_name[f[0]] = name
        elif typ in DFF_SETUP:
            dff_types[typ] += 1
            for b in con.get('Q', []):
                if isinstance(b, int): ffq.add(b); q_owner[b] = name
            for pin, setup in DFF_SETUP[typ].items():
                for b in con.get(pin, []):
                    if isinstance(b, int): endpoints.append((b, setup, name, typ))
        elif typ == 'RAM16SDP4':
            for pin in ('DI','WRE','WAD'):
                for b in con.get(pin, []):
                    if isinstance(b, int): endpoints.append((b, 62, name, typ))
            dos = [b for b in con.get('DO', []) if isinstance(b, int)]
            rads = [b for b in con.get('RAD', []) if isinstance(b, int)]
            for ob in dos:
                ram_q.add(ob); comb_in[ob] = [(rb, 405) for rb in rads]; node_name[ob] = name
        elif typ == 'OBUF':
            for b in con.get('I', []):
                if isinstance(b, int): endpoints.append((b, 0, name, typ))
        elif typ in ('IBUF','TBUF','GND','VCC','$scopeinfo','DLN','DLE','DLNE','DLC','DLCE','DLNC','DLNCE','DLP','DLPE','DLNP','DLNPE'):
            pass
        elif typ.startswith('MULT') or typ.startswith('aq_f_spsram_') or typ.startswith('ALU'):
            unknown[typ] += 1
        else:
            unknown[typ] += 1
    for pname, p in ports.items():
        if p['direction'] in ('output','inout'):
            for b in p.get('bits', []):
                if isinstance(b, int): endpoints.append((b, 0, 'PORT:'+pname, 'PORT'))
    # Kosaraju SCC
    nodes = list(comb_in); nidx = {b:i for i,b in enumerate(nodes)}; n = len(nodes)
    adj = [[] for _ in range(n)]; radj = [[] for _ in range(n)]
    for i,b in enumerate(nodes):
        for ib,_ in comb_in[b]:
            j = nidx.get(ib)
            if j is not None: adj[i].append(j); radj[j].append(i)
    vis = bytearray(n); order = []
    for s in range(n):
        if vis[s]: continue
        st = [(s,0)]; vis[s] = 1
        while st:
            u,pos = st[-1]
            if pos < len(adj[u]):
                v = adj[u][pos]; st[-1] = (u,pos+1)
                if not vis[v]: vis[v]=1; st.append((v,0))
            else: order.append(u); st.pop()
    comp = [-1]*n; comps = []
    for s in reversed(order):
        if comp[s] != -1: continue
        cid = len(comps); mem = []; st = [s]; comp[s] = cid
        while st:
            u = st.pop(); mem.append(u)
            for v in radj[u]:
                if comp[v] == -1: comp[v] = cid; st.append(v)
        comps.append(mem)
    cyclic = set(); cyclic_comps = []
    for mem in comps:
        if len(mem) > 1 or (len(mem) == 1 and mem[0] in adj[mem[0]]):
            cyclic_comps.append(mem)
            for u in mem: cyclic.add(nodes[u])
    dag_set = set(nodes) - cyclic
    cons = defaultdict(list)
    for b in dag_set:
        for ib,dl in comb_in[b]:
            if ib in dag_set: cons[ib].append((b,dl))
    indeg = {b: sum(1 for ib,_ in comb_in[b] if ib in dag_set) for b in dag_set}
    q = deque(b for b in dag_set if indeg[b] == 0); topo = []
    while q:
        b = q.popleft(); topo.append(b)
        for cb,_ in cons[b]:
            indeg[cb] -= 1
            if indeg[cb] == 0: q.append(cb)
    if len(topo) != len(dag_set): raise RuntimeError('DAG topo mismatch')
    arr = {}; prev = {}; src = {}
    for b in ffq: arr[b] = 660; src[b] = 'FFQ'
    for b in ram_q: arr[b] = 565; src[b] = 'RAMQ'
    for b in cyclic: arr[b] = 0; src[b] = 'CUT_LOOP'
    for b in topo:
        best = -1; bp = None; bs = 'SRC'
        for ib,dl in comb_in[b]:
            av = arr.get(ib, 0) + dl
            if av > best:
                best = av; bp = ib; bs = src.get(ib, 'SRC' if ib not in comb_in else 'UNK')
        arr[b] = max(best, 0); prev[b] = bp; src[b] = bs
    # top N distinct endpoint paths (greedy: reuse analyzer)
    eps = []
    for bit, setup, name, kind in endpoints:
        av = arr.get(bit, 0) + setup
        if not eps or av > eps[-1][0]:
            eps.append((av, bit, setup, name, kind, src.get(bit, 'SRC')) )
            eps.sort(key=lambda x: x[0]); eps = eps[-topn:]
    out = dict(cyclic=[len(m) for m in cyclic_comps], unknown=dict(sorted(unknown.items())),
               luts=dict(sorted(lut_types.items())), dffs=dict(sorted(dff_types.items())))
    worst = eps[-1] if eps else None
    if worst:
        av, bit, setup, name, kind, sk = worst
        path = []; seen = set(); cur = bit
        while cur is not None and cur in comb_in and cur not in seen:
            seen.add(cur)
            path.append(node_name.get(cur, hex(cur)))
            cur = prev.get(cur)
        path.reverse()
        launch = q_owner.get(cur, 'CUT_LOOP' if cur in cyclic else sk)
        out.update(worst_ps=av, worst_path_nodes=len(path), endpoint=name,
                   endpoint_kind=kind, endpoint_setup=setup, launch=launch,
                   path_sample=(path[:3], path[-3:]))
    return out

def fmt_kv(d): return ' '.join(f'{k}:{v}' for k,v in sorted(d.items())) or '-'

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--flat-log'); ap.add_argument('--flat-json')
    ap.add_argument('--hier-log'); ap.add_argument('--top', default='openC906')
    ap.add_argument('--tag', default='')
    a = ap.parse_args()
    if a.tag: print('==', a.tag)
    if a.flat_log:
        c = flat_counts_from_log(a.flat_log, a.top)
        print(f"FLAT LUT_SITES={c['lut_sites']} ({fmt_kv(c['luts'])})")
        print(f"FLAT DFF_REGS={c['dff_total']} ({fmt_kv(c['dffs'])})")
        print(f"FLAT MULT=({fmt_kv(c['mult'])}) RAM=({fmt_kv(c['ram'])}) SRAM_MACROS={sum(c['macros'].values())} SRAM_BITS={c['sram_bits']} TOTAL_CELLS={c['total_cells']}")
    if a.flat_json:
        r = timing(a.flat_json, a.top)
        print(f"TIMING LUTS=({fmt_kv(r['luts'])}) DFFS=({fmt_kv(r['dffs'])}) UNKNOWN=({fmt_kv(r['unknown'])})")
        print(f"TIMING CYCLIC_SCCS={len(r['cyclic'])} SIZES={sorted(r['cyclic'], reverse=True)[:8]}")
        if 'worst_ps' in r:
            av = r['worst_ps']
            print(f"TIMING WORST_PS={av} FMAX_PROXY_MHZ={1e6/av:.2f} PATH_LUTS={r['worst_path_nodes']} ENDPOINT={r['endpoint']} LAUNCH={r['launch']}")
    if a.hier_log:
        blocks, tot = hier_totals_from_log(a.hier_log, a.top)
        t = tot(a.top)
        luts = sum(v for k,v in t.items() if k.startswith('LUT'))
        dffs = sum(v for k,v in t.items() if k.startswith('DFF'))
        print(f"HIER FLAT_TOTAL LUT={luts} DFF={dffs} CELLS={sum(t.values())}")
        for name in sorted(blocks):
            if 'aq_rvv_' not in name: continue
            tt = tot(name)
            lu = sum(v for k,v in tt.items() if k.startswith('LUT'))
            df = sum(v for k,v in tt.items() if k.startswith('DFF'))
            print(f"HIER MODULE {name} LUT={lu} DFF={df} CELLS={sum(tt.values())}")

if __name__ == '__main__':
    main()
