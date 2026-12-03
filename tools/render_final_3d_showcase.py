"""Render Dustfall's existing GLBs into a reproducible, clearly labeled CPU showcase.

This does not fabricate mesh detail, import assets into Roblox, or simulate runtime
ParticleEmitters. It uses the existing depth-buffer renderer and embedded GLB colors.
"""
from __future__ import annotations

from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import argparse
import math
import time

import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageOps

from build_base import assemblies, render_faces, transform

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
OUT = ASSETS / "previews" / "final_3d_showcase"
BACKGROUND = (15, 24, 38)
WHITE = (235, 243, 246)
MUTED = (155, 181, 195)
CYAN = (93, 212, 208)
ORANGE = (246, 184, 93)

VACUUMS = {
    "MK1": "vacuum_mk1/Dustfall_MK1_GameReady.glb",
    **{f"MK{i}": f"vacuum_equipment/MK{i}/Dustfall_MK{i}_GameReady.glb" for i in range(2, 6)},
    "PrismaticCycloneX": "prismatic_cyclone_x/Prismatic_Cyclone_X_GameReady.glb",
}
VACUUM_SKINS = ["PrismaticCyclone", "BlackTitanium", "GoldenLunar", "FrozenCrystal", "Meteorite"]
ROBOT_SKINS = ["CyberSweeper", "GoldenExplorer", "ArcticRover"]
SUITS = ["LunarCommander", "DeepSpaceExplorer", "PrismaticAstronaut"]
BASE_THEMES = ["LuxuryObservatory", "IndustrialBlackout", "AdvancedResearchBlue"]
EXPANSIONS = ["SolarPowerStation", "DustStorageSilo", "ResearchLaboratory", "DustProcessingFacility"]
VIEWS = {
    "FrontThreeQuarter": (.9, .52, -1.0),
    "RearThreeQuarter": (-.9, .46, .95),
    "DetailCloseUp": (1.0, .26, -.45),
}


def font(size: int, bold: bool = False):
    name = "DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"
    return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/" + name, size)


def load(path: str) -> trimesh.Scene:
    source = ASSETS / path
    if not source.is_file() or source.stat().st_size == 0:
        raise FileNotFoundError(source)
    return trimesh.load(source, force="scene")


def add_transformed(target: trimesh.Scene, source: trimesh.Scene, prefix: str, matrix: np.ndarray):
    for index, node in enumerate(source.graph.nodes_geometry):
        local, key = source.graph[node]
        target.add_geometry(
            source.geometry[key],
            transform=matrix @ local,
            geom_name=f"{prefix}_{index}_{key}",
            node_name=f"{prefix}_{index}_{node}",
        )


def station(modules: trimesh.Scene, stages=("Floor", "Walls", "Roof", "Collector")) -> trimesh.Scene:
    scene = trimesh.Scene()
    for stage in stages:
        for entry_index, entry in enumerate(assemblies[stage]):
            placement = transform(entry)
            if stage == "Collector":
                placement = placement.copy()
                placement[:3, 3] += [8, 0, 5] if len(stages) > 1 else [0, 0, 0]
            for key, mesh in modules.geometry.items():
                if key.split("__")[0] == entry["component"]:
                    scene.add_geometry(mesh, transform=placement,
                                       geom_name=f"{stage}_{entry_index}_{key}",
                                       node_name=f"{stage}_{entry_index}_{key}")
    return scene


def complete_base(base: trimesh.Scene, expansion: dict[str, trimesh.Scene], garage: trimesh.Scene) -> trimesh.Scene:
    """Slot-one authored tangent offsets; no invented station components."""
    scene = trimesh.Scene()
    add_transformed(scene, base, "StarterBase", np.eye(4))
    positions = {
        "SolarPowerStation": (0, 0, 48),
        "DustStorageSilo": (27, 0, -35),
        "ResearchLaboratory": (-34, 0, 30),
        "DustProcessingFacility": (34, 0, 30),
    }
    for name, model in expansion.items():
        matrix = trimesh.transformations.translation_matrix(positions[name])
        add_transformed(scene, model, name, matrix)
    garage_frame = trimesh.transformations.translation_matrix((-36, 0, 0)) @ \
        trimesh.transformations.rotation_matrix(-math.pi / 2, (0, 1, 0))
    add_transformed(scene, garage, "Garage", garage_frame)
    return scene


def render(scene: trimesh.Scene, eye: tuple[float, float, float], size=(900, 450)) -> Image.Image:
    direction = np.asarray(eye, dtype=float)
    direction /= np.linalg.norm(direction)
    right = np.cross((0, 1, 0), direction)
    right /= np.linalg.norm(right)
    up = np.cross(direction, right)
    light = np.asarray((-.42, .78, -.45), dtype=float)
    light /= np.linalg.norm(light)
    center = scene.bounds.mean(axis=0)
    distance = np.linalg.norm(scene.extents) * 3
    faces = []
    for node in scene.graph.nodes_geometry:
        if "DustFill" in node or "__ImportPivot" in node:
            continue
        matrix, key = scene.graph[node]
        mesh = scene.geometry[key].copy()
        mesh.apply_transform(matrix)
        material = getattr(mesh.visual, "material", None)
        rgba = getattr(material, "baseColorFactor", None)
        if rgba is None:
            rgba = np.array((175, 193, 203, 255), dtype=float)
        else:
            rgba = np.asarray(rgba, dtype=float)
            if rgba.max() <= 1:
                rgba *= 255
        vertices = mesh.vertices - center
        xy = np.column_stack((vertices @ right, -(vertices @ up)))
        depth = vertices @ direction
        reciprocal = 1 / (distance - depth)
        xy *= (distance * reciprocal)[:, None]
        normals = mesh.face_normals
        diffuse = np.clip(.55 + .34 * (normals @ light) + .13 * (normals @ direction), .35, 1.06)
        colors = np.column_stack((np.minimum(255, diffuse[:, None] * rgba[:3]),
                                  np.full(len(diffuse), rgba[3])))
        faces.extend(zip(reciprocal[mesh.faces], xy[mesh.faces], colors))
    if not faces:
        raise ValueError("The GLB scene contains no renderable triangles")
    return render_faces(faces, *size)


def hero(raw: Image.Image, title: str, subtitle: str, path: Path):
    image = Image.new("RGB", (1920, 1080), BACKGROUND)
    image.paste(raw.resize((1800, 900), Image.Resampling.LANCZOS), (60, 95))
    draw = ImageDraw.Draw(image)
    draw.text((64, 28), "DUSTFALL  /  3D ASSET SHOWCASE", font=font(30, True), fill=CYAN)
    draw.text((64, 998), title, font=font(28, True), fill=WHITE)
    draw.text((64, 1034), subtitle, font=font(19), fill=MUTED)
    image.save(path, optimize=True)


def sheet(name: str, title: str, items: list[tuple[str, Image.Image]], columns: int,
          footer: str = "Rendered from existing gameplay GLBs · Studio import and in-game appearance unverified"):
    width, height = 1920, 1080
    rows = math.ceil(len(items) / columns)
    top, bottom = 92, 75
    card_w, card_h = width // columns, (height - top - bottom) // rows
    image = Image.new("RGB", (width, height), BACKGROUND)
    draw = ImageDraw.Draw(image)
    draw.text((42, 30), title, font=font(30, True), fill=CYAN)
    for index, (label, raw) in enumerate(items):
        x = index % columns * card_w
        y = top + index // columns * card_h
        draw.rounded_rectangle((x + 12, y + 6, x + card_w - 12, y + card_h - 8),
                               radius=16, fill=(22, 35, 50), outline=(50, 78, 100), width=2)
        art_h = card_h - 72
        # Fit the actual silhouette without stretching tall or wide models.
        bounds = ImageChops.difference(raw.convert("RGB"), Image.new("RGB", raw.size, BACKGROUND)).getbbox()
        cropped = raw.crop(bounds) if bounds else raw
        art = ImageOps.contain(cropped, (card_w - 64, art_h - 16), Image.Resampling.LANCZOS)
        image.paste(art, (x + (card_w-art.width)//2, y + 16 + (art_h-art.height)//2))
        draw.text((x + 24, y + card_h - 47), label, font=font(20, True), fill=WHITE)
    draw.text((42, 1034), footer, font=font(16), fill=MUTED)
    image.save(OUT / name, optimize=True)


def package():
    archive = OUT / "Dustfall_Final_3D_Showcase.zip"
    with ZipFile(archive, "w", ZIP_DEFLATED, compresslevel=6) as zip_file:
        zip_file.write(OUT / "INDEX.md", "INDEX.md")
        for path in sorted(OUT.glob("*.png")):
            zip_file.write(path, path.name)
    return archive


def main(sample: bool = False, refresh_buildings: bool = False, resume: bool = False):
    OUT.mkdir(parents=True, exist_ok=True)
    start = time.monotonic()
    base_modules = load("base_station/Dustfall_Base_Modules_GameReady.glb")
    base = station(base_modules)
    collector = station(base_modules, ("Collector",))
    expansions = {name: load(f"base_expansion/Dustfall_{name}_GameReady.glb") for name in EXPANSIONS}
    garage = load("robots/Dustfall_Garage_GameReady.glb")
    originals = {name: load(path) for name, path in VACUUMS.items()}
    robot = load("robots/Dustfall_R1_GameReady.glb")
    buildings = {"StarterMoonBase": base, **expansions, "RobotGarage": garage,
                 "DustCollectionStation": collector}
    major = {**{f"Vacuum_{name}": scene for name, scene in originals.items()},
             **{f"Building_{name}": scene for name, scene in buildings.items()},
             "Robot_LunarSweeperR1": robot}
    if refresh_buildings:
        front = {}
        for name in EXPANSIONS:
            key = f"Building_{name}"
            for angle, eye in VIEWS.items():
                raw = render(expansions[name], eye)
                if angle == "FrontThreeQuarter":
                    front[key] = raw
                hero(raw, key.replace("_", " / "),
                     f"{angle} · rendered from corrected GameReady GLB",
                     OUT / f"{key}_{angle}.png")
            print("Refreshed", key, flush=True)
        for name in ("StarterMoonBase", "RobotGarage", "DustCollectionStation"):
            path = OUT / f"Building_{name}_FrontThreeQuarter.png"
            with Image.open(path) as old:
                front[f"Building_{name}"] = old.crop((60, 95, 1860, 995)).resize((900, 450), Image.Resampling.LANCZOS)
        sheet("Base_Buildings.png", "MOON BASE BUILDINGS",
              [(key, front[f"Building_{key}"]) for key in buildings], 4)
        raw = render(complete_base(base, expansions, garage), (1.0, .8, -1.1), (1200, 600))
        hero(raw, "Complete Moon Base / authored slot-one offsets",
             "Starter station + four expansions + Robot Garage · tangent-plane preview, terrain curvature omitted",
             OUT / "Complete_Moon_Base.png")
        archive = package()
        print(f"Refreshed building renders and ZIP ({archive.stat().st_size:,} bytes) in {time.monotonic()-start:.1f}s", flush=True)
        return
    skins = {name: load(f"cosmetics/Dustfall_{name}_GameReady.glb") for name in VACUUM_SKINS}
    robot_skins = {name: load(f"cosmetics/Dustfall_{name}_GameReady.glb") for name in ROBOT_SKINS}
    suits = {name: load(f"cosmetics/Dustfall_{name}_GameReady.glb") for name in SUITS}
    themes = {name: station(load(f"cosmetics/Dustfall_{name}_GameReady.glb")) for name in BASE_THEMES}
    if sample:
        raw = render(originals["MK1"], VIEWS["FrontThreeQuarter"])
        hero(raw, "Handheld Lunar Vacuum MK1", "Front three-quarter · actual GameReady GLB", Path("/tmp/dustfall-showcase-sample-MK1.png"))
        print("Sample rendered", time.monotonic() - start, "seconds", flush=True)
        return

    front: dict[str, Image.Image] = {}
    index: list[tuple[str, str, str]] = []
    for key, scene in major.items():
        for angle, eye in VIEWS.items():
            cached = OUT / f"{key}_{angle}.png"
            raw = Image.open(cached).crop((60,95,1860,995)).resize((900,450)) if resume and cached.exists() else render(scene, eye)
            if angle == "FrontThreeQuarter":
                front[key] = raw
            filename = f"{key}_{angle}.png"
            hero(raw, key.replace("_", " / "), f"{angle} · rendered from existing GameReady GLB",
                 OUT / filename)
            index.append(("Major models", key + " / " + angle, filename))
        print("Rendered major", key, flush=True)

    for group, models in (("Vacuum skin", skins), ("Robot skin", robot_skins),
                          ("Astronaut accessories", suits), ("Base theme", themes)):
        for key, scene in models.items():
            cached = OUT / f"Cosmetic_{key}_FrontThreeQuarter.png"
            raw = Image.open(cached).crop((60,95,1860,995)).resize((900,450)) if resume and cached.exists() else render(scene, VIEWS["FrontThreeQuarter"])
            front[key] = raw
            filename = f"Cosmetic_{key}_FrontThreeQuarter.png"
            hero(raw, key, f"{group} · existing GameReady GLB; runtime animation not simulated",
                 OUT / filename)
            index.append(("Cosmetics", key, filename))
            print("Rendered cosmetic", key, flush=True)

    sheet("Vacuum_Lineup.png", "SIX ORIGINAL VACUUMS",
          [(key, front[f"Vacuum_{key}"]) for key in VACUUMS], 3)
    sheet("Vacuum_Skins.png", "FIVE PREMIUM VACUUM SKINS",
          [(key, front[key]) for key in VACUUM_SKINS], 3)
    sheet("Robot_Skins.png", "LUNAR SWEEPER R1 & SKINS",
          [("LunarSweeperR1", front["Robot_LunarSweeperR1"])] +
          [(key, front[key]) for key in ROBOT_SKINS], 2)
    sheet("Astronaut_Suits.png", "ASTRONAUT COSMETIC ACCESSORIES",
          [(key, front[key]) for key in SUITS], 3,
          "Actual accessory meshes only · avatar rig and clothing are not represented")
    sheet("Base_Buildings.png", "MOON BASE BUILDINGS",
          [(key, front[f"Building_{key}"]) for key in buildings], 4)
    sheet("Base_Themes.png", "THREE MOON BASE THEMES",
          [(key, front[key]) for key in BASE_THEMES], 3)
    full = complete_base(base, expansions, garage)
    cached_base = OUT / "Complete_Moon_Base.png"
    raw = Image.open(cached_base).crop((60,95,1860,995)) if resume and cached_base.exists() else render(full, (1.0, .8, -1.1), (1200, 600))
    hero(raw, "Complete Moon Base / authored slot-one offsets",
         "Starter station + four expansions + Robot Garage · tangent-plane preview, terrain curvature omitted",
         OUT / "Complete_Moon_Base.png")
    sheet("Vacuum_Effects_Reference.png", "VACUUM EFFECT PACKS / STATIC REFERENCE",
          [(name, front["Vacuum_MK1"]) for name in
           ("Cyan Particle Flow", "Rainbow Cyclone", "Golden Stardust", "Meteor Sparks")], 2,
          "Same real MK1 mesh in each card · runtime particles, motion and lights cannot be represented accurately here")
    for filename, title in (("Vacuum_Lineup.png", "Vacuum lineup"),
                            ("Vacuum_Skins.png", "Vacuum skins"),
                            ("Robot_Skins.png", "Robot skins"),
                            ("Astronaut_Suits.png", "Astronaut accessories"),
                            ("Base_Buildings.png", "Base buildings"),
                            ("Base_Themes.png", "Base themes"),
                            ("Complete_Moon_Base.png", "Complete Moon Base"),
                            ("Vacuum_Effects_Reference.png", "Effect pack static reference")):
        index.append(("Comparison sheets", title, filename))

    lines = ["# Project Dustfall: final 3D showcase", "",
             "Every model image below was rendered from an existing GameReady GLB using the project's CPU depth-buffer pipeline. No Blender executable or Roblox Studio importer was available. Embedded GLB material colors are shown; Roblox lighting, transparency, rig fit, particles, sound, and actual gameplay appearance remain unverified.",
             "", "The four base expansion GLBs were regenerated after correcting the source generator's cylinder-axis mapping (trimesh creates Z-axis cylinders while Dustfall authors these buildings Y-up). The assets and comparison image show the corrected geometry.",
             "", "The `Complete_Moon_Base` sheet uses the authored slot-one tangent offsets from base construction. It omits the curved Moon terrain and is a placement reference, not a Studio screenshot. The authored Solar/Garage footprints are close enough to overlap in this slot-one view; verify and correct clearance in Studio before importing these as production buildings.",
             "", "Effect packs are Roblox ParticleEmitters, not GLBs. `Vacuum_Effects_Reference.png` repeats the actual MK1 mesh only to identify the equipment; it does **not** depict the animated effect.", ""]
    previous = None
    for category, label, filename in index:
        if category != previous:
            lines += [f"## {category}", ""]
            previous = category
        lines += [f"### {label}", "", f"![{label}](./{filename})", ""]
    lines += ["## Source model paths", "",
              "- Vacuums: `assets/vacuum_mk1/`, `assets/vacuum_equipment/MK2/` through `MK5/`, `assets/prismatic_cyclone_x/`.",
              "- Original base and collector: `assets/base_station/Dustfall_Base_Modules_GameReady.glb`.",
              "- Expansion buildings: `assets/base_expansion/Dustfall_<Building>_GameReady.glb`.",
              "- Robot and garage: `assets/robots/Dustfall_R1_GameReady.glb`, `Dustfall_Garage_GameReady.glb`.",
              "- Cosmetic meshes: `assets/cosmetics/Dustfall_<Cosmetic>_GameReady.glb`.", "",
              "The local ZIP contains this index and the PNG files only. No assets have been imported into Roblox Studio by this script.", ""]
    (OUT / "INDEX.md").write_text("\n".join(lines))
    archive = package()
    print(f"Showcase complete: {len(list(OUT.glob('*.png')))} PNGs, {archive.stat().st_size:,} ZIP bytes, {time.monotonic()-start:.1f}s", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--sample", action="store_true", help="Render one real MK1 GLB for pipeline inspection")
    parser.add_argument("--refresh-buildings", action="store_true", help="Re-render corrected expansion GLBs and repackage")
    arguments = parser.parse_args()
    main(arguments.sample, arguments.refresh_buildings)
