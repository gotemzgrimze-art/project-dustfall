"""Generate Project Dustfall's stylized cratered Moon assets."""
import math
import zipfile
from pathlib import Path

import numpy as np
import trimesh
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parent / "assets"
OUT.mkdir(parents=True, exist_ok=True)
RADIUS = 110.0
SEED = 20261102
rng = np.random.default_rng(SEED)


def norm(v):
    return np.asarray(v, dtype=float) / np.linalg.norm(v)


craters = []


def add_crater(direction, angular_radius, depth, rim):
    center = norm(direction)
    if np.dot(center, np.array([0, 1, 0])) > np.cos(0.43 + angular_radius):
        return False
    craters.append(
        (center, float(angular_radius), float(depth), float(rim), float(rng.uniform(0, 6.28318)))
    )
    return True


for d, a, dep, rim in [
    ([0.63, 0.23, 0.74], .255, 10.2, 3.2),
    ([-0.40, 0.14, 0.91], .210, 8.2, 2.8),
    ([0.80, -0.48, 0.36], .240, 9.2, 3.0),
    ([-0.78, -0.22, 0.58], .198, 6.6, 2.2),
    ([0.16, -0.83, 0.54], .235, 8.5, 2.4),
    ([-0.72, -0.35, -0.60], .270, 10.1, 3.0),
    ([0.60, 0.17, -0.78], .240, 7.8, 2.9),
    ([0.03, -0.87, -0.49], .258, 9.5, 2.5),
    ([-0.85, 0.20, -0.49], .225, 8.5, 2.6),
]:
    add_crater(d, a, dep, rim)


def scatter_craters(count, a_min, a_max, min_gap, depth_factor=0.33):
    accepted = 0
    for _ in range(count * 80):
        if accepted >= count:
            break
        v = norm(rng.normal(size=3))
        a = float(rng.uniform(a_min, a_max))
        if float(np.dot(v, [0, 1, 0])) > np.cos(0.44 + a):
            continue
        if a > 0.075 and any(
            float(np.dot(v, c)) > np.cos(min_gap * (a + ca)) for c, ca, *_ in craters
        ):
            continue
        depth = RADIUS * a * depth_factor * float(rng.uniform(.85, 1.18))
        rim = max(0.25, depth * float(rng.uniform(.23, .38)))
        add_crater(v, a, depth, rim)
        accepted += 1
    print("Scattered", accepted, "of", count, "at", a_min, a_max, flush=True)


scatter_craters(27, .079, .150, .80, 0.35)
scatter_craters(85, .026, .067, .72, 0.28)
print("Total craters:", len(craters), flush=True)


def smoothstep(x, a, b):
    t = np.clip((x - a) / (b - a), 0., 1.)
    return t * t * (3 - 2 * t)


def displacement(dirs):
    x, y, z = dirs[:, 0], dirs[:, 1], dirs[:, 2]
    n0 = (
        1.05 * np.sin(7.1 * x + 2.2 * z) * np.sin(8.2 * y - 3.1 * z)
        + 0.65 * np.sin(14.7 * z - 4.5 * x) * np.cos(17.2 * y + 2.3 * x)
        + 0.23 * np.sin(39.4 * x + 5.5 * z) * np.cos(33.9 * y - 2.2 * x)
    )
    ang = np.arccos(np.clip(y, -1, 1))
    plateau_flat = 1 - smoothstep(ang, .17, .365)
    rad = RADIUS + n0 * (1 - .85 * plateau_flat)
    rad += np.minimum(8., RADIUS / np.clip(y, 0.75, 1.) - RADIUS) * plateau_flat

    for center, a, depth, rim, phase in craters:
        dot = dirs @ center
        candidate = dot > math.cos(1.36 * a)
        if not candidate.any():
            continue
        angle = np.arccos(np.clip(dot[candidate], -1, 1))
        tangent = np.cross(center, np.array([0, 1, 0]))
        tangent = tangent / max(np.linalg.norm(tangent), 1e-8)
        binormal = np.cross(center, tangent)
        v = dirs[candidate]
        az = np.arctan2(v @ binormal, v @ tangent)
        distortion = 1 + .045 * np.sin(6 * az + phase) + .029 * np.sin(11 * az + phase * 1.7)
        q = angle / (a * distortion)
        bowl = -depth * (1 - smoothstep(q, .12, .955))
        ring = rim * np.exp(-((q - 1.015) / .125) ** 2)
        outside = .15 * rim * np.exp(-((q - 1.23) / .110) ** 2)
        terrace = -.085 * depth * np.exp(-((q - .60) / .090) ** 2) if a > .17 else 0
        rad[candidate] += bowl + ring + outside + terrace
    return rad


def sphere_mesh(lat_segments, lon_segments):
    theta = np.arange(1, lat_segments, dtype=np.float64) * np.pi / lat_segments
    phi = np.arange(lon_segments + 1, dtype=np.float64) * 2 * np.pi / lon_segments
    th, ph = np.meshgrid(theta, phi, indexing="ij")
    dirs = np.stack(
        [np.sin(th) * np.cos(ph), np.cos(th), np.sin(th) * np.sin(ph)], axis=-1
    ).reshape(-1, 3)
    verts = dirs * displacement(dirs)[:, None]
    uv = np.stack([ph.reshape(-1) / (2 * np.pi), 1 - th.reshape(-1) / np.pi], axis=1)
    top = np.repeat([[0., RADIUS, 0.]], lon_segments, axis=0)
    bottom = np.repeat([[0., -RADIUS, 0.]], lon_segments, axis=0)
    topuv = np.stack([(np.arange(lon_segments) + .5) / lon_segments, np.ones(lon_segments)], axis=1)
    bottomuv = np.stack([(np.arange(lon_segments) + .5) / lon_segments, np.zeros(lon_segments)], axis=1)
    ring_count = (lat_segments - 1) * (lon_segments + 1)
    verts = np.concatenate([verts, top, bottom], axis=0)
    uv = np.concatenate([uv, topuv, bottomuv], axis=0)
    faces = []
    stride = lon_segments + 1
    for k in range(lat_segments - 2):
        a = np.arange(lon_segments, dtype=np.int32) + k * stride
        b = a + stride
        faces.append(np.stack([a, a + 1, b], axis=1))
        faces.append(np.stack([a + 1, b + 1, b], axis=1))
    a = np.arange(lon_segments, dtype=np.int32)
    faces.append(np.stack([np.arange(ring_count, ring_count + lon_segments, dtype=np.int32), a, a + 1], axis=1))
    last = (lat_segments - 2) * stride + np.arange(lon_segments, dtype=np.int32)
    faces.append(np.stack([np.arange(ring_count + lon_segments, ring_count + 2 * lon_segments, dtype=np.int32), last + 1, last], axis=1))
    mesh = trimesh.Trimesh(
        vertices=verts.astype("float32"), faces=np.concatenate(faces, axis=0),
        process=False, validate=False,
    )
    mesh.metadata["name"] = "Dustfall_CartoonMoon"
    return mesh, uv.astype("float32")


print("Generating paintable texture...", flush=True)
w, h = 2048, 1024
noise1 = gaussian_filter(rng.normal(size=(h, w)).astype("float32"), sigma=21)
noise2 = gaussian_filter(rng.normal(size=(h, w)).astype("float32"), sigma=3)
noise3 = rng.normal(size=(h, w)).astype("float32")
noise1 /= noise1.std() + 1e-7
noise2 /= noise2.std() + 1e-7
base = np.array([181., 187., 196.], dtype="float32")
variation = 4.4 * noise1 + 2.5 * noise2 + 1.3 * noise3
texture = np.clip(
    base[None, None, :] + variation[:, :, None] * np.array([.92, 1., 1.08])[None, None, :],
    0, 255,
).astype("uint8")
img = Image.fromarray(texture, "RGB")
texture_path = OUT / "Dustfall_Moon_NeutralTexture.png"
img.save(texture_path, optimize=True)

from trimesh.visual.material import SimpleMaterial
from trimesh.visual.texture import TextureVisuals

mat = SimpleMaterial(
    image=img, diffuse=[255, 255, 255, 255], ambient=[110, 110, 110, 255],
    specular=[25, 25, 25, 255], glossiness=4,
)


def make_and_export(label, lat, lon, export_obj=False):
    print("Build", label, lat, lon, flush=True)
    mesh, uv = sphere_mesh(lat, lon)
    mesh.visual = TextureVisuals(uv=uv, image=img, material=mat)
    out = OUT / f"Dustfall_CartoonMoon_{label}.glb"
    mesh.export(out)
    print("exported", out.name, out.stat().st_size, "bytes", len(mesh.vertices), "verts", len(mesh.faces), "faces", flush=True)
    if export_obj:
        obj, files = trimesh.exchange.obj.export_obj(
            mesh, include_texture=True, return_texture=True, mtl_name="Dustfall_Moon.mtl"
        )
        od = OUT / "Dustfall_Moon_OBJ_Files"
        od.mkdir(exist_ok=True)
        (od / "Dustfall_CartoonMoon.obj").write_text(obj)
        for fname, contents in files.items():
            (od / fname).write_bytes(contents)
        with zipfile.ZipFile(OUT / "Dustfall_CartoonMoon_OBJ_Textured.zip", "w", zipfile.ZIP_DEFLATED) as archive:
            for fp in sorted(od.iterdir()):
                archive.write(fp, fp.name)
    return mesh, out


make_and_export("GameReady", 96, 192, True)
make_and_export("HighDetail", 192, 384, False)

readme = """PROJECT DUSTFALL -- CARTOON MOON 3D ASSET
================================================
One spherical Moon with real recessed crater bowls and raised rims.
Diameter: approximately 220 Roblox studs; center: (0, 0, 0).
The flattened buildable area is at the north (+Y) pole.

ROBLOX STUDIO
1. Import Dustfall_CartoonMoon_GameReady.glb with the 3D Importer.
2. If needed, import Dustfall_Moon_NeutralTexture.png separately.
3. Set Anchored=true and initially keep the model centered at (0, 0, 0).
4. Add radial gravity before normal play; Roblox gravity is not planetary.
5. Test Default collision, then PreciseConvexDecomposition if crater floors misbehave.

Keep cleanable dust and debris as separate objects/layers. Do not bake it into this texture.
"""
(OUT / "Dustfall_Moon_README.txt").write_text(readme)
print("All exports finished", flush=True)
