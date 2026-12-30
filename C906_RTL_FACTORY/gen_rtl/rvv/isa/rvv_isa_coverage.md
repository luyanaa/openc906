# RVV ISA coverage manifest (RVV 1.0 + Zvbb)

GENERATED FILE -- do not edit.  Regenerate with:
    python3 C906_RTL_FACTORY/gen_rtl/rvv/isa/gen_rvv_coverage.py
Check with: python3 C906_RTL_FACTORY/gen_rtl/rvv/isa/gen_rvv_coverage.py --check

Arithmetic coverage is proved per legal `(form, funct6, vm, vs1)` key
from `rvv_vec_sem.enc` against executable rows in `rvv_int_isa.enc`.
`ALIAS` means the spelling is not its own table row but all of its legal
encoding keys execute another implemented row.  Memory coverage is the
legal vector load/store space from `rvv_mem_legal.enc`, carried by the
vector LSU; vset is the three decoder-handled configuration forms.

## Summary

| class | implemented | alias-covered | partial | missing | total |
|---|---:|---:|---:|---:|---:|
| integer arithmetic | 229 | 7 | 0 | 0 | 236 |
| integer memory (LSU) | 310 | 0 | 0 | 0 | 310 |
| vset | 3 | 0 | 0 | 0 | 3 |
| **integer total** | **542** | **7** | **0** | **0** | **549** |
| floating-point arithmetic | 101 | 2 | 0 | 0 | 103 |

Integer arithmetic verdicts: 229 implemented, 7 alias-covered, 0 partial, 0 missing.
Remaining floating-point arithmetic gaps are tracked in the detailed
section below and are the next RVV implementation focus.

## Integer arithmetic instructions

| status | mnemonic | forms | keys | covered by |
|---|---|---|---:|---|
| YES | `vaadd.vv` | OPMVV | 64/64 | `vaadd.vv` |
| YES | `vaadd.vx` | OPMVX | 64/64 | `vaadd.vv` |
| YES | `vaaddu.vv` | OPMVV | 64/64 | `vaaddu.vv` |
| YES | `vaaddu.vx` | OPMVX | 64/64 | `vaaddu.vv` |
| YES | `vadc.vim` | OPIVI | 32/32 | `vadc.vim` |
| YES | `vadc.vvm` | OPIVV | 32/32 | `vadc.vvm` |
| YES | `vadc.vxm` | OPIVX | 32/32 | `vadc.vxm` |
| YES | `vadd.vi` | OPIVI | 64/64 | `vadd.vv` |
| YES | `vadd.vv` | OPIVV | 64/64 | `vadd.vv` |
| YES | `vadd.vx` | OPIVX | 64/64 | `vadd.vv` |
| YES | `vand.vi` | OPIVI | 64/64 | `vand.vv` |
| YES | `vand.vv` | OPIVV | 64/64 | `vand.vv` |
| YES | `vand.vx` | OPIVX | 64/64 | `vand.vv` |
| YES | `vandn.vv` | OPIVV | 64/64 | `vandn.vv` |
| YES | `vandn.vx` | OPIVX | 64/64 | `vandn.vv` |
| YES | `vasub.vv` | OPMVV | 64/64 | `vasub.vv` |
| YES | `vasub.vx` | OPMVX | 64/64 | `vasub.vv` |
| YES | `vasubu.vv` | OPMVV | 64/64 | `vasubu.vv` |
| YES | `vasubu.vx` | OPMVX | 64/64 | `vasubu.vv` |
| YES | `vbrev.v` | OPMVV | 2/2 | `vbrev.v` |
| YES | `vbrev8.v` | OPMVV | 2/2 | `vbrev8.v` |
| YES | `vclz.v` | OPMVV | 2/2 | `vclz.v` |
| YES | `vcompress.vm` | OPMVV | 32/32 | `vcompress.vm` |
| YES | `vcpop.m` | OPMVV | 2/2 | `vcpop.m` |
| YES | `vcpop.v` | OPMVV | 2/2 | `vcpop.v` |
| YES | `vctz.v` | OPMVV | 2/2 | `vctz.v` |
| YES | `vdiv.vv` | OPMVV | 64/64 | `vdiv.vv` |
| YES | `vdiv.vx` | OPMVX | 64/64 | `vdiv.vv` |
| YES | `vdivu.vv` | OPMVV | 64/64 | `vdivu.vv` |
| YES | `vdivu.vx` | OPMVX | 64/64 | `vdivu.vv` |
| YES | `vfirst.m` | OPMVV | 2/2 | `vfirst.m` |
| YES | `vid.v` | OPMVV | 2/2 | `vid.v` |
| YES | `viota.m` | OPMVV | 2/2 | `viota.m` |
| YES | `vmacc.vv` | OPMVV | 64/64 | `vmacc.vv` |
| YES | `vmacc.vx` | OPMVX | 64/64 | `vmacc.vv` |
| YES | `vmadc.vi` | OPIVI | 32/32 | `vmadc.vi` |
| YES | `vmadc.vim` | OPIVI | 32/32 | `vmadc.vim` |
| YES | `vmadc.vv` | OPIVV | 32/32 | `vmadc.vv` |
| YES | `vmadc.vvm` | OPIVV | 32/32 | `vmadc.vvm` |
| YES | `vmadc.vx` | OPIVX | 32/32 | `vmadc.vx` |
| YES | `vmadc.vxm` | OPIVX | 32/32 | `vmadc.vxm` |
| YES | `vmadd.vv` | OPMVV | 64/64 | `vmadd.vv` |
| YES | `vmadd.vx` | OPMVX | 64/64 | `vmadd.vv` |
| YES | `vmand.mm` | OPMVV | 31/31 | `vmand.mm` |
| YES | `vmandn.mm` | OPMVV | 32/32 | `vmandn.mm` |
| YES | `vmax.vv` | OPIVV | 64/64 | `vmax.vv` |
| YES | `vmax.vx` | OPIVX | 64/64 | `vmax.vv` |
| YES | `vmaxu.vv` | OPIVV | 64/64 | `vmaxu.vv` |
| YES | `vmaxu.vx` | OPIVX | 64/64 | `vmaxu.vv` |
| YES | `vmerge.vim` | OPIVI | 32/32 | `vmerge.vim` |
| YES | `vmerge.vvm` | OPIVV | 32/32 | `vmerge.vvm` |
| YES | `vmerge.vxm` | OPIVX | 32/32 | `vmerge.vxm` |
| YES | `vmin.vv` | OPIVV | 64/64 | `vmin.vv` |
| YES | `vmin.vx` | OPIVX | 64/64 | `vmin.vv` |
| YES | `vminu.vv` | OPIVV | 64/64 | `vminu.vv` |
| YES | `vminu.vx` | OPIVX | 64/64 | `vminu.vv` |
| ALIAS | `vmmv.m` | OPMVV | 1/1 | `vmand.mm` |
| YES | `vmnand.mm` | OPMVV | 31/31 | `vmnand.mm` |
| YES | `vmnor.mm` | OPMVV | 32/32 | `vmnor.mm` |
| ALIAS | `vmnot.m` | OPMVV | 1/1 | `vmnand.mm` |
| YES | `vmor.mm` | OPMVV | 32/32 | `vmor.mm` |
| YES | `vmorn.mm` | OPMVV | 32/32 | `vmorn.mm` |
| YES | `vmsbc.vv` | OPIVV | 32/32 | `vmsbc.vv` |
| YES | `vmsbc.vvm` | OPIVV | 32/32 | `vmsbc.vvm` |
| YES | `vmsbc.vx` | OPIVX | 32/32 | `vmsbc.vx` |
| YES | `vmsbc.vxm` | OPIVX | 32/32 | `vmsbc.vxm` |
| YES | `vmsbf.m` | OPMVV | 2/2 | `vmsbf.m` |
| YES | `vmseq.vi` | OPIVI | 64/64 | `vmseq.vv` |
| YES | `vmseq.vv` | OPIVV | 64/64 | `vmseq.vv` |
| YES | `vmseq.vx` | OPIVX | 64/64 | `vmseq.vv` |
| YES | `vmsgt.vi` | OPIVI | 64/64 | `vmsgt.vx` |
| YES | `vmsgt.vx` | OPIVX | 64/64 | `vmsgt.vx` |
| YES | `vmsgtu.vi` | OPIVI | 64/64 | `vmsgtu.vx` |
| YES | `vmsgtu.vx` | OPIVX | 64/64 | `vmsgtu.vx` |
| YES | `vmsif.m` | OPMVV | 2/2 | `vmsif.m` |
| YES | `vmsle.vi` | OPIVI | 64/64 | `vmsle.vv` |
| YES | `vmsle.vv` | OPIVV | 64/64 | `vmsle.vv` |
| YES | `vmsle.vx` | OPIVX | 64/64 | `vmsle.vv` |
| YES | `vmsleu.vi` | OPIVI | 64/64 | `vmsleu.vv` |
| YES | `vmsleu.vv` | OPIVV | 64/64 | `vmsleu.vv` |
| YES | `vmsleu.vx` | OPIVX | 64/64 | `vmsleu.vv` |
| YES | `vmslt.vv` | OPIVV | 64/64 | `vmslt.vv` |
| YES | `vmslt.vx` | OPIVX | 64/64 | `vmslt.vv` |
| YES | `vmsltu.vv` | OPIVV | 64/64 | `vmsltu.vv` |
| YES | `vmsltu.vx` | OPIVX | 64/64 | `vmsltu.vv` |
| YES | `vmsne.vi` | OPIVI | 64/64 | `vmsne.vv` |
| YES | `vmsne.vv` | OPIVV | 64/64 | `vmsne.vv` |
| YES | `vmsne.vx` | OPIVX | 64/64 | `vmsne.vv` |
| YES | `vmsof.m` | OPMVV | 2/2 | `vmsof.m` |
| YES | `vmul.vv` | OPMVV | 64/64 | `vmul.vv` |
| YES | `vmul.vx` | OPMVX | 64/64 | `vmul.vv` |
| YES | `vmulh.vv` | OPMVV | 64/64 | `vmulh.vv` |
| YES | `vmulh.vx` | OPMVX | 64/64 | `vmulh.vv` |
| YES | `vmulhsu.vv` | OPMVV | 64/64 | `vmulhsu.vv` |
| YES | `vmulhsu.vx` | OPMVX | 64/64 | `vmulhsu.vv` |
| YES | `vmulhu.vv` | OPMVV | 64/64 | `vmulhu.vv` |
| YES | `vmulhu.vx` | OPMVX | 64/64 | `vmulhu.vv` |
| YES | `vmv.s.x` | OPMVX | 32/32 | `vmv.s.x` |
| YES | `vmv.v.i` | OPIVI | 32/32 | `vmv.v.i` |
| YES | `vmv.v.v` | OPIVV | 32/32 | `vmv.v.v` |
| YES | `vmv.v.x` | OPIVX | 32/32 | `vmv.v.x` |
| YES | `vmv.x.s` | OPMVV | 1/1 | `vmv.x.s` |
| YES | `vmv1r.v` | OPIVI | 1/1 | `vmv1r.v` |
| YES | `vmv2r.v` | OPIVI | 1/1 | `vmv2r.v` |
| YES | `vmv4r.v` | OPIVI | 1/1 | `vmv4r.v` |
| YES | `vmv8r.v` | OPIVI | 1/1 | `vmv8r.v` |
| YES | `vmxnor.mm` | OPMVV | 32/32 | `vmxnor.mm` |
| YES | `vmxor.mm` | OPMVV | 32/32 | `vmxor.mm` |
| YES | `vnclip.wi` | OPIVI | 64/64 | `vnclip.wv` |
| YES | `vnclip.wv` | OPIVV | 64/64 | `vnclip.wv` |
| YES | `vnclip.wx` | OPIVX | 64/64 | `vnclip.wv` |
| YES | `vnclipu.wi` | OPIVI | 64/64 | `vnclipu.wv` |
| YES | `vnclipu.wv` | OPIVV | 64/64 | `vnclipu.wv` |
| YES | `vnclipu.wx` | OPIVX | 64/64 | `vnclipu.wv` |
| ALIAS | `vncvt.x.x.w` | OPIVX | 2/2 | `vnsrl.wv` |
| ALIAS | `vneg.v` | OPIVX | 2/2 | `vrsub.vx` |
| YES | `vnmsac.vv` | OPMVV | 64/64 | `vnmsac.vv` |
| YES | `vnmsac.vx` | OPMVX | 64/64 | `vnmsac.vv` |
| YES | `vnmsub.vv` | OPMVV | 64/64 | `vnmsub.vv` |
| YES | `vnmsub.vx` | OPMVX | 64/64 | `vnmsub.vv` |
| ALIAS | `vnot.v` | OPIVI | 2/2 | `vxor.vv` |
| YES | `vnsra.wi` | OPIVI | 64/64 | `vnsra.wv` |
| YES | `vnsra.wv` | OPIVV | 64/64 | `vnsra.wv` |
| YES | `vnsra.wx` | OPIVX | 64/64 | `vnsra.wv` |
| YES | `vnsrl.wi` | OPIVI | 64/64 | `vnsrl.wv` |
| YES | `vnsrl.wv` | OPIVV | 64/64 | `vnsrl.wv` |
| YES | `vnsrl.wx` | OPIVX | 62/62 | `vnsrl.wv` |
| YES | `vor.vi` | OPIVI | 64/64 | `vor.vv` |
| YES | `vor.vv` | OPIVV | 64/64 | `vor.vv` |
| YES | `vor.vx` | OPIVX | 64/64 | `vor.vv` |
| YES | `vredand.vs` | OPMVV | 64/64 | `vredand.vs` |
| YES | `vredmax.vs` | OPMVV | 64/64 | `vredmax.vs` |
| YES | `vredmaxu.vs` | OPMVV | 64/64 | `vredmaxu.vs` |
| YES | `vredmin.vs` | OPMVV | 64/64 | `vredmin.vs` |
| YES | `vredminu.vs` | OPMVV | 64/64 | `vredminu.vs` |
| YES | `vredor.vs` | OPMVV | 64/64 | `vredor.vs` |
| YES | `vredsum.vs` | OPMVV | 64/64 | `vredsum.vs` |
| YES | `vredxor.vs` | OPMVV | 64/64 | `vredxor.vs` |
| YES | `vrem.vv` | OPMVV | 64/64 | `vrem.vv` |
| YES | `vrem.vx` | OPMVX | 64/64 | `vrem.vv` |
| YES | `vremu.vv` | OPMVV | 64/64 | `vremu.vv` |
| YES | `vremu.vx` | OPMVX | 64/64 | `vremu.vv` |
| YES | `vrev8.v` | OPMVV | 2/2 | `vrev8.v` |
| YES | `vrgather.vi` | OPIVI | 64/64 | `vrgather.vi` |
| YES | `vrgather.vv` | OPIVV | 64/64 | `vrgather.vv` |
| YES | `vrgather.vx` | OPIVX | 64/64 | `vrgather.vx` |
| YES | `vrgatherei16.vv` | OPIVV | 64/64 | `vrgatherei16.vv` |
| YES | `vrol.vv` | OPIVV | 64/64 | `vrol.vv` |
| YES | `vrol.vx` | OPIVX | 64/64 | `vrol.vv` |
| YES | `vror.vi` | OPIVI | 128/128 | `vror.vv` |
| YES | `vror.vv` | OPIVV | 64/64 | `vror.vv` |
| YES | `vror.vx` | OPIVX | 64/64 | `vror.vv` |
| YES | `vrsub.vi` | OPIVI | 64/64 | `vrsub.vx` |
| YES | `vrsub.vx` | OPIVX | 62/62 | `vrsub.vx` |
| YES | `vsadd.vi` | OPIVI | 64/64 | `vsadd.vv` |
| YES | `vsadd.vv` | OPIVV | 64/64 | `vsadd.vv` |
| YES | `vsadd.vx` | OPIVX | 64/64 | `vsadd.vv` |
| YES | `vsaddu.vi` | OPIVI | 64/64 | `vsaddu.vv` |
| YES | `vsaddu.vv` | OPIVV | 64/64 | `vsaddu.vv` |
| YES | `vsaddu.vx` | OPIVX | 64/64 | `vsaddu.vv` |
| YES | `vsbc.vvm` | OPIVV | 32/32 | `vsbc.vvm` |
| YES | `vsbc.vxm` | OPIVX | 32/32 | `vsbc.vxm` |
| YES | `vsext.vf2` | OPMVV | 2/2 | `vsext.vf2` |
| YES | `vsext.vf4` | OPMVV | 2/2 | `vsext.vf4` |
| YES | `vsext.vf8` | OPMVV | 2/2 | `vsext.vf8` |
| YES | `vslide1down.vx` | OPMVX | 64/64 | `vslide1down.vx` |
| YES | `vslide1up.vx` | OPMVX | 64/64 | `vslide1up.vx` |
| YES | `vslidedown.vi` | OPIVI | 64/64 | `vslidedown.vi` |
| YES | `vslidedown.vx` | OPIVX | 64/64 | `vslidedown.vx` |
| YES | `vslideup.vi` | OPIVI | 64/64 | `vslideup.vi` |
| YES | `vslideup.vx` | OPIVX | 64/64 | `vslideup.vx` |
| YES | `vsll.vi` | OPIVI | 64/64 | `vsll.vv` |
| YES | `vsll.vv` | OPIVV | 64/64 | `vsll.vv` |
| YES | `vsll.vx` | OPIVX | 64/64 | `vsll.vv` |
| YES | `vsmul.vv` | OPIVV | 64/64 | `vsmul.vv` |
| YES | `vsmul.vx` | OPIVX | 64/64 | `vsmul.vv` |
| YES | `vsra.vi` | OPIVI | 64/64 | `vsra.vv` |
| YES | `vsra.vv` | OPIVV | 64/64 | `vsra.vv` |
| YES | `vsra.vx` | OPIVX | 64/64 | `vsra.vv` |
| YES | `vsrl.vi` | OPIVI | 64/64 | `vsrl.vv` |
| YES | `vsrl.vv` | OPIVV | 64/64 | `vsrl.vv` |
| YES | `vsrl.vx` | OPIVX | 64/64 | `vsrl.vv` |
| YES | `vssra.vi` | OPIVI | 64/64 | `vssra.vv` |
| YES | `vssra.vv` | OPIVV | 64/64 | `vssra.vv` |
| YES | `vssra.vx` | OPIVX | 64/64 | `vssra.vv` |
| YES | `vssrl.vi` | OPIVI | 64/64 | `vssrl.vv` |
| YES | `vssrl.vv` | OPIVV | 64/64 | `vssrl.vv` |
| YES | `vssrl.vx` | OPIVX | 64/64 | `vssrl.vv` |
| YES | `vssub.vv` | OPIVV | 64/64 | `vssub.vv` |
| YES | `vssub.vx` | OPIVX | 64/64 | `vssub.vv` |
| YES | `vssubu.vv` | OPIVV | 64/64 | `vssubu.vv` |
| YES | `vssubu.vx` | OPIVX | 64/64 | `vssubu.vv` |
| YES | `vsub.vv` | OPIVV | 64/64 | `vsub.vv` |
| YES | `vsub.vx` | OPIVX | 64/64 | `vsub.vv` |
| YES | `vwadd.vv` | OPMVV | 64/64 | `vwadd.vv` |
| YES | `vwadd.vx` | OPMVX | 62/62 | `vwadd.vv` |
| YES | `vwadd.wv` | OPMVV | 64/64 | `vwadd.wv` |
| YES | `vwadd.wx` | OPMVX | 64/64 | `vwadd.wv` |
| YES | `vwaddu.vv` | OPMVV | 64/64 | `vwaddu.vv` |
| YES | `vwaddu.vx` | OPMVX | 62/62 | `vwaddu.vv` |
| YES | `vwaddu.wv` | OPMVV | 64/64 | `vwaddu.wv` |
| YES | `vwaddu.wx` | OPMVX | 64/64 | `vwaddu.wv` |
| ALIAS | `vwcvt.x.x.v` | OPMVX | 2/2 | `vwadd.vv` |
| ALIAS | `vwcvtu.x.x.v` | OPMVX | 2/2 | `vwaddu.vv` |
| YES | `vwmacc.vv` | OPMVV | 64/64 | `vwmacc.vv` |
| YES | `vwmacc.vx` | OPMVX | 64/64 | `vwmacc.vv` |
| YES | `vwmaccsu.vv` | OPMVV | 64/64 | `vwmaccsu.vv` |
| YES | `vwmaccsu.vx` | OPMVX | 64/64 | `vwmaccsu.vv` |
| YES | `vwmaccu.vv` | OPMVV | 64/64 | `vwmaccu.vv` |
| YES | `vwmaccu.vx` | OPMVX | 64/64 | `vwmaccu.vv` |
| YES | `vwmaccus.vx` | OPMVX | 64/64 | `vwmaccus.vx` |
| YES | `vwmul.vv` | OPMVV | 64/64 | `vwmul.vv` |
| YES | `vwmul.vx` | OPMVX | 64/64 | `vwmul.vv` |
| YES | `vwmulsu.vv` | OPMVV | 64/64 | `vwmulsu.vv` |
| YES | `vwmulsu.vx` | OPMVX | 64/64 | `vwmulsu.vv` |
| YES | `vwmulu.vv` | OPMVV | 64/64 | `vwmulu.vv` |
| YES | `vwmulu.vx` | OPMVX | 64/64 | `vwmulu.vv` |
| YES | `vwredsum.vs` | OPIVV | 64/64 | `vwredsum.vs` |
| YES | `vwredsumu.vs` | OPIVV | 64/64 | `vwredsumu.vs` |
| YES | `vwsll.vi` | OPIVI | 64/64 | `vwsll.vv` |
| YES | `vwsll.vv` | OPIVV | 64/64 | `vwsll.vv` |
| YES | `vwsll.vx` | OPIVX | 64/64 | `vwsll.vv` |
| YES | `vwsub.vv` | OPMVV | 64/64 | `vwsub.vv` |
| YES | `vwsub.vx` | OPMVX | 64/64 | `vwsub.vv` |
| YES | `vwsub.wv` | OPMVV | 64/64 | `vwsub.wv` |
| YES | `vwsub.wx` | OPMVX | 64/64 | `vwsub.wv` |
| YES | `vwsubu.vv` | OPMVV | 64/64 | `vwsubu.vv` |
| YES | `vwsubu.vx` | OPMVX | 64/64 | `vwsubu.vv` |
| YES | `vwsubu.wv` | OPMVV | 64/64 | `vwsubu.wv` |
| YES | `vwsubu.wx` | OPMVX | 64/64 | `vwsubu.wv` |
| YES | `vxor.vi` | OPIVI | 62/62 | `vxor.vv` |
| YES | `vxor.vv` | OPIVV | 64/64 | `vxor.vv` |
| YES | `vxor.vx` | OPIVX | 64/64 | `vxor.vv` |
| YES | `vzext.vf2` | OPMVV | 2/2 | `vzext.vf2` |
| YES | `vzext.vf4` | OPMVV | 2/2 | `vzext.vf4` |
| YES | `vzext.vf8` | OPMVV | 2/2 | `vzext.vf8` |

## Integer vector load/store instructions

All legal vector load/store encodings are executed by the vector LSU.

| status | mnemonic | unique encodings |
|---|---|---:|
| YES | `vl1r.v` | 1 |
| YES | `vl1re16.v` | 1 |
| YES | `vl1re32.v` | 1 |
| YES | `vl1re64.v` | 1 |
| YES | `vl2r.v` | 1 |
| YES | `vl2re16.v` | 1 |
| YES | `vl2re32.v` | 1 |
| YES | `vl2re64.v` | 1 |
| YES | `vl4r.v` | 1 |
| YES | `vl4re16.v` | 1 |
| YES | `vl4re32.v` | 1 |
| YES | `vl4re64.v` | 1 |
| YES | `vl8r.v` | 1 |
| YES | `vl8re16.v` | 1 |
| YES | `vl8re32.v` | 1 |
| YES | `vl8re64.v` | 1 |
| YES | `vle16.v` | 2 |
| YES | `vle16ff.v` | 2 |
| YES | `vle32.v` | 2 |
| YES | `vle32ff.v` | 2 |
| YES | `vle64.v` | 2 |
| YES | `vle64ff.v` | 2 |
| YES | `vle8.v` | 2 |
| YES | `vle8ff.v` | 2 |
| YES | `vlm.v` | 1 |
| YES | `vloxei16.v` | 64 |
| YES | `vloxei32.v` | 64 |
| YES | `vloxei64.v` | 64 |
| YES | `vloxei8.v` | 64 |
| YES | `vloxseg2ei16.v` | 64 |
| YES | `vloxseg2ei32.v` | 64 |
| YES | `vloxseg2ei64.v` | 64 |
| YES | `vloxseg2ei8.v` | 64 |
| YES | `vloxseg3ei16.v` | 64 |
| YES | `vloxseg3ei32.v` | 64 |
| YES | `vloxseg3ei64.v` | 64 |
| YES | `vloxseg3ei8.v` | 64 |
| YES | `vloxseg4ei16.v` | 64 |
| YES | `vloxseg4ei32.v` | 64 |
| YES | `vloxseg4ei64.v` | 64 |
| YES | `vloxseg4ei8.v` | 64 |
| YES | `vloxseg5ei16.v` | 64 |
| YES | `vloxseg5ei32.v` | 64 |
| YES | `vloxseg5ei64.v` | 64 |
| YES | `vloxseg5ei8.v` | 64 |
| YES | `vloxseg6ei16.v` | 64 |
| YES | `vloxseg6ei32.v` | 64 |
| YES | `vloxseg6ei64.v` | 64 |
| YES | `vloxseg6ei8.v` | 64 |
| YES | `vloxseg7ei16.v` | 64 |
| YES | `vloxseg7ei32.v` | 64 |
| YES | `vloxseg7ei64.v` | 64 |
| YES | `vloxseg7ei8.v` | 64 |
| YES | `vloxseg8ei16.v` | 64 |
| YES | `vloxseg8ei32.v` | 64 |
| YES | `vloxseg8ei64.v` | 64 |
| YES | `vloxseg8ei8.v` | 64 |
| YES | `vlse16.v` | 64 |
| YES | `vlse32.v` | 64 |
| YES | `vlse64.v` | 64 |
| YES | `vlse8.v` | 64 |
| YES | `vlseg2e16.v` | 2 |
| YES | `vlseg2e16ff.v` | 2 |
| YES | `vlseg2e32.v` | 2 |
| YES | `vlseg2e32ff.v` | 2 |
| YES | `vlseg2e64.v` | 2 |
| YES | `vlseg2e64ff.v` | 2 |
| YES | `vlseg2e8.v` | 2 |
| YES | `vlseg2e8ff.v` | 2 |
| YES | `vlseg3e16.v` | 2 |
| YES | `vlseg3e16ff.v` | 2 |
| YES | `vlseg3e32.v` | 2 |
| YES | `vlseg3e32ff.v` | 2 |
| YES | `vlseg3e64.v` | 2 |
| YES | `vlseg3e64ff.v` | 2 |
| YES | `vlseg3e8.v` | 2 |
| YES | `vlseg3e8ff.v` | 2 |
| YES | `vlseg4e16.v` | 2 |
| YES | `vlseg4e16ff.v` | 2 |
| YES | `vlseg4e32.v` | 2 |
| YES | `vlseg4e32ff.v` | 2 |
| YES | `vlseg4e64.v` | 2 |
| YES | `vlseg4e64ff.v` | 2 |
| YES | `vlseg4e8.v` | 2 |
| YES | `vlseg4e8ff.v` | 2 |
| YES | `vlseg5e16.v` | 2 |
| YES | `vlseg5e16ff.v` | 2 |
| YES | `vlseg5e32.v` | 2 |
| YES | `vlseg5e32ff.v` | 2 |
| YES | `vlseg5e64.v` | 2 |
| YES | `vlseg5e64ff.v` | 2 |
| YES | `vlseg5e8.v` | 2 |
| YES | `vlseg5e8ff.v` | 2 |
| YES | `vlseg6e16.v` | 2 |
| YES | `vlseg6e16ff.v` | 2 |
| YES | `vlseg6e32.v` | 2 |
| YES | `vlseg6e32ff.v` | 2 |
| YES | `vlseg6e64.v` | 2 |
| YES | `vlseg6e64ff.v` | 2 |
| YES | `vlseg6e8.v` | 2 |
| YES | `vlseg6e8ff.v` | 2 |
| YES | `vlseg7e16.v` | 2 |
| YES | `vlseg7e16ff.v` | 2 |
| YES | `vlseg7e32.v` | 2 |
| YES | `vlseg7e32ff.v` | 2 |
| YES | `vlseg7e64.v` | 2 |
| YES | `vlseg7e64ff.v` | 2 |
| YES | `vlseg7e8.v` | 2 |
| YES | `vlseg7e8ff.v` | 2 |
| YES | `vlseg8e16.v` | 2 |
| YES | `vlseg8e16ff.v` | 2 |
| YES | `vlseg8e32.v` | 2 |
| YES | `vlseg8e32ff.v` | 2 |
| YES | `vlseg8e64.v` | 2 |
| YES | `vlseg8e64ff.v` | 2 |
| YES | `vlseg8e8.v` | 2 |
| YES | `vlseg8e8ff.v` | 2 |
| YES | `vlsseg2e16.v` | 64 |
| YES | `vlsseg2e32.v` | 64 |
| YES | `vlsseg2e64.v` | 64 |
| YES | `vlsseg2e8.v` | 64 |
| YES | `vlsseg3e16.v` | 64 |
| YES | `vlsseg3e32.v` | 64 |
| YES | `vlsseg3e64.v` | 64 |
| YES | `vlsseg3e8.v` | 64 |
| YES | `vlsseg4e16.v` | 64 |
| YES | `vlsseg4e32.v` | 64 |
| YES | `vlsseg4e64.v` | 64 |
| YES | `vlsseg4e8.v` | 64 |
| YES | `vlsseg5e16.v` | 64 |
| YES | `vlsseg5e32.v` | 64 |
| YES | `vlsseg5e64.v` | 64 |
| YES | `vlsseg5e8.v` | 64 |
| YES | `vlsseg6e16.v` | 64 |
| YES | `vlsseg6e32.v` | 64 |
| YES | `vlsseg6e64.v` | 64 |
| YES | `vlsseg6e8.v` | 64 |
| YES | `vlsseg7e16.v` | 64 |
| YES | `vlsseg7e32.v` | 64 |
| YES | `vlsseg7e64.v` | 64 |
| YES | `vlsseg7e8.v` | 64 |
| YES | `vlsseg8e16.v` | 64 |
| YES | `vlsseg8e32.v` | 64 |
| YES | `vlsseg8e64.v` | 64 |
| YES | `vlsseg8e8.v` | 64 |
| YES | `vluxei16.v` | 64 |
| YES | `vluxei32.v` | 64 |
| YES | `vluxei64.v` | 64 |
| YES | `vluxei8.v` | 64 |
| YES | `vluxseg2ei16.v` | 64 |
| YES | `vluxseg2ei32.v` | 64 |
| YES | `vluxseg2ei64.v` | 64 |
| YES | `vluxseg2ei8.v` | 64 |
| YES | `vluxseg3ei16.v` | 64 |
| YES | `vluxseg3ei32.v` | 64 |
| YES | `vluxseg3ei64.v` | 64 |
| YES | `vluxseg3ei8.v` | 64 |
| YES | `vluxseg4ei16.v` | 64 |
| YES | `vluxseg4ei32.v` | 64 |
| YES | `vluxseg4ei64.v` | 64 |
| YES | `vluxseg4ei8.v` | 64 |
| YES | `vluxseg5ei16.v` | 64 |
| YES | `vluxseg5ei32.v` | 64 |
| YES | `vluxseg5ei64.v` | 64 |
| YES | `vluxseg5ei8.v` | 64 |
| YES | `vluxseg6ei16.v` | 64 |
| YES | `vluxseg6ei32.v` | 64 |
| YES | `vluxseg6ei64.v` | 64 |
| YES | `vluxseg6ei8.v` | 64 |
| YES | `vluxseg7ei16.v` | 64 |
| YES | `vluxseg7ei32.v` | 64 |
| YES | `vluxseg7ei64.v` | 64 |
| YES | `vluxseg7ei8.v` | 64 |
| YES | `vluxseg8ei16.v` | 64 |
| YES | `vluxseg8ei32.v` | 64 |
| YES | `vluxseg8ei64.v` | 64 |
| YES | `vluxseg8ei8.v` | 64 |
| YES | `vs1r.v` | 1 |
| YES | `vs2r.v` | 1 |
| YES | `vs4r.v` | 1 |
| YES | `vs8r.v` | 1 |
| YES | `vse16.v` | 2 |
| YES | `vse32.v` | 2 |
| YES | `vse64.v` | 2 |
| YES | `vse8.v` | 2 |
| YES | `vsm.v` | 1 |
| YES | `vsoxei16.v` | 64 |
| YES | `vsoxei32.v` | 64 |
| YES | `vsoxei64.v` | 64 |
| YES | `vsoxei8.v` | 64 |
| YES | `vsoxseg2ei16.v` | 64 |
| YES | `vsoxseg2ei32.v` | 64 |
| YES | `vsoxseg2ei64.v` | 64 |
| YES | `vsoxseg2ei8.v` | 64 |
| YES | `vsoxseg3ei16.v` | 64 |
| YES | `vsoxseg3ei32.v` | 64 |
| YES | `vsoxseg3ei64.v` | 64 |
| YES | `vsoxseg3ei8.v` | 64 |
| YES | `vsoxseg4ei16.v` | 64 |
| YES | `vsoxseg4ei32.v` | 64 |
| YES | `vsoxseg4ei64.v` | 64 |
| YES | `vsoxseg4ei8.v` | 64 |
| YES | `vsoxseg5ei16.v` | 64 |
| YES | `vsoxseg5ei32.v` | 64 |
| YES | `vsoxseg5ei64.v` | 64 |
| YES | `vsoxseg5ei8.v` | 64 |
| YES | `vsoxseg6ei16.v` | 64 |
| YES | `vsoxseg6ei32.v` | 64 |
| YES | `vsoxseg6ei64.v` | 64 |
| YES | `vsoxseg6ei8.v` | 64 |
| YES | `vsoxseg7ei16.v` | 64 |
| YES | `vsoxseg7ei32.v` | 64 |
| YES | `vsoxseg7ei64.v` | 64 |
| YES | `vsoxseg7ei8.v` | 64 |
| YES | `vsoxseg8ei16.v` | 64 |
| YES | `vsoxseg8ei32.v` | 64 |
| YES | `vsoxseg8ei64.v` | 64 |
| YES | `vsoxseg8ei8.v` | 64 |
| YES | `vsse16.v` | 64 |
| YES | `vsse32.v` | 64 |
| YES | `vsse64.v` | 64 |
| YES | `vsse8.v` | 64 |
| YES | `vsseg2e16.v` | 2 |
| YES | `vsseg2e32.v` | 2 |
| YES | `vsseg2e64.v` | 2 |
| YES | `vsseg2e8.v` | 2 |
| YES | `vsseg3e16.v` | 2 |
| YES | `vsseg3e32.v` | 2 |
| YES | `vsseg3e64.v` | 2 |
| YES | `vsseg3e8.v` | 2 |
| YES | `vsseg4e16.v` | 2 |
| YES | `vsseg4e32.v` | 2 |
| YES | `vsseg4e64.v` | 2 |
| YES | `vsseg4e8.v` | 2 |
| YES | `vsseg5e16.v` | 2 |
| YES | `vsseg5e32.v` | 2 |
| YES | `vsseg5e64.v` | 2 |
| YES | `vsseg5e8.v` | 2 |
| YES | `vsseg6e16.v` | 2 |
| YES | `vsseg6e32.v` | 2 |
| YES | `vsseg6e64.v` | 2 |
| YES | `vsseg6e8.v` | 2 |
| YES | `vsseg7e16.v` | 2 |
| YES | `vsseg7e32.v` | 2 |
| YES | `vsseg7e64.v` | 2 |
| YES | `vsseg7e8.v` | 2 |
| YES | `vsseg8e16.v` | 2 |
| YES | `vsseg8e32.v` | 2 |
| YES | `vsseg8e64.v` | 2 |
| YES | `vsseg8e8.v` | 2 |
| YES | `vssseg2e16.v` | 64 |
| YES | `vssseg2e32.v` | 64 |
| YES | `vssseg2e64.v` | 64 |
| YES | `vssseg2e8.v` | 64 |
| YES | `vssseg3e16.v` | 64 |
| YES | `vssseg3e32.v` | 64 |
| YES | `vssseg3e64.v` | 64 |
| YES | `vssseg3e8.v` | 64 |
| YES | `vssseg4e16.v` | 64 |
| YES | `vssseg4e32.v` | 64 |
| YES | `vssseg4e64.v` | 64 |
| YES | `vssseg4e8.v` | 64 |
| YES | `vssseg5e16.v` | 64 |
| YES | `vssseg5e32.v` | 64 |
| YES | `vssseg5e64.v` | 64 |
| YES | `vssseg5e8.v` | 64 |
| YES | `vssseg6e16.v` | 64 |
| YES | `vssseg6e32.v` | 64 |
| YES | `vssseg6e64.v` | 64 |
| YES | `vssseg6e8.v` | 64 |
| YES | `vssseg7e16.v` | 64 |
| YES | `vssseg7e32.v` | 64 |
| YES | `vssseg7e64.v` | 64 |
| YES | `vssseg7e8.v` | 64 |
| YES | `vssseg8e16.v` | 64 |
| YES | `vssseg8e32.v` | 64 |
| YES | `vssseg8e64.v` | 64 |
| YES | `vssseg8e8.v` | 64 |
| YES | `vsuxei16.v` | 64 |
| YES | `vsuxei32.v` | 64 |
| YES | `vsuxei64.v` | 64 |
| YES | `vsuxei8.v` | 64 |
| YES | `vsuxseg2ei16.v` | 64 |
| YES | `vsuxseg2ei32.v` | 64 |
| YES | `vsuxseg2ei64.v` | 64 |
| YES | `vsuxseg2ei8.v` | 64 |
| YES | `vsuxseg3ei16.v` | 64 |
| YES | `vsuxseg3ei32.v` | 64 |
| YES | `vsuxseg3ei64.v` | 64 |
| YES | `vsuxseg3ei8.v` | 64 |
| YES | `vsuxseg4ei16.v` | 64 |
| YES | `vsuxseg4ei32.v` | 64 |
| YES | `vsuxseg4ei64.v` | 64 |
| YES | `vsuxseg4ei8.v` | 64 |
| YES | `vsuxseg5ei16.v` | 64 |
| YES | `vsuxseg5ei32.v` | 64 |
| YES | `vsuxseg5ei64.v` | 64 |
| YES | `vsuxseg5ei8.v` | 64 |
| YES | `vsuxseg6ei16.v` | 64 |
| YES | `vsuxseg6ei32.v` | 64 |
| YES | `vsuxseg6ei64.v` | 64 |
| YES | `vsuxseg6ei8.v` | 64 |
| YES | `vsuxseg7ei16.v` | 64 |
| YES | `vsuxseg7ei32.v` | 64 |
| YES | `vsuxseg7ei64.v` | 64 |
| YES | `vsuxseg7ei8.v` | 64 |
| YES | `vsuxseg8ei16.v` | 64 |
| YES | `vsuxseg8ei32.v` | 64 |
| YES | `vsuxseg8ei64.v` | 64 |
| YES | `vsuxseg8ei8.v` | 64 |

## vset configuration instructions

| status | mnemonic |
|---|---|
| YES | `vsetvli` |
| YES | `vsetvl` |
| YES | `vsetivli` |

## Floating-point arithmetic instructions

| status | mnemonic | forms | keys | covered by |
|---|---|---|---:|---|
| ALIAS | `vfabs.v` | OPFVV | 2/2 | `vfsgnjx.vv` |
| YES | `vfadd.vf` | OPFVF | 64/64 | `vfadd.vv` |
| YES | `vfadd.vv` | OPFVV | 64/64 | `vfadd.vv` |
| YES | `vfclass.v` | OPFVV | 2/2 | `vfclass.v` |
| YES | `vfcvt.f.x.v` | OPFVV | 2/2 | `vfcvt.f.x.v` |
| YES | `vfcvt.f.xu.v` | OPFVV | 2/2 | `vfcvt.f.xu.v` |
| YES | `vfcvt.rtz.x.f.v` | OPFVV | 2/2 | `vfcvt.rtz.x.f.v` |
| YES | `vfcvt.rtz.xu.f.v` | OPFVV | 2/2 | `vfcvt.rtz.xu.f.v` |
| YES | `vfcvt.x.f.v` | OPFVV | 2/2 | `vfcvt.x.f.v` |
| YES | `vfcvt.xu.f.v` | OPFVV | 2/2 | `vfcvt.xu.f.v` |
| YES | `vfdiv.vf` | OPFVF | 64/64 | `vfdiv.vv` |
| YES | `vfdiv.vv` | OPFVV | 64/64 | `vfdiv.vv` |
| YES | `vfmacc.vf` | OPFVF | 64/64 | `vfmacc.vv` |
| YES | `vfmacc.vv` | OPFVV | 64/64 | `vfmacc.vv` |
| YES | `vfmadd.vf` | OPFVF | 64/64 | `vfmadd.vv` |
| YES | `vfmadd.vv` | OPFVV | 64/64 | `vfmadd.vv` |
| YES | `vfmax.vf` | OPFVF | 64/64 | `vfmax.vv` |
| YES | `vfmax.vv` | OPFVV | 64/64 | `vfmax.vv` |
| YES | `vfmerge.vfm` | OPFVF | 32/32 | `vfmerge.vfm` |
| YES | `vfmin.vf` | OPFVF | 64/64 | `vfmin.vv` |
| YES | `vfmin.vv` | OPFVV | 64/64 | `vfmin.vv` |
| YES | `vfmsac.vf` | OPFVF | 64/64 | `vfmsac.vv` |
| YES | `vfmsac.vv` | OPFVV | 64/64 | `vfmsac.vv` |
| YES | `vfmsub.vf` | OPFVF | 64/64 | `vfmsub.vv` |
| YES | `vfmsub.vv` | OPFVV | 64/64 | `vfmsub.vv` |
| YES | `vfmul.vf` | OPFVF | 64/64 | `vfmul.vv` |
| YES | `vfmul.vv` | OPFVV | 64/64 | `vfmul.vv` |
| YES | `vfmv.f.s` | OPFVV | 1/1 | `vfmv.f.s` |
| YES | `vfmv.s.f` | OPFVF | 32/32 | `vfmv.s.f` |
| YES | `vfmv.v.f` | OPFVF | 32/32 | `vfmv.v.f` |
| YES | `vfncvt.f.f.w` | OPFVV | 2/2 | `vfncvt.f.f.w` |
| YES | `vfncvt.f.x.w` | OPFVV | 2/2 | `vfncvt.f.x.w` |
| YES | `vfncvt.f.xu.w` | OPFVV | 2/2 | `vfncvt.f.xu.w` |
| YES | `vfncvt.rod.f.f.w` | OPFVV | 2/2 | `vfncvt.rod.f.f.w` |
| YES | `vfncvt.rtz.x.f.w` | OPFVV | 2/2 | `vfncvt.rtz.x.f.w` |
| YES | `vfncvt.rtz.xu.f.w` | OPFVV | 2/2 | `vfncvt.rtz.xu.f.w` |
| YES | `vfncvt.x.f.w` | OPFVV | 2/2 | `vfncvt.x.f.w` |
| YES | `vfncvt.xu.f.w` | OPFVV | 2/2 | `vfncvt.xu.f.w` |
| ALIAS | `vfneg.v` | OPFVV | 2/2 | `vfsgnjn.vv` |
| YES | `vfnmacc.vf` | OPFVF | 64/64 | `vfnmacc.vv` |
| YES | `vfnmacc.vv` | OPFVV | 64/64 | `vfnmacc.vv` |
| YES | `vfnmadd.vf` | OPFVF | 64/64 | `vfnmadd.vv` |
| YES | `vfnmadd.vv` | OPFVV | 64/64 | `vfnmadd.vv` |
| YES | `vfnmsac.vf` | OPFVF | 64/64 | `vfnmsac.vv` |
| YES | `vfnmsac.vv` | OPFVV | 64/64 | `vfnmsac.vv` |
| YES | `vfnmsub.vf` | OPFVF | 64/64 | `vfnmsub.vv` |
| YES | `vfnmsub.vv` | OPFVV | 64/64 | `vfnmsub.vv` |
| YES | `vfrdiv.vf` | OPFVF | 64/64 | `vfrdiv.vf` |
| YES | `vfrec7.v` | OPFVV | 2/2 | `vfrec7.v` |
| YES | `vfredmax.vs` | OPFVV | 64/64 | `vfredmax.vs` |
| YES | `vfredmin.vs` | OPFVV | 64/64 | `vfredmin.vs` |
| YES | `vfredosum.vs` | OPFVV | 64/64 | `vfredosum.vs` |
| YES | `vfredusum.vs` | OPFVV | 64/64 | `vfredusum.vs` |
| YES | `vfrsqrt7.v` | OPFVV | 2/2 | `vfrsqrt7.v` |
| YES | `vfrsub.vf` | OPFVF | 64/64 | `vfrsub.vf` |
| YES | `vfsgnj.vf` | OPFVF | 64/64 | `vfsgnj.vv` |
| YES | `vfsgnj.vv` | OPFVV | 64/64 | `vfsgnj.vv` |
| YES | `vfsgnjn.vf` | OPFVF | 64/64 | `vfsgnjn.vv` |
| YES | `vfsgnjn.vv` | OPFVV | 62/62 | `vfsgnjn.vv` |
| YES | `vfsgnjx.vf` | OPFVF | 64/64 | `vfsgnjx.vv` |
| YES | `vfsgnjx.vv` | OPFVV | 62/62 | `vfsgnjx.vv` |
| YES | `vfslide1down.vf` | OPFVF | 64/64 | `vfslide1down.vf` |
| YES | `vfslide1up.vf` | OPFVF | 64/64 | `vfslide1up.vf` |
| YES | `vfsqrt.v` | OPFVV | 2/2 | `vfsqrt.v` |
| YES | `vfsub.vf` | OPFVF | 64/64 | `vfsub.vv` |
| YES | `vfsub.vv` | OPFVV | 64/64 | `vfsub.vv` |
| YES | `vfwadd.vf` | OPFVF | 64/64 | `vfwadd.vv` |
| YES | `vfwadd.vv` | OPFVV | 64/64 | `vfwadd.vv` |
| YES | `vfwadd.wf` | OPFVF | 64/64 | `vfwadd.wv` |
| YES | `vfwadd.wv` | OPFVV | 64/64 | `vfwadd.wv` |
| YES | `vfwcvt.f.f.v` | OPFVV | 2/2 | `vfwcvt.f.f.v` |
| YES | `vfwcvt.f.x.v` | OPFVV | 2/2 | `vfwcvt.f.x.v` |
| YES | `vfwcvt.f.xu.v` | OPFVV | 2/2 | `vfwcvt.f.xu.v` |
| YES | `vfwcvt.rtz.x.f.v` | OPFVV | 2/2 | `vfwcvt.rtz.x.f.v` |
| YES | `vfwcvt.rtz.xu.f.v` | OPFVV | 2/2 | `vfwcvt.rtz.xu.f.v` |
| YES | `vfwcvt.x.f.v` | OPFVV | 2/2 | `vfwcvt.x.f.v` |
| YES | `vfwcvt.xu.f.v` | OPFVV | 2/2 | `vfwcvt.xu.f.v` |
| YES | `vfwmacc.vf` | OPFVF | 64/64 | `vfwmacc.vv` |
| YES | `vfwmacc.vv` | OPFVV | 64/64 | `vfwmacc.vv` |
| YES | `vfwmsac.vf` | OPFVF | 64/64 | `vfwmsac.vv` |
| YES | `vfwmsac.vv` | OPFVV | 64/64 | `vfwmsac.vv` |
| YES | `vfwmul.vf` | OPFVF | 64/64 | `vfwmul.vv` |
| YES | `vfwmul.vv` | OPFVV | 64/64 | `vfwmul.vv` |
| YES | `vfwnmacc.vf` | OPFVF | 64/64 | `vfwnmacc.vv` |
| YES | `vfwnmacc.vv` | OPFVV | 64/64 | `vfwnmacc.vv` |
| YES | `vfwnmsac.vf` | OPFVF | 64/64 | `vfwnmsac.vv` |
| YES | `vfwnmsac.vv` | OPFVV | 64/64 | `vfwnmsac.vv` |
| YES | `vfwredosum.vs` | OPFVV | 64/64 | `vfwredosum.vs` |
| YES | `vfwredusum.vs` | OPFVV | 64/64 | `vfwredusum.vs` |
| YES | `vfwsub.vf` | OPFVF | 64/64 | `vfwsub.vv` |
| YES | `vfwsub.vv` | OPFVV | 64/64 | `vfwsub.vv` |
| YES | `vfwsub.wf` | OPFVF | 64/64 | `vfwsub.wv` |
| YES | `vfwsub.wv` | OPFVV | 64/64 | `vfwsub.wv` |
| YES | `vmfeq.vf` | OPFVF | 64/64 | `vmfeq.vv` |
| YES | `vmfeq.vv` | OPFVV | 64/64 | `vmfeq.vv` |
| YES | `vmfge.vf` | OPFVF | 64/64 | `vmfge.vf` |
| YES | `vmfgt.vf` | OPFVF | 64/64 | `vmfgt.vf` |
| YES | `vmfle.vf` | OPFVF | 64/64 | `vmfle.vv` |
| YES | `vmfle.vv` | OPFVV | 64/64 | `vmfle.vv` |
| YES | `vmflt.vf` | OPFVF | 64/64 | `vmflt.vv` |
| YES | `vmflt.vv` | OPFVV | 64/64 | `vmflt.vv` |
| YES | `vmfne.vf` | OPFVF | 64/64 | `vmfne.vv` |
| YES | `vmfne.vv` | OPFVV | 64/64 | `vmfne.vv` |
