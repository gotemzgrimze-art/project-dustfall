"""Check real HUD feedback batching/cancellation with explicit UI/tween doubles."""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
source=(root/'src/moon/client/StorageFeedback.luau').read_text()
subprocess.run([str(args.luau_dir/'luau-compile'),'--null',str(root/'src/moon/client/StorageFeedback.luau')],check=True)
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text(),r'''
local UDim={new=function(...) return {...} end}
Enum.TextXAlignment={Center="Center"}
local reduced=false
local Theme={Colors={Cyan=color(131,241,230),Coins=color(255,213,138)},ButtonRadius=18,Changed=signal(),
 preferences=function() return {reducedMotion=reduced,simple=false} end,
 duration=function(seconds) return if reduced then 0 else seconds end}
local animations={}
local counts={}
local Glass={
 panel=function(parent,name,size,position)
  local p=Instance.new("Frame"); p.Name=name; p.Size=size; p.Position=position; p.Parent=parent; return p
 end,
 text=function(parent,name,text)
  local p=Instance.new("TextLabel"); p.Name=name; p.Text=text; p.Parent=parent; return p
 end,
 animate=function(object,properties,seconds)
  if animations[object] then animations[object]:Cancel() end
  counts[object]=(counts[object] or 0)+1
  seconds=Theme.duration(seconds)
  if seconds==0 then for key,value in properties do object[key]=value end; return end
  local tween=services.TweenService:Create(object,{Time=seconds},properties)
  animations[object]=tween; tween:Play()
 end,
}
modules.LiquidGlassTheme,modules.GlassComponents=Theme,Glass
''',f'local Feedback=(function()\n{source}\nend)()',r'''
local hud={gui=Instance.new("ScreenGui"),storage=Instance.new("Frame"),sell=Instance.new("TextButton"),toolValue=Instance.new("TextLabel"),connections={},sellEnabled=true}
hud.gui.Parent=workspace
hud.sell.ZIndex=2
local bar=Instance.new("Frame"); bar.Name="StorageBar"; bar.Parent=hud.storage
local feedback=Feedback.new(hud)
feedback:update(10,false,false) -- Initial existing inventory is not a collection event.
advance(.6)
assert(not feedback.notice.Visible)
feedback:update(11,false,false); feedback:update(13,false,false); feedback:update(13,false,false)
assert(not feedback.notice.Visible)
advance(.51)
assert(feedback.notice.Visible and feedback.label.Text=="+3 DUST")
assert(#hud.storage:GetChildren()==2,"Repeated collection must reuse one notification")
advance(.9)
assert(not feedback.notice.Visible and hud.toolValue.Visible)
feedback:update(0,false,false); advance(.6)
assert(not feedback.notice.Visible,"Selling decreases must never create a Dust reward")
feedback:update(29,false,false); advance(.51)
feedback:update(30,true,false)
assert(feedback.pulsing and feedback.attention.Visible)
local count=counts[feedback.barScale]
feedback:update(30,true,false)
assert(counts[feedback.barScale]==count,"Full-bar animation should happen on the transition only")
advance(.3)
assert(feedback.barScale.Scale==1)
feedback:sold()
assert(not feedback.pulsing and not feedback.attention.Visible and feedback.stroke.Transparency==1)
feedback:update(30,true,false) -- Simulate SaleResult preceding replicated Dust=0.
assert(not feedback.pulsing)
advance(2)
assert(not feedback.attention.Visible and feedback.stroke.Transparency==1)
feedback:update(0,false,false); feedback:update(1,false,false); advance(.51)
assert(feedback.label.Text=="+1 DUST")
feedback:update(30,true,false)
assert(feedback.pulsing)
reduced=true; Theme.Changed:Fire()
assert(not feedback.pulsing)
feedback:update(0,false,false); feedback:update(30,true,false)
assert(not feedback.pulsing and feedback.barScale.Scale==1)
hud.gui:Destroy(); advance(3)
assert(feedback.destroyed and not feedback.pulsing)
print("PASS: actual feedback batches positive inventory deltas, ignores initialization/decreases, reuses one glass notice, animates full once, cancels pulse on sale including stale attributes, respects reduced motion and cleans up")
print("NOT TESTED: native glass appearance, animation timing/readability, or mobile rendering in Studio")
''']
with tempfile.TemporaryDirectory(prefix='dustfall-feedback-check-') as directory:
    harness=Path(directory)/'check.luau'; harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
