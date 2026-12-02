"""Export original Dustfall appearance variants from the established source meshes.

These GLBs are import candidates, not uploaded Roblox assets. The named parent
components retain their pivots; added accents are separate decorative geometry.
"""
from pathlib import Path
import copy, json, math
import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets'/'cosmetics';OUT.mkdir(parents=True,exist_ok=True)
C={
 'white':[232,237,240,255],'navy':[50,78,100,255],'dark':[37,44,56,255],
 'orange':[246,184,93,255],'cyan':[93,212,208,255],'gold':[218,176,100,255],
 'silver':[184,203,215,255],'black':[39,45,52,255],'ice':[176,226,242,255],
 'violet':[178,135,255,255],'glass':[169,201,218,112],
}
PALETTES={
 'PrismaticCyclone':{'WhiteShell':'white','MotorHousing':'black','Mechanicals':'dark','SafetyTrim':'cyan','StatusLights':'violet','Turbine':'violet','LogoPlate':'white'},
 'BlackTitanium':{'WhiteShell':'black','MotorHousing':'dark','Mechanicals':'black','SafetyTrim':'silver','StatusLights':'cyan','Turbine':'silver','LogoPlate':'black'},
 'GoldenLunar':{'WhiteShell':'white','MotorHousing':'navy','Mechanicals':'dark','SafetyTrim':'gold','StatusLights':'gold','Turbine':'gold','LogoPlate':'white'},
 'FrozenCrystal':{'WhiteShell':'silver','MotorHousing':'navy','Mechanicals':'dark','SafetyTrim':'ice','StatusLights':'ice','Turbine':'ice','LogoPlate':'silver'},
 'Meteorite':{'WhiteShell':'black','MotorHousing':'dark','Mechanicals':'black','SafetyTrim':'orange','StatusLights':'orange','Turbine':'orange','LogoPlate':'black'},
 'CyberSweeper':{'White':'black','Navy':'navy','Orange':'cyan','Cyan':'cyan'},
 'GoldenExplorer':{'White':'white','Navy':'dark','Orange':'gold','Cyan':'gold'},
 'ArcticRover':{'White':'silver','Navy':'navy','Orange':'ice','Cyan':'ice'},
 'LuxuryObservatory':{'White':'white','Navy':'silver','Orange':'gold','Cyan':'gold'},
 'IndustrialBlackout':{'White':'black','Navy':'dark','Orange':'orange','Cyan':'cyan'},
 'AdvancedResearchBlue':{'White':'silver','Navy':'navy','Orange':'cyan','Cyan':'cyan'},
}
BASES={
 'Vacuum':('assets/vacuum_equipment/MK5/Dustfall_MK5_HighDetail.glb','assets/vacuum_equipment/MK5/Dustfall_MK5_GameReady.glb'),
 'Robot':('assets/robots/Dustfall_R1_Source.glb','assets/robots/Dustfall_R1_GameReady.glb'),
 'Base':('assets/base_station/Dustfall_Base_Modules_Source.glb','assets/base_station/Dustfall_Base_Modules_GameReady.glb'),
}
KIND={**dict.fromkeys(list(PALETTES)[:5],'Vacuum'),**dict.fromkeys(list(PALETTES)[5:8],'Robot'),**dict.fromkeys(list(PALETTES)[8:],'Base')}

def material(name,rgba):
 return trimesh.visual.material.PBRMaterial(name=name,baseColorFactor=rgba,
  metallicFactor=.38 if name in ('gold','silver','black') else .12,
  roughnessFactor=.31 if name in ('gold','silver','glass') else .49,
  alphaMode='BLEND' if rgba[3]<255 else 'OPAQUE')

def tint(scene,palette,kind):
 for node,mesh in scene.geometry.items():
  old=getattr(getattr(mesh.visual,'material',None),'name','') or ''
  slot=old.split('__')[-1].split('_')[0]
  if kind=='Vacuum':
   for candidate in ('WhiteShell','MotorHousing','Mechanicals','SafetyTrim','StatusLights','Turbine','LogoPlate','ChamberGlass','DustFill'):
    if candidate in old or candidate in node: slot=candidate;break
  if slot in ('ChamberGlass','Glass'):
   mesh.visual=trimesh.visual.TextureVisuals(material=material('glass',C['glass']))
  elif slot!='DustFill':
   color=palette.get(slot)
   if color: mesh.visual=trimesh.visual.TextureVisuals(material=material(color,C[color]))

def add(scene,name,mesh,color):
 mesh.visual=trimesh.visual.TextureVisuals(material=material(color,C[color]))
 scene.add_geometry(mesh,geom_name=name,node_name=name)

def box(size,position):
 mesh=trimesh.creation.box(extents=size);mesh.apply_translation(position);return mesh

def accents(scene,name,kind):
 if kind=='Vacuum':
  if name=='PrismaticCyclone':
   shades=['orange','gold','cyan','violet']
   for i in range(12):
    a=i*math.tau/12;mesh=box((.18,.09,.46),(.7*math.cos(a),.66+.4*math.sin(a),-.55))
    add(scene,f'RGBRingSegment_{i:02d}',mesh,shades[i%4])
  elif name=='BlackTitanium':
   for side in (-1,1):
    for i in range(4):add(scene,f'TitaniumCoolingFin_{side}_{i}',box((.08,.2,.32),(side*.86,.75+i*.16,.38)),'silver')
  elif name=='GoldenLunar':
   for z in (-1.1,-.65,-.2):add(scene,f'GoldChamberBand_{z}',box((.94,.045,.07),(0,.26,z)),'gold')
  elif name=='FrozenCrystal':
   for side in (-1,1):
    for i in range(3):
     mesh=trimesh.creation.cone(.12,.35,sections=5);mesh.apply_translation((side*(.58+i*.12),.7,-.4+i*.4));add(scene,f'CrystalFacet_{side}_{i}',mesh,'ice')
  elif name=='Meteorite':
   for side in (-1,1):
    for i in range(3):add(scene,f'ImpactPlate_{side}_{i}',box((.12,.24,.2),(side*.88,.42+i*.26,-.5+i*.34)),'orange')
 elif kind=='Robot':
  color={'CyberSweeper':'cyan','GoldenExplorer':'gold','ArcticRover':'ice'}[name]
  for side in (-1,1):add(scene,f'{name}_ArmorRail_{side}',box((.1,.14,2.6),(side*1.45,1.65,0)),color)
 elif kind=='Base':
  color={'LuxuryObservatory':'gold','IndustrialBlackout':'orange','AdvancedResearchBlue':'cyan'}[name]
  for x in (-13,13):add(scene,f'{name}_StationTrim_{x}',box((.14,.12,5.5),(x,10,0)),color)

def suit(name,high):
 scene=trimesh.Scene();n=48 if high else 20
 trim={'LunarCommander':'orange','DeepSpaceExplorer':'cyan','PrismaticAstronaut':'violet','ResearcherAccents':'cyan'}[name]
 shell={'LunarCommander':'white','DeepSpaceExplorer':'navy','PrismaticAstronaut':'white','ResearcherAccents':'silver'}[name]
 helmet=trimesh.creation.icosphere(subdivisions=3 if high else 2,radius=1.02)
 add(scene,'HelmetShell',helmet,shell)
 add(scene,'HelmetVisor',box((1.48,.62,.1),(0,.07,-.86)),'glass')
 add(scene,'LifeSupportPack',box((1.25,1.65,.48),(0,0,.22)),'navy')
 add(scene,'PackIndicator',box((.58,.13,.06),(0,.45,.49)),trim)
 for side in (-1,1):
  add(scene,f'ShoulderArmor_{side}',box((.56,.32,.72),(side*1.2,.3,0)),shell)
  add(scene,f'ShoulderTrim_{side}',box((.56,.07,.74),(side*1.2,.49,0)),trim)
 return scene

def supporter_flag(high):
 scene=trimesh.Scene()
 mast=trimesh.creation.cylinder(radius=.09,height=8,sections=32 if high else 12)
 mast.apply_translation((0,4,0));add(scene,'FlagMast',mast,'silver')
 add(scene,'FlagCloth',box((3,1.65,.08),(1.52,6.9,0)),'navy')
 add(scene,'FlagSafetyBand',box((3,.18,.1),(1.52,6.25,-.02)),'orange')
 add(scene,'FlagEmblem',box((.7,.7,.12),(1.52,7.05,-.08)),'cyan')
 add(scene,'FlagBase',box((.65,.3,.65),(0,.16,0)),'dark')
 return scene

def preview(scene,path):
 image=Image.new('RGB',(640,540),(12,22,34));draw=ImageDraw.Draw(image)
 vertices=[];faces=[];colors=[]
 for mesh in scene.geometry.values():
  offset=len(vertices);vertices.extend(mesh.vertices);faces.extend(mesh.faces+offset)
  rgba=getattr(mesh.visual.material,'baseColorFactor',[190,206,220,255]);colors.extend([tuple(rgba[:3])]*len(mesh.faces))
 v=np.asarray(vertices);f=np.asarray(faces);center=(v.min(0)+v.max(0))/2
 eye=np.array([1.,.75,-1.3]);eye/=np.linalg.norm(eye)
 right=np.cross([0,1,0],eye);right/=np.linalg.norm(right);up=np.cross(eye,right)
 q=v-center;screen=np.stack((q@right,q@up,q@eye),1);span=max(np.ptp(screen[:,0]),np.ptp(screen[:,1]))
 xy=screen[:,:2]*(445/max(span,1e-6))+[320,285];depth=screen[:,2]
 order=np.argsort(depth[f].mean(axis=1))[::max(1,len(f)//5000)]
 for i in order:
  tri=xy[f[i]];draw.polygon([tuple(p) for p in tri],fill=colors[i])
 draw.text((24,20),path.stem,fill=(230,243,249))
 image.save(path)

manifest={'version':1,'models':{}}
for name,kind in KIND.items():
 entry={'type':kind,'sourceBase':BASES[kind][0],'gameplayBase':BASES[kind][1]}
 for high,label in ((True,'Source'),(False,'GameReady')):
  scene=trimesh.load(ROOT/BASES[kind][0 if high else 1],force='scene')
  tint(scene,PALETTES[name],kind);accents(scene,name,kind)
  target=OUT/f'Dustfall_{name}_{label}.glb';scene.export(target,include_normals=True)
  entry[label]={'path':str(target.relative_to(ROOT)),'triangles':sum(len(m.faces) for m in scene.geometry.values()),
   'materials':len({m.visual.material.name for m in scene.geometry.values()}),
   'components':sorted(scene.geometry),'bounds':np.round(scene.bounds[1]-scene.bounds[0],3).tolist()}
  if not high:preview(scene,OUT/f'Dustfall_{name}_Preview.png')
 manifest['models'][name]=entry
for name in ('LunarCommander','DeepSpaceExplorer','PrismaticAstronaut','ResearcherAccents'):
 entry={'type':'Astronaut'}
 for high,label in ((True,'Source'),(False,'GameReady')):
  scene=suit(name,high);target=OUT/f'Dustfall_{name}_{label}.glb';scene.export(target,include_normals=True)
  entry[label]={'path':str(target.relative_to(ROOT)),'triangles':sum(len(m.faces) for m in scene.geometry.values()),
   'materials':len({m.visual.material.name for m in scene.geometry.values()}),
   'components':sorted(scene.geometry),'bounds':np.round(scene.bounds[1]-scene.bounds[0],3).tolist()}
  if not high:preview(scene,OUT/f'Dustfall_{name}_Preview.png')
 manifest['models'][name]=entry
name='SupporterFlag';entry={'type':'Supporter'}
for high,label in ((True,'Source'),(False,'GameReady')):
 scene=supporter_flag(high);target=OUT/f'Dustfall_{name}_{label}.glb';scene.export(target,include_normals=True)
 entry[label]={'path':str(target.relative_to(ROOT)),'triangles':sum(len(m.faces) for m in scene.geometry.values()),
  'materials':len({m.visual.material.name for m in scene.geometry.values()}),
  'components':sorted(scene.geometry),'bounds':np.round(scene.bounds[1]-scene.bounds[0],3).tolist()}
 if not high:preview(scene,OUT/f'Dustfall_{name}_Preview.png')
manifest['models'][name]=entry
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(f"Exported {len(manifest['models'])} cosmetic model pairs and previews to {OUT}")
