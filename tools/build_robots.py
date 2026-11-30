"""Original modular rover/garage GLBs and runtime recipes. No uploaded IDs.
Run .venv/bin/python tools/build_robots.py (trimesh/numpy/Pillow).
"""
from pathlib import Path
import json
import trimesh
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals
from build_base import panel,cylinder,hoop,part,geometry,COLORS,lua

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/robots';OUT.mkdir(parents=True,exist_ok=True)
components={}
components['R1Body']=[panel((3.5,.5,4.1),(0,1,0),'Navy'),panel((1.55,1.25,3.1),(-.85,1.7,.1)),
 panel((1.6,.2,2.5),(-.8,2.45,.25)),panel((2.3,.5,.8),(0,1,-2.15),'Navy'),
 panel((2,.18,.4),(0,.82,-2.62),'Dark'),panel((2.3,.12,.12),(0,1.03,-2.65),'Orange'),
 panel((.55,.35,2.2),(0,1.45,-.1),'Navy'),panel((.1,.3,1.9),(1.72,1.7,0),'Orange'),
 panel((.1,.3,1.9),(-1.72,1.7,0),'Orange'),panel((1.2,.5,.08),(0,2.05,-1.49),'Navy'),
 cylinder(.35,.12,(0,2.6,-.3),'Dark'),cylinder(.18,.18,(0,2.7,-.3),'Cyan'),
 cylinder(.54,1.55,(.75,1.68,.45),'Glass',alpha=.55),cylinder(.11,1.4,(.75,1.68,.45),'Metal'),
 hoop(.56,.07,(.75,.92,.45),'Navy'),hoop(.56,.07,(.75,2.48,.45),'Cyan')]
for x in (-1.2,1.2):
 components['R1Body'] += [panel((.5,.24,.12),(x,1.55,-1.54),'Cyan'),panel((.5,.14,.12),(x,1.45,1.62),'Orange')]
for z in (-1.2,0,1.2):
 components['R1Body'] += [cylinder(.14,3.8,(0,.95,z),'Metal',(0,0,90))]
for z in (-.9,-.5,-.1,.3,.7):
 components['R1Body'].append(panel((.7,.08,.14),(-.75,2.37,z),'Dark'))
for x in (-1.5,1.5):
 for z in (-1.2,0,1.2):components['R1Body'].append(cylinder(.12,.13,(x,2.15,z),'Metal'))
components['R1Wheel']=[cylinder(.65,.48,(0,0,0),'Dark',(0,0,90)),cylinder(.4,.52,(0,0,0),'Navy',(0,0,90)),
 cylinder(.18,.56,(0,0,0),'Orange',(0,0,90))]
for angle in range(0,360,45):components['R1Wheel'].append(panel((.52,.09,.18),(0,0,0),'Metal',(angle,0,0)))
components['R1Sensor']=[cylinder(.28,.18,(0,0,0),'Navy'),panel((.85,.3,.35),(0,.18,0),'Dark'),panel((.45,.12,.06),(0,.18,-.2),'Cyan')]
components['R1Fan']=[cylinder(.3,.08,(0,0,0),'Navy',(90,0,0)),cylinder(.1,.12,(0,0,0),'Cyan',(90,0,0))]
for angle in (0,60,120,180,240,300):components['R1Fan'].append(panel((.52,.08,.05),(0,0,0),'Metal',(0,0,angle)))
components['GarageFoundation']=[panel((22,.6,18),(0,-.1,0),'Navy'),panel((20.5,.18,16.5),(0,.3,0),'Metal')]
for x in (-8,-4,0,4,8):components['GarageFoundation'].append(panel((.05,.025,16),(x,.41,0),'Navy'))
for x in (-8,8):components['GarageFoundation'].append(panel((.15,.04,14),(x,.44,0),'Cyan'))
for x in (-9,9):
 for z in (-7,7):components['GarageFoundation'] += [cylinder(.5,1.5,(x,-.7,z),'Dark'),hoop(.6,.09,(x,-.1,z),'Orange')]
components['GarageFrame']=[]
for x in (-10.5,10.5):
 for z in (-8.5,0,8.5):components['GarageFrame'] += [cylinder(.5,9,(x,4.9,z),'Navy'),panel((1.2,.4,1.2),(x,.8,z),'Dark'),panel((.12,3,.14),(x,5,z-.6),'Orange')]
components['GarageFrame'] += [panel((22,1,1.2),(0,9.4,-8.5)),panel((9,.12,.16),(0,8.7,-9.2),'Cyan')]
components['GaragePanels']=[]
for x in (-10.5,10.5):
 for z in (-5.6,0,5.6):
  components['GaragePanels'] += [panel((.7,7.8,5.3),(x,4.7,z)),panel((.12,1.8,4.7),(x+( -.42 if x<0 else .42),2,z),'Navy')]
components['GaragePanels'] += [panel((21,8,.6),(0,4.8,8.5)),panel((4.8,7.8,.7),(-8,4.7,-8.5)),panel((4.8,7.8,.7),(8,4.7,-8.5))]
for x in (-7.7,7.7):
 components['GaragePanels'] += [panel((3,.14,.1),(x,2,-8.92),'Orange'),panel((2.7,2.1,.1),(x,5.7,-8.94),'Navy')]
components['GarageRoof']=[]
for x in (-8.25,-2.75,2.75,8.25):
 components['GarageRoof'] += [panel((5.6,.7,18),(x,10.2-1.1*(x/11)**2,0),'Navy',(0,0,-x*1.1)),panel((5.2,.3,17.6),(x,10.7-1.1*(x/11)**2,0),'White',(0,0,-x*1.1))]
components['GarageRoof'] += [panel((4,.7,3),(5,11,3),'Navy'),cylinder(.14,3,(-5,12,4),'Metal'),hoop(.65,.08,(-5,12.7,4),'White'),cylinder(.2,.2,(-5,13.6,4),'Cyan')]
for x in (3.7,4.2,4.7,5.2,5.7,6.2):components['GarageRoof'].append(panel((.16,.16,2.4),(x,11.45,3),'Dark'))
components['GarageDoor']=[panel((10.7,7.8,.35),(0,4.6,-8.7),'Navy')]
for y in (1.5,2.7,3.9,5.1,6.3,7.5):components['GarageDoor'] += [panel((10.1,1,.25),(0,y,-8.96)),panel((8,.06,.08),(0,y-.4,-9.12),'Metal')]
components['GarageDoor'].append(panel((2.7,.18,.1),(0,4.2,-9.2),'Cyan'))
components['GarageDock']=[panel((5,.12,6),(0,.5,3),'Navy'),panel((4.5,.04,.14),(0,.59,5.4),'Cyan'),panel((2,1.5,.8),(0,1.3,6.7),'White'),
 panel((1.6,.08,.08),(0,1.7,6.22),'Cyan'),panel((2.5,3.5,1),(7,2.25,2),'Navy'),panel((2.1,1.7,.18),(7,3,1.4),'Cyan')]
for x in (-2.2,2.2):components['GarageDock'].append(panel((.12,.05,5.4),(x,.59,3),'Cyan'))
for x in (-8.3,8.3):
 for y in (3,3.4,3.8):components['GaragePanels'].append(panel((.1,.12,3.4),(x, y,7.9),'Dark'))

counts={}
for high,label in ((True,'Source'),(False,'GameReady')):
 scene=trimesh.Scene();counts[label]={}
 for component,recipe in components.items():
  groups={}
  for entry in recipe:groups.setdefault((entry['color'],entry['alpha']),[]).append(geometry(entry,high))
  for (color,alpha),meshes in groups.items():
   m=trimesh.util.concatenate(meshes)
   m.visual=TextureVisuals(material=PBRMaterial(name=color,baseColorFactor=COLORS[color]+[round((1-alpha)*255)],roughnessFactor=.55,metallicFactor=.18,alphaMode='BLEND' if alpha else 'OPAQUE'))
   name=component+'__'+color
   scene.add_geometry(m,node_name=name,geom_name=name)
   counts[label][name]=len(m.faces)
 scene.export(OUT/f'Dustfall_RobotModules_{label}.glb',include_normals=True)
 print(label,sum(counts[label].values()),'triangles',len(scene.geometry),'meshes')
 # Also export an assembled rover with six separate wheel nodes and a garage.
 rover=trimesh.Scene();garage=trimesh.Scene()
 for node in scene.graph.nodes_geometry:
  transform,name=scene.graph[node]
  mesh=scene.geometry[name]
  component=name.split('__')[0]
  if component.startswith('Garage'):
   garage.add_geometry(mesh.copy(),geom_name=name,node_name=name)
  elif component=='R1Body':
   rover.add_geometry(mesh.copy(),geom_name=name,node_name=name)
  elif component=='R1Wheel':
   for side,x in enumerate((-1.95,1.95)):
    for axle,z in enumerate((-1.25,0,1.25)):
     m=mesh.copy();m.apply_translation((x,.65,z))
     rover.add_geometry(m,geom_name=name+f'_{side}_{axle}',node_name=name+f'_{side}_{axle}')
  elif component in ('R1Sensor','R1Fan'):
   m=mesh.copy();m.apply_translation((0,2.8,-.3) if component=='R1Sensor' else (0,1.15,-2.86))
   rover.add_geometry(m,geom_name=name,node_name=name)
 rover.export(OUT/f'Dustfall_R1_{label}.glb',include_normals=True)
 garage.export(OUT/f'Dustfall_Garage_{label}.glb',include_normals=True)
 counts[label]['AssembledR1Total']=sum(len(m.faces) for m in rover.geometry.values())
 counts[label]['AssembledGarageTotal']=sum(len(m.faces) for m in garage.geometry.values())
 print('Assembled R1',counts[label]['AssembledR1Total'],'Garage',counts[label]['AssembledGarageTotal'])

(ROOT/'src/base/shared/RobotRecipes.luau').write_text('-- Generated by tools/build_robots.py.\nreturn '+lua({'colors':COLORS,'components':components})+'\n')
(OUT/'manifest.json').write_text(json.dumps(counts,indent=2)+'\n')
