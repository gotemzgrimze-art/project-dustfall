"""CPU preview sheet of the actual exported event GLBs."""
from pathlib import Path
import json
import numpy as np
import trimesh
from PIL import Image,ImageDraw
from build_base import render_faces

root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'assets/events/manifest.json').read_text())
eye=np.array([.8,.48,-.72]);eye/=np.linalg.norm(eye)
right=np.cross([0,1,0],eye);right/=np.linalg.norm(right)
up=np.cross(eye,right)
light=np.array([-.35,.85,-.4]);light/=np.linalg.norm(light)
cards=[]
for name,entry in manifest['models'].items():
    model=trimesh.load(root/entry['gameready']['file'],force='scene')
    center=model.bounds.mean(axis=0)
    tris=[]
    for node in model.graph.nodes_geometry:
        matrix,key=model.graph[node]
        mesh=model.geometry[key].copy();mesh.apply_transform(matrix)
        rgba=mesh.visual.material.baseColorFactor
        vertices=mesh.vertices-center
        xy=np.column_stack((vertices@right,-vertices@up))
        depth=vertices@eye
        shade=np.clip(.56+.44*(mesh.face_normals@light),.3,1)
        colors=np.column_stack((shade[:,None]*rgba[:3],np.full(len(shade),rgba[3])))
        tris.extend(zip(depth[mesh.faces],xy[mesh.faces],colors))
    cards.append((name,render_faces(tris,330,260)))
out=Image.new('RGB',(4*330,3*292),(15,24,38))
draw=ImageDraw.Draw(out)
for index,(name,image) in enumerate(cards):
    x=(index%4)*330;y=(index//4)*292
    out.paste(image,(x,y));draw.text((x+12,y+265),name,fill=(210,229,240))
path=root/'assets/events/EventPropsPreview.png'
out.save(path)
print(path)
