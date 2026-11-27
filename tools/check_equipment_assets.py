"""Inspect actual exported meshes, runtime source budgets and original audio."""
import hashlib
import json
from pathlib import Path
import wave
import numpy as np
import trimesh
from build_equipment import build

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/vacuum_equipment'
manifest=json.loads((OUT/'manifest.json').read_text())
fingerprints=set()
for tier in range(2,6):
    folder=OUT/f'MK{tier}'
    spec=manifest[f'MK{tier}']
    assert 40000<=spec['source_triangles']<=80000
    assert 5000<=spec['game_triangles']<=12000
    for label,key in [('HighDetail','source_triangles'),('GameReady','game_triangles')]:
        scene=trimesh.load(folder/f'Dustfall_MK{tier}_{label}.glb',force='scene')
        assert sum(len(m.faces) for m in scene.geometry.values())==spec[key]
        for m in scene.geometry.values():
            assert np.isfinite(m.vertices).all() and np.isfinite(m.vertex_normals).all()
            assert (m.area_faces>1e-12).all(),'Degenerate triangles'
        if label=='GameReady':
            assert max(len(m.faces) for m in scene.geometry.values())<20000
            for name in ('ChamberGlass','Turbine','Trigger','DustFill','LogoPlate'): assert name in scene.geometry
            assert scene.geometry['ChamberGlass'].visual.material.alphaMode=='BLEND'
            assert scene.geometry['LogoPlate'].visual.material.baseColorTexture is not None
    a,b=build(tier,False),build(tier,False)
    def fingerprint(parts):
        digest=hashlib.sha256()
        for name,_,m in parts:
            digest.update(name.encode());digest.update(m.vertices.tobytes());digest.update(m.faces.tobytes())
        return digest.hexdigest()
    digest=fingerprint(a)
    assert digest==fingerprint(b),'Nondeterministic geometry'
    assert digest not in fingerprints,'Duplicate tier geometry'
    fingerprints.add(digest)
    nozzle=next(m for name,_,m in a if name=='WideHollowNozzle')
    # The forward mouth has a rectangular aperture with no face spanning its center.
    z=nozzle.bounds[0,2]
    front=nozzle.triangles[np.all(np.abs(nozzle.triangles[:,:,2]-z)<1e-6,axis=1)]
    for tri in front:
        xy=tri[:,:2]-[0,-.4]
        signs=[np.linalg.det(np.stack((xy[(i+1)%3]-xy[i],-xy[i]))) for i in range(3)]
        assert not (all(v>1e-10 for v in signs) or all(v<-1e-10 for v in signs)),'Capped nozzle mouth'
    assert (folder/'Preview.png').is_file() and (folder/'Label.png').is_file()
    print(f'PASS: MK{tier} {spec["source_triangles"]} source / {spec["game_triangles"]} gameplay triangles; finite, nondegenerate, distinct/deterministic, hollow mouth, glass and logo')
for source in (ROOT/'src/vacuum/shared').glob('MK*Geometry*.luau'):
    assert source.stat().st_size<190000,(source,source.stat().st_size)
for tier in range(1,6):
    for kind in ('Start','Loop','Stop'):
        with wave.open(str(OUT/f'MK{tier}/Motor_{kind}.wav')) as audio:
            assert audio.getnchannels()==1 and audio.getsampwidth()==2 and audio.getframerate()==22050
            samples=np.frombuffer(audio.readframes(audio.getnframes()),dtype='<i2')
            assert len(samples)>4000 and np.max(np.abs(samples.astype(float)))<32767
for label in ('Source','GameReady'):
    scene=trimesh.load(OUT/'shop'/f'Dustfall_VacuumShop_{label}.glb',force='scene')
    assert scene.geometry and all(len(m.faces)<20000 and np.isfinite(m.vertices).all() for m in scene.geometry.values())
print('PASS: compact runtime component sources, both shop GLBs, all 15 original unclipped WAVs')
print('NOT TESTED: Roblox asset upload/import, native smooth shading/transparency or audio moderation/playback')
