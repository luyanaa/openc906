#!/usr/bin/env python3
# testbench follows the handshake: the modelled DC labels its stage with the
# tag of the beat it created.
import io, re
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v"
s = io.open(P, encoding="utf-8").read()

subs = [
    (r"^    reg  beat_disp, stage_busy;\n",
     "    reg  create_pulse, stage_busy;\n    reg  [7:0] stage_tag;\n"),
    (r"^    wire beat_req, beat_store;\n",
     "    wire beat_req, beat_store;\n    wire [7:0] beat_tag;\n"),
    (r"^        \.beat_disp \(beat_disp\), \.stage_busy \(stage_busy\),\n",
     "        .beat_tag (beat_tag), .stage_tag (stage_tag),\n"
     "        .stage_busy (stage_busy),\n"),
    (r"^        beat_disp <= 1'b0;\n", "        create_pulse <= 1'b0;\n"),
    (r"^                beat_disp  <= 1'b1;\n                stage_busy <= 1'b1;\n",
     "                create_pulse <= 1'b1;\n"
     "                stage_busy   <= 1'b1;\n"
     "                // the access now in the stage is the beat that asked for it\n"
     "                stage_tag    <= beat_tag;\n"),
    (r"^            create_d1 <= beat_disp;\n", "            create_d1 <= create_pulse;\n"),
]
for old, new in subs:
    n = len(re.findall(old, s, re.M))
    assert n == 1, "%d matches for %r" % (n, old[:70])
    s = re.sub(old, new, s, count=1, flags=re.M)
io.open(P, "w", encoding="utf-8").write(s)
print("patched tb", len(subs))
