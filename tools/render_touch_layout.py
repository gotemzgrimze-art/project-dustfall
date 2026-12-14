"""Draw mobile safe-area rectangles from HUDLayout and its c881a95 baseline."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFont

parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", type=Path, required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
source = Path("src/moon/client/HUDLayout.luau")
baseline = subprocess.check_output(["git", "show", f"c881a95:{source}"], cwd=root, text=True)
script = """
local w,h = 320,480
local scale=Layout.fitScale(w,h,1)
local layout=Layout.calculate(w,h,true,scale)
for _,key in {"location","coins","score","progress","nav","shop","map","storage","sell","clean","navPopup"} do
    if not layout[key] then continue end
    local rect=layout[key]
    print(key,rect[1]*scale,rect[2]*scale,rect[3]*scale,rect[4]*scale)
end
w,h=360,640
scale=Layout.fitScale(w,h,1)
layout=Layout.calculate(w,h,true,scale)
print("actions",layout.sell[2]*scale)
if Layout.tutorial then
    local rect,factor=Layout.tutorial(w,h,layout,scale,false)
    print("tutorial",rect[2],rect[4]*factor)
else
    -- Original ReleaseUI used a 192px guide at half the screen height.
    print("tutorial",math.min(h-192-8,h*.5),192)
end
"""


def capture(module):
    with tempfile.TemporaryDirectory() as tmp:
        test = Path(tmp) / "layout.luau"
        test.write_text("local Layout=(function()\n"+module+"\nend)()\n"+script)
        rows = subprocess.check_output([args.luau_dir/"luau", test], text=True)
    result = {}
    for line in rows.splitlines():
        key, *values = line.split()
        result[key] = list(map(float, values))
    return result


image = Image.new("RGB", (852, 770), "#0b1320")
pen = ImageDraw.Draw(image)
cyan, white, muted, warning = "#5dd4d0", "#f2f6ff", "#a4bed2", "#ffbc71"


def label(x, y, message, size, color=white, anchor="la"):
    font = ImageFont.truetype("DejaVuSans.ttf", size)
    pen.text((x,y), message, font=font, fill=color, anchor=anchor)


label(45, 22, "Touch controls   /   320 × 480 safe area", 25)
label(45, 61, "Production layout bounds with navigation expanded and interface scale set to 1.0", 15, muted)
for index, code in enumerate((baseline,(root/source).read_text())):
    rows = capture(code)
    left,top = 55+422*index,136
    label(left, 100, "Before   /   c881a95" if not index else "After   /   shared action row", 17, cyan)
    pen.rounded_rectangle((left,top,left+320,top+480),12,fill="#111f31",outline="#59748b")
    for key, title in {"location":"Location + XP", "coins":"Coins", "score":"Score","progress":"Zone progress",
                       "nav":"Menu","shop":"Shop","map":"Map","storage":"Storage","sell":"Sell dust",
                       "clean":"Clean","navPopup":"Navigation"}.items():
        if key not in rows:
            continue
        x,y,w,h = rows[key]
        x,y=x+left,y+top
        accent = key in ("sell","clean","navPopup")
        pen.rounded_rectangle((x,y,x+w,y+h),8,fill="#17424f" if accent else "#213752",outline=cyan if accent else "#3e5972")
        if not index and key=="navPopup":
            label(x+w/2,y+h-20,title,12,white,"mm")
        elif not index and key=="sell":
            label(x+w-70,y+h/2,title,12,white,"mm")
        else:
            label(x+w/2,y+h/2,title,12,white,"mm")
    x,y,w,h=rows["sell"]
    a,b,c,d=rows["navPopup"]
    if a+c>x and b+d>y:
        pen.rectangle((left+x,top+y,left+a+c,top+min(b+d,y+h)),fill="#7d412a",outline=warning)
        label(left+(x+a+c)/2,top+y+h/2,"Overlap",12,warning,"mm")
    action, = rows["actions"]
    top, height = rows["tutorial"]
    clearance=action-(top+height)
    label(left,642,"Tutorial at 360 × 640",16,white)
    label(left,671,f"{abs(clearance):.0f} px "+("below the top of Sell" if clearance<0 else "gap above Sell and Clean"),15,warning if clearance<0 else cyan)
label(45,725,"Geometry only. Native Roblox input, glyphs and CoreGui still need device testing.",15,muted)
image.save(root / "assets/previews/Touch_Layout.png")
