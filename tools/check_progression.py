"""Run production progression/ledger/vacuum/UI with explicit engine/cloud doubles.
No native Roblox Studio or live Marketplace/DataStore operations are exercised.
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
for directory,names in [('vacuum/shared',['LevelConfig','ProgressionUnlocks']),
    ('moon/shared',['PlanetConfig','PlanetSurfaceUtilities','PlanetRegionGenerator','CraterGenerator','PlanetHeight']),
    ('base/shared',['RobotDefinitions','RobotState','BaseConfig','BaseRules']),('dust/shared',['DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','DustState','DustPlanner','DustSurface']),
    ('vacuum/shared',['CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','VacuumConfig','CollectionBudget','EconomyConfig'])]:
    for name in names:module(directory,name)
for path in sorted((root/'src/vacuum/shared').glob('MK*Geometry_*.luau')):module('vacuum/shared',path.stem)
for tier in range(1,6):module('vacuum/shared',f'MK{tier}Geometry')
for name in ['VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','MissionService','ProgressionService']:module('vacuum/server',name)
module('dust/server','DustService')
parts.append(r'''
local Levels,Unlocks,Ledger=modules.LevelConfig,modules.ProgressionUnlocks,modules.CoinLedger
for level=1,49 do
 assert(Levels.required(level)==100+35*(level-1))
 assert(Levels.level(Levels.threshold(level))==level)
 assert(Levels.level(Levels.threshold(level+1)-1)==level)
end
assert(Levels.required(12)==485 and Levels.threshold(50)==46060)
assert(Levels.level(1000000)==50 and Levels.view(1000000).maximum)
for _,pair in {{1,1},{5,1.04},{10,1.09},{20,1.19},{30,1.29},{41,1.40},{50,1.40}} do
 assert(math.abs(Levels.view(Levels.threshold(pair[1])).strength-pair[2])<1e-12)
end
assert(Levels.level(Levels.collect(nil,Levels.threshold(22)).totalXP)==22)
for _,invalid in {-1,.5,math.huge,0/0,'100'} do assert(not pcall(Levels.collect,nil,invalid)) end
assert(not pcall(Levels.read,{version=1,totalXP=0,collectionXP=1}))
assert(Levels.collect({version=1,totalXP=Levels.MaxXP,collectionXP=0},30).totalXP==Levels.MaxXP)
local old={Coins=456,equipment={version=1,owned={MK5=true},equipped='MK5'},
 base={version=1,ownerId=90,purchased={FloorBuilt=true},levels={Floor=1},expansions={}},
 missions={version=1,claimed={FirstSweep=true},progress=0},receipts={kept={coins=500}},OtherResearch={kept=true}}
local migrated=Ledger.claim(old,'TEST',100,90)
assert(migrated.progression.totalXP==0 and old.progression==nil and migrated.equipment.owned.MK5 and migrated.Coins==456)
assert(migrated.base.purchased.FloorBuilt and migrated.missions.claimed.FirstSweep and migrated.receipts.kept.coins==500 and migrated.OtherResearch.kept)
local legacy=Ledger.equip(migrated,'TEST','MK5',false,101)
assert(legacy.equipment.equipped=='MK5' and legacy.Coins==456)
local rejected,why=Ledger.equip(migrated,'TEST','MK2',true,101)
assert(not rejected and why=='LevelRequired' and migrated.Coins==456)
local eligible=Ledger.progressionProgress(migrated,'TEST',Levels.collect(nil,Levels.threshold(3)))
local bought=Ledger.equip(eligible,'TEST','MK2',true,101)
assert(bought.Coins==381 and Ledger.equip(bought,'TEST','MK2',true,102).Coins==381)
local poor=table.clone(eligible);poor.Coins=74
rejected,why=Ledger.equip(poor,'TEST','MK2',true,101);assert(not rejected and why=='InsufficientCoins')
local definition={Id='Storage',SaveKey='StorageBuilt',Price=250,Prerequisites={'FloorBuilt'},MinLevel=15}
rejected,why=Ledger.build(migrated,'TEST',90,definition,101);assert(not rejected and why=='LevelRequired')
local builder=Ledger.progressionProgress(migrated,'TEST',Levels.collect(nil,Levels.threshold(15)))
assert(Ledger.build(builder,'TEST',90,definition,101).Coins==206)
assert(modules.BaseRules.color(definition,migrated.base.purchased,1000,true,true,14)=='Grey')
assert(modules.BaseRules.color(definition,migrated.base.purchased,249,true,true,15)=='Red')
assert(modules.BaseRules.color(definition,migrated.base.purchased,250,true,true,15)=='Green')
local expansion={Solar={5,500},DustSilo={10,1500},ResearchLab={15,3000},ProcessingFacility={20,6000}}
for index,item in modules.BaseConfig.Buildings do
 if index<=4 then assert(item.MinLevel==1 and item.Price==0)
 elseif item.Id=="Garage" then assert(item.MinLevel==30 and item.Price==3000)
 else local expected=expansion[item.Id];assert(expected and item.MinLevel==expected[1] and item.Price==expected[2]) end
end
local denied=Ledger.claim({Coins=0,missions={version=1,claimed={FirstSweep=true,DustDelivery=true},progress=0}},'LOCK',100,91)
rejected,why=Ledger.missionAction(denied,'LOCK','Accept','LunarShift',101);assert(not rejected and why=='LevelRequired')
for _,tier in modules.BaseConfig.FutureBuildings do assert(tier.MinLevel==Unlocks.Buildings[tier.Id]) end
for _,level in {2,10,22,41,50} do
 for _,rate in {5,8,12,20,35,65} do
  local effective=rate*Levels.view(Levels.threshold(level)).strength
  for _,fps in {30,60,144} do
   local tokens,elapsed,count=0,0,0
   for frame=1,fps*10 do
    elapsed+=1/fps
    if elapsed>=.1 then
     tokens=modules.CollectionBudget.advance(tokens,elapsed,effective,true,.15);elapsed=0
     local amount=math.floor(tokens);tokens-=amount;count+=amount
    end
   end
   assert(count<=math.ceil(effective*10) and count>=effective*10-effective*.15-2,'Fractional strength rate lost throughput')
  end
 end
end
print('PASS: XP formula/all 49 thresholds, multiple levels, maximum 50, strength cap, invalid/overflow guards; safe legacy profile migration and grandfathered equipment; durable purchase/build/mission level gates')
print('PASS: fractional strength-adjusted budgets for all six vacuum rates at 30/60/144 Hz')

-- Every mission claim commits its XP and reward flag together, including retries.
local quest=Ledger.claim({Coins=0,progression=Levels.collect(nil,Levels.threshold(5))},'QUEST',100,92)
local initial=quest.progression.totalXP
for index,item in modules.MissionDefinitions.Ordered do
 quest=Ledger.missionAction(quest,'QUEST','Accept',item.Id,101)
 quest.missions.progress=item.Required -- Isolated completed-objective ledger fixture.
 local previous=quest
 quest=Ledger.missionAction(quest,'QUEST','Claim',item.Id,102)
 assert(previous.missions.claimed[item.Id]~=true)
 local duplicate=Ledger.missionAction(quest,'QUEST','Claim',item.Id,103)
 assert(duplicate.progression.totalXP==quest.progression.totalXP and duplicate.Coins==quest.Coins)
end
assert(quest.progression.totalXP==initial+450 and quest.Coins==310)
local merged=Ledger.progressionProgress(quest,'QUEST',Levels.collect(nil,Levels.threshold(5)+20))
assert(merged.progression.totalXP==initial+470)
assert(Ledger.progressionProgress(merged,'QUEST',Levels.collect(nil,Levels.threshold(5)+20)).progression.totalXP==initial+470)
merged=Ledger.inventoryProgress(merged,'QUEST',{version=1,collected=30,sold=0})
local sale=Ledger.sell(merged,'QUEST',1,30,104)
assert(sale.Coins==340 and sale.progression.totalXP==merged.progression.totalXP)
assert(Ledger.progressionProgress(sale,'OTHER',Levels.collect(nil,100))==nil)
print('PASS: all four atomic mission XP rewards total 450, duplicate claim/replayed snapshot safety, sell grants no XP, stale-session rejection')

local a,rootA=newPlayer(1,5000)
local b,rootB=newPlayer(2,0)
-- A third player retains a legitimately owned older vacuum at Level 1.
local veteran=newPlayer(3,0)
store.records.player_3.equipment={version=1,owned={MK1=true,MK5=true},equipped='MK5'}
Players.LocalPlayer=a
move(a,rootA,Vector3.yAxis);move(b,rootB,Vector3.yAxis)
''')
entry('dust/server','DustLayer.server')
entry('vacuum/server','Vacuum.server')
module('dust/shared','SurfaceCoordinates')
module('dust/shared','MapLandmarks')
module('dust/server','CleaningStatisticsService')
entry('dust/server','Exploration.server')
parts.append(r'''
advance(.05)
local Economy,Inventory,Sell=modules.EconomyService,modules.VacuumInventory,modules.SellService
local Service,Dust,Grid=modules.ProgressionService,modules.DustService,modules.DustGrid
local shared=Replicated.DustfallVacuum
assert(a:GetAttribute('TotalXP')==0 and a:GetAttribute('PlayerLevel')==1 and a:GetAttribute('Dust')==0 and a:GetAttribute('DustCapacity')==30)
assert(veteran:GetAttribute('EquippedVacuumId')=='MK5' and veteran:GetAttribute('PlayerLevel')==1)
local cursor=0
local function harvest(amount)
 local start=a:GetAttribute('Dust')
 local tool=a.Character:FindFirstChildOfClass('Tool') or a.Backpack:FindFirstChildOfClass('Tool');equip(a,tool)
 shared.VacuumIntent.OnServerEvent:Fire(a,true)
 for i=1,2400 do
  if a:GetAttribute('Dust')-start>=amount then break end
  frames(1/60,function()
   cursor+=1
   move(a,rootA,vec(((cursor%110)-55)*.0015,1,-.12+(math.floor(cursor/110)%41)*.006).Unit)
   if cursor%10==0 then shared.VacuumIntent.OnServerEvent:Fire(a,true) end
  end)
 end
 shared.VacuumIntent.OnServerEvent:Fire(a,false)
 assert(a:GetAttribute('Dust')-start>=amount,'Actual harvest failed')
end
local function sell()
 local dust,coins,xp=a:GetAttribute('Dust'),a:GetAttribute('Coins'),a:GetAttribute('TotalXP')
 Sell.request(a);advance(.6)
 assert(a:GetAttribute('Dust')==0 and a:GetAttribute('Coins')==coins+dust and a:GetAttribute('TotalXP')==xp)
end
local version=Dust.state.version
harvest(20)
assert(a:GetAttribute('TotalXP')==20 and a:GetAttribute('Dust')==20 and Dust.state.version==version+20)
local xp=a:GetAttribute('TotalXP')
shared.VacuumIntent.OnServerEvent:Fire(a,{'XP',1000000});frames(.5)
assert(a:GetAttribute('TotalXP')==xp)
harvest(10);assert(a:GetAttribute('Dust')==30 and a:GetAttribute('TotalXP')==30)
version=Dust.state.version
shared.VacuumIntent.OnServerEvent:Fire(a,true);frames(1);shared.VacuumIntent.OnServerEvent:Fire(a,false)
assert(Dust.state.version==version and a:GetAttribute('TotalXP')==30)
sell()
for i=1,3 do harvest(30);sell() end
assert(a:GetAttribute('TotalXP')==120 and a:GetAttribute('PlayerLevel')==2 and math.abs(Service.rate(a,20)-20.2)<1e-12)
local before=a:GetAttribute('TotalXP')
Dust.clearFootprint(modules.PlanetSurfaceUtilities.frame(vec(600,0,0),Vector3.xAxis),3,3)
assert(a:GetAttribute('TotalXP')==before)
-- UI-spoofed replicated attributes never become authoritative level state.
a:SetAttribute('PlayerLevel',50)
local direction=modules.PlanetRegionGenerator.Definitions[2].Direction
assert(not Service.region(a,modules.PlanetConfig.Center+direction*600))
local anchor=Instance.new('Part');anchor.CFrame=rootA.CFrame;anchor.Parent=workspace
modules.EquipmentService.registerShop(a,anchor)
shared.EquipmentRequest.OnServerEvent:Fire(a,'Buy','MK2');advance(.6)
assert(not a:GetAttribute('VacuumOwned_MK2') and a:GetAttribute('Coins')==5120)
assert(shared.EquipmentResult.messages[#shared.EquipmentResult.messages].args[1]=='LevelRequired')
-- Native server hook, not client attributes, advances the real account for later checks.
assert(Economy.progression(a).level==2)
print('PASS: real vacuum cells award matching XP/inventory, failed/full/debug actions excluded, selling has no XP, actual level-up/strength and authoritative shop denial despite spoofed attributes')

-- Regions use authoritative spherical classification on the affected cells.
for index,required in Unlocks.Regions do
 local regionDirection=modules.PlanetRegionGenerator.Definitions[index].Direction
 assert(modules.PlanetRegionGenerator.sample(regionDirection)==index)
 for _,level in {math.max(1,required-1),required} do
  local id=100+index*10+level
  local player=newPlayer(id,0)
  store.records['player_'..id].progression=Levels.collect(nil,Levels.threshold(level))
  task.spawn(Economy.open,player);advance(.02)
  local point=modules.PlanetConfig.Center+regionDirection*600
  local allowed,classified=Service.region(player,point)
  assert(classified==index and allowed==(level>=required))
 end
end
-- Real vacuum requests on locked Dust Plains must leave dust visible/unchanged.
table.clear(shared.ProgressionNotice.messages) -- Isolate this locked-region notice from earlier storage-full feedback.
move(a,rootA,direction);local lockedVersion=Dust.state.version;xp=a:GetAttribute('TotalXP')
shared.VacuumIntent.OnServerEvent:Fire(a,true)
frames(2,function(i) if i%10==0 then shared.VacuumIntent.OnServerEvent:Fire(a,true) end end)
shared.VacuumIntent.OnServerEvent:Fire(a,false)
assert(Dust.state.version==lockedVersion and a:GetAttribute('TotalXP')==xp and a:GetAttribute('Dust')==0)
assert(#shared.ProgressionNotice.messages>0 and #shared.ProgressionNotice.messages<=1)
assert(shared.ProgressionNotice.messages[1].args[1]=='REGION LOCKED — LEVEL 5 REQUIRED')
-- Find an actual boundary; the same cleanAt predicate keeps locked cells intact.
local unlocked=modules.PlanetRegionGenerator.Definitions[1].Direction
local boundary
for i=1,2000 do
 local d=(unlocked*(1-i/2000)+direction*(i/2000)).Unit
 if modules.PlanetRegionGenerator.sample(d)==2 then boundary=d;break end
end
assert(boundary)
local _,point=modules.DustSurface.sample(boundary)
local removed=Dust.cleanAt(point,8,30,function(p) return Service.region(a,p) end)
assert(#removed>0,'Boundary did not offer unlocked cells')
for _,cell in removed do assert(modules.PlanetRegionGenerator.sample((cell[5]-modules.PlanetConfig.Center).Unit)==1) end
assert(a:GetAttribute('TotalXP')==xp,'Resource-only/internal clearing must not itself grant XP')
print('PASS: all five region thresholds on spherical coordinates; real locked vacuum preserves dust/XP, notification throttle and mixed-boundary per-cell filtering')

-- Collection during a yield must survive snapshot adoption and persist once.
local update=store.UpdateAsync
function store:UpdateAsync(key,transform) task.wait(.2);return update(self,key,transform) end
local baseXP=a:GetAttribute('TotalXP')
task.spawn(function() Economy.changeEquipment(a,'MK1',true) end);advance(.05)
Service.collected(a,7);advance(.3)
assert(a:GetAttribute('TotalXP')==baseXP+7 and store.records.player_1.progression.totalXP==baseXP)
store.UpdateAsync=update
task.spawn(Economy.save,a);advance(.1);assert(store.records.player_1.progression.totalXP==baseXP+7)
-- Claim while cleaning: snapshot merge preserves collection plus once-only XP.
local missionAnchor=Instance.new('Part');missionAnchor.CFrame=rootA.CFrame;missionAnchor.Parent=workspace
modules.MissionService.register(a,missionAnchor)
shared.MissionRequest.OnServerEvent:Fire(a,'Accept','FirstSweep');advance(.6)
modules.MissionService.collected(a,20)
local drops=3
function store:UpdateAsync(key,transform)
 local result=update(self,key,transform)
 if drops>0 then drops-=1;error('Injected committed response loss') end
 return result
end
for i=1,100 do shared.MissionRequest.OnServerEvent:Fire(a,'Claim','FirstSweep') end
advance(4);store.UpdateAsync=update
assert(a:GetAttribute('TotalXP')==baseXP+7+50 and store.records.player_1.progression.totalXP==baseXP+7+50)
local confirmed=a:GetAttribute('TotalXP')
shared.MissionRequest.OnServerEvent:Fire(a,'Claim','FirstSweep');advance(.6)
assert(a:GetAttribute('TotalXP')==confirmed)
local saved=store.records.player_1
Players.PlayerRemoving:Fire(a);a.Parent=nil;advance(.1)
saved=store.records.player_1
local returning=newPlayer(1,0);store.records.player_1=saved
Players.PlayerAdded:Fire(returning);advance(.05)
assert(returning:GetAttribute('TotalXP')==confirmed and returning:GetAttribute('PlayerLevel')==Levels.level(confirmed))
returning.CharacterAdded:Fire(returning.Character);advance(.05)
assert(returning:GetAttribute('TotalXP')==confirmed and returning:GetAttribute('Dust')==0)
print('PASS: in-flight save merge, durable batches/rejoin/respawn, atomic mission XP with three lost committed responses and rapid duplicate requests')
-- A level-5 player already in Dust Plains becomes eligible without respawning.
local worker=newPlayer(900,0);Players.PlayerAdded:Fire(worker);advance(.05)
assert(not Service.region(worker,modules.PlanetConfig.Center+direction*600))
Service.collected(worker,Levels.threshold(5)) -- Isolated authoritative award fixture.
assert(Service.region(worker,modules.PlanetConfig.Center+direction*600) and worker:GetAttribute('PlayerLevel')==5)
-- Premium statistics use the same account and never bypass the region predicate.
assert(math.abs(Service.rate(worker,65)-67.6)<1e-12)
assert(not Service.region(worker,modules.PlanetConfig.Center+modules.PlanetRegionGenerator.Definitions[5].Direction*600))
print('PASS: immediate unlock/strength changes without respawn; premium base rate uses shared strength and remains region restricted')
''')
# Actual controller, with rendering boundary doubles. Levels are not copied.
parts.append(r'''
local UDim={new=function(...) return {...} end}
local Theme={Colors={Cyan=color(131,241,230),Secondary=color(173,197,212),White=color(243,250,255)}}
local Glass={text=function(parent,name,text,size,position)
 local p=Instance.new('TextLabel');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new('TextButton');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent
 local border=Instance.new('UIStroke');border.Name='ReflectiveBorder';border.Parent=p
 return p
end,progress=function(parent,name)
 local p=Instance.new('Frame');p.Name=name;p.Parent=parent;return function(value) p.ratio=value end
end,animate=function(object,properties) for key,value in properties do object[key]=value end end}
modules.GlassComponents,modules.LiquidGlassTheme=Glass,Theme
modules.ClientPreferences={get=function(key) return key~='NextUnlockVisible' or true end}
Players.LocalPlayer=worker
local hud={connections={},gui=Instance.new('ScreenGui'),location=Instance.new('Frame')}
hud.gui.Parent=workspace;hud.location.Parent=hud.gui
function hud:open(name) self.selected=name end
function hud:close() self.selected=nil end
function hud:notifyBase(message) self.message=message end
''')
module('moon/client','ProgressionUIController')
parts.append(r'''
local ui=modules.ProgressionUIController.new(hud);advance(.05)
assert(ui.button.Text=='LEVEL 5 · 0 / 240 XP')
assert(not hud.message,'Loading a saved level must not replay level-ups')
ui.button.Activated:Fire();assert(hud.selected=='Progression')
local body=Instance.new('Frame');ui:render(body)
assert(ui.detail.Text:find('CLEANING STRENGTH · +4%',1,true) and ui.detail.Text:find('FUTURE CONTENT'))
Service.collected(worker,Levels.threshold(12)-Levels.threshold(5))
assert(ui.button.Text=='LEVEL 12 · 0 / 485 XP' and hud.message=='LEVEL UP · LEVEL 12')
assert(hud.location.XPBar.ratio==0)
advance(4.1)
assert(hud.message=='MK3 PURCHASE UNLOCKED')
local regionNotice=false
for _=1,10 do advance(4.1);if hud.message=='NEW REGION UNLOCKED · CRATER FIELDS' then regionNotice=true;break end end
assert(regionNotice)
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape});assert(not hud.selected)
Service.collected(worker,Levels.threshold(50)-Levels.threshold(12))
assert(ui.button.Text=='LEVEL 50 · MAX LEVEL' and hud.location.XPBar.ratio==1)
hud.gui:Destroy();advance(30)
print('PASS: actual Liquid Glass XP/level bar, progression panel, server state updates, no load-time fake level-up, queued region/equipment notices, Escape and MAX LEVEL')
print('NOT TESTED: native Studio E/touch, UI appearance/text clipping, physics/collisions, live DataStores/Marketplace or multiplayer performance')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-progression-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
