"""Render fallback wedges from check_moon.py stdout. Usage: render_geology.py LOG PNG"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

groups = {}
for line in Path(sys.argv[1]).read_text().splitlines():
    if line.startswith("WEDGE\t"):
        values = list(map(float, line.split()[1:]))
        groups.setdefault(int(values[0]), []).append(np.array(values[1:]))
image = Image.new("RGB", (1100, 280), "#151f2e")
draw = ImageDraw.Draw(image)
draw.text((25, 20), "DUSTFALL   /   REGIONAL OUTCROPS", fill="white")
names = ["Starter Grounds", "Dust Plains", "Crater Fields", "Meteor Highlands", "Dark Side"]
corners = np.array([[-1,-1,-1],[1,-1,-1],[-1,-1,1],[1,-1,1],[-1,1,1],[1,1,1]]) / 2
faces = [(0,1,3,2),(2,3,5,4),(0,2,4),(1,5,3),(0,4,5,1)]
for region, name in enumerate(names, 1):
    bed, shard = groups[region]
    polygons = []
    for part in (bed, shard):
        world = (corners*part[:3]) @ part[6:15].reshape(3,3) + part[3:6]
        local = (world-bed[3:6]) @ bed[6:15].reshape(3,3).T / bed[0]
        x,y,z = local.T
        screen = np.column_stack((.84*x-.54*z, -.9*y+.24*x+.38*z))
        for index, face in enumerate(faces):
            inds = list(face)
            depth = (.54*x+.45*y+.84*z)[inds].mean()
            tint = tuple((part[15:18]*[.55,.78,.82,.64,1.12][index]).clip(0,255).astype(int))
            pts = screen[inds]*114+[105+220*(region-1),152]
            polygons.append((depth,pts,tint))
    for _,points,color in sorted(polygons,key=lambda item:item[0]):
        draw.polygon([tuple(pt) for pt in points],fill=color)
    draw.text((30+220*(region-1),232),name,fill="white")
Path(sys.argv[2]).parent.mkdir(parents=True,exist_ok=True)
image.save(sys.argv[2])
