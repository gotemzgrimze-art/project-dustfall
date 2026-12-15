"""Headless layout proof. Run with Luau on PATH and the project's Pillow / numpy.
Projects the generated game meshes with the real shop camera from the test run.
No native lighting, font shaping or Roblox screen capture.
"""
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
from collections import defaultdict

import numpy as np
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
out = root / "assets/previews/quality_feel"
out.mkdir(parents=True, exist_ok=True)
trace = subprocess.check_output([sys.executable, str(root / 'tools/check_equipment.py'),
                                 '--luau-dir', str(Path(shutil.which("luau")).parent),
                                 '--layout-trace'], text=True)
cards = []
icons = defaultdict(list)
for line in trace.splitlines():
    kind, *fields = line.split('\t')
    if kind == 'CARD':
        tier, width, height, *details = fields
        rects = {}
        cards.append((tier, int(width), int(height), details, rects))
    if kind == 'RECT':
        rects[fields[0]] = tuple(map(int, fields[1:]))
    if kind == 'ICON':
        icons[fields[0]].append(list(map(float, fields[1:])))

theme = (root/'src/moon/client/LiquidGlassTheme.luau').read_text()
palette = {k: tuple(map(int, v.split(','))) for k, v in re.findall(r'(\w+)=Color3.fromRGB\(([\d,]+)\)',theme)}
deep, mint, cream = (palette[k] for k in ('Deep','Cyan','Coins'))
white = (255,255,255)
font = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
scale = 3


def box(x, y, w, h):
    return tuple(round(t*scale) for t in (x,y,x+w,y+h))


def label(text, x, y, size, ink=white, anchor="mm"):
    draw.text((x*scale,y*scale),text,font=ImageFont.truetype(font, size*scale),fill=ink,anchor=anchor)


def render_tool(tier, pos, look, fov, x, y, width, height):
    right = np.cross(look,[0,1,0])
    right /= np.linalg.norm(right)
    projection = np.array([right,np.cross(look,right),look]).T
    focal = height/2/math.tan(math.radians(fov/2))
    triangles = []
    for file in sorted((root/'src/vacuum/shared').glob(tier+'Geometry_*.luau')):
        if 'DustFill' in file.name:
            continue
        fields = dict(re.findall(r'\["(\w+)"\]=\{([^{}]+)\}',file.read_text()))
        vertices = np.fromstring(fields['vertices'],sep=',').reshape(-1,3)
        indices = np.fromstring(fields['faces'],dtype=int,sep=',').reshape(-1,3)-1
        rgb = np.fromstring(fields['color'],sep=',')[:3]
        view = (vertices-pos) @ projection
        pixels = (view[:,:2]*focal/view[:,2:] + (x+width/2,y+height/2))*scale
        normals = np.fromstring(fields['normals'],sep=',').reshape(-1,3)[indices].mean(1)
        lighting = .68+.38*np.clip(normals @ [.45,.8,-.4],0,1)
        alpha = 90 if 'ChamberGlass' in file.name else 255
        for depth, points, color in zip(view[indices,2].mean(1),pixels[indices],lighting[:,None]*rgb):
            triangles.append((depth,points,tuple(color.clip(0,255).astype(int))+(alpha,)))
    for _, points, color in sorted(triangles,key=lambda t:-t[0]):
        draw.polygon(points.flatten().tolist(),fill=color)


image = Image.new('RGB',(1040*scale,878*scale),'#0e1c28')
draw = ImageDraw.Draw(image,'RGBA')
label('Equipment   /   Card layout at 1× UI scale',30,30,20,white,'lm')
label('Production mesh projections and UI values   ·   Headless rendering with substitute typography',30,61,14,mint,'lm')
for tier,w,h,data,rect in cards:
    if tier not in ('MK2','MK3'):
        continue
    x,y = (638 if w<400 else 56), (100 if tier=='MK2' else 116+h)
    draw.rounded_rectangle(box(x,y,w,h),radius=16*scale,fill=deep,outline='#435567',width=scale)
    for field, (dx,dy,bw,bh) in rect.items():
        px,py=x+dx,y+dy
        if field=='preview':
            render_tool(tier,np.array(data[:3],float),np.array(data[3:6],float),float(data[6]),px,py,bw,bh)
            continue
        if field in ('name','action'):
            selected=field=='name' and tier=='MK2'
            draw.rounded_rectangle(box(px,py,bw,bh),radius=12*scale,fill='#3a575e' if selected else '#36485b',
                                   outline=mint if selected else '#647687',width=scale)
            label(data[7 if field=='name' else 10],px+bw/2,py+bh/2,16 if field=='name' else 15)
        elif field=='stats':
            for i,stat in enumerate(data[8].split('|')):
                label(stat,px,py+bh/2+(i-1)*18,15,palette['White'],'lm')
        else:
            label(data[9],px,py+bh/2,14,mint if tier=='MK2' else cream,'lm')
label('1366 × 768  ·  laptop',56,685,16,cream,'lm')
label('390 × 844  ·  portrait',56,718,16,cream,'lm')
label('Scrolled card excerpts  /  MK2 equipped',56,762,14,palette['Secondary'],'lm')
label('Fixture balance   0 Coins    •    Level 10',56,789,14,palette['Secondary'],'lm')
image.resize((1040,878),Image.Resampling.LANCZOS).save(out/'Equipment.png')

image=Image.new('RGB',(810*scale,380*scale),deep)
draw=ImageDraw.Draw(image)
label('HUD   /   Native shape recipes',25,30,19,white,'lm')
for i,(name,shapes) in enumerate(sorted(icons.items())):
    x,y=80+160*(i%5),93+106*(i//5)
    for shape in shapes:
        cx,cy,w,h,r,rotation,stroke=(shape+[0,0])[:7]
        tile=Image.new("RGBA",(72*scale,72*scale))
        g=ImageDraw.Draw(tile)
        g.rounded_rectangle(box(36-w,36-h,2*w,2*h),round(r*2*scale),outline=white if stroke else None,
                            fill=None if stroke else white,width=round(stroke*2*scale))
        tile=tile.rotate(-rotation)
        image.paste(tile,(round((x+2*cx-60)*scale),round((y+2*cy-60)*scale)),tile)
    label(name,x,y+40,15,mint)
image.resize((810,380),Image.Resampling.LANCZOS).save(out/'Icons.png')
