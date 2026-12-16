"""Exercise every actual import recipe against GLB accessors and Studio service doubles."""
import argparse
import ast
from pathlib import Path
import json
import struct
import subprocess
import tempfile

from studio_asset_index import ROOT as root, generate, INDEX, models, vector

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
assert generate()==INDEX.read_text(), 'Run python tools/studio_asset_index.py'
# Check the archive too, without treating source or exploded views as templates.
archive=list((root/'assets').rglob('*.glb'))
for path in archive:
    data=path.read_bytes()
    assert data[:12]==struct.pack('<4sII',b'glTF',2,len(data)),path
    doc=json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
    assert doc['nodes'] and doc['meshes'] and doc['materials'],path
    for dep in doc.get('images',[])+doc.get('buffers',[]):
        uri=dep.get('uri')
        if uri and not uri.startswith('data:'):
            assert (path.parent/uri).is_file(),(path,uri)
print('Checked',len(archive),'GLB containers and dependencies')
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text()]
def module(directory,name):
    parts.append(f'modules["{name}"]=(function()\n'+(root/f'src/{directory}/{name}.luau').read_text()+'\nend)()')
for path in sorted((root/'src/vacuum/shared').glob('*Geometry_*.luau')):
    module('vacuum/shared',path.stem)
for directory,names in [
    ('vacuum/shared','ProgressionUnlocks EquipmentDefinitions MissionTerminalRecipe VacuumShopRecipe MK1Geometry MK2Geometry MK3Geometry MK4Geometry MK5Geometry PrismaticGeometry'),
    ('base/shared','BaseRecipes RobotRecipes BaseExpansionImportManifest'),
    ('moon/shared','PlanetConfig PlanetSurfaceUtilities'),
    ('vacuum/shared','VacuumConfig'),
    ('vacuum/server','VacuumModel'),
    ('moon/client','StudioAssetPage'),
    ('base/server','StudioExtraBounds StudioAssetCatalog StudioMeshImport StudioAssetReport')]:
    for name in names.split(): module(directory,name)
parts.append('local actual={}')
for path,key,records in models():
    parts.append(f'actual.{path.stem}={{')
    for name,(center,size,alpha) in records.items():
        parts.append(f'["{name}"]={{center={vector(center)},size={vector(size)}}},')
    parts.append('}')
parts.append((root/'tests/studio_assets.spec.luau').read_text())
with tempfile.TemporaryDirectory() as temp:
    scene=Path(temp)/'check.luau'
    scene.write_text('\n'.join(parts))
    subprocess.run([args.luau_dir/'luau',scene],check=True)
