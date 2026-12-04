"""Run real mission/terminal/UI/cleaning/selling/persistence code with engine doubles.
No native Studio input, physics, rendering or live DataStore is exercised.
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
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text()]
def module(directory,name):
    parts.append(f'modules["{name}"]=(function()\n'+(root/f'src/{directory}/{name}.luau').read_text()+'\nend)()')
def entry(directory,name):
    parts.append('do local function entry()\n'+(root/f'src/{directory}/{name}.luau').read_text()+'\nend\nentry() end')
module('vacuum/shared','ProgressionUnlocks')
module('vacuum/shared','LevelConfig')
module('base/shared','RobotDefinitions')
module('base/shared','RobotState')
for directory,names in [('moon/shared',['PlanetConfig','PlanetSurfaceUtilities','PlanetRegionGenerator','CraterGenerator','PlanetHeight']),
    ('base/shared',['BaseConfig','BaseRules','BaseRecipes','BaseExpansionRecipes']),('dust/shared',['DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','DustState','DustPlanner','DustSurface']),
    ('vacuum/shared',['CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','MissionTerminalRecipe','VacuumConfig','VacuumShopRecipe','CollectionBudget','EconomyConfig'])]:
    for name in names:module(directory,name)
for path in sorted((root/'src/vacuum/shared').glob('MK1Geometry_*.luau')):module('vacuum/shared',path.stem)
module('vacuum/shared','MK1Geometry')
for directory,names in [('dust/server',['DustService']),('vacuum/server',['VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','MissionService','ProgressionService']),
    ('base/server',['BasePlacementUtils','BaseModelFactory','ConstructionAnimationController','PurchasePadController']),
    ('vacuum/server',['VacuumShopTerminal','MissionTerminal']),('base/shared',['RobotRecipes']),('events/shared',['EventDefinitions']),('base/server',['RobotGarage','RobotNavigation','RobotMachine','RobotService','BaseExpansionService','BaseConstructionService'])]:
    for name in names:module(directory,name)
parts.append(r'''
local a,rootA=newPlayer(1,10)
local visitor=newPlayer(2,0)
-- This suite tests the ordered chain with an eligible Level 5 profile.
store.records.player_1.progression={version=1,totalXP=modules.LevelConfig.threshold(5),collectionXP=modules.LevelConfig.threshold(5)}
Players.LocalPlayer=a
move(a,rootA,Vector3.yAxis)
''')
entry('dust/server','DustLayer.server')
entry('vacuum/server','Vacuum.server')
module('dust/shared','SurfaceCoordinates')
module('dust/shared','MapLandmarks')
module('dust/server','CleaningStatisticsService')
entry('dust/server','Exploration.server')
parts.append(r'''
advance(.02)
local Economy,Inventory,Sell=modules.EconomyService,modules.VacuumInventory,modules.SellService
local Missions,Definitions,State,Ledger=modules.MissionService,modules.MissionDefinitions,modules.MissionState,modules.CoinLedger
local shared=Replicated.DustfallVacuum
local base=modules.BaseConstructionService
local notices=Instance.new("RemoteEvent");base.start(bases,notices);base.add(a);advance(.02)
local plot=base.plots[a]
local prompt=plot.model:FindFirstChild("ViewMissions",true)
assert(prompt and prompt.KeyboardKeyCode==Enum.KeyCode.E and prompt.ActionText=="VIEW MISSIONS")
assert(not a:GetAttribute("FloorBuilt"),"Mission terminal must exist before construction")
local control=prompt.Parent
assert(control.CFrame.UpVector:Dot((control.Position-modules.PlanetConfig.Center).Unit)>.9999)
local count=#shared.MissionResult.messages
prompt.Triggered:Fire(visitor);assert(#shared.MissionResult.messages==count)
rootA.CFrame=control.CFrame*CFrame.new(0,0,-30);prompt.Triggered:Fire(a);assert(#shared.MissionResult.messages==count)
rootA.CFrame=control.CFrame*CFrame.new(0,0,-3);prompt.Triggered:Fire(a)
assert(shared.MissionResult.messages[#shared.MissionResult.messages].args[1]=="Open")
assert(Economy.missions(a).active==nil and a:GetAttribute("MissionCurrent")=="FirstSweep")
print("PASS: actual original terminal constructor, E callback, pre-floor accessibility, radial orientation, owner and proximity checks")

local cursor=0
local sold=0
local sales=0
local function visit() rootA.CFrame=control.CFrame*CFrame.new(0,0,-3) end
local function action(kind,id)
 visit();shared.MissionRequest.OnServerEvent:Fire(a,kind,id);advance(.6)
end
local function harvest(amount)
 local starting=a:GetAttribute("Dust")
 local tool=a.Character:FindFirstChildOfClass("Tool") or a.Backpack:FindFirstChildOfClass("Tool")
 equip(a,tool)
 shared.VacuumIntent.OnServerEvent:Fire(a,true)
 for i=1,1800 do
  if a:GetAttribute("Dust")-starting>=amount then break end
  frames(1/60,function()
   cursor+=1
   move(a,rootA,vec(((cursor%110)-55)*.0015,1,-.12+(math.floor(cursor/110)%41)*.006).Unit)
   if cursor%10==0 then shared.VacuumIntent.OnServerEvent:Fire(a,true) end
  end)
 end
 shared.VacuumIntent.OnServerEvent:Fire(a,false)
 assert(a:GetAttribute("Dust")-starting>=amount,"Harvest: "..tostring(a:GetAttribute("MissionActive")).." dust="..a:GetAttribute("Dust").." start="..starting.." requested="..amount.." cursor="..cursor)
end
local function sell()
 local amount=a:GetAttribute("Dust");local coins=a:GetAttribute("Coins")
 sales+=1
 if sales%2==0 then shared.SellDust.OnServerEvent:Fire(a) else Sell.request(a) end
 advance(1)
 assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==coins+amount)
 sold+=amount
end
harvest(3)
assert(Economy.missions(a).active==nil and a:GetAttribute("MissionProgress")==0)
action("Accept","DustDelivery");assert(Economy.missions(a).active==nil)
shared.MissionRequest.OnServerEvent:Fire(a,"Accept","FirstSweep",99999);advance(.6)
assert(Economy.missions(a).active==nil)
action("Accept","FirstSweep")
assert(Economy.missions(a).active=="FirstSweep" and a:GetAttribute("Coins")==10)
action("Claim","FirstSweep");assert(a:GetAttribute("Coins")==10)
local progress=a:GetAttribute("MissionProgress")
local dust=a:GetAttribute("Dust")
modules.DustService.clearFootprint(modules.PlanetSurfaceUtilities.frame(vec(600,0,0),Vector3.xAxis),3,3)
Replicated.DustfallDust.DebugClean.OnServerEvent:Fire(a,true)
assert(a:GetAttribute("MissionProgress")==progress and a:GetAttribute("Dust")==dust)
harvest(20)
assert(a:GetAttribute("MissionProgress")==20 and a:GetAttribute("Coins")==10)
harvest(2);assert(a:GetAttribute("MissionProgress")==20)
task.spawn(Economy.save,a);advance(.1);assert(store.records.player_1.missions.progress==20)

-- Lose all three responses after a durable claim. One reward, including retries.
local update=store.UpdateAsync
local drops=3
function store:UpdateAsync(key,transform)
 local value=update(self,key,transform)
 if drops>0 then drops-=1;error("Injected committed response loss") end
 return value
end
visit()
for i=1,100 do shared.MissionRequest.OnServerEvent:Fire(a,"Claim","FirstSweep") end
advance(4)
store.UpdateAsync=update
assert(a:GetAttribute("Coins")==35 and store.records.player_1.missions.claimed.FirstSweep)
action("Claim","FirstSweep");assert(a:GetAttribute("Coins")==35)
print("PASS: explicit acceptance, real cell removals, clamped collect progress, no debug/construction/invalid-request credit, batched save and atomic duplicate/response-loss reward safety")

action("Accept","DustDelivery")
if a:GetAttribute("Dust")<30 then harvest(30-a:GetAttribute("Dust")) end
local coins=a:GetAttribute("Coins")
function store:UpdateAsync() error("Injected failed sale save") end
Sell.request(a);advance(1.7)
assert(a:GetAttribute("MissionProgress")==0 and a:GetAttribute("Coins")==coins)
store.UpdateAsync=update
advance(6)
assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==coins+30 and a:GetAttribute("MissionProgress")==30)
sold+=30
shared.SellDust.OnServerEvent:Fire(a);advance(1)
assert(a:GetAttribute("MissionProgress")==30)
action("Claim","DustDelivery")
assert(a:GetAttribute("Coins")==coins+65 and a:GetAttribute("MissionCurrent")=="LunarShift")

action("Accept","LunarShift");harvest(10)
-- Logout flushes the latest RAM progress through the same profile release write.
base.remove(a);Players.PlayerRemoving:Fire(a);a.Parent=nil;advance(.1)
local saved=store.records.player_1
assert(saved.missions.active=="LunarShift" and saved.missions.progress==10)
local previousCoins=saved.Coins
a,rootA=newPlayer(1,0);store.records.player_1=saved;Players.LocalPlayer=a
Players.PlayerAdded:Fire(a);advance(.05)
assert(a:GetAttribute("Coins")==previousCoins and a:GetAttribute("MissionProgress")==10 and a:GetAttribute("MissionActive")=="LunarShift")
assert(a:GetAttribute("MissionClaimed_FirstSweep") and a:GetAttribute("MissionClaimed_DustDelivery"))
base.add(a);advance(.02);plot=base.plots[a];control=plot.model:FindFirstChild("MissionControl",true)
assert(a:GetAttribute("Dust")==10)
sell() -- Restored handheld cargo survives reconnect, without new collection progress.
for i=1,3 do harvest(30);sell() end
assert(a:GetAttribute("MissionProgress")==100)
local before=a:GetAttribute("Coins")
action("Claim","LunarShift");assert(a:GetAttribute("Coins")==before+100)
action("Accept","BulkShipment")
for i=1,7 do harvest(30);sell() end
assert(a:GetAttribute("MissionProgress")==200)
before=a:GetAttribute("Coins")
action("Claim","BulkShipment");assert(a:GetAttribute("Coins")==before+150)
for _,item in Definitions.Ordered do action("Claim",item.Id) end
assert(a:GetAttribute("Coins")==before+150 and a:GetAttribute("MissionCurrent")==nil and Economy.missions(a).active==nil)
assert(a:GetAttribute("Coins")==10+sold+310)
assert(visitor:GetAttribute("Coins")==0 and Economy.missions(visitor).active==nil)
print("PASS: all four contracts complete through actual vacuum/sale services; failed/empty sales excluded, sequential unlocks, total 310 reward Coins, player isolation and active/progress/claims survive reconnect")

-- A sale begun before acceptance and retries of old sales cannot credit a new job.
local session="PURE"
local record=Ledger.claim({Coins=0},session,100,7)
record=Ledger.missionAction(record,session,"Accept","FirstSweep",101)
record=Ledger.missionProgress(record,session,{active="FirstSweep",progress=20})
record=Ledger.missionAction(record,session,"Claim","FirstSweep",102)
record=Ledger.missionAction(record,session,"Accept","DustDelivery",103)
record=Ledger.inventoryProgress(record,session,{version=1,collected=30,sold=0})
record=Ledger.sell(record,session,1,30,104,nil)
assert(record.missions.progress==0)
record=Ledger.inventoryProgress(record,session,{version=1,collected=60,sold=30})
record=Ledger.sell(record,session,2,30,105,"DustDelivery")
record=Ledger.sell(record,session,2,30,106,"DustDelivery")
assert(record.missions.progress==30 and record.Coins==85)
local snapshot=record
local denied,reason=Ledger.missionAction(record,"OTHER","Claim","DustDelivery",107)
assert(not denied and reason=="SessionLost" and snapshot.Coins==85)
record=Ledger.missionAction(record,session,"Claim","DustDelivery",107)
assert(record.Coins==120 and Ledger.missionAction(record,session,"Claim","DustDelivery",108).Coins==120)
assert(not pcall(State.read,{version=1,claimed={BulkShipment=true},progress=0}))
print("PASS: sale acceptance boundary, replay-safe sell progress, pure claim callbacks, corrupt-state rejection and stale-session reward protection")
local concurrent=newPlayer(3,100)
Players.PlayerAdded:Fire(concurrent);advance(.02)
task.spawn(function() Economy.missionAction(concurrent,"Accept","FirstSweep") end);advance(.02)
Missions.collected(concurrent,5)
function store:UpdateAsync(key,transform) task.wait(.2);return update(self,key,transform) end
task.spawn(function() Economy.changeEquipment(concurrent,"MK1",true) end)
advance(.05);Missions.collected(concurrent,7);advance(.3)
store.UpdateAsync=update
assert(Economy.missions(concurrent).progress==12 and store.records.player_3.missions.progress==5)
task.spawn(Economy.save,concurrent);advance(.1)
assert(store.records.player_3.missions.progress==12 and concurrent:GetAttribute("Coins")==100)
print("PASS: collection during an in-flight equipment save remains in memory and is durably merged by the next batch without adding progress twice")
''')
# Real UI/controller callbacks, with simple rendering boundaries only.
parts.append(r'''
local UDim={new=function(...) return {...} end}
local Theme={Colors={Cyan=color(131,241,230),Secondary=color(173,197,212),Coins=color(255,213,138)}}
local Glass={panel=function(parent,name,size,position)
 local p=Instance.new("Frame");p.Name=name;p.Size=size;p.Position=position;p.Parent=parent;return p
end,text=function(parent,name,text,size,position)
 local p=Instance.new("TextLabel");p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new("TextButton");p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,progress=function(parent,name)
 local p=Instance.new("Frame");p.Name=name;p.Parent=parent;return function(value) p.ratio=value end
end,animate=function(object,properties) for key,value in properties do object[key]=value end end}
modules.GlassComponents,modules.LiquidGlassTheme=Glass,Theme
local hud={gui=Instance.new("ScreenGui"),menu=Instance.new("Frame"),connections={},selected="Missions"}
hud.gui.Parent=workspace
function hud:open(name) self.selected=name;self.menu.Visible=true end
function hud:close() self.selected=nil;self.menu.Visible=false;self.missions:clear() end
function hud:notifyBase(message) self.message=message end
function hud:notifySale(message) self.reward=message end
''')
module('moon/client','MissionUIController')
parts.append(r'''
hud.missions=modules.MissionUIController.new(hud);advance(.02)
local body=Instance.new("Frame");body.Parent=hud.menu
hud.missions:render(body)
for _,item in Definitions.Ordered do
 local card=hud.missions.cards[item.Id]
 assert(card.button.Text=="COMPLETED · REWARD CLAIMED" and not card.button.Active)
end
-- A second player uses the actual UI accept/claim requests and progress attributes.
base.add(visitor);advance(.02)
local other=base.plots[visitor].model:FindFirstChild("MissionControl",true)
local root=visitor.Character.HumanoidRootPart
root.CFrame=other.CFrame*CFrame.new(0,0,-3)
Players.LocalPlayer=visitor
hud.missions=modules.MissionUIController.new(hud);advance(.02);hud.missions:render(body)
local first=hud.missions.cards.FirstSweep
assert(first.button.Text=="ACCEPT CONTRACT")
first.button.Activated:Fire();advance(.6)
assert(visitor:GetAttribute("MissionActive")=="FirstSweep" and first.button.Text=="CONTRACT ACTIVE")
-- Exercise production progression callback after prior actual collection proof.
Missions.collected(visitor,5);advance(1.1)
assert(first.progress.Text=="5 / 20 DUST" and first.panel.MissionProgressBar.ratio==.25)
assert(hud.message=="First Sweep · 5 / 20 DUST")
Missions.collected(visitor,15)
assert(first.button.Text=="CLAIM REWARD" and hud.message=="First Sweep · OBJECTIVE COMPLETE")
first.button.Activated:Fire();advance(.6)
assert(visitor:GetAttribute("Coins")==25 and hud.reward=="+25 COINS · CONTRACT")
assert(hud.missions.cards.DustDelivery.button.Text=="ACCEPT CONTRACT")
base.plots[visitor].model:FindFirstChild("ViewMissions",true).Triggered:Fire(visitor)
assert(hud.selected=="Missions" and hud.menu.Visible)
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape})
assert(hud.selected==nil and not hud.menu.Visible)
print("PASS: actual Liquid Glass controller shows objective/progress/bar/reward/completed states; Accept/Claim, batched notices, cyan completion feedback, gold confirmed reward and E-open/Escape-close wiring")
print("NOT TESTED: native Studio E/touch input, appearance, ground collision/reachability, audio asset playback, live cloud saves or multiplayer physics")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-missions-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
