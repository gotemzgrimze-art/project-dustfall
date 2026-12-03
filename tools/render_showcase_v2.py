"""Render revised production GLBs and a reproducible before/after comparison."""
from pathlib import Path
import subprocess
import sys
import io
import json
from PIL import Image
import numpy as np
import trimesh
import render_final_3d_showcase as showcase

BEFORE = 'assets-before-visual-v2'
original_load = showcase.load


def dressed_rig(scene):
    """Representative R6 proportions, using the runtime accessory size/offsets."""
    result = trimesh.Scene()
    shell = (232, 237, 240, 255)
    for name, size, center in (
        ('Torso', (2, 2, 1), (0, 3, 0)),
        ('LeftArm', (1, 2, 1), (-1.5, 3, 0)),
        ('RightArm', (1, 2, 1), (1.5, 3, 0)),
        ('LeftLeg', (1, 2, 1), (-.5, 1, 0)),
        ('RightLeg', (1, 2, 1), (.5, 1, 0)),
        ('Head', (2, 1, 1), (0, 4.5, 0)),
    ):
        if name == 'Head':
            mesh = trimesh.creation.icosphere(subdivisions=3)
            mesh.apply_scale((.9, .43, .43))
        else:
            mesh = trimesh.creation.box(extents=np.array(size)*(.97 if name != 'Torso' else 1))
        mesh.apply_translation(center)
        mesh.visual = trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(
            baseColorFactor=((50, 78, 100, 255) if name != 'Torso' else shell), roughnessFactor=.6))
        result.add_geometry(mesh, node_name=name)
    for name, mesh in scene.geometry.items():
        if name == 'HelmetShell': size, center = (2.64, 1.32, 1.32), (0, 4.5, 0)
        elif name == 'HelmetVisor': size, center = (1.82, .47, .13), (0, 4.5, -.66)
        elif name == 'LifeSupportPack': size, center = (1.25, 1.65, .5), (0, 3.1, .72)
        elif name == 'PackIndicator': size, center = (.55, .13, .04), (0, 3.4, .98)
        elif name.startswith('Shoulder'):
            side = -1 if name.endswith('_-1') else 1
            trim = 'Trim' in name
            size = (.5, .07, .75) if trim else (.52, .28, .72)
            center = (side*1.1, 4.06 if trim else 3.72, 0)
        else: continue
        part = mesh.copy()
        part.vertices = (part.vertices - part.bounds.mean(0)) * (np.array(size)/part.extents) + center
        result.add_geometry(part, node_name=name)
    return result


def load(path):
    scene = original_load(path)
    if any(f'Dustfall_{name}_' in path for name in showcase.SUITS):
        return dressed_rig(scene)
    return scene


if __name__ == '__main__':
    showcase.OUT = showcase.ASSETS / 'previews/final_3d_showcase_v2'
    showcase.load = load
    original_sheet = showcase.sheet
    def sheet(name, title, items, columns, footer="Production GLB geometry · Studio appearance unverified"):
        if name == "Astronaut_Suits.png":
            title = "ASTRONAUT COSMETICS / REPRESENTATIVE R6"
            footer = "Runtime accessory dimensions on an illustrative R6 mannequin · other avatar configurations unverified"
        original_sheet(name, title, items, columns, footer)
    showcase.sheet = sheet
    if "--package-only" in sys.argv:
        groups = {
            "Vacuum_Lineup": [(n, f"Vacuum_{n}_FrontThreeQuarter.png") for n in showcase.VACUUMS],
            "Vacuum_Skins": [(n, f"Cosmetic_{n}_FrontThreeQuarter.png") for n in showcase.VACUUM_SKINS],
            "Robot_Skins": [("LunarSweeperR1", "Robot_LunarSweeperR1_FrontThreeQuarter.png")] + [(n, f"Cosmetic_{n}_FrontThreeQuarter.png") for n in showcase.ROBOT_SKINS],
            "Astronaut_Suits": [(n, f"Cosmetic_{n}_FrontThreeQuarter.png") for n in showcase.SUITS],
            "Base_Themes": [(n, f"Cosmetic_{n}_FrontThreeQuarter.png") for n in showcase.BASE_THEMES],
            "Base_Buildings": [(n, f"Building_{n}_FrontThreeQuarter.png") for n in ["StarterMoonBase", *showcase.EXPANSIONS, "RobotGarage", "DustCollectionStation"]],
        }
        for name, entries in groups.items():
            images = []
            for label, filename in entries:
                with Image.open(showcase.OUT/filename) as image:
                    images.append((label, image.crop((60,95,1860,995)).resize((900,450))))
            columns = 4 if name == "Base_Buildings" else 2 if name == "Robot_Skins" else 3
            sheet(name+".png", name.replace("_", " ").upper(), images, columns)
    else:
        showcase.main(resume="--resume" in sys.argv)
    comparisons = []
    for name, path in (
        ('Research laboratory', 'base_expansion/Dustfall_ResearchLaboratory_GameReady.glb'),
        ('Processing facility', 'base_expansion/Dustfall_DustProcessingFacility_GameReady.glb'),
        ('Heavy extractor MK5', showcase.VACUUMS['MK5']),
    ):
        blob = subprocess.check_output(['git', 'show', f'{BEFORE}:assets/{path}'], cwd=showcase.ROOT)
        old = trimesh.load(io.BytesIO(blob), file_type='glb', force='scene')
        for label, scene in (('Before', old), ('After', original_load(path))):
            comparisons.append((name + ' / ' + label, showcase.render(scene, showcase.VIEWS['FrontThreeQuarter'])))
    showcase.sheet('Before_After_Comparison.png', 'PRODUCTION GEOMETRY / BEFORE AND AFTER', comparisons, 2)
    lines = ['# Dustfall production geometry showcase v2', '',
             'Rendered from production GLBs with the existing CPU depth-buffer renderer. Materials use embedded colors. Native Roblox shading and transparency require Studio review.', '',
             'Before assets and generators are reproducible with Git tag `assets-before-visual-v2` (commit `9a72274`). The first showcase remains in its original directory.', '',
             'Astronaut previews use representative R6 dimensions and runtime accessory offsets. Avatar body colors are illustrative. R15 and custom avatar fitting remain unverified.', '',
             'The complete base is a tangent-plane layout preview. Runtime construction uses the existing spherical grounding function. Solar moved to local (0, 0, 48) and Silo to (27, 0, -35) to clear both Garage layouts. Existing saved ownership reconstructs at the configured placement without purchase charges.', '',
             'Particle effects are represented by a labeled static reference. Studio animation, collision, imports, and gameplay remain unverified.', '']
    for path in sorted(showcase.OUT.glob('*.png')):
        lines.extend([f'## {path.stem}', '', f'![{path.stem}](./{path.name})', ''])
    (showcase.OUT/'INDEX.md').write_text('\n'.join(lines))
    print(showcase.package())
