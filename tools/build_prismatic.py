"""Original Prismatic Cyclone X geometry, GLBs, runtime data and audio.

Run .venv/bin/python tools/build_prismatic.py. Uses mechanical geometry helpers,
not the MK1/MK5 assembled model. No uploaded IDs, Blender or external assets.
"""
from pathlib import Path
import json
import math
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals
from build_vacuum import ring, tube, torus, grip, box, mesh, rounded_loop, cap_pleats, material_batches
from build_equipment import lua, audio

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/prismatic_cyclone_x'
OUT.mkdir(parents=True,exist_ok=True)
COLORS={'WhiteShell':[232,237,240,255],'Titanium':[142,155,171,255],'Mechanicals':[28,35,47,255],
    'SafetyTrim':[246,184,93,255],'ChamberGlass':[169,201,218,83],'Turbine':[155,174,188,255],
    'RGBRing':[131,241,230,255],'RGBStrips':[176,145,255,255],'RGBNozzle':[111,187,255,255],
    'Trigger':[246,184,93,255],'DustFill':[153,152,154,255],'LogoPlate':[232,237,240,255]}
MOTION={'Turbine':([0,.75,.53],[0,0,1]),'Trigger':([0,.12,-.08],[1,0,0]),'DustFill':([0,-.41,-.86],[0,1,0])}

def armor_sector(start,segments):
    # Solid curved armor segments with real open vents between the six panels.
    profile=[(-.48,.54),(-.44,.63),(-.33,.70),(.18,.70),(.32,.66),(.39,.54)]
    vertices=[]
    for inward in (False,True):
        for z,r in profile:
            for a in np.linspace(start,start+math.radians(44),segments+1):
                radius=r-(.055 if inward else 0)
                vertices.append([radius*math.cos(a),.75+radius*math.sin(a),.12+z])
    stride=segments+1;layer=len(profile)*stride;faces=[]
    for side in range(2):
        for j in range(len(profile)-1):
            for i in range(segments):
                a=side*layer+j*stride+i;b=a+stride
                pair=[[a,a+1,b],[a+1,b+1,b]]
                faces.extend([f[::-1] for f in pair] if side else pair)
    for j in range(len(profile)-1):
        for i in (0,segments):
            a=j*stride+i;b=a+stride
            pair=[[a,b,a+layer],[b,b+layer,a+layer]]
            faces.extend([f[::-1] for f in pair] if i==segments else pair)
    for j in (0,len(profile)-1):
        for i in range(segments):
            a=j*stride+i
            pair=[[a,a+layer,a+1],[a+1,a+layer,a+1+layer]]
            faces.extend([f[::-1] for f in pair] if j else pair)
    result=mesh(vertices,faces)
    assert result.is_watertight and result.is_winding_consistent
    return result

def nozzle(segments):
    profiles=[(-1.02,-.25,.50,.32,.08),(-1.38,-.32,.73,.30,.07),(-2.30,-.40,1.34,.32,.08),
              (-2.33,-.40,1.34,.32,.08),(-2.33,-.40,1.20,.20,.045),(-1.38,-.32,.59,.18,.04),(-1.02,-.25,.36,.20,.04)]
    vertices=[];faces=[];stride=segments*4
    profiles.append(profiles[0])
    for z,y,w,h,r in profiles: vertices.extend([[x,yy+y,z] for x,yy in rounded_loop(w,h,r,segments)])
    for j in range(len(profiles)-1):
        for i in range(stride):
            a=j*stride+i;b=j*stride+(i+1)%stride
            faces.extend([[a,b,a+stride],[b,b+stride,a+stride]])
    return mesh(vertices,np.array(faces)[:,::-1])

def build(high):
    seg=128 if high else 48
    loops,sections=(128,12) if high else (32,6)
    parts=[]
    def add(name,kind,m):
        m.update_faces(m.nondegenerate_faces());m.remove_unreferenced_vertices()
        if m.is_watertight and m.volume<0:m.invert()
        m.merge_vertices()
        m.fix_normals(multibody=True)
        assert m.is_watertight and m.is_winding_consistent,name
        parts.append((name,kind,m))
    for i in range(6):add(f'PetalArmor{i}','WhiteShell',armor_sector(i*math.pi/3,112 if high else 16))
    add('TitaniumMotorFrame','Titanium',tube(.53,.045,.83,seg,'z',(0,.75,.12)))
    add('RearFloatingRGBRing','RGBRing',torus(.57,.028,loops,sections,'z',(0,.75,.63)))
    add('FrontMotorSeal','Titanium',torus(.54,.045,loops,sections,'z',(0,.75,-.32)))
    add('DarkErgonomicGrip','Mechanicals',grip(96 if high else 32,24 if high else 7))
    add('GripCollar','SafetyTrim',torus(.18,.045,loops,sections,'y',(0,.14,.13)))
    # A split manifold braces the cyclone head under the removable armor.
    for side in (-1,1):
        mount=trimesh.creation.cylinder(radius=.10,sections=seg//2,
            segment=[(side*.34,.73,-.19),(side*.24,.66,-.84)])
        add(f'CycloneManifold{side}','Titanium',mount)
    add('LargeChamber','ChamberGlass',tube(.47,.022,1.1,seg,'y',(0,.14,-.86)))
    for y,kind in [(-.41,'SafetyTrim'),(.69,'WhiteShell')]:
        add(f'ChamberSeal{y}',kind,torus(.46,.038,loops,sections,'y',(0,y,-.86)))
    add('ChamberCyanRefractionRim','RGBRing',torus(.455,.012,loops,sections,'y',(0,.65,-.86)))
    # Folded filter and exposed rear impeller remain separately editable.
    vertices=[];faces=[];pleats=144 if high else 64;layers=24 if high else 4
    for j in range(layers):
        for i in range(pleats):
            a=i*math.tau/pleats;r=.19+(.025 if i%2 else 0)
            vertices.append([r*math.cos(a),-.32+j/(layers-1)*.92,-.86+r*math.sin(a)])
    for j in range(layers-1):
        for i in range(pleats):
            a=j*pleats+i;b=j*pleats+(i+1)%pleats
            faces.extend([[a,b,a+pleats],[b,b+pleats,a+pleats]])
    cap_pleats(vertices,faces,pleats,layers)
    add('PleatedInternalFilter','Titanium',mesh(vertices,faces))
    add('RotorHub','Turbine',ring([(-.03,0),(-.03,.11),(.03,.11),(.03,0)],seg,'z',(0,.75,.53)))
    for i in range(12):
        az=i*math.tau/12;v=[];f=[];steps=22 if high else 5
        for j in range(steps):
            r=.11+j/(steps-1)*.32;a=az+j/(steps-1)*.65
            for z,da in [(-.014,-.045),(-.014,.045),(.014,-.045),(.014,.045)]:
                v.append([r*math.cos(a+da),.75+r*math.sin(a+da),.53+z])
        for j in range(steps-1):
            a=j*4;b=a+4
            for u,w in [(0,1),(1,3),(3,2),(2,0)]:f.extend([[a+u,b+u,a+w],[a+w,b+u,b+w]])
        last=len(v)-4
        f.extend([[0,1,3],[0,3,2],[last,last+3,last+1],[last,last+2,last+3]])
        add(f'SweptRotorBlade{i}','Turbine',mesh(v,f))
    for i in range(30 if high else 18):
        az=i*math.tau/(30 if high else 18)
        add(f'OpenVent{i}','Mechanicals',box([.025,.17,.09],(.34*math.cos(az),.75+.34*math.sin(az),.72),trimesh.transformations.rotation_matrix(az,[0,0,1])))
    add('SuctionDuct','WhiteShell',nozzle(32 if high else 8))
    for x in (-.51,.51):
        add(f'TitaniumBridge{x}','Titanium',ring([(-.9,.06),(.12,.06),(.18,.04)],seg,'z',(x,.19,-.14)))
        add(f'RGBBodyStrip{x}','RGBStrips',box([.025,.075,.70],(x,.65,-.04)))
        add(f'MagneticSidePod{x}','Mechanicals',tube(.15,.03,.42,seg,'z',(x,.15,.33)))
        add(f'PodTrim{x}','SafetyTrim',torus(.14,.025,loops,sections,'z',(x,.15,.55)))
    for x in (-.42,0,.42):add(f'IlluminatedNozzle{x}','RGBNozzle',box([.24,.024,.05],(x,-.225,-2.29)))
    add('Trigger','Trigger',grip(32 if high else 8,10 if high else 3).apply_scale([.38,.28,.38]).apply_translation([0,.05,-.18]))
    add('DustFill','DustFill',ring([(-.39,0),(-.39,.395),(.39,.395),(.39,0)],seg,'y',(0,-.02,-.86)))
    add('IdentityPlaque','LogoPlate',box([.012,.16,.40],(.715,.73,.03)))
    for side in (-1, 1):
        add(f'SculptedHaloMount{side}', 'WhiteShell', box((.1,.25,.55),(side*.68,.72,.36)))
    add('OuterFloatingHalo', 'RGBRing', torus(.78,.026,loops,sections,'z',(0,.75,.68)))
    add('HaloTitaniumBacking', 'Titanium', torus(.81,.018,loops,sections,'z',(0,.75,.65)))
    return parts

def export(parts,high,label):
    entries=parts
    if not high:
        groups={};entries=[]
        for _,kind,m in parts:groups.setdefault(kind,[]).append(m)
        for kind,meshes in groups.items():
            chunks=list(material_batches(meshes))
            entries.extend((kind if len(chunks)==1 else f'{kind}_{i+1}',kind,m) for i,m in enumerate(chunks))
    scene=trimesh.Scene();records=[]
    for name,kind,m in entries:
        uv=np.stack([(m.vertices[:,2]-m.bounds[0,2])/max(m.extents[2],1e-6),(m.vertices[:,1]-m.bounds[0,1])/max(m.extents[1],1e-6)],axis=1) if kind=='LogoPlate' else None
        m.visual=TextureVisuals(uv=uv,material=PBRMaterial(name=kind,baseColorFactor=COLORS[kind],baseColorTexture=label if kind=='LogoPlate' else None,
            metallicFactor=.4 if kind=='Titanium' else .1,roughnessFactor={"ChamberGlass":.19,"Titanium":.34,"Mechanicals":.64}.get(kind,.43),alphaMode='BLEND' if kind=='ChamberGlass' else 'OPAQUE',doubleSided=True))
        scene.add_geometry(m,node_name=name,geom_name=name)
        if not high:
            pivot,axis=MOTION.get(kind,([0,0,0],[0,1,0]))
            records.append(dict(name=name,color=COLORS[kind],center=m.bounds.mean(axis=0).tolist(),size=m.extents.tolist(),
                vertices=np.round(m.vertices,6).reshape(-1).tolist(),normals=np.round(m.vertex_normals,6).reshape(-1).tolist(),
                faces=(m.faces+1).reshape(-1).tolist(),pivot=pivot,axis=axis))
    scene.export(OUT/f'Prismatic_Cyclone_X_{"HighDetail" if high else "GameReady"}.glb',include_normals=True)
    return records,{name:len(m.faces) for name,m in scene.geometry.items()}

def preview(parts):
    img=Image.new('RGB',(1200,1000),(14,23,38));draw=ImageDraw.Draw(img,'RGBA')
    eye=np.array([3.,2.,-4.]);eye/=np.linalg.norm(eye);right=np.cross([0,1,0],eye);right/=np.linalg.norm(right);up=np.cross(eye,right)
    light=np.array([-.3,.8,-.6]);light/=np.linalg.norm(light);triangles=[]
    for _,kind,m in parts:
        if kind=='DustFill':continue
        v=m.vertices-[0,.25,-.5];xy=np.stack([v@right,-v@up],axis=1)*270+[600,500];depth=v@eye
        for face,normal in zip(m.faces,m.face_normals):
            rgba=COLORS[kind];shade=.55+.45*max(0,float(normal@light))
            triangles.append((float(depth[face].mean()),xy[face],tuple(round(c*shade) for c in rgba[:3])+(rgba[3],)))
    for _,xy,color in sorted(triangles,key=lambda x:x[0]):draw.polygon([tuple(p) for p in xy],fill=color)
    draw.text((30,25),'DUSTFALL / PRISMATIC CYCLONE X / ACTUAL MESH',fill=(232,237,240))
    img.save(OUT/'Preview.png')

if __name__=='__main__':
    label=Image.new('RGB',(640,256),(232,237,240));draw=ImageDraw.Draw(label)
    font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
    draw.text((28,40),'DUSTFALL',font=ImageFont.truetype(font,56),fill=(50,78,100))
    draw.text((28,135),'PRISMATIC / CYCLONE X',font=ImageFont.truetype(font,30),fill=(50,78,100))
    label.save(OUT/'Label.png')
    high,low=build(True),build(False)
    _,source=export(high,True,label);records,game=export(low,False,label)
    shared=ROOT/'src/vacuum/shared';names=[]
    for record in records:
        name='PrismaticGeometry_'+record['name'];names.append(name)
        content='-- Generated by tools/build_prismatic.py.\nreturn '+lua(record)+'\n'
        assert len(content)<190000,(name,len(content))
        (shared/(name+'.luau')).write_text(content)
    (shared/'PrismaticGeometry.luau').write_text('-- Generated original premium geometry.\nreturn {parts={'+','.join('require(script.Parent.'+n+')' for n in names)+'},nozzle={0,-.4,-2.35}}\n')
    preview(low);audio(6,OUT)
    manifest={'source_triangles':sum(source.values()),'game_triangles':sum(game.values()),'game_meshes':game,
        'generated':['HighDetail GLB','GameReady GLB','Label PNG','Preview PNG','runtime triangle data','original motor WAVs'],
        'not_generated':['FBX','.blend','normal map']}
    (OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print(json.dumps(manifest,indent=2),flush=True)
