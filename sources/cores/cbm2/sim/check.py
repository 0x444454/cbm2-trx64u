#!/usr/bin/env python3
"""Local checks: no Vivado, no board, no proprietary machine ROMs.
Needs Python 3.11+, g++, GHDL (mcode), Icarus Verilog and Verilator.
GHDL lowers the actual VHDL for mixed-language simulation; only generated
Verilog names/case and its redundant alu_q self-alias are normalized here.
The board build reads the original VHDL, never these generated simulation files.
"""
import json, os, re, shutil, subprocess, tomllib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[3]
CORE=ROOT/'cores/cbm2'
OUT=ROOT/'build/cbm2/check'
OUT.mkdir(parents=True,exist_ok=True)
LOG=OUT/'checks.log'
def run(args,cwd=ROOT,env=None):
    p=subprocess.run([str(x) for x in args],cwd=cwd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=180)
    with LOG.open('a') as log:log.write('$ '+' '.join(str(x) for x in args)+'\n'+p.stdout+'\n')
    if p.returncode:
        print(p.stdout[-6000:]);raise SystemExit('FAILED: '+str(args[0]))
    return p.stdout
for name in ['ghdl','iverilog','vvp','verilator','g++']:
    if not shutil.which(name):raise SystemExit('Missing '+name+'; install the simulation prerequisites')
LOG.write_text('CBM-II source checks\n')
desc=tomllib.loads((CORE/'app/desc.toml').read_text())
settings=[v['key'] for v in desc['core_setting']]
assert settings[settings.index('CPU speed')+1:settings.index('CPU speed')+3]==['GFX Engine','$C000-$CFFF RAM']
assert desc['video']['bpp']==4
files=tomllib.loads((CORE/'core.toml').read_text())['rtl']
gw=OUT/'ghdl';gw.mkdir(exist_ok=True)
opts=['--std=93c','-fsynopsys','-fexplicit','-frelaxed-rules']
for f in files:
    if f.endswith('.vhd'):run(['ghdl','-a',*opts,CORE/f],cwd=gw)
converted=[]
for ent in ['cpu_6509','cbm2_keyboard','mc6845','video_vicii_656x','fpga64_rgbcolor','video_sync_vic']:
    s=run(['ghdl','--synth',*opts,'--out=verilog',ent],cwd=gw)
    # GHDL warnings can share stdout in some distributions: keep from the module.
    s=s[s.index('module '):]
    for word in ['do','break']:s=re.sub(r'\b'+word+r'\b','v_'+word,s)
    s=s.replace('  assign alu_q = alu_q; // (signal)','')
    seen=False;lines=[]
    for line in s.splitlines():
        if line=='  wire [7:0] alu_q;':
            if seen:continue
            seen=True
        lines.append(line)
    path=OUT/(ent+'.v');path.write_text('\n'.join(lines)+'\n');converted.append(str(path))
# VHDL ports are case insensitive; lowered Verilog ports are case sensitive.
s=(CORE/'rtl/upstream/cbm2_main.sv').read_text()
for ent,inst in [('cpu_6509','cpu'),('video_vicii_656x','vicII'),('fpga64_rgbcolor','vic_colors'),('mc6845','crtc'),('cbm2_keyboard','keyboard')]:
    v=(OUT/(ent+'.v')).read_text();decl=v[v.index('module '+ent):];decl=decl[:decl.index(');')]
    ports={x.lower():x for x in re.findall(r'(?:input|output)\s+(?:\[[^\]]+\]\s+)?(\w+)',decl)}
    m=re.search(r'\b'+inst+r'\s*\(',s);start=m.start();end=s.index(');',start)+2
    b=re.sub(r'\.(\w+)\(',lambda m:'.'+ports.get(m[1].lower(),ports.get('v_'+m[1].lower(),m[1]))+'(',s[start:end])
    s=s[:start]+b+s[end:]
# The simulator specializes the unused P500 VIC; board RTL retains its generics.
s=re.sub(r'video_vicii_656x\s*#\(.*?\) vicII','video_vicii_656x vicII',s,flags=re.S)
(OUT/'main_sim.sv').write_text(s)
s=(CORE/'rtl/ieee_drive/ieeedrv_logic.sv').read_text()
for match in reversed(list(re.finditer(r'T65\s+\w+\s*\(',s))):
    start=match.start();end=s.index(');',start)+2
    b=s[start:end].replace('T65 ','t65 ')
    b=re.sub(r'\.(\w+)\(',lambda m:'.'+('v_do' if m[1]=='DO' else m[1].lower())+'(',b)
    for key in ['rdy','abort_n','nmi_n']:
        if '.'+key+'(' not in b:b=b.replace('(',f'(.{key}(1\'b1),',1)
    s=s[:start]+b+s[end:]
(OUT/'drive_sim.sv').write_text(s)
rtl=[]
for f in files:
    if f.endswith('.vhd'):continue
    if f.endswith('/cbm2_main.sv'):rtl.append(str(OUT/'main_sim.sv'))
    elif f.endswith('/ieeedrv_logic.sv'):rtl.append(str(OUT/'drive_sim.sv'))
    else:rtl.append(str(CORE/f))
rtl+=converted+[str(CORE/'layer2_cbm2.v')]
# Existing SID/drive state machines initialize block-local static variables;
# Verilator diagnoses those initializers alongside their <= assignments.
vl=['-Wno-fatal','-Wno-lint','-Wno-BLKANDNBLK','-DCBM2_SIM']
run(['verilator','--lint-only',*vl,'--top-module','layer2_cbm2',*rtl])
for name,source in [('memory','cbm2_memory.v'),('gfx_memory','cbm2_memory.v'),('palette','cbm2_memory.v'),('video','cbm2_pixw.v'),('low_video','cbm2_pixw.v'),('p500_video','cbm2_pixw.v'),('p500_ntsc_video','cbm2_pixw.v'),('video_frames','cbm2_pixw.v'),('keys','cbm2_keys.v')]:
    opts_iv=['-B',os.environ['IVERILOG_LIB']] if os.environ.get('IVERILOG_LIB') else []
    run(['iverilog',*opts_iv,'-g2012','-s','tb_'+name,'-o',OUT/('tb_'+name),CORE/'rtl'/source,CORE/'sim'/('tb_'+name+'.sv')])
    print(run(['vvp',OUT/('tb_'+name)]).splitlines()[0])
run(['iverilog',*opts_iv,'-g2012','-s','tb_gfx_video','-o',OUT/'tb_gfx_video',CORE/'rtl/cbm2_memory.v',CORE/'rtl/cbm2_gfx.v',CORE/'sim/tb_gfx_video.sv'])
print(run(['vvp',OUT/'tb_gfx_video']).splitlines()[0])
run(['iverilog',*opts_iv,'-g2012','-s','tb_buslogic','-o',OUT/'tb_buslogic',CORE/'rtl/cbm2_ram.sv',CORE/'rtl/upstream/cbm2_buslogic.sv',CORE/'sim/tb_buslogic.sv'])
print(run(['vvp',OUT/'tb_buslogic']).splitlines()[0])
run(['verilator','--binary','--timing','--build-jobs','2','-Wno-fatal','--top-module','tb_tpi','--Mdir',OUT/'obj_tpi',CORE/'rtl/upstream/mos_tpi.sv',CORE/'sim/tb_tpi.sv'])
print(run([OUT/'obj_tpi/Vtb_tpi']).splitlines()[0])
sdk=Path(run(['python3','tools/sdk_pin.py','--path']).strip())
sdk=Path(run(['python3',CORE/'tools/prepare_sdk.py',sdk]).strip().splitlines()[-1])
run(['python3',sdk/'tools/descrec.py','compile',CORE/'app/desc.toml',OUT/'desc.bin','--maps',sdk/'maps','--sizes',CORE/'app/sdk.toml','--toml-a',CORE/'app/gateware.toml'])
run(['python3',sdk/'tools/app_build.py','build','--sdk',sdk,'--toml-b',CORE/'app/sdk.toml','--out',OUT/'app','--src',CORE/'app/lib','--record',OUT/'desc.bin','--dry-run'])
incs=[sdk/'base/inc'/p for p in (sdk/'base/incdirs.txt').read_text().splitlines()]
run(['g++','-std=c++17','-O1','-ffunction-sections','-fdata-sections',
     '-I'+str(OUT/'app/drv'),'-I'+str(OUT/'app'),*['-I'+str(p) for p in incs],
     CORE/'sim/test_led_windows.cc',sdk/'base/src/coreapp/src/descrec.cc',
     sdk/'base/src/coreapp/src/overlay.cc','-Wl,--gc-sections','-o',OUT/'test_led_windows'])
print(run([OUT/'test_led_windows',OUT/'desc.bin']).strip())
run(['g++','-std=c++17','-O1','-I'+str(sdk/'include'),CORE/'sim/test_app.cc','-o',OUT/'test_app'])
print(run([OUT/'test_app']).strip())
run(['g++','-std=c++17','-O1','-ffunction-sections','-fdata-sections','-DVIDEOMODE_NO_BOARD=1',
     '-I'+str(sdk/'base/inc/coreapp/src'),'-I'+str(sdk/'menusim/app/video'),
     '-I'+str(sdk/'base/inc/uicore'),'-I'+str(sdk/'base/inc/app/view'),
     CORE/'sim/test_video_geometry.cc',sdk/'base/src/coreapp/src/video.cc',
     sdk/'menusim/app/video/videomode.cc',sdk/'menusim/app/video/edid.cc',
     '-Wl,--gc-sections','-o',OUT/'test_video_geometry'])
print(run([OUT/'test_video_geometry']).strip())
run(['verilator','--binary','--timing','--build-jobs','2','-O1',*vl,'--top-module','tb_boot','--Mdir',OUT/'obj_boot',*rtl,CORE/'sim/tb_boot.sv'])
print(run([OUT/'obj_boot/Vtb_boot']).splitlines()[0])
run(['python3','tools/layer2_ports.py','check','cbm2'])
run(['tools/build_core.sh','cbm2','--stage-only'])
print('PASS all local checks. Vivado, real ROM boot, SID audio and disk I/O on the board remain unverified.')
