"""Validate generated expansion source/game GLBs and their import mapping."""
from pathlib import Path
import json
import numpy as np
import trimesh

root=Path(__file__).resolve().parents[1]
folder=root/'assets/base_expansion'
manifest=json.loads((folder/'manifest.json').read_text())
assert set(manifest['models'])=={'SolarPowerStation','DustStorageSilo','ResearchLaboratory','DustProcessingFacility'}
required={
 'SolarPowerStation':{'SolarPanel_Left','SolarPanel_Right','Solar_PowerCore','Solar_CellGrid','__ImportPivot'},
 'DustStorageSilo':{'Silo_TankCore','Silo_GlassChamber','Silo_FilterRotorBlade','Silo_StatusGlow','__ImportPivot'},
 'ResearchLaboratory':{'ResearchLab_Door','ResearchLab_DoorGlass','ResearchLab_Hologram','ResearchLab_SampleChamber','__ImportPivot'},
 'DustProcessingFacility':{'Processing_CentrifugeRotor','Processing_RotorBlade','Processing_ConveyorBelt','Processing_Terminal','__ImportPivot'},
}
upright={'SolarPowerStation':('Solar_Foundation',False),
         'DustStorageSilo':('Silo_TankCore',True),
         'ResearchLaboratory':('ResearchLab_Foundation',False),
         'DustProcessingFacility':('Processing_Foundation',False)}
for name,row in manifest['models'].items():
 assert {'source','gameready'}<=set(row)
 assert required[name]<=set(row['gameready']['components']),name
 for tier in ('source','gameready'):
  data=row[tier];path=root/data['file'];assert path.is_file() and path.stat().st_size>1000
  scene=trimesh.load(path,force='scene')
  assert scene.geometry and np.isfinite(scene.bounds).all()
  axis_part,tall=upright[name]
  extents=scene.geometry[axis_part].extents
  assert (extents[1]>extents[0])==tall,(name,tier,'cylinder up axis',extents)
  assert len(scene.geometry)<=110,(name,len(scene.geometry))
  assert sum(len(m.faces) for m in scene.geometry.values())==data['triangles']
  for node,mesh in scene.geometry.items():
   assert np.isfinite(mesh.vertices).all() and np.isfinite(mesh.face_normals).all() and mesh.nondegenerate_faces().all(),(name,node)
   assert mesh.is_watertight,(name,node)
  assert len({m.visual.material.name for m in scene.geometry.values()})==data['materials']
 assert row['gameready']['triangles']<=8000,name
 preview=folder/f'Dustfall_{name}_Preview.png';assert preview.is_file() and preview.stat().st_size>1000
 assert all((root/f'assets/base_expansion/Dustfall_{name}_{tier}.glb').is_file() for tier in ('Source','GameReady'))
 print(f"PASS: {name}: source {row['source']['triangles']:,} triangles; gameplay {row['gameready']['triangles']:,} triangles, {row['gameready']['materials']} materials, {row['gameready']['nodes']} named components; preview and exports present")
import_source=(root/'src/base/shared/BaseExpansionImportManifest.luau').read_text()
for name,components in required.items():
 assert f'{name}={{Model="{name}"' in import_source
 for component in components: assert f'["{component}"]' in import_source,(name,component)
guide=(root/'studio/PrepareBaseExpansionImport.luau').read_text()
assert 'StudioMeshImport).expansion' in guide
assert 'ImportedGameReady' in (root/'src/base/server/StudioMeshImport.luau').read_text()
print('PASS: GLB component names match generated Studio import manifest and fallback-safe import helper')
print('NOT TESTED: imported MeshPart appearance, Roblox importer pivot/material behavior, Studio collision or device performance')
