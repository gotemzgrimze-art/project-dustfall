"""Generate original lunar-event props with the existing Dustfall base mesh pipeline.

Run: .venv/bin/python tools/build_event_props.py
The exported GLBs are import candidates; Studio upload is a separate manual step.
"""
from pathlib import Path
import json
import math
from build_base import panel, cylinder, hoop, component_scene, geometry

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/events'
OUT.mkdir(parents=True,exist_ok=True)

def disk(radius,y,color='Navy',height=.18): return cylinder(radius,height,(0,y,0),color)
def lamp(y=2.5): return [cylinder(.09,1,(0,y,0),'Metal'),cylinder(.21,.2,(0,y+.55,0),'Cyan'),hoop(.27,.05,(0,y+.32,0),'White')]
def base(): return [disk(1.85,.12),disk(1.6,.27,'White',.16),hoop(1.68,.08,(0,.36,0),'Orange')]
def vents(y=1.4,z=-1.1): return [panel((.1,.12,.12),(x,y,z),'Dark') for x in (-.75,-.5,-.25,0,.25,.5,.75)]
def pod():
 p=base()+[cylinder(1.12,2.7,(0,1.7,0),'White'),cylinder(1.19,.32,(0,2.9,0),'Navy'),
   cylinder(.75,.9,(0,3.15,0),'Orange'),hoop(1.14,.08,(0,1.6,0),'Navy'),
   panel((1.1,.78,.1),(0,1.8,-1.1),'Dark'),panel((.85,.45,.06),(0,1.82,-1.17),'Cyan')]
 for a in range(0,360,120):
  rad=math.radians(a);x,z=math.sin(rad)*1.45,math.cos(rad)*1.45
  p += [panel((.34,1.35,.5),(x,.75,z),'Navy',(0,a,18)),disk(.3,.08,'Dark',.12)]
 p+=vents(1.2,-1.14)
 return p
def meteor(gold=True):
 p=[disk(1.55,.08,'Dark'),cylinder(1.18,1.5,(0,.95,0),'Metal'),
  hoop(1.23,.17,(0,1.22,0),'Orange' if gold else 'Cyan',(22,0,10)),
  hoop(.83,.11,(0,1.7,0),'Navy',(8,0,-19)),cylinder(.55,.65,(0,1.9,0),'Orange' if gold else 'Metal')]
 for a in range(0,360,60):
  rad=math.radians(a)
  p.append(panel((.35,.9,.42),(math.sin(rad)*1.15,1.1,math.cos(rad)*1.15),'Navy',(0,a,20)))
 return p
def probe():
 p=base()+[panel((2.3,1.3,1.75),(0,1.15,0),'White'),panel((1.85,.65,.1),(0,1.2,-.92),'Dark'),
  panel((1.4,.13,.05),(0,1.25,-1),'Cyan'),cylinder(.14,2,(.65,2.4,.45),'Metal'),
  hoop(.65,.06,(.65,3.4,.45),'Cyan',(0,0,25))]
 for x in (-2.2,2.2):
  p += [panel((2.2,.13,1.25),(x,1.2,0),'Navy'),panel((1.9,.04,1.05),(x,1.3,0),'Dark'),
   panel((.05,.04,1.05),(x,1.34,0),'Cyan')]
 p+=vents(.7,-.9)
 return p
def vein():
 p=[disk(1.8,.03,'Dark')]
 for i in range(9):
  a=i*2.4;radius=.22+math.sqrt(i)*.42
  x,z=math.sin(a)*radius,math.cos(a)*radius
  p.append(cylinder(.27+.08*(i%3),.6+.27*(i%4),(x,.48+.12*(i%4),z),'Metal',(17,0,13)))
  p.append(hoop(.32,.05,(x,.65,z),'Cyan',(0,12,22)))
 return p
def rover():
 p=[panel((3.5,.7,2),(0,1.1,0),'Navy'),panel((3.05,.58,1.75),(0,1.57,0),'White'),
  panel((2.5,.13,.12),(0,1.5,-1.03),'Orange'),cylinder(.55,.5,(0,1.4,-1.25),'Dark',(90,0,0)),
  hoop(.56,.08,(0,1.4,-1.55),'Cyan',(90,0,0))]
 for x in (-1.75,1.75):
  for z in (-.78,.78):
   p += [cylinder(.6,.3,(x,.62,z),'Dark',(0,0,90)),cylinder(.37,.31,(x,.62,z),'Metal',(0,0,90))]
 p+=lamp(2.25)
 return p
def satellite():
 p=base()+[cylinder(.78,2.25,(0,1.55,0),'White'),hoop(.8,.1,(0,1.8,0),'Orange'),
  panel((1.2,.65,.1),(0,1.65,-.8),'Dark'),panel((.9,.1,.06),(0,1.7,-.9),'Cyan')]
 for x in (-2.2,2.2):
  p += [panel((2.8,.12,1.7),(x,1.85,0),'Navy'),panel((2.5,.04,1.45),(x,1.94,0),'Dark')]
  for z in (-.35,.35): p.append(panel((2.4,.05,.04),(x,1.98,z),'Cyan'))
 p+=lamp(3.4)
 return p
def core():
 p=base()+[cylinder(1.4,2.4,(0,1.7,0),'Dark'),cylinder(.8,2.55,(0,1.75,0),'Metal'),
  hoop(1.45,.15,(0,1.15,0),'Orange',(18,0,0)),hoop(1.45,.15,(0,2.35,0),'Cyan',(-18,0,0))]
 for a in range(0,360,45):
  rad=math.radians(a)
  p.append(panel((.22,2.3,.47),(math.sin(rad)*1.3,1.65,math.cos(rad)*1.3),'Navy',(0,a,0)))
 p+=lamp(3.7)
 return p
def transmitter():
 p=base()+[panel((1.45,1.25,1.45),(0,1.05,0),'White'),panel((1.1,.8,.1),(0,1.05,-.78),'Dark'),
  panel((.75,.09,.06),(0,1.15,-.85),'Cyan'),cylinder(.16,3.6,(0,3,0),'Metal'),
  hoop(.65,.07,(0,4.3,0),'Cyan',(18,0,0)),hoop(.5,.07,(0,3.6,0),'White',(0,0,20))]
 return p
def scan():
 p=base()+[cylinder(.75,1.45,(0,1.1,0),'White'),cylinder(.52,.18,(0,1.9,0),'Dark'),
  hoop(1.1,.11,(0,2.1,0),'Cyan',(23,0,0)),hoop(.9,.09,(0,2.4,0),'Metal',(0,0,35)),
  panel((1.15,.72,.1),(0,1,-.77),'Dark'),panel((.9,.07,.05),(0,1.13,-.84),'Cyan')]
 return p
def beacon():
 p=base()+[cylinder(1.08,2.7,(0,1.65,0),'Navy'),cylinder(.75,2.45,(0,1.75,0),'Glass',alpha=.35),
  cylinder(.55,1.8,(0,1.8,0),'Cyan'),hoop(1.25,.12,(0,3.1,0),'Orange',(10,0,0)),
  hoop(1.38,.1,(0,2.2,0),'Cyan',(0,0,20))]
 p+=lamp(4)
 return p

recipes={
 'SupplyPod':pod(),'GoldenMeteor':meteor(True),'ResearchProbe':probe(),'SilverVein':vein(),
 'LostRover':rover(),'MeteorFragment':meteor(False),'MiningSatellite':satellite(),
 'AncientCore':core(),'GhostTransmitter':transmitter(),'ScanStation':scan(),'ResearchBeacon':beacon(),
}
manifest={'pipeline':'tools/build_base.py geometry and PBR materials','models':{}}
for name,recipe in recipes.items():
 item={}
 for high,label in ((True,'Source'),(False,'GameReady')):
  scene,counts,bounds=component_scene({name:[(part['color'],part['alpha'],geometry(part,high)) for part in recipe]})
  filename=f'Dustfall_{name}_{label}.glb'
  scene.export(OUT/filename,include_normals=True)
  item[label.lower()]={'file':f'assets/events/{filename}','triangles':sum(counts.values()),'parts':len(recipe),
                     'meshes':list(counts),'bounds':bounds}
 manifest['models'][name]=item
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2))
print('Exported',len(recipes),'event props and',len(recipes)*2,'GLB files')
