"""Run the production event scheduler/deposit service against a small engine double.

This checks control flow and accounting, not native Roblox terrain or visuals.
"""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(node.value) for node in tree.body if isinstance(node,ast.Assign)
            and any(isinstance(target,ast.Name) and target.id=='prefix' for target in node.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text()]
for folder,name in [('moon/shared','PlanetConfig'),('moon/shared','PlanetSurfaceUtilities'),('moon/shared','PlanetRegionGenerator'),
                    ('moon/shared','CraterGenerator'),('events/shared','EventDefinitions'),('events/shared','EventSelector'),
                    ('events/shared','EventDustState')]:
    parts.append(f'modules["{name}"]=(function()\n{(root/f"src/{folder}/{name}.luau").read_text()}\nend)()')
parts.append('''
UDim={new=function(...) return {...} end}
local seed=0
Random={new=function() return {
 NextNumber=function()
  seed+=1
  if seed<=2 then return 0 end
  return (seed*0.6180339887)%1
 end,
 NextInteger=function(_,a,b) return a end,
} end}
services.HttpService.GenerateGUID=function() return "event-instance-0001" end
local grants={}
modules.EconomyService={
 ready=function(player) return player:GetAttribute("Ready")==true end,
 progression=function(player) return {level=player:GetAttribute("PlayerLevel") or 1} end,
 queueEventReward=function(player) return player:GetAttribute("Ready")==true end,
 eventReward=function(player,id,eventId,tier,coins,xp)
  assert(player:GetAttribute("Ready") and id=="event-instance-0001" and eventId=="DustSurge")
  assert(not grants[tier],"Duplicate event reward")
  grants[tier]={coins=coins,xp=xp}
  return true
 end,
}
''')
parts.append(f'modules.LunarEventService=(function()\n{(root/"src/events/server/LunarEventService.luau").read_text()}\nend)()')
parts.append('''
local a,root=newPlayer(777,0)
Players.LocalPlayer=a
move(a,root,Vector3.yAxis)
a:SetAttribute("Ready",true);a:SetAttribute("CleaningReady",true);a:SetAttribute("PlayerLevel",1);a:SetAttribute("CleanScore",0)
local service=modules.LunarEventService
service.start();advance(599)
assert(service.snapshot(a).Phase=="WAITING" and #workspace.DustfallEventWorld:GetChildren()==0)
advance(2)
local warning=service.snapshot(a)
assert(warning.Phase=="WARNING" and warning.EventId=="DustSurge" and #workspace.DustfallEventWorld:GetChildren()==1)
for _,piece in workspace.DustfallEventWorld:GetDescendants() do
 if piece:IsA("BasePart") then assert(piece.Transparency==1,"Warning exposed inactive physical event dust") end
end
assert(service.collect(a,root.Position,root.Position,2.5,10,Vector3.yAxis)==0,"Warning dust must be inactive")
advance(60)
assert(service.snapshot(a).Phase=="ACTIVE")
local eventModel=workspace.DustfallEventWorld:GetChildren()[1]
local visible=false
for _,piece in eventModel:GetDescendants() do
 if piece.Name=="EventDust" and piece.Transparency<1 then visible=true end
end
assert(visible,"Event dust did not become visible on activation")
local steps=0
while service.snapshot(a).Phase=="ACTIVE" and service.snapshot(a).Cleaned<100 do
 local found=false
 for _,item in eventModel:GetDescendants() do
  if item.Name=="EventDust" and item.Parent then
   local up=(item.Position-modules.PlanetConfig.Center).Unit
   local units,state=service.collect(a,item.Position+up*1.1,item.Position-up*.2,2.5,10,-up)
   if units>0 then service.confirmCollected(a,units,state);found=true;break end
  end
 end
 assert(found,"Event dust became unreachable in headless surface fixture")
 steps+=1;assert(steps<=120,"Duplicate or stalled temporary resource")
end
advance(.1)
assert(grants.Complete and grants.Complete.coins==100 and grants.Complete.xp==50)
assert(service.snapshot(a).Phase=="WAITING" and #workspace.DustfallEventWorld:GetChildren()==0)
assert(a:GetAttribute("CleanScore")==0,"Event Dust must not credit permanent score")
advance(180)
assert(service.snapshot(a).Phase=="WAITING","No immediate replacement during cooldown")
local manual=service.admin(a,"Start","SupplyPod")
assert(manual and manual.Phase=="ACTIVE" and manual.EventId=="SupplyPod")
assert(service.admin(a,"Start","DustSurge")==nil,"Manual event overlapped another")
assert(service.admin(a,"Timer","SupplyPod",30).EndsAt-os.time()==30)
assert(service.admin(a,"Stop").Phase=="WAITING" and #workspace.DustfallEventWorld:GetChildren()==0)
assert(service.admin(a,"Pause").Paused==true)
assert(service.admin(a,"Queue","DustSurge").Queued=="DustSurge")
assert(service.admin(a,"Reset").Queued==nil and service.admin(a,"Status").Paused==false)
assert(service.admin(a,"Warn","GoldenMicrometeor").Phase=="WARNING")
assert(service.admin(a,"Stop").Phase=="WAITING")
assert(service.collect(a,root.Position,root.Position,2.5,10,Vector3.yAxis)==0,"Cancelled dust remained collectable")
print("PASS: real scheduler waits for ready Moon, 60-second warning, one event, real temporary deposit depletion, once-only completion reward and cleanup")
print("PASS: manual event launch, overlap rejection, bounded timer, stop cleanup, pause, queue, reset and warning reuse the production lifecycle")
print("NOT TESTED: native surface reachability, rendering, ProximityPrompt, Tool/nozzle input or live DataStore")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-event-runtime-') as directory:
    path=Path(directory)/'check.luau';path.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(path)],check=True)
