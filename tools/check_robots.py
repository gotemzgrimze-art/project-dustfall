"""Production robot/base/navigation/accounting/UI on isolated engine/cloud doubles.
Analytic sphere + oriented-box ray intersections are not Studio voxel physics.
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
for directory,names in [('vacuum/shared',['LevelConfig','ProgressionUnlocks','CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','MissionTerminalRecipe','VacuumShopRecipe','VacuumConfig','EconomyConfig']),
 ('moon/shared',['PlanetConfig','PlanetSurfaceUtilities','PlanetRegionGenerator','CraterGenerator','PlanetHeight']),
 ('base/shared',['RobotDefinitions','RobotState','RobotRecipes','RobotVisualFactory','BaseConfig','BaseRules','BaseRecipes','BaseExpansionRecipes']),
 ('dust/shared',['DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','SurfaceCoordinates','MapLandmarks','DustState','DustPlanner','DustSurface']),
 ('vacuum/server',['VacuumInventory','CoinLedger','EconomyService','SellService','ProgressionService']),
 ('dust/server',['DustService']),('base/server',['BasePlacementUtils','BaseModelFactory','ConstructionAnimationController','PurchasePadController','RobotGarage','RobotNavigation','RobotMachine','RobotService'])]:
    for name in names:module(directory,name)
# Existing terminals are independently exercised in their own integration suites.
# Use the real services here too, with their ordinary dependencies.
for name in ['PassEntitlementService','EquipmentService','MissionService','VacuumShopTerminal','MissionTerminal']:module('vacuum/server',name)
module('events/shared','EventDefinitions')
module('base/server','BaseExpansionService')
module('base/server','BaseConstructionService')
module('dust/server','CleaningStatisticsService')
parts.append(r'''
local Ledger,Levels,Config=modules.CoinLedger,modules.LevelConfig,modules.RobotDefinitions.R1
local Definitions,State,Rules=modules.RobotDefinitions,modules.RobotState,modules.BaseRules
local garageDef
for _,building in modules.BaseConfig.Buildings do if building.Id=='Garage' then garageDef=building end end
assert(garageDef.Id=='Garage' and garageDef.Price==3000 and garageDef.MinLevel==30)
local tutorial={FloorBuilt=true,WallsBuilt=true,RoofBuilt=true,DustCollectorBuilt=true}
local function profile(level,coins,garage)
 local purchased=table.clone(tutorial);purchased.GarageBuilt=garage
 return {Coins=coins,progression=Levels.collect(nil,Levels.threshold(level)),equipment={version=1,owned={MK1=true,MK4=true},equipped='MK4'},
  base={version=1,ownerId=7,purchased=purchased,levels={},expansions={kept=true}},receipts={kept={coins=500}}}
end
local p=Ledger.claim(profile(29,10000,false),'PURE',100,7)
assert(not Ledger.build(p,'PURE',7,garageDef,101))
assert(Rules.color(garageDef,tutorial,10000,true,true,29)=='Grey')
assert(Rules.color(garageDef,tutorial,2999,true,true,30)=='Red')
assert(Rules.color(garageDef,tutorial,3000,true,true,30)=='Green')
assert(Rules.color(garageDef,tutorial,10000,false,true,30)=='Grey')
p=Ledger.claim(profile(30,10000,false),'PURE',100,7)
local noGarage,why=Ledger.robotBuy(p,'PURE',7,101);assert(not noGarage and why=='GarageRequired')
p=Ledger.build(p,'PURE',7,garageDef,101)
assert(p.Coins==7000 and p.base.purchased.GarageBuilt)
assert(Ledger.build(p,'PURE',7,garageDef,102).Coins==7000)
p=Ledger.robotBuy(p,'PURE',7,103)
assert(p.Coins==5000 and p.robots.owned.R1.level==1 and p.equipment.owned.MK4 and p.receipts.kept.coins==500)
assert(Ledger.robotBuy(p,'PURE',7,104).Coins==5000)
p=Ledger.robotProgress(p,'PURE',State.collect(p.robots,60))
assert(p.robots.owned.R1.collected==60 and not pcall(State.collect,p.robots,1))
p.missions={version=1,claimed={FirstSweep=true},active='DustDelivery',progress=0}
local xp=p.progression.totalXP
p=Ledger.robotDelivery(p,'PURE',60,105)
assert(p.Coins==5060 and p.robots.owned.R1.delivered==60 and p.progression.totalXP==xp and p.missions.progress==0)
for i=1,100 do p=Ledger.robotDelivery(p,'PURE',60,106) end
assert(p.Coins==5060 and not pcall(Ledger.robotDelivery,p,'PURE',61,106))
assert(not Ledger.robotDelivery(p,'STALE',60,106))
assert(not pcall(State.read,{version=1,owned={R1={level=1,collected=61,delivered=0}}}))
print('PASS: exact garage/robot prices, level/prerequisite/visitor projection gates, pure idempotent purchase/delivery, cargo cap, no XP/mission reward and old profile preservation')

-- A realistic headless geometry boundary: actual oriented Part colliders + sphere.
local sphereRay=workspace.Raycast
local function boxRay(part,origin,delta)
 local o=part.CFrame:PointToObjectSpace(origin)
 local d=part.CFrame:Inverse():VectorToWorldSpace(delta)
 local lo,hi,normal=0,1,nil
 for _,axis in {'X','Y','Z'} do
  local half=part.Size[axis]/2
  if math.abs(d[axis])<1e-10 then if math.abs(o[axis])>half then return nil end
  else
   local a,b=(-half-o[axis])/d[axis],(half-o[axis])/d[axis]
   local sign=-1
   if a>b then a,b=b,a;sign=1 end
   if a>lo then lo=a;normal=(if axis=='X' then Vector3.xAxis elseif axis=='Y' then Vector3.yAxis else Vector3.zAxis)*sign end
   hi=math.min(hi,b)
   if lo>hi then return nil end
  end
 end
 if lo<0 or lo>1 or not normal then return nil end
 return {Position=origin+delta*lo,Normal=part.CFrame:VectorToWorldSpace(normal),Instance=part,Material=Enum.Material.Metal}
end
function workspace:Raycast(origin,delta,params)
 if delta.Magnitude<1e-8 then return nil end
 local included=params and params.FilterDescendantsInstances or {workspace}
 local best
 local function accepts(part)
  if not part.CanQuery or params and params.RespectCanCollide and not part.CanCollide then return false end
  for _,ancestor in included do if part:IsDescendantOf(ancestor) then return true end end
  return false
 end
 local terrainIncluded=false
 for _,ancestor in included do if terrain:IsDescendantOf(ancestor) then terrainIncluded=true end end
 if terrainIncluded then best=sphereRay(self,origin,delta,nil) end
 for _,part in bases:GetDescendants() do
  if part:IsA('BasePart') and accepts(part) then
   local hit=boxRay(part,origin,delta)
   if hit and (not best or (hit.Position-origin).Magnitude<(best.Position-origin).Magnitude) then best=hit end
  end
 end
 return best
end
local a,rootA=newPlayer(1,7000)
local b,rootB=newPlayer(2,10000)
Players.LocalPlayer=a
store.records.player_1={Coins=7000,progression=Levels.collect(nil,Levels.threshold(30)),base={version=1,ownerId=1,purchased=table.clone(tutorial),levels={},expansions={}},OtherResearch={kept=true}}
local Economy,Inventory=modules.EconomyService,modules.VacuumInventory
Inventory.add(a);Inventory.collect(a,10)
task.spawn(Economy.open,a);task.spawn(Economy.open,b);advance(.05)
modules.EquipmentService.start(function() end);modules.MissionService.start();modules.SellService.start();modules.ProgressionService.start()
''')
entry('dust/server','DustLayer.server')
entry('dust/server','Exploration.server')
parts.append(r'''
local Base,Robots=modules.BaseConstructionService,modules.RobotService
local notices=Instance.new('RemoteEvent');Base.start(bases,notices);Base.add(a);advance(.05)
local plot=Base.plots[a]
assert(plot.definition.Id=='Garage' and not a:GetAttribute('GarageBuilt'))
assert(plot.expansion and plot.expansion.definition.Id=='Solar' and plot.expansion.pad,
 'The expansion lane must coexist with the original Garage pad')
-- Visitors cannot substitute for an owner at the actual grounded pad entry.
rootA.CFrame=plot.padFrame*CFrame.new(10,3,0)
rootB.CFrame=plot.padFrame*CFrame.new(0,3,0);rootB:SetAttribute('Grounded',true)
Base.step(.05);advance(.05);assert(not a:GetAttribute('GarageBuilt'))
rootA.CFrame=plot.padFrame*CFrame.new(5,3,0);rootA:SetAttribute('Grounded',true);Base.step(.05)
rootA.CFrame=plot.padFrame*CFrame.new(0,3,0);Base.step(.05);advance(3.3)
assert(a:GetAttribute('GarageBuilt') and a:GetAttribute('Coins')==4000 and plot.pad==nil,'garage '..tostring(a:GetAttribute('GarageBuilt'))..' coins '..tostring(a:GetAttribute('Coins'))..' armed '..tostring(plot.entry.armed)..' busy '..tostring(plot.busy)..' warnings '..table.concat(warnings,' | '))
assert(plot.expansion and plot.expansion.definition.Id=='Solar' and plot.expansion.pad,
 'Building the Garage must leave the expansion lane available')
local record=Robots.records[a]
assert(record and not record.robot)
assert(record.garage.frame.UpVector:Dot((record.garage.frame.Position-modules.PlanetConfig.Center).Unit)>.999)
local label=record.garage.model:FindFirstChild('GarageSign')
assert(label and record.garage.prompt.KeyboardKeyCode==Enum.KeyCode.E)
-- Approach opens the garage even before a robot has been bought.
rootA.CFrame=record.garage.frame*CFrame.new(0,3,-11)
frames(.8)
assert(record.doorOpen)
local prompt=record.garage.prompt
rootA.CFrame=prompt.Parent.CFrame*CFrame.new(0,0,-2)
local results=Replicated.DustfallBase.RobotResult
local count=#results.messages
prompt.Triggered:Fire(b);assert(#results.messages==count)
prompt.Triggered:Fire(a);assert(results.messages[#results.messages].args[1]=='Open')
local update=store.UpdateAsync
local drops=3
function store:UpdateAsync(key,transform)
 local saved=update(self,key,transform)
 if drops>0 then drops-=1;error('Injected robot purchase committed response loss') end
 return saved
end
for i=1,100 do Replicated.DustfallBase.RobotRequest.OnServerEvent:Fire(a,'Buy') end
advance(5);store.UpdateAsync=update
assert(a:GetAttribute('RobotOwned_R1') and a:GetAttribute('Coins')==2000 and record.robot)
assert(#workspace.DustfallRobots:GetChildren()==1)
Replicated.DustfallBase.RobotRequest.OnServerEvent:Fire(a,'Buy');advance(.5)
assert(a:GetAttribute('Coins')==2000 and #workspace.DustfallRobots:GetChildren()==1)
Replicated.DustfallBase.RobotRequest.OnServerEvent:Fire(b,'Deploy');advance(.5)
assert(not record.robot.deployed)
print('PASS: real grounded construction pad, exact 3000 debit/3-second assembly, radial garage/dock, door opens before robot ownership, E owner/range wiring, 2000 purchase response-loss retry and one proxy')

-- Hold a real active manual collection mission while the robot works.
local accepted
task.spawn(function() accepted=Economy.missionAction(a,'Accept','FirstSweep') end);advance(.1)
assert(accepted and a:GetAttribute('MissionActive')=='FirstSweep')
-- Execute the real navigation, machine, resource ledger and delivery together.
advance(.3)
local beforeScore=a:GetAttribute('CleanScore')
local beforeXP=a:GetAttribute('TotalXP')
local beforeDust=a:GetAttribute('Dust')
local manualMissions=a:GetAttribute('MissionProgress')
local collectedVersion=modules.DustService.state.version
local removed=0
local stop=modules.DustService.subscribe(function(_,cells,silent) if not silent then removed+=#cells end end)
Replicated.DustfallBase.RobotRequest.OnServerEvent:Fire(a,'Deploy');advance(.05)
local seen={}
local initial=record.robot.frame.Position
for tick=1,2400 do
 frames(.1)
 seen[record.robot.state]=true
 if (a:GetAttribute('RobotDelivered') or 0)>=60 then break end
end
assert((a:GetAttribute('RobotDelivered') or 0)>=60,'Robot failed full loop: '..record.robot.state..' cargo '..tostring(a:GetAttribute('RobotCargo'))..' warnings '..table.concat(warnings,' | '))
assert(seen.DEPLOYING and seen.SEARCHING and seen.TRAVELING and seen.CLEANING and seen.RETURNING and seen.UNLOADING)
assert(removed==a:GetAttribute('RobotLifetime') and a:GetAttribute('RobotCargo')<=60)
assert(a:GetAttribute('CleanScore')==beforeScore+removed and a:GetAttribute('RobotCleanScore')==removed)
assert(a:GetAttribute('Coins')==2000+a:GetAttribute('RobotDelivered'))
assert(a:GetAttribute('TotalXP')==beforeXP and a:GetAttribute('Dust')==beforeDust and a:GetAttribute('MissionProgress')==manualMissions)
assert(record.robot.battery<100 and (record.robot.frame.Position-record.dock.Position).Magnitude<1)
assert(record.robot.frame.UpVector:Dot((record.robot.frame.Position-modules.PlanetConfig.Center).Unit)>.98)
print('PASS: production deployment physically advances via bounded spherical routes, real visible dust delta/cargo, full tank return, docking/unloading 1:1 Coins, no manual inventory/XP/mission changes')

-- Recall powers down at dock; charging resumes only while online.
Replicated.DustfallBase.RobotRequest.OnServerEvent:Fire(a,'Recall')
for i=1,300 do frames(.1);if record.robot.state=='IDLE' then break end end
assert(record.robot.state=='IDLE' and not record.robot.deployed and record.robot.battery==100)
local earned=a:GetAttribute('Coins')
frames(10);assert(a:GetAttribute('Coins')==earned)
-- Recover already-persisted unbanked cargo at the dock after reconnect.
local collected=a:GetAttribute('RobotLifetime')
Economy.collectRobot(a,5)
function store:UpdateAsync(key,transform) task.wait(.2);return update(self,key,transform) end
local changed
task.spawn(function() changed=Economy.changeEquipment(a,'MK1',true) end);advance(.05)
Economy.collectRobot(a,7);advance(.3)
assert(changed and a:GetAttribute('RobotCargo')==12 and store.records.player_1.robots.owned.R1.collected==collected+5)
store.UpdateAsync=update
task.spawn(Economy.save,a);advance(.1)
assert(store.records.player_1.robots.owned.R1.collected==collected+12)
Base.remove(a);task.spawn(Economy.close,a);advance(.1);a.Parent=nil
local saved=store.records.player_1
local returning,returnRoot=newPlayer(1,0);store.records.player_1=saved;Players.LocalPlayer=returning
Inventory.add(returning);task.spawn(Economy.open,returning);Players.PlayerAdded:Fire(returning);advance(.4)
Base.add(returning);advance(.05)
record=Robots.records[returning]
assert(record and record.robot and returning:GetAttribute('RobotCargo')==12)
assert(returning:GetAttribute('Coins')==earned and returning:GetAttribute('RobotOwned_R1') and returning:GetAttribute('GarageBuilt'))
-- Lose three committed delivery responses. The robot retains its transaction until confirmed.
drops=3
function store:UpdateAsync(key,transform)
 local value=update(self,key,transform)
 if drops>0 then drops-=1;error('Injected committed unload response loss') end
 return value
end
for i=1,100 do frames(.1) end
store.UpdateAsync=update
assert(returning:GetAttribute('RobotCargo')==0 and returning:GetAttribute('Coins')==earned+12)
local total=Economy.robots(returning).owned.R1.collected
local result
task.spawn(function() result=Economy.robotAction(returning,'Deliver',total) end);advance(.1)
assert(result and returning:GetAttribute('Coins')==earned+12 and returning:GetAttribute('Dust')==0)
assert(store.records.player_1.OtherResearch.kept)
stop()
print('PASS: recall, charging and docked no-income behavior; saved ownership/cargo/statistics, reconstruct at dock, repeated/unknown-outcome delivery pays once and keeps unrelated data')

-- Pure machine fault injection: blocked route stays STUCK, preserves cargo/battery,
-- retries slowly and resumes a real route without changing position by recovery.
local Machine=modules.RobotMachine
local origin=CFrame.new(0,600,0)
local blocked=true
local cargo=60
local io={dock=origin,exit=origin*CFrame.new(0,0,-10),ready=function() return true end,cargo=function() return cargo end,
 plan=function(_,goal) return if blocked then nil else {goal} end,move=function(frame) return frame,0,false end,
 returnThreshold=function() return 20 end,target=function() return nil end,clean=function() error('Must not clean') end,
 delivering=function() return false end,deliver=function() error('Must not deliver away from dock') end,door=function() end,publish=function() end}
local machine=Machine.new(io,origin*CFrame.new(0,0,-20));machine.state='RETURNING';machine.battery=25
for i=1,250 do Machine.step(machine,.1) end
assert(machine.state=='STUCK' and machine.battery==25 and cargo==60 and (machine.frame.Position-vec(0,600,-20)).Magnitude<1e-8)
blocked=false
for i=1,90 do Machine.step(machine,.1);if machine.state=='RETURNING' then break end end
assert(machine.state=='RETURNING' and machine.path and (machine.frame.Position-vec(0,600,-20)).Magnitude<1e-8)
machine.state,machine.battery,machine.deployed='SEARCHING',19,true
Machine.step(machine,.1);assert(machine.state=='RETURNING')
print('PASS: low battery triggers return; blocked routes become stable STUCK with preserved cargo/battery, slow safe retries and no recovery teleport')

-- Use actual navigation at six axes and offset center; obstacle strips force detour.
local Nav=modules.RobotNavigation
for _,axis in {Vector3.yAxis,-Vector3.yAxis,Vector3.xAxis,-Vector3.xAxis,Vector3.zAxis,-Vector3.zAxis,vec(1,2,3).Unit} do
 local frame=modules.PlanetSurfaceUtilities.frame(modules.PlanetConfig.Center+axis*600,axis)
 local nav=Nav.new({frame=frame,support={}})
 local start=assert(nav:sample(frame.Position))
 local goal=assert(nav:sample(frame:PointToWorldSpace(vec(18,0,-14))))
 local path=assert(nav:plan(start,goal))
 local current=start
 for _,waypoint in path do
  for i=1,100 do
   local nextFrame,distance,done=nav:move(current,waypoint,.1)
   assert(distance<=Config.Speed*.1+.001)
   assert(math.abs((nextFrame.Position-modules.PlanetConfig.Center).Magnitude-600)<.001)
   assert(nextFrame.UpVector:Dot((nextFrame.Position-modules.PlanetConfig.Center).Unit)>.9999)
   current=nextFrame;if done then break end
  end
 end
 assert((current.Position-goal.Position).Magnitude<.5)
end
-- Actual collision probes must route around an oriented building obstruction.
local frame=modules.PlanetSurfaceUtilities.frame(Vector3.xAxis*600,Vector3.xAxis)
local nav=Nav.new({frame=frame,support={}})
local start=assert(nav:sample(frame.Position))
local goal=assert(nav:sample(frame:PointToWorldSpace(vec(24,0,0))))
local wall=modules.BaseModelFactory.collider(bases,vec(1.5,5,10),frame*CFrame.new(12,2,0),'RobotTestObstruction')
assert(not nav:edge(start,goal))
local detour=assert(nav:plan(start,goal),'Local graph failed to avoid wall')
assert(#detour>1)
local current=start
for _,waypoint in detour do
 local reached=false
 for i=1,100 do local nextFrame,_,done=nav:move(current,waypoint,.1);current=nextFrame;if done then reached=true;break end end
 assert(reached,'A planned obstacle detour was not drivable')
end
assert((current.Position-goal.Position).Magnitude<.5);wall:Destroy()
local center=modules.PlanetConfig.Center
modules.PlanetConfig.Center=vec(150,-500,250)
frame=modules.PlanetSurfaceUtilities.frame(modules.PlanetConfig.Center-Vector3.yAxis*600,-Vector3.yAxis)
nav=Nav.new({frame=frame,support={}})
start=assert(nav:sample(frame.Position));goal=assert(nav:sample(frame:PointToWorldSpace(vec(10,0,-8))))
assert(nav:plan(start,goal))
modules.PlanetConfig.Center=center
-- Robot adapter rejects cleaning from a forged/remote position and wrong state.
local lifetime=returning:GetAttribute('RobotLifetime')
local dustVersion=modules.DustService.state.version
local dark=modules.PlanetRegionGenerator.Definitions[5].Direction
local darkFrame=modules.PlanetSurfaceUtilities.frame(dark*600,dark)
assert(record.robot.io.clean(darkFrame,60)==0)
assert(not modules.ProgressionService.region(returning,dark*600))
-- Isolated actor-pose fixture proves the actual cleaning predicate at Dark Side,
-- independently of the normal local operating-radius restriction.
local savedFrame,savedState,savedOrigin=record.robot.frame,record.robot.state,record.nav.origin
record.robot.frame,record.robot.state,record.nav.origin=darkFrame,'CLEANING',darkFrame
assert(record.robot.io.clean(darkFrame,6)==0,'Level 30 robot cleaned locked Dark Side')
record.robot.frame,record.robot.state,record.nav.origin=savedFrame,savedState,savedOrigin
assert(returning:GetAttribute('RobotLifetime')==lifetime and modules.DustService.state.version==dustVersion)
print('PASS: oriented obstruction forces an actually drivable detour, translated-center navigation, locked Dark Side predicate and remote-pose/state cleaning rejection')
print('PASS: actual spherical navigation/movement on top, sides, bottom and arbitrary directions with speed/normal/surface constraints; native voxel collision remains untested')
''')
# Actual management UI and preview factory with UI-only rendering boundary doubles.
parts.append(r'''
local UDim={new=function(...) return {...} end}
local Theme={Colors={Cyan=color(93,212,208),Secondary=color(173,197,212),Coins=color(255,213,138),Warning=color(246,184,93)}}
local Glass={panel=function(parent,name,size,position)
 local p=Instance.new('Frame');p.Name=name;p.Size=size;p.Position=position;p.Parent=parent;return p
end,text=function(parent,name,text,size,position)
 local p=Instance.new('TextLabel');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new('TextButton');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,progress=function(parent,name)
 local p=Instance.new('Frame');p.Name=name;p.Parent=parent;return function(value) p.ratio=value end
end}
modules.GlassComponents,modules.LiquidGlassTheme=Glass,Theme
local hud={connections={},gui=Instance.new('ScreenGui'),menu=Instance.new('Frame')}
hud.gui.Parent=workspace
function hud:open(name) self.selected=name;self.menu.Visible=true end
function hud:close() self.selected=nil;self.menu.Visible=false;self.robots:clear() end
function hud:notifySale(message) self.message=message end
''')
module('moon/client','RobotUIController')
parts.append(r'''
hud.robots=modules.RobotUIController.new(hud);advance(.05)
local body=Instance.new('Frame');body.Parent=hud.menu
hud.robots:render(body)
assert(hud.robots.preview and #hud.robots.preview.wheels==6)
assert(hud.robots.button.Text=='DEPLOY' and hud.robots.stats.Text:find('COINS DELIVERED',1,true))
record.garage.prompt.Triggered:Fire(returning) -- Too far, owner proximity still applies.
returnRoot.CFrame=record.garage.anchor.CFrame
record.garage.prompt.Triggered:Fire(returning);assert(hud.selected=='Robots')
hud.robots.button.Activated:Fire();advance(.5)
assert(returning:GetAttribute('RobotDeployed') and hud.robots.button.Text=='RECALL')
hud.robots.button.Activated:Fire();advance(.5)
assert(not returning:GetAttribute('RobotDeployed'))
local visual=hud.robots.preview
modules.RobotVisualFactory.update(visual,CFrame.identity,.2,12,.5,'CLEANING')
assert(visual.spin>0 and visual.fanSpin>0 and visual.fill.Transparency<1 and math.abs(visual.fill.Size.X-.675)<1e-8)
for _,part in visual.model:GetDescendants() do if part:IsA('BasePart') then assert(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch) end end
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape})
assert(not hud.selected and not hud.robots.preview)
print('PASS: actual Liquid Glass robot management/preview, live state/bars/stats, E-open, Deploy/Recall, transparent fill/wheel/sensor/fan hooks, safe noncolliding visuals and Escape cleanup')
-- Render/audio/CFrame APIs below are explicit test boundaries, not native playback.
services.RunService.RenderStepped=signal()
function cf:Lerp(other,alpha)
 return modules.PlanetSurfaceUtilities.frame(self.Position:Lerp(other.Position,alpha),other.UpVector,other.LookVector)
end
Config.Sound.MotorId='fixture://motor-hook'
Config.Sound.SuctionId='fixture://suction-hook'
local playerScripts=Instance.new('Folder');playerScripts.Name='PlayerScripts';playerScripts.Parent=Players.LocalPlayer
local effectScript=Instance.new('LocalScript')
local proxy=record.proxy
''')
source=(root/'src/base/client/RobotEffects.client.luau').read_text()
parts.append('do local script=effectScript\n'+source+'\nend')
parts.append(r'''
local rendered=proxy:FindFirstChild('LunarSweeperR1Visual')
assert(rendered)
proxy:SetAttribute('Activity','CLEANING');proxy:SetAttribute('Speed',12);proxy:SetAttribute('Cargo',30)
services.RunService.RenderStepped:Fire(.2)
local effect=rendered:FindFirstChild('RobotEffectsAnchor')
assert(effect.Suction.Enabled and effect.MotorId.IsPlaying and effect.SuctionId.IsPlaying)
assert(math.abs(rendered.DustFill.Size.X-.675)<1e-8)
proxy:SetAttribute('Activity','UNLOADING');proxy:SetAttribute('Speed',0)
services.RunService.RenderStepped:Fire(.2)
assert(rendered.RobotTransfer.UnloadingHose.Enabled and rendered.RobotTransfer.TransferDust.Enabled)
proxy:SetAttribute('Activity','IDLE');proxy:SetAttribute('Speed',0)
services.RunService.RenderStepped:Fire(.2)
assert(not rendered.RobotTransfer.UnloadingHose.Enabled and not rendered.RobotTransfer.TransferDust.Enabled)
assert(not effect.Suction.Enabled and not effect.MotorId.IsPlaying and not effect.SuctionId.IsPlaying)
effectScript:Destroy()
assert(not proxy:FindFirstChild('LunarSweeperR1Visual'))
services.RunService.RenderStepped:Fire(.2)
print('PASS: actual client proxy effects update tank, suction and motor hooks, stop on idle and release visuals/sounds/connections on cleanup')
print('NOT TESTED: native Studio locomotion/collision, voxel crater contact, glass/text rendering/mobile, client interpolation/audio/particles, live persistence, streaming or multiplayer performance')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-robots-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
