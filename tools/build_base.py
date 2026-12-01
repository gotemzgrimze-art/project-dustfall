"""Reproducible original modular station meshes, recipes and CPU preview.

Run .venv/bin/python tools/build_base.py (numpy, trimesh, Pillow).
No Blender, uploaded IDs or external model assets are required to generate GLBs.
"""
from pathlib import Path
import json
import math
import numpy as np
import trimesh
from PIL import Image, ImageDraw
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals
from build_vacuum import ring, torus, rounded_loop, mesh

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'assets/base_station'
OUT.mkdir(parents=True, exist_ok=True)
COLORS = {'White':[232,237,240], 'Navy':[50,78,100], 'Dark':[37,44,56],
          'Cyan':[93,212,208], 'Orange':[246,184,93], 'Glass':[169,201,218],
          'Metal':[143,159,173], 'Green':[116,216,153]}
components = {}

def part(shape, size, position, color='White', rotation=(0,0,0), alpha=0):
    return dict(shape=shape, size=list(size), position=list(position), color=color,
                rotation=list(rotation), alpha=alpha)

def panel(s,p,c='White',r=(0,0,0)): return part('Panel',s,p,c,r)
def cylinder(radius,height,p,c='Navy',r=(0,0,0),alpha=0):
    return part('Cylinder',(radius*2,height,radius*2),p,c,r,alpha)
def hoop(radius,thickness,p,c='Cyan',r=(0,0,0)):
    return part('Ring',(radius*2,thickness,radius*2),p,c,r)

components['FloorPlate']=[panel((7.35,.55,6.35),(0,0,0),'Navy'), panel((6.95,.22,5.95),(0,.35,0)),
    panel((.055,.025,5.5),(-2.7,.48,0),'Cyan'),panel((5.6,.025,.06),(0,.48,2.5),'Metal')]
components['EdgeTrim']=[panel((7.5,.6,.75),(0,0,0),'Navy'),panel((6.7,.08,.12),(0,.36,0),'Cyan')]
for x in (-2.7,2.7): components['EdgeTrim'].append(panel((.7,.05,.42),(x,.34,0),'Orange', (0,25,0)))
components['Support']=[cylinder(.58,1.6,(0,-.6,0)),cylinder(.85,.22,(0,-1.5,0),'Dark'),
    hoop(.55,.12,(0,-.1,0),'Orange'),panel((1.6,.25,1.6),(0,.1,0),'Metal')]
components['Column']=[panel((.9,10.8,.9),(0,5.4,0),'Navy'),panel((1.45,.55,1.45),(0,.3,0),'Dark'),
    panel((1.35,.5,1.35),(0,10.55,0),'Metal'),panel((.22,6.9,.12),(0,5.4,-.5),'Cyan')]
components['WallPanel']=[panel((7.15,10.6,.65),(0,5.5,0),'Navy'),panel((6.65,7.1,.3),(0,6.7,-.42)),
    panel((6.65,2.4,.35),(0,1.8,-.43),'Metal'),panel((5.8,.09,.06),(0,3.15,-.64),'Orange')]
for y in (1.1,1.35,1.6): components['WallPanel'].append(panel((2,.09,.08),(1.2,y,-.66),'Dark'))
components['Window']=[panel((7.15,3.1,.7),(0,1.8,0),'Navy'),panel((6.6,2.5,.3),(0,1.8,-.4)),
    panel((7.15,.6,.7),(0,10.5,0),'Navy'),panel((.45,7,.7),(-3.3,6.6,0),'Navy'),
    panel((.45,7,.7),(3.3,6.6,0),'Navy'),part('Panel',(6.2,6.5,.18),(0,6.6,0),'Glass',alpha=.42),
    panel((6,.075,.08),(0,3.45,-.4),'Cyan')]
components['Corner']=[cylinder(.72,10.8,(0,5.4,0),'White'),cylinder(.8,.55,(0,.35,0),'Navy'),
    cylinder(.8,.5,(0,10.5,0),'Navy'),panel((.12,6,.12),(.57,6,-.57),'Orange')]
components['DoorFrame']=[panel((1,10.5,1.3),(-4,5.25,0),'Navy'),panel((1,10.5,1.3),(4,5.25,0),'Navy'),
    panel((9,1.2,1.4),(0,10.1,0)),panel((7,.16,.14),(0,9.3,-.8),'Cyan'),
    panel((.3,1.5,.14),(-4,5,-.75),'Orange'),panel((.3,1.5,.14),(4,5,-.75),'Orange')]
components['EntranceJamb']=[panel((2.8,10.6,.65),(0,5.5,0),'Navy'),panel((2.4,9,.3),(0,5.5,-.4)),
    panel((1.8,.08,.1),(0,2,-.6),'Orange'),panel((.08,5,.08),(0,6,-.6),'Cyan')]
components['SlidingDoor']=[panel((3.45,8.5,.38),(0,4.5,0),'Navy'),panel((2.95,6.9,.2),(0,4.7,-.28)),
    panel((.08,6.1,.06),(1.3,4.7,-.42),'Cyan'),part('Panel',(1.3,1.2,.12),(0,6,-.42),'Glass',alpha=.42)]
components['RoofPanel']=[panel((7.6,.55,6.6),(0,0,0),'Navy'),panel((7.15,.3,6.1),(0,.4,0)),
    panel((6.4,.035,.09),(0,.59,2.6),'Metal')]
components['RoofBeam']=[panel((7.6,.7,.8),(0,0,0),'Navy'),panel((6.7,.09,.14),(0,-.4,0),'Cyan')]
components['RoofGable']=[part('Arch',(30,2.4,.55),(0,0,0),'White')]
components['RoofVent']=[panel((4,1.1,3),(0,.5,0),'Navy'),panel((3.5,.3,2.5),(0,1.15,0),'Metal')]
for x in np.linspace(-1.4,1.4,8): components['RoofVent'].append(panel((.13,.2,2.1),(float(x),1.4,0),'Dark'))
components['Antenna']=[panel((2.2,.5,2.2),(0,.25,0),'Navy'),cylinder(.14,3.5,(0,2,0),'Metal'),
    cylinder(.28,.35,(0,3.9,0),'Cyan'),hoop(1.05,.1,(0,2.5,0),'White',(0,0,25)),
    cylinder(.8,.12,(0,2.5,0),'Navy',(0,0,25))]
components['ExteriorLight']=[panel((.5,1.2,.5),(0,0,0),'Navy'),panel((.3,.8,.12),(0,0,-.32),'Cyan')]
components['Pipe']=[cylinder(.16,3,(0,1.5,0),'Metal'),cylinder(.16,1.64,(.78,3.03,0),'Metal',(0,0,90)),
    cylinder(.25,.3,(0,.3,0),'Orange'),hoop(.23,.08,(1.5,3,0),'Navy',(0,0,90))]
components['Mechanical']=[panel((1.6,1.8,.12),(0,0,0),'Navy'),panel((1.2,.08,.04),(0,.5,-.09),'Cyan')]
components['Collector']=[panel((6,.65,4.2),(0,.35,0),'Navy'),panel((2.9,6.7,3.2),(-1.25,4,0)),
    panel((2.6,6.7,1),(1.4,4,.9),'Navy'),
    panel((5,1.2,3.5),(0,7.6,0),'Navy'),hoop(1.25,.2,(-1.3,3.2,-1.95),'Orange',(90,0,0)),
    cylinder(1.05,.3,(-1.3,3.2,-1.8),'Dark',(90,0,0)),
    cylinder(.83,4.6,(1.5,4.3,-1.2),'Glass',alpha=.52),cylinder(.36,4,(1.5,4.3,-1.2),'Metal'),
    hoop(.86,.14,(1.5,2,-1.2),'Navy'),hoop(.86,.14,(1.5,6.6,-1.2),'Cyan'),
    panel((2.2,1.3,.2),(-1.3,5.8,-1.75),'Dark'),panel((1.8,.08,.05),(-1.3,5.9,-1.89),'Cyan'),
    panel((4.4,.18,.1),(0,1.1,-2.17),'Orange')]
for x in np.linspace(-1.8,1.8,7): components['Collector'].append(panel((.16,.55,.2),(float(x),7.6,-1.85),'Dark'))
components['PurchasePad']=[cylinder(2.35,.24,(0,.12,0),'Navy'),cylinder(2.05,.12,(0,.3,0),'Dark'),
    cylinder(1.85,.08,(0,.41,0),'Green'),hoop(2.17,.09,(0,.32,0),'Green')]
for a in range(0,360,90):
    angle=math.radians(a)
    components['PurchasePad'].append(panel((.15,.035,.7),(1.7*math.sin(angle),.46,1.7*math.cos(angle)),'White',(0,a,0)))

# Assembly entries are reusable components in a single tangent coordinate frame.
assemblies={name:[] for name in ('Floor','Walls','Roof','Collector')}
def place(stage,name,p,r=(0,0,0),order=0):
    assemblies[stage].append(dict(component=name,position=list(p),rotation=list(r),order=order))
for x in (-11.25,-3.75,3.75,11.25):
    for z in (-9.75,-3.25,3.25,9.75): place('Floor','FloorPlate',(x,0,z),order=2)
    for z in (-13,13): place('Floor','EdgeTrim',(x,.1,z),order=3)
for x in (-15,15):
    for z in (-9.75,-3.25,3.25,9.75): place('Floor','EdgeTrim',(x,.1,z),(0,90,0),3)
for x in (-14,14):
    for z in (-12,0,12): place('Floor','Support',(x,-.4,z),order=0)
for x in (-15,15):
    for z in (-13,13): place('Walls','Corner',(x,.5,z))
    for z in (-9.75,-3.25,3.25,9.75): place('Walls','Window' if abs(z)<5 else 'WallPanel',(x,.5,z),(0,90 if x<0 else -90,0),2)
    for z in (-6.5,6.5): place('Walls','Column',(x,.5,z),order=1)
for x in (-11.25,-3.75,3.75,11.25): place('Walls','Window',(x,.5,13),(0,180,0),2)
for x in (-11,11): place('Walls','WallPanel',(x,.5,-13),order=2)
for x in (-6,6): place('Walls','EntranceJamb',(x,.5,-13),order=2)
place('Walls','DoorFrame',(0,.5,-13),order=4)
for x in (-1.75,1.75): place('Walls','SlidingDoor',(x,.5,-13),order=4)
for x in (-5,5): place('Walls','ExteriorLight',(x,8,-13.9),order=5)
for x in (-11.25,-3.75,3.75,11.25):
    y=13.5-2*(x/15)**2
    angle=math.degrees(math.atan(-4*x/225))
    for z in (-9.75,-3.25,3.25,9.75): place('Roof','RoofPanel',(x,y,z),(0,0,angle),2)
    for z in (-13,0,13): place('Roof','RoofBeam',(x,y-.3,z),(0,0,angle),1)
place('Roof','RoofVent',(-6,14,2),order=3)
place('Roof','RoofVent',(6,14,2),order=3)
place('Roof','Antenna',(0,14,8),order=4)
for z in (-13,13): place('Roof','RoofGable',(0,11.2,z),order=2)
place('Collector','Collector',(0,.5,0),order=2)
place('Collector','Pipe',(-3.3,.5,.5),order=3)

def transform(p):
    rx,ry,rz=np.radians(p['rotation'])
    t=trimesh.transformations.euler_matrix(rx,ry,rz,axes='sxyz')
    t[:3,3]=p['position']
    return t

def geometry(p,high):
    sx,sy,sz=p['size']; seg=96 if high else 32
    if p['shape']=='Cylinder':
        m=trimesh.creation.cylinder(radius=sx/2,height=sy,sections=seg)
        m.apply_transform(trimesh.transformations.rotation_matrix(math.pi/2,[1,0,0]))
    elif p['shape']=='Ring':
        m=torus(sx/2,sy,seg,12 if high else 6,'y',(0,0,0))
    elif p['shape']=='Arch':
        v=[]; f=[]; steps=48 if high else 16
        for x in np.linspace(-sx/2,sx/2,steps+1):
            top=sy-2*(x/(sx/2))**2
            v.extend([[x,0,-sz/2],[x,top,-sz/2],[x,0,sz/2],[x,top,sz/2]])
        for i in range(steps):
            a=i*4
            for b,c,d,e in [(a,a+4,a+5,a+1),(a+2,a+3,a+7,a+6),
                            (a+1,a+5,a+7,a+3),(a,a+2,a+6,a+4)]:
                f.extend([[b,c,d],[b,d,e]])
        f.extend([[0,1,2],[1,3,2],[steps*4,steps*4+2,steps*4+1],[steps*4+1,steps*4+2,steps*4+3]])
        m=mesh(v,f); m.fix_normals()
    else:
        radius=min(sx,sy)*.16
        points=rounded_loop(sx,sy,radius,10 if high else 3)
        v=[[x,y,z] for z in (-sz/2,sz/2) for x,y in points]
        count=len(points); f=[]
        v.extend([[0,0,-sz/2],[0,0,sz/2]])
        for i in range(count):
            j=(i+1)%count
            f.extend([[i,j,count+i],[j,count+j,count+i],[count*2,j,i],[count*2+1,count+i,count+j]])
        m=mesh(v,f)
        m.fix_normals()
    m.apply_transform(transform(p))
    m.update_faces(m.nondegenerate_faces()); m.remove_unreferenced_vertices()
    return m

def build(high):
    result={}
    for name,recipe in components.items():
        result[name]=[(p['color'],p['alpha'],geometry(p,high)) for p in recipe]
    return result

def component_scene(parts):
    scene=trimesh.Scene(); bounds={}; counts={}
    for component,items in parts.items():
        grouped={}
        for color,alpha,m in items: grouped.setdefault((color,alpha),[]).append(m)
        for (color,alpha),meshes in grouped.items():
            m=trimesh.util.concatenate(meshes)
            name=component+'__'+color
            rgba=COLORS[color]+[round((1-alpha)*255)]
            m.visual=TextureVisuals(material=PBRMaterial(name=color,baseColorFactor=rgba,roughnessFactor={'Glass':.20,'Metal':.36,'Dark':.64}.get(color,.49),
                metallicFactor=.62 if color=='Metal' else .12,alphaMode='BLEND' if alpha else 'OPAQUE'))
            scene.add_geometry(m,geom_name=name,node_name=name)
            counts[name]=len(m.faces)
            bounds[name]={'center':m.bounds.mean(axis=0).tolist(),'size':m.extents.tolist(),'alpha':alpha,'color':color}
    return scene,counts,bounds

def export(parts,label):
    scene,counts,bounds=component_scene(parts)
    scene.export(OUT/f'Dustfall_Base_Modules_{label}.glb',include_normals=True)
    return counts,bounds

def lua(v):
    if isinstance(v,dict): return '{'+','.join('['+json.dumps(k)+']='+lua(x) for k,x in v.items())+'}'
    if isinstance(v,(list,tuple)): return '{'+','.join(lua(x) for x in v)+'}'
    return json.dumps(v,separators=(',',':'))

def render_faces(tris,width,height):
    # Per-pixel depth avoids painter-order artifacts across large panel faces.
    coordinates=np.concatenate([t[1] for t in tris]); lo=coordinates.min(axis=0); hi=coordinates.max(axis=0)
    scale=min((width*.92)/(hi[0]-lo[0]),(height*.88)/(hi[1]-lo[1]))
    pixels=np.empty((height,width,3),dtype=float); pixels[:]=[15,24,38]
    depth_buffer=np.full((height,width),-np.inf)
    for depths,points,c in sorted(tris,key=lambda t:float(t[0].mean())):
        points=(points-(lo+hi)/2)*scale+[width/2,height*.525]
        xmin,ymin=np.maximum(np.floor(points.min(axis=0)).astype(int),[0,0])
        xmax,ymax=np.minimum(np.ceil(points.max(axis=0)).astype(int),[width-1,height-1])
        if xmax<xmin or ymax<ymin: continue
        xx,yy=np.meshgrid(np.arange(xmin,xmax+1)+.5,np.arange(ymin,ymax+1)+.5)
        a,b,d=points
        denominator=(b[1]-d[1])*(a[0]-d[0])+(d[0]-b[0])*(a[1]-d[1])
        if abs(denominator)<1e-8: continue
        u=((b[1]-d[1])*(xx-d[0])+(d[0]-b[0])*(yy-d[1]))/denominator
        v=((d[1]-a[1])*(xx-d[0])+(a[0]-d[0])*(yy-d[1]))/denominator
        w=1-u-v
        z=u*depths[0]+v*depths[1]+w*depths[2]
        db=depth_buffer[ymin:ymax+1,xmin:xmax+1]
        visible=(u>=0)&(v>=0)&(w>=0)&(z>db)
        patch=pixels[ymin:ymax+1,xmin:xmax+1]
        alpha=c[3]/255
        patch[visible]=patch[visible]*(1-alpha)+np.array(c[:3])*alpha
        db[visible]=z[visible]
    return Image.fromarray(np.clip(pixels,0,255).astype('uint8'))

def preview(parts):
    tris=[]; eye=np.array([.9,.75,-1]); eye/=np.linalg.norm(eye)
    right=np.cross([0,1,0],eye); right/=np.linalg.norm(right); up=np.cross(eye,right)
    light=np.array([-.3,.9,-.7]); light/=np.linalg.norm(light)
    assembled=trimesh.Scene()
    for stage,entries in assemblies.items():
        for i,entry in enumerate(entries):
            for j,(color,alpha,source) in enumerate(parts[entry['component']]):
                m=source.copy(); m.apply_transform(transform(entry))
                if stage=='Collector': m.apply_translation((8,0,5))
                # Render the roof apart to show the habitat's modules/interior.
                if stage=='Roof': m.apply_translation((0,8,0))
                m.visual=TextureVisuals(material=PBRMaterial(baseColorFactor=COLORS[color]+[round((1-alpha)*255)],roughnessFactor=.6))
                assembled.add_geometry(m,node_name=f'{stage}_{i}_{j}')
                xy=np.stack([m.vertices@right,-m.vertices@up],axis=1)
                depth=m.vertices@eye
                for face,n in zip(m.faces,m.face_normals):
                    shade=.55+.45*max(0,float(n@light))
                    rgba=tuple(round(c*shade) for c in COLORS[color])+(round((1-alpha)*255),)
                    tris.append((depth[face],xy[face],rgba))
    image=render_faces(tris,1400,1000)
    draw=ImageDraw.Draw(image)
    draw.text((30,25),'DUSTFALL / MODULAR LUNAR HABITAT - EXPLODED ROOF VIEW',fill=(232,237,240))
    image.save(OUT/'Dustfall_Base_Preview.png')
    assembled.export(OUT/'Dustfall_Base_Assembly_Exploded.glb',include_normals=True)

if __name__=='__main__':
    high,game=build(True),build(False)
    hc,_=export(high,'Source'); gc,bounds=export(game,'GameReady')
    preview(game)
    shared=ROOT/'src/base/shared'; shared.mkdir(parents=True,exist_ok=True)
    (shared/'BaseRecipes.luau').write_text('-- Generated by tools/build_base.py. Native geometry fallback + import bounds.\nreturn '+lua({'components':components,'assemblies':assemblies,'colors':COLORS,'bounds':bounds})+'\n')
    manifest={'components':len(components),'source_triangles':sum(hc.values()),'game_triangles':sum(gc.values()),
        'game_mesh_triangles':gc,'assembly_components':{k:len(v) for k,v in assemblies.items()},
        'generated':['GLB source','GLB gameplay modules','GLB exploded assembly','PNG preview','Luau recipes'],
        'unavailable':['Blender source','FBX','baked normal maps']}
    (OUT/'manifest.json').write_text(json.dumps(manifest,indent=2))
    print(json.dumps(manifest,indent=2))
