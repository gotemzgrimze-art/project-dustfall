"""Build original Dustfall MK1 master/game meshes, runtime data and previews.

Run .venv/bin/python tools/build_vacuum.py. Requires numpy, trimesh and Pillow.
Coordinates are in intended Roblox studs, +Y up, nozzle toward -Z, grip at origin.
"""
from pathlib import Path
import json
import math
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/vacuum_mk1'
OUT.mkdir(parents=True,exist_ok=True)
COLORS={'WhiteShell':[232,237,240,255],'MotorHousing':[50,78,100,255],
        'Mechanicals':[37,44,56,255],'SafetyTrim':[246,184,93,255],
        'StatusLights':[93,212,208,255],'ChamberGlass':[169,201,218,78],
        'Turbine':[135,156,169,255],'Trigger':[246,184,93,255],
        'DustFill':[153,152,154,255],'LogoPlate':[232,237,240,255]}
MOTION={'Turbine':([0,.46,-.72],[0,1,0]),'Trigger':([0,.12,-.08],[1,0,0]),'DustFill':([0,-.28,-.72],[0,1,0])}

def mesh(vertices,faces):
    return trimesh.Trimesh(vertices=np.array(vertices),faces=np.array(faces),process=False)

def ring(profile,segments,axis='z',center=(0,0,0),ellipticity=1):
    v=[]
    if profile[0]!=profile[-1] and profile[0][1]>0 and profile[-1][1]>0:
        # Return along the inner bore so spun sleeves retain their open mouths.
        first,last=profile[0],profile[-1]
        bore=min(first[1],last[1])*.86
        profile=[*profile,(last[0],bore),(first[0],bore),first]
    for position,radius in profile:
        for i in range(segments):
            t=i*2*math.pi/segments
            p=[radius*math.cos(t),radius*math.sin(t)*ellipticity,position]
            if axis=='y': p=[p[0],p[2],-p[1]]
            v.append(np.array(p)+center)
    f=[]
    for j in range(len(profile)-1):
        for i in range(segments):
            a=j*segments+i; b=j*segments+(i+1)%segments
            f.extend([[a,b,a+segments],[b,b+segments,a+segments]])
    return mesh(v,f)

def tube(radius,thickness,length,segments,axis,center):
    return ring([(-length/2,radius), (length/2,radius),(length/2,radius-thickness),
                 (-length/2,radius-thickness),(-length/2,radius)],segments,axis,center)

def torus(major,minor,segments,sections,axis,center):
    v=[];f=[]
    for i in range(segments):
        u=i*2*math.pi/segments
        for j in range(sections):
            t=j*2*math.pi/sections
            p=[(major+minor*math.cos(t))*math.cos(u),(major+minor*math.cos(t))*math.sin(u),minor*math.sin(t)]
            if axis=='y': p=[p[0],p[2],-p[1]]
            v.append(np.array(p)+center)
    for i in range(segments):
        for j in range(sections):
            a=i*sections+j;b=((i+1)%segments)*sections+j;c=((i+1)%segments)*sections+(j+1)%sections;d=i*sections+(j+1)%sections
            f.extend([[a,b,d],[b,c,d]])
    return mesh(v,f)

def box(size,position,rotation=None):
    m=trimesh.creation.box(extents=size)
    if rotation is not None: m.apply_transform(rotation)
    m.apply_translation(position)
    return m

def rounded_loop(w,h,r,segments):
    points=[]
    for x,y,start in [(w/2-r,h/2-r,0),(-w/2+r,h/2-r,math.pi/2),(-w/2+r,-h/2+r,math.pi),(w/2-r,-h/2+r,1.5*math.pi)]:
        for i in range(segments):
            t=start+i/segments*math.pi/2
            points.append((x+r*math.cos(t),y+r*math.sin(t)))
    return points

def nozzle(segments, lip=False):
    # A genuinely hollow flared duct, including lip and internal walls.
    profiles=[(-.84,-.19,.38,.30,.07),(-1.14,-.35,.48,.28,.065),(-1.58,-.40,.87,.25,.055),
              (-1.64,-.40,.87,.25,.055),(-1.64,-.40,.77,.15,.035),(-1.14,-.35,.38,.18,.04),(-.84,-.19,.28,.20,.04)]
    if lip:
        # A rolled perimeter gasket, with the metal duct visible behind it.
        profiles=[(-1.574,-.40,.877,.257,.057),(-1.59,-.40,.89,.27,.061),
                  (-1.644,-.40,.89,.27,.061),(-1.653,-.40,.865,.245,.055),
                  (-1.653,-.40,.767,.147,.034),(-1.636,-.40,.765,.145,.034)]
    v=[];f=[]
    profiles.append(profiles[0])
    for z,y,w,h,r in profiles:
        v.extend([[x,yy+y,z] for x,yy in rounded_loop(w,h,r,segments)])
    stride=4*segments
    for j in range(len(profiles)-1):
        for i in range(stride):
            a=j*stride+i;b=j*stride+(i+1)%stride
            f.extend([[a,b,a+stride],[b,b+stride,a+stride]])
    return mesh(v,np.array(f)[:,::-1])

def cap_pleats(vertices,faces,teeth,layers):
    for layer in (0,layers-1):
        start=layer*teeth
        center=len(vertices)
        vertices.append(np.mean(vertices[start:start+teeth],axis=0))
        for i in range(teeth):
            tri=[center,start+i,start+(i+1)%teeth]
            faces.append(tri if layer else tri[::-1])

def material_batches(meshes):
    # Keep entire physical pieces together, including their caps and inner walls.
    batch=[]; count=0
    for item in meshes:
        if batch and count+len(item.faces)>1800:
            yield trimesh.util.concatenate(batch)
            batch=[]; count=0
        batch.append(item); count+=len(item.faces)
    if batch: yield trimesh.util.concatenate(batch)

def strut(start,end,radius,segments):
    return trimesh.creation.cylinder(radius=radius,sections=segments,segment=[start,end])

def grip(segments,layers):
    v=[];f=[]
    for j in range(layers):
        t=j/(layers-1); y=-.91+t*1.12
        z=.13+.09*math.sin(t*math.pi)
        radius=.13+.025*math.sin(t*math.pi)
        for i in range(segments):
            a=i/segments*2*math.pi
            v.append([radius*math.cos(a),y,z+.19*math.sin(a)])
    for j in range(layers-1):
        for i in range(segments):
            a=j*segments+i;b=j*segments+(i+1)%segments
            f.extend([[a,a+segments,b],[b,a+segments,b+segments]])
    for j in (0,layers-1):
        center=np.array(v[j*segments:(j+1)*segments]).mean(axis=0)
        index=len(v);v.append(center)
        for i in range(segments):
            a=j*segments+i;b=j*segments+(i+1)%segments
            f.append([index,a,b] if j==0 else [index,b,a])
    return mesh(v,f)

def build(high):
    seg=128 if high else 48
    major,minor=(112,14) if high else (24,5)
    parts=[]
    def add(name,group,m):
        m.update_faces(m.nondegenerate_faces())
        m.remove_unreferenced_vertices()
        # Correct closed component winding where possible, without welding
        # separately editable source parts together.
        if m.is_watertight and m.volume<0: m.invert()
        m.merge_vertices()
        m.fix_normals(multibody=True)
        assert m.is_watertight and m.is_winding_consistent,name
        parts.append((name,group,m))
    # Rounded spun motor casing; the rear cage remains physically open.
    profile=[(-.42,.33),(-.39,.41),(-.34,.46),(-.27,.48),(.18,.48),(.25,.465),(.31,.43),(.33,.35)]
    add('SpunMotorHousing','MotorHousing',ring(profile,seg,center=(0,.63,.12)))
    add('CycloneTransferElbow','MotorHousing',strut((0,.62,-.23),(0,.48,-.71),.16,seg//2))
    add('CycloneTopCoupler','Mechanicals',tube(.20,.035,.085,seg//2,'y',(0,.54,-.72)))
    add('FrontWhiteShroud','WhiteShell',ring([(-.48,.24),(-.46,.32),(-.43,.38),(-.4,.40),(-.35,.41)],seg,center=(0,.63,.12)))
    add('ErgonomicGrip','Mechanicals',grip(80 if high else 32,22 if high else 7))
    for j in range(5):
        add(f'GripRib{j}','MotorHousing',torus(.155,.012,major,minor,'y',(0,-.73+j*.12,.17)))
    add('GripCollar','WhiteShell',torus(.17,.055,major,minor,'y',(0,.15,.13)))
    add('TransparentShell','ChamberGlass',tube(.36,.025,.83,seg,'y',(0,.13,-.72)))
    for y,group in [(-.29,'SafetyTrim'),(.55,'WhiteShell')]:
        add(f'ChamberSeal{y}',group,torus(.35,.035,major,minor,'y',(0,y,-.72)))
    # Pleated internal filter with real alternating radial creases.
    pleats=128 if high else 48
    v=[];f=[];layers=22 if high else 3
    for j in range(layers):
        y=-.18+j/(layers-1)*.59
        for i in range(pleats):
            t=i/pleats*2*math.pi;r=.13+(.022 if i%2 else 0)
            v.append([r*math.cos(t),y,-.72+r*math.sin(t)])
    for j in range(layers-1):
        for i in range(pleats):
            a=j*pleats+i;b=j*pleats+(i+1)%pleats
            f.extend([[a,b,a+pleats],[b,b+pleats,a+pleats]])
    cap_pleats(v,f,pleats,layers)
    add('PleatedFilter','WhiteShell',mesh(v,f))
    add('FilterCap','Mechanicals',ring([(-.04,0),(-.04,.17),(.04,.17),(.04,0)],seg,'y',(0,.40,-.72)))
    # Rotor is a separate assembly for continuous turbine animation.
    add('TurbineHub','Turbine',ring([(-.025,0),(-.025,.085),(.025,.085),(.025,0)],seg,'y',(0,.46,-.72)))
    for i in range(16 if high else 10):
        az=i/(16 if high else 10)*2*math.pi
        v=[];f=[];steps=18 if high else 4
        for j in range(steps):
            t=j/(steps-1);r=.085+t*.21;a=az+t*.55
            for dy,angle in [(-.012,a-.06),(-.012,a+.06),(.012,a-.06),(.012,a+.06)]:
                v.append([r*math.cos(angle),.46+dy,-.72+r*math.sin(angle)])
        for j in range(steps-1):
            a=j*4;b=a+4
            for u,w in [(0,1),(1,3),(3,2),(2,0)]: f.extend([[a+u,b+u,a+w],[a+w,b+u,b+w]])
        f.extend([[0,1,3],[0,3,2],[len(v)-4,len(v)-1,len(v)-3],[len(v)-4,len(v)-2,len(v)-1]])
        add(f'CurvedBlade{i}','Turbine',mesh(v,f))
    add('WideHollowNozzle','MotorHousing',nozzle(24 if high else 6))
    add('NozzleLip','SafetyTrim',nozzle(12 if high else 4,lip=True))
    # Rear cage: radial ribs with real gaps rather than painted vent marks.
    bars=36 if high else 18
    for i in range(bars):
        a=i/bars*2*math.pi
        transform=trimesh.transformations.rotation_matrix(a,[0,0,1])
        add(f'ExhaustFin{i}','Mechanicals',box([.035,.29,.13],[.26*math.cos(a),.63+.26*math.sin(a),.58],transform))
    add('ExhaustRing','MotorHousing',torus(.43,.035,major,minor,'z',(0,.63,.58)))
    add('RearHub','SafetyTrim',ring([(-.02,0),(-.02,.09),(.02,.09),(.02,0)],seg,'z',(0,.63,.62)))
    for side in (-1,1):
        add(f'StatusLens{side}','StatusLights',box([.018,.045,.22],[side*.475,.67,.04]))
        for z in (-.12,.22):
            screw=ring([(-.015,0),(-.015,.035),(.015,.035),(.015,0)],32 if high else 8)
            screw.apply_transform(trimesh.transformations.rotation_matrix(math.pi/2,[0,1,0]))
            screw.apply_translation([side*.46,.72,z])
            add(f'Fastener{side}_{z}','Mechanicals',screw)
    add('PowerButton','StatusLights',ring([(-.01,0),(-.01,.075),(.01,.075),(.01,0)],seg,'y',(0,1.105,.06)))
    add('Trigger','Trigger',grip(24 if high else 8,8 if high else 3).apply_scale([.35,.25,.35]).apply_translation([0,.04,-.16]))
    add('DustFill','DustFill',ring([(-.30,0),(-.30,.30),(.30,.30),(.30,0)],64 if high else 24,'y',(0,.02,-.72)))
    # Solid logo plaque and a UV mapped original wordmark are editable objects.
    add('LogoPlaque','WhiteShell',box([.018,.14,.34],[.478,.48,-.02]))
    add('DustfallWordmark','LogoPlate',box([.008,.13,.33],[.49,.48,-.02]))
    add('StarterTopSpine', 'WhiteShell', strut((0,1.08,-.16),(0,1.08,.32),.065,seg//2))
    return parts

def texture():
    image=Image.new('RGB',(512,256),(232,237,240));draw=ImageDraw.Draw(image)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',52)
    draw.text((30,68),'DUSTFALL',font=font,fill=(50,78,100))
    draw.text((34,138),'LUNAR  /  MK1',font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',26),fill=(50,78,100))
    draw.rectangle((32,198,478,208),fill=(93,212,208))
    image.save(OUT/'Dustfall_MK1_Label.png')
    return image

def material(group):
    rgba=COLORS[group]
    return PBRMaterial(name=group,baseColorFactor=rgba,baseColorTexture=Image.open(OUT/'Dustfall_MK1_Label.png') if group=='LogoPlate' else None,metallicFactor=.25 if group in ('MotorHousing','Turbine') else .05,
                       roughnessFactor=.24 if group=='ChamberGlass' else .48,alphaMode='BLEND' if group=='ChamberGlass' else 'OPAQUE',doubleSided=True)

def export(label,parts,combine):
    scene=trimesh.Scene()
    groups={}
    for name,group,m in parts:
        groups.setdefault(group,[]).append(m)
        if not combine:
            uv=np.stack([(m.vertices[:,2]-m.bounds[0,2])/max(m.extents[2],1e-6),(m.vertices[:,1]-m.bounds[0,1])/max(m.extents[1],1e-6)],axis=1) if group=='LogoPlate' else None
            m.visual=TextureVisuals(uv=uv,material=material(group))
            scene.add_geometry(m,node_name=name,geom_name=name)
    combined=[]
    for group,meshes in groups.items():
        m=trimesh.util.concatenate(meshes)
        uv=np.stack([(m.vertices[:,2]-m.bounds[0,2])/max(m.extents[2],1e-6),(m.vertices[:,1]-m.bounds[0,1])/max(m.extents[1],1e-6)],axis=1) if group=='LogoPlate' else None
        m.visual=TextureVisuals(uv=uv,material=material(group))
        combined.append((group,m))
        if combine: scene.add_geometry(m,node_name=group,geom_name=group)
    scene.export(OUT/f'Dustfall_MK1_{label}.glb',include_normals=True)
    return scene,combined

def preview(parts,name='Dustfall_MK1_Preview.png'):
    # CPU orthographic render of actual exported geometry, not a concept image.
    image=Image.new('RGB',(1400,1100),(16,25,40))
    eye=np.array([3.,2.,-4.]);eye/=np.linalg.norm(eye)
    right=np.cross([0,1,0],eye);right/=np.linalg.norm(right);up=np.cross(eye,right)
    light=np.array([-.3,.8,-.6]);light/=np.linalg.norm(light)
    triangles=[]
    center=np.array([0,.15,-.35])
    for _,group,m in parts:
        if group=='DustFill': continue
        vertices=m.vertices-center
        xy=np.stack([vertices@right,vertices@up],axis=1)*370+[700,550]
        xy[:,1]=1100-xy[:,1]
        depth=vertices@eye
        for i,face in enumerate(m.faces):
            shade=.42+.58*max(0,float(m.face_normals[i]@light))
            rgba=COLORS[group]
            color=tuple(int(v*shade) for v in rgba[:3])+(rgba[3],)
            triangles.append((float(depth[face].mean()),xy[face],color))
    draw=ImageDraw.Draw(image,'RGBA')
    for _,xy,color in sorted(triangles,key=lambda x:x[0]): draw.polygon([tuple(v) for v in xy],fill=color)
    draw.text((40,35),'DUSTFALL  /  HANDHELD LUNAR VACUUM MK1',fill=(232,237,240,255))
    image.save(OUT/name)

def runtime(combined):
    records=[]
    for name,m in combined:
        center=m.bounds.mean(axis=0)
        records.append({'name':name,'color':COLORS[name],
                        'center':center.tolist(),'size':m.extents.tolist(),
                        'vertices':np.round(m.vertices,6).reshape(-1).tolist(),
                        'normals':np.round(m.vertex_normals,6).reshape(-1).tolist(),
                        'faces':(m.faces+1).reshape(-1).tolist(),
                        'pivot':MOTION.get(name,([0,0,0],[0,1,0]))[0],
                        'axis':MOTION.get(name,([0,0,0],[0,1,0]))[1]})
    data={'parts':records,'nozzle':[0,-.4,-1.66]}
    def lua(value):
        if isinstance(value,dict): return '{'+','.join('['+json.dumps(k)+']='+lua(v) for k,v in value.items())+'}'
        if isinstance(value,list): return '{'+','.join(lua(v) for v in value)+'}'
        return json.dumps(value,separators=(',',':'))
    target=ROOT/'src/vacuum/shared/MK1Geometry.luau'
    target.parent.mkdir(parents=True,exist_ok=True)
    names=[]
    for record in records:
        name='MK1Geometry_'+record['name']
        content='-- Generated mesh component; rebuild with tools/build_vacuum.py.\nreturn '+lua(record)+'\n'
        assert len(content)<190000,'Split component further to stay below Studio source-string limits'
        (target.parent/(name+'.luau')).write_text(content)
        names.append(name)
    target.write_text('-- Generated index; components are split to avoid oversized Source properties.\nreturn {parts={'+','.join('require(script.Parent.'+name+')' for name in names)+'},nozzle={0,-0.4,-1.66}}\n')

if __name__=='__main__':
    texture()
    high=build(True);low=build(False)
    hs,_=export('HighDetail',high,False)
    ls,combined=export('GameReady',low,True)
    runtime(combined)
    preview(low)
    preview(high,'Dustfall_MK1_HighDetail_Preview.png')
    report={'high_triangles':sum(len(m.faces) for _,_,m in high),'game_triangles':sum(len(m.faces) for _,m in combined),
            'game_meshes':{name:len(m.faces) for name,m in combined},'high_objects':len(high),
            'formats_generated':['GLB','PNG','Luau triangle data'],'formats_not_generated':['FBX','.blend','normal map']}
    (OUT/'manifest.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report,indent=2))
