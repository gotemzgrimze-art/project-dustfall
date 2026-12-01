"""Render the exported gameplay meshes with the station pipeline's CPU depth buffer."""
from pathlib import Path
import colorsys
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont
from build_base import ROOT, assemblies, render_faces, transform

assets = ROOT / 'assets'
out = assets / 'production'
out.mkdir(exist_ok=True)
def scene(pattern):
    path, = assets.glob(pattern)
    return trimesh.load(path, force='scene')

def view(model, eye=(.9,.44,-.82), size=(540,390), rgb=False):
    eye=np.array(eye,dtype=float); eye/=np.linalg.norm(eye)
    right=np.cross([0,1,0],eye); right/=np.linalg.norm(right)
    up=np.cross(eye,right)
    light=np.array([.55,.75,-.36])
    center=model.bounds.mean(axis=0)
    distance=np.linalg.norm(model.extents)*3
    tris=[]
    for node in model.graph.nodes_geometry:
        if node=='DustFill': continue
        matrix,key=model.graph[node]; m=model.geometry[key].copy(); m.apply_transform(matrix)
        material=m.visual.material
        rgba=material.baseColorFactor.copy()
        if rgb and node.startswith('RGB'):
            hue=.08+(.28 if 'Strips' in node else .55 if 'Nozzle' in node else 0)
            rgba[:3]=np.array(colorsys.hsv_to_rgb(hue,.58,.96))*255
        v=m.vertices-center
        xy=np.column_stack((v@right,-v@up)); depth=v@eye
        if not np.allclose(eye,(1,0,0)):
            reciprocal=1/(distance-depth)
            xy*=distance*reciprocal[:,None]
            depth=reciprocal
        shade=np.clip(.57+.40*(m.face_normals@light)+.12*np.maximum(0,m.face_normals@eye)**8,.35,1)
        colors=np.column_stack((shade[:,None]*rgba[:3],np.full(len(shade),rgba[3])))
        tris.extend(zip(depth[m.faces],xy[m.faces],colors))
    return render_faces(tris,*size)

def sheet(name,cards,cols):
    width,height=cards[0][1].size
    canvas=Image.new('RGB',(cols*width,((len(cards)+cols-1)//cols)*(height+44)),(15,24,38))
    draw=ImageDraw.Draw(canvas)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',20)
    for i,(label,img) in enumerate(cards):
        x=i%cols*width; y=i//cols*(height+44)
        canvas.paste(img,(x,y)); draw.text((x+24,y+height),label,font=font,fill=(211,230,236))
    canvas.save(out/name)

vac=[scene(f'**/Dustfall_MK{i}_GameReady.glb') for i in range(1,6)]
premium=scene('**/Prismatic*GameReady.glb')
sheet('VacuumLineup.png',[(f'MK{i}',view(m)) for i,m in enumerate(vac,1)]+[('Prismatic Cyclone X',view(premium,rgb=True))],3)
modules=scene('**/Dustfall_Base_Modules_GameReady.glb')
station=trimesh.Scene()
collector=trimesh.Scene()
for stage,entries in assemblies.items():
    for entry in entries:
        for key,m in modules.geometry.items():
            if key.split('__')[0]!=entry['component']: continue
            matrix=transform(entry)
            if stage=='Collector':
                collector.add_geometry(m,transform=matrix.copy())
                matrix[:3,3]+=[8,0,5]
            station.add_geometry(m,transform=matrix)
sheet('StationAndRover.png',[(label,view(model)) for label,model in [
    ('Starter station',station),('R1 / six-wheel sweeper',scene('**/Dustfall_R1_GameReady.glb')),
    ('Robot garage',scene('**/Dustfall_Garage_GameReady.glb')),('Equipment workstation',scene('**/Dustfall_VacuumShop_GameReady.glb')),
    ('Contracts console',scene('**/Dustfall_MissionTerminal_GameReady.glb')),
    ('Collection station',collector)]],3)
# Close-up of the external shell and filter. Keep the original parts in authored position.
chamber=trimesh.Scene()
master=scene('**/Prismatic*HighDetail.glb')
for name in ('LargeChamber','PleatedInternalFilter','ChamberCyanRefractionRim'):
    chamber.add_geometry(master.geometry[name],geom_name=name,node_name=name)
detail=view(chamber,(1,.28,-.28))
sheet('VacuumDetail.png',[('MK1 / side profile',view(vac[0],(1,0,0))),('Prismatic / operating light phase',view(premium,(1,.38,.83),rgb=True)),('Chamber / filter detail',detail)],3)
