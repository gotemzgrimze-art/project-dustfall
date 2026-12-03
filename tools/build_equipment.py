"""Generate original MK2–MK5 master/game GLBs, runtime meshes, previews and audio.

Run .venv/bin/python tools/build_equipment.py (numpy, trimesh, Pillow).
Uses the editable MK1 mechanical library, with separately shaped tier assemblies.
No Blender, external assets, uploaded IDs or image-generation service required.
"""
from pathlib import Path
import json
import math
import wave
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals
import build_vacuum as lib

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/vacuum_equipment'
SHARED=ROOT/'src/vacuum/shared'
OUT.mkdir(parents=True,exist_ok=True)
SPECS={2:(1.12,1.15,-1.95),3:(1.30,1.35,-2.10),4:(1.42,1.48,-2.15),5:(1.62,1.68,-2.25)}

def build(tier,high):
    motor,chamber,nozzle=SPECS[tier]
    parts=lib.build(high)
    shaped=[]
    for name,group,m in parts:
        m=m.copy()
        if name in ('WideHollowNozzle','NozzleLip'):
            m.vertices[:,0]*=1+(tier-1)*.13
            m.vertices[:,2]=-.84+(m.vertices[:,2]+.84)*(abs(nozzle)-.84)/(.82)
        elif 'Grip' not in name and name not in ('Trigger',):
            if name.startswith(('Transparent','Chamber','Pleated','Filter','CurvedBlade','Turbine','DustFill')):
                pivot=np.array([0,.13,-.72])
                m.vertices=(m.vertices-pivot)*[chamber,1+(tier-1)*.08,chamber]+pivot+[0,.02*(tier-1),-.06*(tier-1)]
            else:
                pivot=np.array([0,.63,.12])
                m.vertices=(m.vertices-pivot)*[motor,1+(tier-1)*.11,1+(tier-1)*.13]+pivot
        shaped.append((name,group,m))
    segments=96 if high else 24
    loops,sections=(80,10) if high else (24,5)
    def add(name,group,m): shaped.append((name,group,m))
    # Tier-specific silhouettes, not uniform resizes of the same starter tool.
    if tier==2:
        add('ForwardCycloneCollar','WhiteShell',lib.torus(.41,.06,loops,sections,'y',(0,.68,-.78)))
        add('LongNozzleCoupling','SafetyTrim',lib.torus(.22,.04,loops,sections,'z',(0,-.24,-1.2)))
        add('PackLatch','Mechanicals',lib.strut((0,-.50,.11),(0,-.53,.47),.12,segments//2))
        add('RearPowerPack','MotorHousing',lib.ring([(-.2,.26),(-.15,.31),(.18,.31),(.22,.24)],segments,'y',(0,-.55,.5)))
    elif tier==3:
        for i in range(3):
            add(f'CycloneCrown{i}','WhiteShell',lib.torus(.24,.035,loops,sections,'y',((i-1)*.34,1.45,-.12)))
            add(f'CycloneCore{i}','MotorHousing',lib.tube(.20,.035,.36,segments,'y',((i-1)*.34,1.28,-.12)))
        add('CyanCollectorCollar','StatusLights',lib.torus(.46,.025,loops,sections,'y',(0,.72,-.84)))
    else:
        # Real twin auxiliary turbines, radial vent fins and structural rails.
        for side in (-1,1):
            x=side*(.57 if tier==4 else .68)
            add(f'AuxiliaryMotor{side}','MotorHousing',lib.ring([(-.30,.20),(-.24,.28),(.28,.28),(.34,.20)],segments,'z',(x,.65,.26)))
            add(f'AuxiliarySeal{side}','SafetyTrim',lib.torus(.25,.035,loops,sections,'z',(x,.65,.58)))
            for i in range(8):
                a=i*math.pi/4
                add(f'AuxVent{side}_{i}','Mechanicals',lib.box([.025,.14,.08],(x+.16*math.cos(a),.65+.16*math.sin(a),.6),trimesh.transformations.rotation_matrix(a,[0,0,1])))
            add(f'ReinforcementRail{side}','WhiteShell',lib.box([.08,.13,1.25],(side*.56,.24,-.3)))
        if tier==5:
            # Bridge handle clears the turbine housing and joins its two armored saddles.
            for z in (-.38,.52):
                add(f'CarryPost{z}','Mechanicals',lib.strut((0,1.22,z),(0,1.69,z),.09,segments//2))
            add('CarryGrip','WhiteShell',lib.strut((0,1.69,-.38),(0,1.69,.52),.105,segments//2))
            add('OversizedTurbineCage','Mechanicals',lib.tube(.38,.045,.45,segments,'z',(0,1.24,.28)))
            add('TopTurbineLens','StatusLights',lib.torus(.34,.04,loops,sections,'z',(0,1.24,.52)))
            for side in (-1,1):
                add(f'LongEquipmentLamp{side}','StatusLights',lib.box([.045,.12,.7],(side*.81,.92,-.12)))
            add('ReinforcedDustSeal','SafetyTrim',lib.torus(.59,.045,loops,sections,'y',(0,-.22,-.96)))
    # Visible tier progression with dedicated exposed mechanical assemblies.
    if tier == 3:
        for side in (-1, 1):
            add(f'DualCyclonePod{side}', 'WhiteShell', lib.ring([(-.3,.16),(-.24,.23),(.2,.23),(.3,.15)], segments, 'y', (side*.62,.95,-.65)))
            add(f'DualCycloneGlass{side}', 'ChamberGlass', lib.tube(.18,.02,.4,segments,'y',(side*.62,.95,-.65)))
    if tier >= 4:
        for side in (-1, 1):
            add(f'ImpactGuard{side}', 'Mechanicals', lib.strut((side*.8,-.3,-1.5),(side*.8,.55,-.6),.065,segments//2))
            add(f'SweptArmor{side}', 'WhiteShell', lib.strut((side*.7,.55,-.5),(side*.7,1.1,.4),.14,segments//2))
    if tier == 5:
        for side in (-1, 1):
            add(f'HeavyPowerCell{side}', 'MotorHousing', lib.ring([(-.4,.18),(-.3,.29),(.3,.29),(.4,.18)],segments,'y',(side*.95,.75,.38)))
            add(f'PowerCellHalo{side}', 'StatusLights', lib.torus(.25,.028,loops,sections,'y',(side*.95,1.05,.38)))
    if tier == 2:
        add('StreamlinedBackbone','WhiteShell',lib.strut((0,1.18,-.5),(0,1.18,.32),.12,segments//2))
    for _,_,m in shaped:
        m.update_faces(m.nondegenerate_faces())
        m.remove_unreferenced_vertices()
        if m.is_watertight and m.volume<0: m.invert()
    return shaped

def texture(tier,directory):
    img=Image.new('RGB',(512,256),(232,237,240));draw=ImageDraw.Draw(img)
    font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
    draw.text((30,55),'DUSTFALL',font=ImageFont.truetype(font,52),fill=(50,78,100))
    draw.text((32,133),f'LUNAR / MK{tier}',font=ImageFont.truetype(font,29),fill=(50,78,100))
    draw.rectangle((30,200,480,208),fill=(93,212,208))
    img.save(directory/'Label.png')
    return img

def export(tier,parts,source,directory,label):
    scene=trimesh.Scene();records=[]
    groups={}
    if source:
        entries=[(name,group,m) for name,group,m in parts]
    else:
        for _,group,m in parts: groups.setdefault(group,[]).append(m)
        entries=[]
        for group,meshes in groups.items():
            chunks=list(lib.material_batches(meshes))
            entries.extend((group if len(chunks)==1 else f'{group}_{i+1}',group,m) for i,m in enumerate(chunks))
    for name,group,m in entries:
        rgba=lib.COLORS[group]
        uv=None
        if group=='LogoPlate':
            uv=np.stack([(m.vertices[:,2]-m.bounds[0,2])/max(m.extents[2],1e-6),(m.vertices[:,1]-m.bounds[0,1])/max(m.extents[1],1e-6)],axis=1)
        m.visual=TextureVisuals(uv=uv,material=PBRMaterial(name=group,baseColorFactor=rgba,baseColorTexture=label if group=='LogoPlate' else None,
            roughnessFactor=.24 if group=='ChamberGlass' else .48,metallicFactor=.22 if group=='MotorHousing' else .05,
            alphaMode='BLEND' if group=='ChamberGlass' else 'OPAQUE',doubleSided=True))
        scene.add_geometry(m,node_name=name,geom_name=name)
        if not source:
            pivot,axis=lib.MOTION.get(group,([0,0,0],[0,1,0]))
            if group in ('Turbine','DustFill'):
                pivot=(np.array(pivot)-[0,.13,-.72])*[SPECS[tier][1],1+(tier-1)*.08,SPECS[tier][1]]+[0,.13+.02*(tier-1),-.72-.06*(tier-1)]
                pivot=pivot.tolist()
            records.append(dict(name=name,color=rgba,center=m.bounds.mean(axis=0).tolist(),size=m.extents.tolist(),
                vertices=np.round(m.vertices,6).reshape(-1).tolist(),normals=np.round(m.vertex_normals,6).reshape(-1).tolist(),
                faces=(m.faces+1).reshape(-1).tolist(),pivot=pivot,axis=axis))
    kind='HighDetail' if source else 'GameReady'
    scene.export(directory/f'Dustfall_MK{tier}_{kind}.glb',include_normals=True)
    return records,scene

def lua(value):
    if isinstance(value,dict): return '{'+','.join('['+json.dumps(k)+']='+lua(v) for k,v in value.items())+'}'
    if isinstance(value,list): return '{'+','.join(lua(v) for v in value)+'}'
    return json.dumps(value,separators=(',',':'))

def runtime(tier,records):
    names=[]
    for record in records:
        name=f'MK{tier}Geometry_'+record['name'];names.append(name)
        content='-- Generated by tools/build_equipment.py.\nreturn '+lua(record)+'\n'
        assert len(content)<190000,(name,len(content))
        (SHARED/(name+'.luau')).write_text(content)
    (SHARED/f'MK{tier}Geometry.luau').write_text('-- Generated mesh index.\nreturn {parts={'+','.join('require(script.Parent.'+n+')' for n in names)+'},nozzle={0,-.4,'+str(SPECS[tier][2])+'}}\n')

def preview(tier,parts,directory):
    img=Image.new('RGB',(1100,900),(16,25,40));draw=ImageDraw.Draw(img,'RGBA')
    eye=np.array([3.,2.,-4.]);eye/=np.linalg.norm(eye)
    right=np.cross([0,1,0],eye);right/=np.linalg.norm(right);up=np.cross(eye,right)
    light=np.array([-.3,.8,-.6]);light/=np.linalg.norm(light)
    triangles=[]
    for _,group,m in parts:
        if group=='DustFill': continue
        v=m.vertices-[0,.15,-.4]
        xy=np.stack([v@right,v@up],axis=1)*230+[550,450];xy[:,1]=900-xy[:,1]
        for face,normal in zip(m.faces,m.face_normals):
            rgba=lib.COLORS[group];shade=.42+.58*max(0,float(normal@light))
            triangles.append((float((v@eye)[face].mean()),xy[face],tuple(int(c*shade) for c in rgba[:3])+(rgba[3],)))
    for _,xy,color in sorted(triangles,key=lambda item:item[0]): draw.polygon([tuple(p) for p in xy],fill=color)
    draw.text((30,25),f'DUSTFALL / MK{tier} / ACTUAL GAME GEOMETRY',fill=(232,237,240))
    img.save(directory/'Preview.png')

def audio(tier,directory):
    rate=22050
    for kind,duration in [('Start',.22),('Loop',.8),('Stop',.25)]:
        t=np.arange(round(rate*duration))/rate
        frequency=140-(tier-1)*10
        phase=2*np.pi*frequency*t
        if kind=='Start': phase*=.65+.35*t/duration
        elif kind=='Stop': phase*=1-.3*t/duration
        signal=.11*np.sin(phase)+.045*np.sin(phase*3)+.02*np.sin(phase*9)
        if kind!='Loop': signal*=np.sin(np.pi*t/duration)**.65
        samples=np.clip(signal*32767,-32768,32767).astype('<i2')
        with wave.open(str(directory/f'Motor_{kind}.wav'),'wb') as wav:
            wav.setnchannels(1);wav.setsampwidth(2);wav.setframerate(rate);wav.writeframes(samples.tobytes())

if __name__=='__main__':
    manifest={}
    for tier in range(1,6):
        directory=OUT/f'MK{tier}';directory.mkdir(exist_ok=True)
        audio(tier,directory)
        if tier==1: continue # Preserve the existing detailed starter mesh.
        label=texture(tier,directory)
        high,low=build(tier,True),build(tier,False)
        _,source=export(tier,high,True,directory,label)
        records,game=export(tier,low,False,directory,label)
        runtime(tier,records);preview(tier,low,directory)
        manifest[f'MK{tier}']={'source_triangles':sum(len(m.faces) for m in source.geometry.values()),
            'game_triangles':sum(len(m.faces) for m in game.geometry.values()),'meshes':{name:len(m.faces) for name,m in game.geometry.items()}}
        assert 5000<=manifest[f'MK{tier}']['game_triangles']<=12000
        assert all(len(m.faces)<=20000 for m in game.geometry.values())
        print(f'MK{tier}: '+json.dumps(manifest[f'MK{tier}']),flush=True)
    (OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
