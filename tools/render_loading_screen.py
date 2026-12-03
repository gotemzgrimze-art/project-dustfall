"""Render the existing Dustfall Moon GLB and a loading-screen composition preview."""
from pathlib import Path
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/release'
OUT.mkdir(exist_ok=True)
scene = trimesh.load(ROOT/'assets/Dustfall_CartoonMoon_GameReady.glb', force='scene')
mesh = trimesh.util.concatenate([g for g in scene.geometry.values()])
vertices = mesh.vertices - mesh.bounds.mean(axis=0)
direction = np.array([.45, .3, 1.0]); direction /= np.linalg.norm(direction)
right = np.cross([0, 1, 0], direction); right /= np.linalg.norm(right)
up = np.cross(direction, right)
light = np.array([-.55, .7, .55]); light /= np.linalg.norm(light)
center = np.array([450, 450]); scale = 405/max(np.ptp(vertices@right), np.ptp(vertices@up)) * 2
screen = np.column_stack((vertices@right, -(vertices@up)))*scale + center
depth = vertices@direction
moon = Image.new('RGBA', (900, 900), (0, 0, 0, 0))
draw = ImageDraw.Draw(moon)
faces = sorted(mesh.faces, key=lambda f: float(depth[f].mean()))
for f in faces:
    a, b, c = vertices[f]
    normal = np.cross(b-a, c-a)
    normal /= max(np.linalg.norm(normal), 1e-9)
    shade = float(np.clip(.52 + .39*(normal@light), .25, .98))
    tint = np.array([191, 202, 211])*shade
    draw.polygon([tuple(point) for point in screen[f]], fill=tuple(tint.astype(int))+(255,))
moon.save(OUT/'Dustfall_LoadingMoon.png', optimize=True)

preview = Image.new('RGB', (1920, 1080), (11, 19, 32))
canvas = ImageDraw.Draw(preview)
for index in range(1, 60):
    x = (index*197)%1920; y = (index*433+71)%1080
    color = (92, 133, 153) if index%5 else (93, 212, 208)
    canvas.ellipse((x, y, x+2, y+2), fill=color)
preview.paste(moon.resize((760, 760), Image.Resampling.LANCZOS), (1020, 100), moon.resize((760, 760), Image.Resampling.LANCZOS))
font = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
bold = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
canvas.text((115, 225), 'PROJECT DUSTFALL', font=ImageFont.truetype(bold, 65), fill=(232, 237, 240))
canvas.text((120, 326), 'RESTORE THE MOON', font=ImageFont.truetype(bold, 30), fill=(93, 212, 208))
canvas.text((121, 383), 'LUNAR CLEANUP OPERATIONS  /  MISSION 01', font=ImageFont.truetype(font, 17), fill=(246, 184, 93))
canvas.rounded_rectangle((100, 815, 1820, 995), radius=20, fill=(23, 36, 53), outline=(86, 127, 147), width=2)
canvas.text((135, 846), 'GENERATING MOON TERRAIN...', font=ImageFont.truetype(bold, 25), fill=(232, 237, 240))
canvas.rounded_rectangle((155, 905, 1770, 913), radius=4, fill=(50, 78, 100))
canvas.rounded_rectangle((155, 905, 720, 913), radius=4, fill=(93, 212, 208))
canvas.text((135, 940), 'Hold your vacuum to collect lunar dust.', font=ImageFont.truetype(font, 21), fill=(232, 237, 240))
preview.save(OUT/'Dustfall_LoadingScreen_V2_Preview.png', optimize=True)
print('Rendered original Moon GLB and composition preview')
