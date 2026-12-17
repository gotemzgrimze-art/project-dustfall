"""Exercise actual HUD layout, data projection and accessibility policy modules.

These headless checks do not measure Roblox text layout, visuals or interaction.
"""
import argparse
import ast
from pathlib import Path
import re
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--luau-dir",type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
button_writes=re.compile(r"\b(?:button|sell|chip)\.(?:TextColor3|TextTransparency)\b|"
                         r"Glass\.animate\([^,\n]*(?:button|sell|chip),\s*\{\s*(?:TextColor3|TextTransparency)\s*=")
button_creation=re.compile(r"""Instance\.new\(\s*["'](?:TextButton|ImageButton)["']""")
for file in (root/"src").rglob("*.luau"):
    if file.name=="GlassComponents.luau":
        continue
    source=file.read_text(encoding="utf-8")
    assert not button_writes.search(source), f"Button state overrides white text in {file.relative_to(root)}"
    assert not button_creation.search(source), f"Use shared white-label controls in {file.relative_to(root)}"
files=[root/f"src/moon/client/{name}.luau" for name in ("LiquidGlassTheme","GlassComponents","HUDModel","HUDLayout","LiquidGlassHUD")]
subprocess.run([str(args.luau_dir/"luau-compile"),"--null",*map(str,files)],check=True)
tree=ast.parse((root/"tools/check_moon.py").read_text())
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=="prefix" for t in n.targets))
parts=[prefix]
for name in ("HUDModel","HUDLayout"):
    source=(root/f"src/moon/client/{name}.luau").read_text()
    parts.append(f'local {name}=(function()\n{source}\nend)()')
parts.append(r'''
local function overlaps(a,b)
 return a[1]<b[1]+b[3] and a[1]+a[3]>b[1] and a[2]<b[2]+b[4] and a[2]+a[4]>b[2]
end
for _,touch in {false,true} do
for _,viewport in {{280,240},{320,480},{340,540},{392,810},{412,750},{420,511},{430,900},{600,440},{601,441},{660,480},{740,470},{759,519},{667,375},{844,390},{896,414},{915,412},{360,640},{390,760},{480,250},{568,320},{600,800},{760,520},{844,320},{1024,768},{1280,720},{1920,1080},{2560,1440}} do
 for _,requested in {0.8,.85,.9,.95,1,1.05,1.1,1.15,1.2} do
 local scale=HUDLayout.fitScale(viewport[1],viewport[2],requested)
 assert(scale<=requested and scale>0)
 local w,h=viewport[1]/scale,viewport[2]/scale
 local layout=HUDLayout.calculate(viewport[1],viewport[2],touch,scale)
 for _,name in {"location","coins","progress","nav","shop","map","score","storage","sell","menu","navPopup"} do
  local r=layout[name]
  assert(r[1]>=0 and r[2]>=0 and r[3]>0 and r[4]>0 and r[1]+r[3]<=w and r[2]+r[4]<=h,"out of bounds: "..name.." at "..w.."x"..h)
 end
 local names={"location","coins","progress","nav","shop","map","score","storage","sell"}
 assert((layout.clean~=nil)==touch)
 if touch then
  table.insert(names,"clean")
  local clean=layout.clean
  assert(clean[1]+clean[3]<=w and clean[2]+clean[4]<=h)
 end
 for _,collapsed in {false,true} do
  local panel,factor=HUDLayout.tutorial(viewport[1],viewport[2],layout,scale,collapsed)
  local rect={panel[1]/scale,panel[2]/scale,panel[3]*factor/scale,panel[4]*factor/scale}
  assert(rect[1]>=0 and rect[2]>=0 and rect[1]+rect[3]<=w and rect[2]+rect[4]<=h)
  for _,key in {"storage","sell","clean"} do
   assert(not layout[key] or not overlaps(layout[key],rect),"Tutorial blocked "..key)
  end
 end
 for i=1,#names do for j=i+1,#names do assert(not overlaps(layout[names[i]],layout[names[j]]),string.format("overlapping HUD: %s/%s at %dx%d, %.2f (%s)",names[i],names[j],viewport[1],viewport[2],scale,tostring(touch))) end end
 if layout.collapsed then
  assert(layout.navPopup[4]>=58)
  for _,name in names do assert(not overlaps(layout.navPopup,layout[name]),"Menu blocked "..name) end
 end
 if layout.radar then for _,name in names do assert(not overlaps(layout.radar,layout[name]),"radar overlaps "..name) end end
end
end
end
local absent=HUDModel.values({},nil,nil)
assert(absent.coins=="—" and absent.storage=="— / —" and absent.progress==nil and not absent.canSell)
assert(absent.tool=="No vacuum equipped")
local full=HUDModel.values({Coins=124,CoinsReady=true,Dust=30,DustCapacity=30,ZoneCleaningPercent=42},"Lunar Vacuum",.2,1)
assert(full.coins=="124" and full.storage=="30 / 30" and full.full and full.storageRatio==1 and full.canSell and full.earnings==30)
assert(full.progress==.42 and full.progressTitle=="ZONE CLEANING" and full.tool=="Lunar Vacuum")
local empty=HUDModel.values({Coins=0,CoinsReady=true,Dust=0,DustCapacity=30},nil,.005,1)
assert(empty.coins=="0" and empty.storageRatio==0 and not empty.full and empty.progressTitle=="MOON CLEANING" and not empty.canSell)
local pending=HUDModel.values({Coins=0,CoinsReady=true,SellingDust=true,Dust=24,DustCapacity=30},nil,nil,1)
assert(pending.selling and not pending.canSell and pending.earnings==24)
assert(not HUDModel.values({Coins=10,CoinsReady=true,Dust=24,DustCapacity=30,EquipmentChanging=true},nil,nil,1).canSell)
local unloaded=HUDModel.values({Dust=24,DustCapacity=30},nil,nil,1)
assert(not unloaded.canSell and unloaded.coins=="—")
local invalid=HUDModel.values({Coins=0/0,Dust=-1,DustCapacity=0,ZoneCleaningPercent=math.huge},nil,math.huge,1)
assert(invalid.coins=="—" and invalid.storageRatio==nil and invalid.progress==nil)
print("PASS: HUD rectangles at 27 desktop/mobile resolutions, 9 interface scales, mouse/touch, expanded navigation, tutorial clearance for sell, storage and clean; Coins, preview and unavailable/empty/full/pending state")

local function signal()
 local listeners={}
 return {
  Connect=function(_,callback)
   local record={callback=callback,active=true}; table.insert(listeners,record)
   return {Disconnect=function() record.active=false end}
  end,
  Fire=function() for _,record in listeners do if record.active then record.callback() end end end,
 }
end
local preferenceSignal=signal()
local motionSignal=signal()
local guiService={PreferredTransparency=.5,ReducedMotionEnabled=false,GetPropertyChangedSignal=function(_,name) return if name=="PreferredTransparency" then preferenceSignal else motionSignal end}
local inputService={TouchEnabled=false,KeyboardEnabled=true}
local quality={SavedQualityLevel={Value=8},GetPropertyChangedSignal=function() return signal() end}
local function UserSettings() return {GetService=function() return quality end} end
local Instance={new=function(class)
 assert(class=="BindableEvent")
 local event=signal()
 return {Event=event,Fire=function() event:Fire() end}
end}
game.GetService=function(_,name) return if name=="GuiService" then guiService else inputService end
''')
source=(root/"src/moon/client/LiquidGlassTheme.luau").read_text()
parts.append(f'local Theme=(function()\n{source}\nend)()')
parts.append(r'''
assert(Theme.preferences().transparency==.5 and Theme.duration(.2)==.2)
local changed=0
Theme.Changed:Connect(function() changed+=1 end)
Theme.setOverride("Opaque",true)
assert(Theme.preferences().transparency==0 and changed==1)
Theme.setOverride("Opaque",false)
guiService.PreferredTransparency=0
preferenceSignal:Fire()
assert(Theme.preferences().transparency==0 and changed==3)
guiService.ReducedMotionEnabled=true
assert(Theme.duration(.2)==0)
guiService.ReducedMotionEnabled=false
Theme.setOverride("ReducedMotion",true)
assert(Theme.duration(.2)==0)
Theme.setOverride("ReducedMotion",false)
quality.SavedQualityLevel.Value=2
assert(Theme.preferences().simple and Theme.duration(.2)==0)
quality.SavedQualityLevel.Value=0
inputService.TouchEnabled,inputService.KeyboardEnabled=true,false
assert(Theme.preferences().simple)
print("PASS: actual theme policy honors transparency, reduced motion, preference changes, low-quality and touch simplification")
''')
parts.append((root/"tools/gameplay_runtime.luau").read_text())
parts.append(r'''
modules.LiquidGlassTheme=Theme
local UDim={new=function(...) return {...} end}
local ColorSequenceKeypoint,NumberSequenceKeypoint=UDim,UDim
Enum.ApplyStrokeMode={Border="Border"}
Enum.UserInputType={MouseButton1="MouseButton1",Touch="Touch"}
local isA=methods.IsA
function methods:IsA(class)
 if class=="GuiButton" then return self.ClassName=="TextButton" or self.ClassName=="ImageButton" end
 return isA(self,class)
end
local newInstance=Instance.new
function Instance.new(class)
 local object=newInstance(class)
 if object:IsA("GuiButton") then
  for _,name in {"MouseEnter","MouseLeave","SelectionGained","SelectionLost","InputBegan","InputEnded"} do
   object[name]=signal()
  end
 end
 return object
end
''')
source=(root/"src/moon/client/GlassComponents.luau").read_text()
parts.append(f'local Glass=(function()\n{source}\nend)()')
parts.append(r'''
local container=Instance.new("Frame")
local white=Color3.fromRGB(255,255,255)
local function sameColor(a,b) return a[1]==b[1] and a[2]==b[2] and a[3]==b[3] end
local function contrast(color)
 local luminance=0
 for i,weight in {0.2126,0.7152,0.0722} do
  local channel=color[i]/255
  luminance+=weight*(if channel<=0.04045 then channel/12.92 else ((channel+0.055)/1.055)^2.4)
 end
 return 1.05/(0.05+luminance)
end
guiService.PreferredTransparency=1
quality.SavedQualityLevel.Value=8
inputService.TouchEnabled,inputService.KeyboardEnabled=false,true
local button,selectButton=Glass.button(container,"Test","ACTIVATE",UDim2.fromOffset(120,44),UDim2.new(),white)
local nested=Instance.new("Frame");nested.Parent=button
local badge=Glass.text(nested,"Badge","C",UDim2.fromOffset(16,16),UDim2.new(),11,Theme.Colors.Coins)
local description=Glass.text(container,"Description","Detail",UDim2.fromOffset(120,20),UDim2.new(),12,Theme.Colors.Coins)
assert(sameColor(description.TextColor3,Theme.Colors.Coins))
local function checkState()
 assert(sameColor(button.TextColor3,white) and button.TextTransparency==0)
 assert(sameColor(badge.TextColor3,white) and badge.TextTransparency==0)
 assert(not button:FindFirstChildOfClass("UIGradient"),"A button gradient would tint white glyphs")
 local background=button.BackgroundColor3:Lerp(white,button.BackgroundTransparency)
 if button:FindFirstChild('Reflection') and button.Reflection.Visible then background=background:Lerp(white,1-button.Reflection.BackgroundTransparency) end
 assert(contrast(background)>=4.5,"Button fill against a white backdrop has insufficient contrast")
end
advance(.15);checkState()
selectButton(true);advance(.15);checkState()
button.MouseEnter:Fire();advance(.15);checkState()
button.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton1})
advance(.15);checkState()
assert(button:FindFirstChildOfClass("UIScale").Scale<1)
button.InputEnded:Fire();button.MouseLeave:Fire();advance(.15);checkState()
button.Active=false;selectButton(false);advance(.15);checkState()
Theme.setOverride("Opaque",true);advance(.15);checkState()
Theme.setOverride("Opaque",false)
quality.SavedQualityLevel.Value=0
inputService.TouchEnabled,inputService.KeyboardEnabled=true,false
preferenceSignal:Fire()
button.Active=true
button.InputBegan:Fire({UserInputType=Enum.UserInputType.Touch});checkState()
button.SelectionGained:Fire();checkState()
button.SelectionLost:Fire();checkState()
local touchButton=Instance.new("ImageButton")
local touchTitle=Instance.new("TextLabel");touchTitle.Parent=touchButton
Glass.touchButton(touchButton)
assert(sameColor(touchTitle.TextColor3,white) and touchTitle.TextTransparency==0)
assert(touchTitle.TextStrokeTransparency==0 and contrast(touchButton.ImageColor3)>=4.5)
print("PASS: actual button and nested label colors stay opaque white in normal, selected, hover, pressed, disabled, focus, touch and opaque styles; fills maintain 4.5:1 modeled contrast")
''')
parts.append('modules.GlassComponents=Glass')
for module in ('HUDIcons','WorkshopPrompts','WorkshopBasePreview'):
    source=(root/f"src/moon/client/{module}.luau").read_text()
    parts.append(f'modules.{module}=(function()\n{source}\nend)()')
parts.append(r'''
for _,surface in {"Cream","Paper"} do
 for _,color in {"Ink","Secondary","Link","Ochre","Warning"} do
  assert(contrast(Theme.Colors[color])/contrast(Theme.Colors[surface])>=4.5,color.." on "..surface)
 end
end
local sheet=Glass.panel(container,"Menu",UDim2.new(),UDim2.new())
assert(sheet.BackgroundTransparency==0 and sameColor(sheet.BackgroundColor3,Theme.Colors.Cream))
for name in modules.HUDIcons.shapes do
 local icon=modules.HUDIcons.draw(sheet,name,24,UDim2.new())
 local filled=false
 for _,shape in icon:GetChildren() do
  if shape.BackgroundTransparency~=1 then filled=true
  else assert(shape:FindFirstChildOfClass("UIStroke").Thickness>0) end
 end
 assert(filled,name.." has no solid shapes")
end
Enum.ProximityPromptStyle,Enum.ProximityPromptInputType=enum(),enum()
local pg=Instance.new("PlayerGui")
local screen=Instance.new("ScreenGui");screen.Parent=pg
local bases=workspace:FindFirstChild("DustfallBases")
local prompt=Instance.new("ProximityPrompt")
prompt.Name,prompt.Style,prompt.HoldDuration="OpenResearch",Enum.ProximityPromptStyle.Default,0
prompt.PromptShown,prompt.PromptHidden,prompt.AncestryChanged=signal(),signal(),signal()
prompt.Enabled=true
local activated=0
function methods:InputHoldBegin() activated+=1 end
function methods:InputHoldEnd() assert(self==prompt) end
prompt.Parent=bases
modules.WorkshopPrompts.start(screen)
assert(prompt.Style==Enum.ProximityPromptStyle.Custom)
local held=Instance.new("ProximityPrompt")
held.Name,held.Style,held.HoldDuration=prompt.Name,Enum.ProximityPromptStyle.Default,1
held.Parent=bases
assert(held.Style==Enum.ProximityPromptStyle.Default)
prompt.PromptShown:Fire(Enum.ProximityPromptInputType.Touch)
prompt.PromptShown:Fire(Enum.ProximityPromptInputType.Touch)
assert(#pg:GetChildren()==2 and pg.WorkshopPrompt.Use.Label.Text=="Tap   Discovery archive")
pg.WorkshopPrompt.Use.Activated:Fire()
prompt.Enabled=false
pg.WorkshopPrompt.Use.Activated:Fire()
assert(activated==1)
prompt.PromptHidden:Fire()
assert(not pg:FindFirstChild("WorkshopPrompt"))
screen:Destroy()
assert(prompt.Style==Enum.ProximityPromptStyle.Default)
print("PASS: workshop panel contrast, visible sticker fills and prompt routing, touch activation and cleanup")
local lookAt=CFrame.lookAt
CFrame.lookAt=function(p,t,u) return lookAt(p,t,u or Vector3.yAxis) end
function methods:GetBoundingBox()
 assert(#self:GetChildren()==1)
 return self:GetChildren()[1].CFrame,vec(10,10,10)
end
local shop={calls=0}
function shop:viewport(parent,name,size,position)
 self.calls+=1
 local v=Instance.new('ViewportFrame');v.Name=name;v.Parent=parent
 v.CurrentCamera={FieldOfView=30}
 local w=Instance.new('WorldModel');w.Parent=v
 return w
end
local config={Buildings={{Id="Floor"}}}
local owner={UserId=22}
local function drawBase() modules.WorkshopBasePreview.show(sheet,shop,owner,config) end
drawBase()
assert(shop.calls==0,"No plot yet")
local plot=Instance.new("Model");plot.Name="Base_22";plot.Parent=bases
local floor=Instance.new("Model");floor.Name="Floor";floor.Parent=plot
local proxy=Instance.new("Part");proxy.Name="FloorCollision";proxy.Anchored=true;proxy.Archivable=true
proxy.Transparency=1;proxy.CFrame=CFrame.new(0,600,0);proxy.Parent=floor
local tile=Instance.new("MeshPart");tile.Anchored=true;tile.Archivable=true
tile.CFrame=CFrame.new(0,601,0);tile.Parent=floor
local use=Instance.new("ProximityPrompt");use.Parent=tile
drawBase()
local copy=sheet.WorkshopPlot.WorldModel.Model.MeshPart
assert(shop.calls==1 and copy~=tile and copy.CFrame.Position.Y==1)
assert(not copy.CanCollide and not copy.CanQuery and not copy.CanTouch and #copy:GetChildren()==0)
assert(tile.CanCollide and tile.Position.Y==601 and use.Parent==tile)
for i=1,420 do tile:Clone().Parent=floor end
drawBase()
assert(shop.calls==1,"Dense plots must skip the viewport")
print("PASS: local base preview excludes proxies and prompts, leaves live parts untouched and skips dense plots")
''')
with tempfile.TemporaryDirectory(prefix="dustfall-ui-check-") as directory:
    harness=Path(directory)/"check.luau"
    harness.write_text("\n".join(parts))
    subprocess.run([str(args.luau_dir/"luau"),str(harness)],check=True)
print("NOT TESTED: native rendering/readability, input interactions, animation appearance, CoreGui overlap and respawn behavior in Studio")
