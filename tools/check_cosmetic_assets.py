"""Validate exported cosmetic GLBs. Native Studio import is a separate check."""
from pathlib import Path
import json
import numpy as np
import trimesh

root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'assets/cosmetics/manifest.json').read_text())
assert len(manifest['models'])==16
for name,row in manifest['models'].items():
 assert (root/f'assets/cosmetics/Dustfall_{name}_Preview.png').is_file(),name
 for tier in ('Source','GameReady'):
  data=row[tier];path=root/data['path']
  assert path.is_file() and path.stat().st_size>1024,(name,tier)
  scene=trimesh.load(path,force='scene')
  assert len(scene.geometry)==len(data['components']) and set(scene.geometry)==set(data['components']),(name,tier)
  assert sum(len(m.faces) for m in scene.geometry.values())==data['triangles'] and data['triangles']>0,(name,tier)
  assert np.isfinite(scene.bounds).all() and (scene.bounds[1]-scene.bounds[0]>0).all(),(name,tier)
  for mesh in scene.geometry.values():
   assert len(mesh.vertices)>0 and len(mesh.faces)>0 and np.isfinite(mesh.vertices).all(),(name,tier)
   assert np.isfinite(mesh.vertex_normals).all(),(name,tier)
   assert getattr(mesh.visual,'material',None) is not None,(name,tier)
  if row['type']=='Vacuum':
   chamber='TransparentShell' if tier=='Source' else 'ChamberGlass'
   assert chamber in scene.geometry and any('Turbine' in key for key in scene.geometry),(name,tier)
   assert scene.geometry[chamber].visual.material.baseColorFactor[3]<255,(name,tier)
  if row['type']=='Robot': assert any('R1Wheel' in key for key in scene.geometry),(name,tier)
  if row['type']=='Astronaut': assert {'HelmetShell','HelmetVisor','LifeSupportPack'}.issubset(scene.geometry),(name,tier)
  if row['type']=='Supporter': assert {'FlagMast','FlagCloth','FlagEmblem'}.issubset(scene.geometry),(name,tier)
 assert row['Source']['triangles']>=row['GameReady']['triangles'],name
 print(f"PASS {name}: {row['GameReady']['triangles']} gameplay triangles, {row['GameReady']['materials']} materials")
print('PASS: 16 real source/gameplay GLB pairs, valid geometry/normals/materials, moving parts, preview renders')
print('NOT TESTED: Roblox Studio import, scale, transparency, lighting, animation and device performance')
