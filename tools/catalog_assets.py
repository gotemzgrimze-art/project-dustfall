"""Read the actual GLB chunks, validate production geometry, write the Studio handoff."""
import json
import re
import struct
from pathlib import Path
import numpy as np
import trimesh

root=Path(__file__).resolve().parents[1]
assets=root/'assets'
catalog={}
def inspect(path,production):
    raw=path.read_bytes()
    length,=struct.unpack_from('<I',raw,12)
    doc=json.loads(raw[20:20+length])
    for image in doc.get('images',[]):
        assert 'bufferView' in image or (path.parent/image['uri']).exists()
    scene=trimesh.load(path,force='scene',process=False)
    groups={}
    for node in scene.graph.nodes_geometry:
        matrix,key=scene.graph[node]
        mesh=scene.geometry[key]
        assert len(mesh.faces) and np.isfinite(mesh.vertices).all()
        if production:
            assert np.allclose(matrix,np.eye(4)), (path,node,'unapplied transform')
            assert len(mesh.faces)<=20000 and mesh.nondegenerate_faces().all(),(path,node)
            assert np.isfinite(mesh.vertex_normals).all() and np.all(mesh.extents>0)
            topology=mesh.copy()
            topology.merge_vertices(merge_norm=True,merge_tex=True)
            assert topology.is_watertight and topology.is_winding_consistent,(path,node,'open or inverted seam')
        groups[node]=len(mesh.faces)
    if production:
        for m in doc['meshes']:
            for p in m['primitives']:
                assert 'NORMAL' in p['attributes'] and 'material' in p
    return dict(file=str(path.relative_to(root)),triangles=sum(groups.values()),nodes=groups,
                materials=len(doc.get('materials',[])),embedded_images=len(doc.get('images',[])),
                size=np.round(scene.extents,4).tolist())

for game in sorted(assets.rglob('*GameReady.glb')):
    name=game.stem.removesuffix('_GameReady')
    source=next(path for label in ('Source','HighDetail') if (path:=game.with_name(name+'_'+label+'.glb')).exists())
    legacy='CartoonMoon' in name
    info=inspect(game,not legacy)
    master=inspect(source,False)
    vacuum=re.search(r'MK[1-5]|Prismatic',name)
    if vacuum:
        tier=vacuum[0]; template='Vacuum'+('PRISMATIC' if tier=='Prismatic' else tier)
        shared=root/'src/vacuum/shared'
        prefix=tier+'Geometry'
        geometry=(shared/(prefix+'.luau')).read_text()
        parts=set(re.findall(r'require\(script.Parent.'+prefix+r'_(\w+)\)',geometry))
        assert parts==info['nodes'].keys()
        assert {'Turbine','Trigger','DustFill','ChamberGlass','LogoPlate'}<=parts
        for group,m in trimesh.load(game,force='scene',process=False).geometry.items():
            record=(shared/(prefix+'_'+group+'.luau')).read_text()
            for field,expected in [('center',m.bounds.mean(axis=0)),('size',m.extents)]:
                v=re.search(r'\["'+field+r'"\]=\{([^}]+)',record)[1]
                assert np.allclose(np.fromstring(v,sep=','),expected,atol=1e-5),(group,field)
        textures=[str(p.relative_to(root)) for p in game.parent.glob('*Label.png')]
        integration='Tool, chamber fill, trigger, turbine and viewport.'+(' Three RGB channels.' if tier=='Prismatic' else '')
    elif legacy:
        template=None; integration='Archived 220-stud art reference. The live Moon uses procedural terrain.'
        textures=['assets/Dustfall_Moon_NeutralTexture.png']
    else:
        textures=[]
        template=sorted({n.split('__')[0] for n in info['nodes']})
        integration={'Dustfall_Base_Modules':'BaseModelFactory stages, sliding door, purchase pad, collector.',
                     'Dustfall_RobotModules':'RobotGarage and RobotVisualFactory use components, door, fan, sensor and wheel pivots.',
                     'Dustfall_R1':'Assembled reference. Install RobotModules to drive runtime animation.',
                     'Dustfall_Garage':'Assembled reference. Install RobotModules to drive construction and door.',
                     'Dustfall_MissionTerminal':'MissionTerminal and BaseModelFactory. Static shell around runtime sign and prompt.',
                     'Dustfall_VacuumShop':'VacuumShopTerminal and BaseModelFactory. Static shell around runtime sign and prompt.'}[name]
        recipe={'Dustfall_Base_Modules':'base/shared/BaseRecipes','Dustfall_RobotModules':'base/shared/RobotRecipes',
                'Dustfall_MissionTerminal':'vacuum/shared/MissionTerminalRecipe','Dustfall_VacuumShop':'vacuum/shared/VacuumShopRecipe'}.get(name)
        if recipe:
            text=(root/('src/'+recipe+'.luau')).read_text().split('["bounds"]=',1)[1]
            for group,m in trimesh.load(game,force='scene',process=False).geometry.items():
                entry=text.split('["'+group+'"]=',1)[1]
                for field,expected in [('center',m.bounds.mean(axis=0)),('size',m.extents)]:
                    value=re.search(r'\["'+field+r'"\]=\{([^}]+)',entry)[1]
                    assert np.allclose(np.fromstring(value,sep=','),expected,atol=1e-5),(group,field)
    if name in {"Dustfall_R1","Dustfall_Garage"}: template=None
    catalog[name]=dict(source={k:v for k,v in master.items() if k!='nodes'},gameplay=info,
                       template=template,textures=textures,integration=integration,studio_import='unverified')
extra=inspect(assets/'base_station/Dustfall_Base_Assembly_Exploded.glb',False)
assert len(catalog)*2+1==len(list(assets.rglob('*.glb')))
(assets/'production/ImportManifest.json').write_text(json.dumps(dict(models=catalog,exploded_reference=extra['file']),indent=2)+'\n')
print('Validated',len(catalog),'model pairs and the exploded reference')
for k,r in catalog.items(): print(k,r['source']['triangles'],r['gameplay']['triangles'],r['gameplay']['materials'])

lines=['PROJECT DUSTFALL | 3D ASSET INVENTORY','',
       'Production families have source masters and exported gameplay meshes. Import status for every model is UNVERIFIED IN STUDIO.',
       'Animations listed below have Luau controllers. Native motion, appearance and performance require an imported place playtest.',
       'Use docs/ASSET_HANDOFF.md for the installation sequence and ImportManifest.json for all exact MeshPart names.','']
for name,r in catalog.items():
    source,game=r['source'],r['gameplay']
    lines.extend([name,
                  f"  Source    {source['file']} ({source['triangles']:,} triangles)",
                  f"  Gameplay  {game['file']} ({game['triangles']:,} triangles, {len(game['nodes'])} mesh nodes)",
                  f"  Materials embedded in GLB: {game['materials']}. Embedded images: {game['embedded_images']}.",
                  '  Texture source: '+(', '.join(r['textures']) or 'authored material factors'),
                  '  Integration: '+r['integration'],
                  '  Next: '+('Keep as a historical scale reference.' if 'CartoonMoon' in name else
                              'Inspect assembled geometry; import the RobotModules library for gameplay.' if name in ('Dustfall_R1','Dustfall_Garage') else
                              'Install the gameplay export in Studio and check scale, materials and moving parts.'),''])
lines.extend(['Additional exploded station reference',extra['file'],f"{extra['triangles']:,} triangles. Use the Base_Modules library for construction."])
(assets/'production/AssetInventory.txt').write_text('\n'.join(lines)+'\n')
