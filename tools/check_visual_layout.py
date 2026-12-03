"""Conservative tangent-plane mesh clearance checks for both Garage orientations."""
import itertools
import re
import numpy as np
import trimesh
import render_final_3d_showcase as render

config = (render.ROOT/'src/base/shared/BaseConfig.luau').read_text()
models = {name: render.load(f'base_expansion/Dustfall_{name}_GameReady.glb') for name in render.EXPANSIONS}
positions = {}
for name in models:
    match = re.search(r'Model="'+name+r'".*?Position=Vector3.new\(([^)]+)\)', config)
    assert match, name
    positions[name] = np.array([float(v) for v in match[1].split(',')])
base = render.station(render.load('base_station/Dustfall_Base_Modules_GameReady.glb'))
garage = render.load('robots/Dustfall_Garage_GameReady.glb')
for side in (-1, 1):
    bounds = {'Starter': base.bounds[:, [0, 2]]}
    for name, scene in models.items():
        bounds[name] = (scene.bounds + positions[name])[:, [0, 2]]
    frame = trimesh.transformations.translation_matrix((side*36, 0, 0)) @ trimesh.transformations.rotation_matrix(side*np.pi/2, (0, 1, 0))
    placed = trimesh.Scene()
    render.add_transformed(placed, garage, 'Garage', frame)
    bounds['Garage'] = placed.bounds[:, [0, 2]]
    for (a, aa), (b, bb) in itertools.combinations(bounds.items(), 2):
        gaps = np.maximum(bb[0]-aa[1], aa[0]-bb[1])
        assert max(gaps) > 1, (side, a, b, gaps)
    # Both purchase pads require at least a 2.5-stud clear radius.
    for pad in ((-10, -20), (-28, -23)):
        for name, box in bounds.items():
            distance = np.linalg.norm(np.maximum(np.maximum(box[0]-pad, np.array(pad)-box[1]), 0))
            assert distance > 2.5, (side, 'pad', name, distance)
print('PASS: all building mesh bounds have clearance in both Garage layouts; both pad disks remain clear')
print('NOT TESTED: crater slopes, native collision, dynamic solar arms, or player/robot path traversal')
