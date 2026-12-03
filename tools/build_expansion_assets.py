"""Generate original Dustfall lunar-base expansion GLBs from reusable mesh primitives.

The script emits editable source scenes (denser curved components) and optimized
gameplay scenes. It intentionally never creates or assumes Roblox MeshIds.
"""
from pathlib import Path
import json, math
import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets'/'base_expansion'
OUT.mkdir(parents=True,exist_ok=True)
COLORS={
 'White':[232,237,240,255], 'Navy':[50,78,100,255], 'Dark':[37,44,56,255],
 'Cyan':[93,212,208,255], 'Orange':[246,184,93,255], 'Metal':[142,160,174,255],
 'Glass':[169,201,218,112], 'Panel':[30,49,69,255], 'Grey':[104,113,120,255],
 'Gold':[218,176,100,255],
}

class Building:
 def __init__(self,name,high): self.name=name;self.high=high;self.parts=[]
 def box(self,node,size,pos,color,rot=(0,0,0),bevel=0):
  # Bevel language is expressed in the silhouette through layered rounded caps
  # and edge rails while keeping a robust, low-cost box core.
  m=trimesh.creation.box(extents=size)
  rx,ry,rz=np.radians(rot)
  m.apply_transform(trimesh.transformations.euler_matrix(rx,ry,rz,axes='sxyz'))
  m.apply_translation(pos);self._mat(m,color);self.parts.append((node,m))
 def cyl(self,node,radius,height,pos,color,axis='y',sections=None):
  m=trimesh.creation.cylinder(radius=radius,height=height,sections=sections or (64 if self.high else 24))
  # trimesh cylinders are Z-up. Our authored station coordinates are Y-up.
  if axis=='x': m.apply_transform(trimesh.transformations.rotation_matrix(math.pi/2,[0,1,0]))
  elif axis=='y': m.apply_transform(trimesh.transformations.rotation_matrix(-math.pi/2,[1,0,0]))
  elif axis!='z': raise ValueError('Unsupported cylinder axis: '+axis)
  m.apply_translation(pos);self._mat(m,color);self.parts.append((node,m))
 def _mat(self,m,color):
  rgba=COLORS[color]
  m.visual=trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(
   name=color,baseColorFactor=rgba,metallicFactor=.58 if color=='Metal' else .12,
   roughnessFactor=.24 if color in ('Glass','Panel') else .48,alphaMode='BLEND' if rgba[3]<255 else 'OPAQUE'))
 def finish(self):
  scene=trimesh.Scene();groups={}
  for node,m in self.parts: groups.setdefault(node,[]).append(m)
  for node,meshes in groups.items():
   merged=trimesh.util.concatenate(meshes)
   scene.add_geometry(merged,geom_name=node,node_name=node)
  return scene

def rounded_tank(b):
 b.cyl('Silo_TankCore',5.0,17,(0,10,0),'Navy')
 b.cyl('Silo_GlassChamber',4.65,15.8,(0,10.4,0),'Glass')
 for y in (2,3.2,17.8,19):
  b.cyl('Silo_ClampingRing',5.45,.5,(0,y,0),'Metal')
  b.cyl('Silo_SafetyBand',5.5,.14,(0,y+.28,0),'Orange')
 b.cyl('Silo_RoofCap',4.8,1.6,(0,20.3,0),'White')
 b.cyl('Silo_FilterHousing',2.4,2.4,(0,22.1,0),'Navy')
 b.cyl('Silo_FilterTop',2.5,.4,(0,23.5,0),'Cyan')
 for a in range(0,360,45):
  t=math.radians(a);x,z=5.8*math.cos(t),5.8*math.sin(t)
  b.cyl('Silo_SupportLeg',.48,14,(x,8,z),'Metal')
  b.cyl('Silo_Foot',.78,.5,(x,1,z),'Navy')
  b.box('Silo_Strut',(2.2,.28,.38),(x*.76,13,z*.76),'Orange',(0,-a,22))
 for a in range(0,360,30):
  t=math.radians(a);x,z=4.8*math.cos(t),4.8*math.sin(t)
  b.cyl('Silo_FilterRotorBlade',.12,5.5,(x,10,z),'Metal','y')
 for z in (-1.8,-.9,0,.9,1.8): b.box('Silo_LadderRung',(1.2,.13,.16),(-5.9,5+z,-.2),'Orange')
 b.box('Silo_StatusScreen',(2.7,1.6,.18),(0,13,-5.08),'Dark')
 b.box('Silo_StatusGlow',(2.25,.18,.08),(0,13.42,-5.2),'Cyan')
 b.box('Silo_DisplayText',(1.8,.16,.06),(0,12.65,-5.2),'White')
 for y in (5,7,9,11,13): b.box('Silo_TransparentChamberMark',(.3,.08,.07),(2.3,y,-4.95),'Orange')

def solar(b):
 b.cyl('Solar_Foundation',6.8,.9,(0,.5,0),'Navy')
 b.cyl('Solar_Deck',5.9,.32,(0,1.12,0),'White')
 b.cyl('Solar_TowerBase',1.7,1.2,(0,1.8,0),'Orange')
 b.cyl('Solar_PowerCore',1.35,6,(0,5.2,0),'Navy')
 b.cyl('Solar_CoreArmor',1.05,5.3,(0,5.5,0),'White')
 b.cyl('Solar_CyanStatusBand',1.12,.24,(0,7.8,0),'Cyan')
 b.cyl('Solar_UpperRotaryMount',1.65,.42,(0,8.3,0),'Metal')
 for side in (-1,1):
  x=side*9
  b.cyl('Solar_PanelPivot',.68,1.1,(side*3.8,4.8,0),'Orange','x')
  b.box('Solar_ArticulatedArm',(7,.42,.56),(side*6.5,5,0),'Metal',(0,0,-side*14))
  b.box('Solar_ArmConduit',(6.4,.14,.2),(side*6.5,5.32,0),'Orange',(0,0,-side*14))
  b.box('SolarPanel_'+('Left' if side<0 else 'Right'),(10,.42,7),(x,6.35,0),'Navy',(0,0,side*15))
  b.box('Solar_BlueBlackCells',(9.72,.12,6.72),(x,6.63,0),'Panel',(0,0,side*15))
  for k in (-3,-1.5,0,1.5,3): b.box('Solar_CellGrid',(9.7,.045,.055),(x,6.71,k),'Cyan',(0,0,side*15))
  for k in (-4,-2,0,2,4): b.box('Solar_CellGrid',(.055,.045,6.65),(x+k,6.71,0),'Metal',(0,0,side*15))
  b.box('Solar_ArrayEdge',(10.3,.35,.28),(x,6.45,-3.6),'Metal',(0,0,side*15))
 b.box('Solar_Display',(2.4,1.4,.2),(0,4.5,-1.4),'Dark')
 b.box('Solar_DisplayCyan',(2,.12,.08),(0,4.92,-1.54),'Cyan')
 for x in (-4.8,4.8):
  b.cyl('Solar_JunctionBox',.62,1.3,(x,1.8,0),'Metal')
  b.box('Solar_OrangeCable',(4,.18,.2),(x/2,2.4,0),'Orange',(0,0,10 if x>0 else -10))
 for z in (-4.5,4.5):
  b.cyl('Solar_DeckPiston',.2,2,(0,1.8,z),'Metal')

def lab(b):
 b.cyl('ResearchLab_Foundation',13.7,.9,(0,.5,0),'Navy')
 b.box('ResearchLab_Floor',(27,.55,22),(0,1.12,0),'White')
 b.box('ResearchLab_RearWall',(27,11.8,1.05),(0,7,10.5),'Navy')
 b.box('ResearchLab_SideWall',(1.05,11.8,20),(-13,7,0),'Navy')
 b.box('ResearchLab_SideWall',(1.05,11.8,20),(13,7,0),'Navy')
 b.box('ResearchLab_FrontLeft',(8.2,11.8,1.05),(-9.4,7,-10.5),'Navy')
 b.box('ResearchLab_FrontRight',(8.2,11.8,1.05),(9.4,7,-10.5),'Navy')
 b.box('ResearchLab_DoorHeader',(10,1.4,1.2),(0,12.1,-10.5),'White')
 # Rounded architectural bands cap the broad wall planes.
 for y in (2,12.4): b.box('ResearchLab_ExteriorTrim',(27.4,.35,1.25),(0,y,10.6),'White')
 for x in (-9,-3,3,9):
  b.box('ResearchLab_WindowFrame',(4.8,6.4,.42),(x,7.6,10.15),'White')
  b.box('ResearchLab_CurvedBlueGlass',(4.15,5.6,.16),(x,7.6,9.9),'Glass')
  b.box('ResearchLab_WindowMullion',(.14,5.5,.1),(x,7.6,9.79),'Cyan')
  b.box('ResearchLab_WindowSill',(5,.22,.45),(x,4.35,10.08),'Metal')
 b.box('ResearchLab_DoorFrame',(9.4,10.8,.65),(0,6.5,-10.88),'Metal')
 b.box('ResearchLab_Door',(4.4,8.7,.3),(0,6.5,-10.55),'White')
 b.box('ResearchLab_DoorGlass',(2.2,5.8,.12),(0,7,-10.35),'Glass')
 b.box('ResearchLab_DoorAccent',(.12,7,.08),(1.75,6.5,-10.25),'Cyan')
 # Interior work areas, archive hologram and containment equipment.
 b.box('ResearchLab_HoloTable',(7,.65,4.5),(0,2.1,-1),'Navy')
 b.cyl('ResearchLab_TableEmitter',1.2,.25,(0,2.55,-1),'Cyan')
 b.box('ResearchLab_Hologram',(5,.12,3),(0,4,-1),'Cyan')
 for x in (-9,-4,4,9):
  b.box('ResearchLab_Workstation',(3,1.2,1.6),(x,2,-5),'White')
  b.box('ResearchLab_Terminal',(2.4,1.4,.16),(x,3.1,-5.7),'Dark')
  b.box('ResearchLab_TerminalDisplay',(2,.72,.08),(x,3.15,-5.82),'Cyan')
 b.cyl('ResearchLab_SampleChamber',1.25,3.5,(-9,3,-1),'Glass')
 b.cyl('ResearchLab_SampleStand',1.5,.38,(-9,1.5,-1),'Metal')
 for y in (2.2,4): b.cyl('ResearchLab_ChamberRing',1.4,.18,(-9,y,-1),'Orange')
 for x in (-11,11):
  b.cyl('ResearchLab_StructuralColumn',.42,12,(x,7,0),'Metal')
  b.cyl('ResearchLab_CyanColumnRing',.52,.2,(x,11,0),'Cyan')
 b.box('ResearchLab_Roof',(27.8,1.1,22.8),(0,13.2,0),'White')
 for z in (-8,-4,0,4,8): b.box('ResearchLab_RoofRib',(27.4,.22,.34),(0,13.85,z),'Metal')
 for x in (-8,8):
  b.box('ResearchLab_VentBase',(4,1.2,4),(x,14.2,-2),'Navy')
  for z in (-1,0,1): b.box('ResearchLab_VentSlat',(3.3,.16,.22),(x,14.9,-2+z),'Metal')
 b.cyl('ResearchLab_Antenna',.14,4,(0,16,8),'Metal')
 b.cyl('ResearchLab_AntennaBeacon',.38,.5,(0,18.2,8),'Cyan')
 b.box('ResearchLab_Sign',(8,1.5,.3),(0,12.8,11.35),'Navy')
 b.box('ResearchLab_SignGlow',(6.5,.2,.12),(0,13,11.55),'Cyan')

def processing(b):
 b.cyl('Processing_Foundation',16,.9,(0,.5,0),'Navy')
 b.box('Processing_Floor',(31,.6,27),(0,1.05,0),'Metal')
 # Distinct housing blocks form a readable industrial silhouette.
 for x,w,h,d in ((-11,9,10,17),(0,14,15,21),(11,9,11,17)):
  b.box('Processing_Housing',(w,h,d),(x,h/2+1.2,0),'Navy')
  b.box('Processing_Armor',(w-.75,h-1.2,d-.8),(x,h/2+1.8,-.3),'White')
  b.box('Processing_RoofRail',(w+.25,.42,d+.3),(x,h+1.5,0),'Metal')
  b.box('Processing_RoofStripe',(w,.12,.2),(x,h+1.8,-d/2),'Orange')
 # Main centrifuge with separated, animatable ring, rotor and blades.
 b.cyl('Processing_CentrifugeShell',6.2,11,(0,6.8,0),'Navy')
 b.cyl('Processing_CentrifugeGlass',5.4,9,(0,7.3,0),'Glass')
 b.cyl('Processing_CentrifugeRotor',4.5,.8,(0,7.3,0),'Metal')
 b.cyl('Processing_RotorHub',1.4,2.1,(0,7.3,0),'Orange')
 for a in range(0,360,45):
  t=math.radians(a);x,z=3.1*math.cos(t),3.1*math.sin(t)
  b.box('Processing_RotorBlade',(2.7,.24,.6),(x,7.3,z),'Cyan',(0,-a,0))
 for y in (2.1,3,12.2):
  b.cyl('Processing_CentrifugeRing',6.6,.34,(0,y,0),'Metal')
  b.cyl('Processing_RingSafety',6.72,.13,(0,y+.22,0),'Orange')
 # Inlet pipes, pressure couplers, filter banks and output vessels.
 for side in (-1,1):
  x=side*10
  for z in (-6,-3,0,3,6):
   b.cyl('Processing_IntakePipe',.3,8,(x,5,z),'Metal','y')
   b.cyl('Processing_PipeCoupler',.45,.38,(x,2,z),'Orange')
  for z in (-5,0,5):
   b.cyl('Processing_FilterHousing',1.1,4,(side*12.2,6,z),'Navy')
   b.cyl('Processing_FilterCore',.78,3.2,(side*12.2,6,z),'Cyan')
  b.cyl('Processing_OutputVessel',1.8,5,(side*13.2,3.6,9),'Glass')
  b.cyl('Processing_OutputCap',1.95,.5,(side*13.2,6.3,9),'Metal')
 # Enclosed transport/conveyor channel and entrance terminal.
 b.box('Processing_ConveyorBase',(13,1.1,4),(0,2,-11),'Navy')
 b.box('Processing_ConveyorBelt',(11,.16,3),(0,2.65,-11),'Dark')
 for x in (-4,-2,0,2,4): b.cyl('Processing_ConveyorRoller',.24,3,(x,2.8,-11),'Metal','z')
 b.box('Processing_Terminal',(6,3.2,.5),(0,3.2,-14),'Navy')
 b.box('Processing_TerminalDisplay',(4.6,1.6,.12),(0,3.8,-14.32),'Cyan')
 b.box('Processing_TerminalOrangeTrim',(6.1,.2,.56),(0,5,-14),'Orange')
 # Braced roof ducts and exhaust louvers.
 for x in (-13,-7,7,13):
  b.cyl('Processing_SupportColumn',.46,9,(x,5.5,0),'Metal')
  b.cyl('Processing_ColumnMarker',.57,.28,(x,9,0),'Cyan')
 for x in (-9,0,9):
  b.box('Processing_ExhaustDuct',(3,1.4,5),(x,14,-2),'Navy')
  for z in (-3,-2,-1,0): b.box('Processing_ExhaustLouver',(2.5,.14,.2),(x,14.8,z),'Metal')
 b.box('Processing_MainSign',(8,2,.3),(0,13.2,10.8),'Dark')
 b.box('Processing_SignGlow',(6,.18,.12),(0,13.5,11),'Cyan')

BUILDERS={'SolarPowerStation':solar,'DustStorageSilo':rounded_tank,'ResearchLaboratory':lab,'DustProcessingFacility':processing}

def preview(scene,path):
 # A small real-geometry shaded preview renderer, no unrelated concept art.
 verts=[];faces=[]
 for mesh in scene.geometry.values():
  off=len(verts);verts.extend(mesh.vertices);faces.extend(mesh.faces+off)
 v=np.asarray(verts);f=np.asarray(faces);center=(v.min(0)+v.max(0))/2
 eye=np.array([1.,.8,-1.4]);eye/=np.linalg.norm(eye);right=np.cross([0,1,0],eye);right/=np.linalg.norm(right);up=np.cross(eye,right)
 q=v-center;screen=np.stack((q@right,q@up,q@eye),1);span=max(np.ptp(screen[:,0]),np.ptp(screen[:,1]))
 scale=760/span;xy=screen[:,:2]*scale+[512,540];depth=screen[:,2]
 image=Image.new('RGB',(1024,850),(12,20,32));draw=ImageDraw.Draw(image)
 # Painter order by average depth is acceptable for this presentation image.
 for face in sorted(f,key=lambda face:float(depth[face].mean())):
  tri=xy[face];normal=np.cross(v[face[1]]-v[face[0]],v[face[2]]-v[face[0]]);normal/=max(np.linalg.norm(normal),1e-8)
  light=max(.28,min(1.,.64+.36*abs(float(normal@np.array([.4,.8,-.5])))))
  color=np.array([180,200,216])*light
  draw.polygon([tuple(p) for p in tri],fill=tuple(color.astype(int)))
 image.save(path)

manifest={'version':1,'artDirection':'Dustfall premium stylized lunar industrial','models':{}}
for name,builder in BUILDERS.items():
 row={}
 for high,label in ((True,'Source'),(False,'GameReady')):
  b=Building(name,high);builder(b);b.box('__ImportPivot',(0.04,0.04,0.04),(0,.02,0),'White');scene=b.finish()
  path=OUT/f'Dustfall_{name}_{label}.glb';scene.export(path,include_normals=True)
  row[label.lower()]={'file':str(path.relative_to(ROOT)),'triangles':sum(len(m.faces) for m in scene.geometry.values()),
   'materials':len({m.visual.material.name for m in scene.geometry.values()}),'nodes':len(scene.geometry),
   'bounds':np.round(scene.bounds[1]-scene.bounds[0],3).tolist(),'components':sorted(scene.geometry.keys()),
   'meshBounds':{node:{'center':np.round(mesh.bounds.mean(0),5).tolist(),'size':np.round(mesh.extents,5).tolist()} for node,mesh in scene.geometry.items()}}
  if not high: preview(scene,OUT/f'Dustfall_{name}_Preview.png')
 manifest['models'][name]=row
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
lines=['-- Generated by tools/build_expansion_assets.py; used by the Studio import helper.','return {']
for model,row in manifest['models'].items():
 game=row['gameready'];components=game['components']
 lines.append(f'\t{model}={{Model="{model}",Components={{')
 for comp in components: lines.append(f'\t\t["{comp}"]=true,')
 lines.append('\t},Bounds={')
 for comp,bounds in game['meshBounds'].items():
  center=','.join(f'{v:g}' for v in bounds['center']);size=','.join(f'{v:g}' for v in bounds['size'])
  lines.append(f'\t\t["{comp}"]={{center={{{center}}},size={{{size}}}}},')
 lines.append('\t}},')
lines.append('}')
(ROOT/'src/base/shared/BaseExpansionImportManifest.luau').write_text('\n'.join(lines)+'\n')
print(json.dumps(manifest,indent=2))
