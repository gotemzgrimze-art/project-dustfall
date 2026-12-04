"""Production restoration/statistics/map/navigation tests with explicit engine doubles.
No native Studio renderer, physics, input or cloud persistence is run here.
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
def module(folder,name):
    parts.append(f'modules["{name}"]=(function()\n'+(root/f'src/{folder}/{name}.luau').read_text()+'\nend)()')
def entry(folder,name):
    parts.append('do local function entry()\n'+(root/f'src/{folder}/{name}.luau').read_text()+'\nend\nentry() end')
for folder,names in [('vacuum/shared',['LevelConfig','ProgressionUnlocks']),('moon/shared',['PlanetConfig','PlanetSurfaceUtilities','PlanetRegionGenerator','CraterGenerator','PlanetHeight']),
 ('dust/shared',['DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','SurfaceCoordinates','MapLandmarks','DustState','DustPlanner','DustSurface']),
 ('base/shared',['RobotDefinitions','RobotState','BaseConfig']),('vacuum/shared',['CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','VacuumConfig','EconomyConfig','CollectionBudget'])]:
    for name in names:module(folder,name)
for path in sorted((root/'src/vacuum/shared').glob('MK1Geometry_*.luau')):module('vacuum/shared',path.stem)
module('vacuum/shared','MK1Geometry')
for folder,names in [('dust/server',['DustService']),('vacuum/server',['VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','MissionService','ProgressionService']),('dust/server',['CleaningStatisticsService'])]:
    for name in names:module(folder,name)
parts.append(r'''
local State,Index,Ledger=modules.CleaningState,modules.CleaningSurfaceIndex,modules.CoinLedger
local total=0;for _,value in Index.Totals do total+=value end;assert(total==1572864 and total==Index.Total)
local p=Ledger.claim({Coins=123,progression={version=1,totalXP=300,collectionXP=150},robots={version=1,owned={R1={level=1,collected=35,delivered=30}}},Extra={kept=true}},'PURE',100,9)
assert(p.cleaning.manual==150 and p.cleaning.automated==35 and p.cleaning.historical==185)
assert(State.surface(p.cleaning).units==0 and p.Extra.kept)
local fresh=Ledger.claim({Coins=0},'FRESH',100,8)
assert(fresh.cleaning.manual==0 and fresh.cleaning.automated==0)
local cells={}
for face=1,6 do table.insert(cells,{face,250,250}) end
local marked,added=State.mark(fresh.cleaning,cells,'Manual')
assert(added==6 and marked.manual==6 and marked.automated==0)
local duplicate,n=State.mark(marked,cells,'Robot');assert(n==0 and duplicate.manual==6 and duplicate.automated==0)
assert(State.merge(marked,marked).manual==6)
assert(not pcall(State.mark,marked,cells,'Temporary'))
assert(not pcall(State.read,{version=1,manual=-1,automated=0,historical=0,surfaces={}}))
local reconstructed=0;State.eachMask(State.surface(marked),function(face,x,y) assert(face>=1 and x==250 and y==250);reconstructed+=1 end)
assert(reconstructed==6)
print('PASS: exact 1,572,864 original units, safe historical manual/robot migration, sparse persisted masks, duplicate/temporary rejection and mask reconstruction')

-- Real region-classified mask fixtures exercise all four durable milestone thresholds.
local profile=Ledger.claim({Coins=0},'MILESTONE',100,10)
local state=profile.cleaning
local all={}
for face=1,6 do for y=0,511 do for x=0,511 do
 if State.region(face,x,y)==1 then table.insert(all,{face,x,y}) end
end end end
assert(#all==Index.Totals[1])
local cursor=1
local coins=0
local quarterState
for _,threshold in modules.MapConfig.Milestones do
 local target=math.ceil(Index.Totals[1]*threshold.Percent/100)
 while cursor<=target do
  local batch={}
  for index=cursor,math.min(target,cursor+4095) do table.insert(batch,all[index]) end
  state=State.mark(state,batch,'Manual');cursor+=#batch
 end
 profile=Ledger.cleaningProgress(profile,'MILESTONE',state)
 if threshold.Percent==25 then quarterState=State.read(state) end
 profile=Ledger.cleaningMilestones(profile,'MILESTONE',101)
 coins+=threshold.Coins
 assert(profile.Coins==coins and State.surface(profile.cleaning).paid['1_'..threshold.Percent])
 profile=Ledger.cleaningMilestones(profile,'MILESTONE',102)
 assert(profile.Coins==coins)
end
assert(coins==1850 and State.surface(profile.cleaning).regions[1]==Index.Totals[1])
local loaded=Ledger.claim(Ledger.release(profile,'MILESTONE'),'RETURN',200,10)
assert(Ledger.cleaningMilestones(loaded,'RETURN',201).Coins==1850)
assert(not Ledger.cleaningMilestones(loaded,'STALE',201))
print('PASS: real classified region masks reach 25/50/75/100, one-time 100/250/500/1000 Coin rewards, restored flags, callback replay/rejoin/stale-session safety')

local a,rootA=newPlayer(1,0)
local b,rootB=newPlayer(2,0)
store.records.player_1.robots={version=1,owned={R1={level=1,collected=0,delivered=0}}}
Players.LocalPlayer=a
move(a,rootA,Vector3.yAxis);move(b,rootB,Vector3.yAxis)
''')
entry('dust/server','DustLayer.server')
entry('dust/server','Exploration.server')
entry('vacuum/server','Vacuum.server')
parts.append(r'''
advance(.5)
local Economy,Inventory,Sell=modules.EconomyService,modules.VacuumInventory,modules.SellService
local Dust,Stats=modules.DustService,modules.CleaningStatisticsService
assert(a:GetAttribute('CleaningReady') and a:GetAttribute('CleanScore')==0,table.concat(warnings,' | '))
assert(Stats.summary(a,true).World==0)
local tool=a.Backpack:FindFirstChildOfClass('Tool');equip(a,tool)
local lastCells
Dust.subscribeConfirmed(function(player,cells) if player==a then lastCells=cells end end)
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(a,true)
for tick=1,900 do
 if a:GetAttribute('Dust')>=10 then break end
 frames(1/60,function(i)
  move(a,rootA,vec((tick%100)*.001,1,-.05).Unit)
  if tick%10==0 then Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(a,true) end
 end)
end
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(a,false)
assert(a:GetAttribute('Dust')==10 and a:GetAttribute('CleanScore')==10 and a:GetAttribute('ManualCleanScore')==10)
assert(Dust.confirm(a,lastCells,'Manual')==false and a:GetAttribute('CleanScore')==10)
local before=a:GetAttribute('CleanScore')
Replicated.DustfallVacuum.SellDust.OnServerEvent:Fire(a);advance(.6)
assert(a:GetAttribute('Coins')==10 and a:GetAttribute('Dust')==0 and a:GetAttribute('CleanScore')==before)
local _,point=modules.DustSurface.sample(vec(.15,1,.05).Unit)
local ignored=Dust.cleanAt(point,4,10,nil,{player=a,kind='Temporary'})
assert(#ignored==0 and a:GetAttribute('CleanScore')==10)
local robotic=Dust.cleanAt(point,4,5,nil,{player=a,kind='Robot'})
Economy.collectRobot(a,#robotic);assert(Dust.confirm(a,robotic,'Robot'))
assert(#robotic>0 and a:GetAttribute('RobotCleanScore')==#robotic and a:GetAttribute('CleanScore')==10+#robotic)
local score=a:GetAttribute('CleanScore')
local region=State.region(robotic[1][1],robotic[1][2],robotic[1][3])
local summary=Stats.summary(a,true)
assert(summary.World==score and summary.Personal[1]==score and summary.Personal[2]==0)
local weighted=0
for index=1,5 do weighted+=summary.Regions[index] end
assert(weighted==summary.World)
Stats.step();assert(math.abs(a:GetAttribute('MoonCleaningPercent')-score/Index.Total*100)<1e-9)
local own=Economy.cleaning(a)
local prior=State.surface(own).units
Dust.clearFootprint(modules.PlanetSurfaceUtilities.frame(vec(600,0,0),Vector3.xAxis),3,3)
assert(a:GetAttribute('CleanScore')==score and State.surface(Economy.cleaning(a)).units==prior)
local beforeExempt=State.surface(Economy.cleaning(b)).units
Dust.clearFootprint(modules.PlanetSurfaceUtilities.frame(vec(-600,0,0),-Vector3.xAxis),3,3,b)
local protected=State.surface(Economy.cleaning(b))
assert(protected.units>beforeExempt and protected.exempt==protected.units and b:GetAttribute('CleanScore')==0)
assert(State.read(Economy.cleaning(b)))
print('PASS: actual vacuum inventory-credit confirmation -> score/masks, actual robot-cargo confirmation, 1:1 selling adds no score, temporary/debug/construction exclusions and weighted world/region counters')

-- Concurrent saving retains new masks/attribution rather than replacing newer RAM state.
local update=store.UpdateAsync
function store:UpdateAsync(key,transform) task.wait(.2);return update(self,key,transform) end
local saved
task.spawn(function() saved=Economy.changeEquipment(a,'MK1',true) end);advance(.05)
local _,other=modules.DustSurface.sample(vec(.19,1,.09).Unit)
local cells=Dust.cleanAt(other,3,2,nil,{player=a,kind='Manual'})
Inventory.collect(a,#cells);Dust.confirm(a,cells,'Manual')
advance(.3);store.UpdateAsync=update
assert(saved and a:GetAttribute('CleanScore')==score+#cells)
task.spawn(Economy.save,a);advance(.1)
assert(store.records.player_1.cleaning.manual+store.records.player_1.cleaning.automated==score+#cells)
local savedMasks=Economy.cleaning(a)
local snapshot=store.records.player_1
Players.PlayerRemoving:Fire(a);a.Parent=nil;advance(.1)
snapshot=store.records.player_1
-- Simulate a fresh world's dust masks, then reload the same profile through real services.
-- Reset is TEST-ONLY. Production never clears the authoritative state on UI close.
Dust.state=modules.DustState.new()
Stats.world={removed=0,regions={0,0,0,0,0},heat={}}
local returning,returnRoot=newPlayer(1,0);store.records.player_1=snapshot
Players.LocalPlayer=returning;Players.PlayerAdded:Fire(returning);advance(.5)
assert(returning:GetAttribute('CleaningReady') and returning:GetAttribute('CleanScore')==score+#cells)
local restored=0
State.eachCoverage(State.surface(savedMasks),function(face,x,y,mask)
 local expected=mask or modules.DustGrid.All
 assert(Dust.state:mask(face,x,y)==expected)
 restored+=modules.DustGrid.pop(expected)/16
end)
assert(restored==score+#cells and Stats.world.removed==restored)
assert(not Dust.confirm(returning,lastCells,'Manual'))
local request=Replicated.DustfallDust.MapSnapshot
assert(request.OnServerInvoke(returning,'Map',9999)==nil)
assert(request.OnServerInvoke(returning,'Map').World==restored)
assert(request.OnServerInvoke(returning,'Map')==nil)
print('PASS: collection during an in-flight save survives, clean logout/rejoin restores actual cleaned cells, no repeat score and summary RPC validates/rate limits requests')

local Coordinates=modules.SurfaceCoordinates
for _,up in {Vector3.yAxis,-Vector3.yAxis,Vector3.xAxis,Vector3.zAxis,vec(1,2,3).Unit} do
 local forward=modules.PlanetSurfaceUtilities.forward(Vector3.zAxis,up)
 local right=forward:Cross(up)
 local origin=modules.PlanetConfig.Center+up*600
 local near=modules.PlanetConfig.Center+(up*math.cos(.1)+forward*math.sin(.1))*600
 local bearing=Coordinates.bearing(origin,near,forward)
 assert(math.abs(bearing.distance-60)<1e-7 and math.abs(bearing.x)<1e-7 and bearing.y<-.999)
 local side=modules.PlanetConfig.Center+(up*math.cos(.1)+right*math.sin(.1))*600
 assert(Coordinates.bearing(origin,side,forward).x>.999)
 local opposite=Coordinates.bearing(origin,modules.PlanetConfig.Center-up*600,forward)
 assert(opposite.ambiguous and math.abs(opposite.distance-math.pi*600)<1e-7 and opposite.distance>modules.MapConfig.RadarRange)
end
local camera=CFrame.lookAt(vec(0,0,30),Vector3.zero,Vector3.yAxis)
local picked=Coordinates.pick(camera,100,100,200,200,35,10)
assert(picked and picked.Z>.999)
local projected=Coordinates.project(camera,vec(0,0,10),200,200,35)
assert(math.abs(projected.X-100)<1e-8 and math.abs(projected.Y-100)<1e-8)
print('PASS: top/equator/underside/arbitrary tangent bearings, arc distances, antipodal safeguards, globe ray picking and camera projection')
''')
# Real UI controllers use explicit GUI sizing, input, camera and mesh boundaries.
parts.append(r'''
local nativeTypeof=typeof
local function typeof(value) return if getmetatable(value)==mt then 'Vector3' else nativeTypeof(value) end
Enum.UserInputType=setmetatable({},{__index=function(_,key) return key end})
services.UserInputService.InputChanged=signal()
services.UserInputService.InputEnded=signal()
local makeInstance=Instance.new
Instance.new=function(class)
 local object=makeInstance(class)
 object.InputBegan=signal();object.InputChanged=signal();object.InputEnded=signal()
 object.AbsoluteSize=vec(360,246,0);object.AbsolutePosition=vec(20,20,0)
 return object
end
function methods:InvokeServer(...) return self.OnServerInvoke(Players.LocalPlayer,...) end
local UDim={new=function(...) return {...} end}
local Theme={Colors={Deep=color(38,60,82),White=color(243,250,255),Cyan=color(131,241,230),Secondary=color(173,197,212),Coins=color(255,213,138)}}
local Glass={panel=function(parent,name,size,position)
 local p=Instance.new('Frame');p.Name=name;p.Size=size;p.Position=position;p.Parent=parent;return p
end,text=function(parent,name,text,size,position)
 local p=Instance.new('TextLabel');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new('TextButton');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent
 return p,function(value) p:SetAttribute('SelectedStyle',value) end
end}
modules.GlassComponents,modules.LiquidGlassTheme=Glass,Theme
move(returning,returnRoot,Vector3.yAxis)
local camera=Instance.new('Camera');camera.CFrame=CFrame.lookAt(returnRoot.Position+vec(0,20,35),returnRoot.Position,Vector3.yAxis)
workspace.CurrentCamera=camera
local base=Instance.new('Model');base.Name='Base_1';base:SetAttribute('OwnerUserId',1);base.Parent=bases
local shop=Instance.new('Part');shop.Name='ShopControl';shop.CFrame=CFrame.new(vec(20,600,0));shop.Parent=base
local hud={connections={},gui=Instance.new('ScreenGui'),root=Instance.new('Frame'),menu=Instance.new('Frame'),cleanScoreValue=Instance.new('TextLabel'),selected='Map',layout={radar={20,550,150,150}}}
hud.gui.Parent=workspace;hud.root.Parent=hud.gui;hud.menu.Parent=hud.root;hud.menu.Visible=true
local body=Instance.new('Frame');body.Parent=hud.menu
function hud:open(name)
 if self.selected==name and self.menu.Visible then self:close();return end
 self.selected=name;self.menu.Visible=true
 self.map:clear();self.map:render(body)
end
function hud:close() self.map:clear();self.selected=nil;self.menu.Visible=false end
function hud:refresh() self.guidance=self.map and self.map:guidance() end
function hud:notifyBase(text) self.notice=text end
function hud:notifySale(text) self.reward=text end
''')
for name in ['WaypointController','GlobeViewController','RadarController','MoonMapController']:
    module('moon/client',name)
parts.append(r'''
hud.map=modules.MoonMapController.new(hud)
hud.map:render(body);advance(1.5);hud.map:tick()
assert(hud.map.snapshot and hud.cleanScoreValue.Text==tostring(returning:GetAttribute('CleanScore')))
assert(hud.map.globe and #hud.map.globe.meshes==5 and #hud.map.markers==1)
assert(hud.map.markers[1].Kind=='Shop' and hud.map.globe.markers.Player)
assert(not hud.map.globe.markers.Waypoint)
local globe=hud.map.globe
local beforeYaw=globe.yaw
local drag={UserInputType=Enum.UserInputType.MouseButton1,Position=vec(200,140,0)}
globe.view.InputBegan:Fire(drag)
services.UserInputService.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Position=vec(230,155,0)})
services.UserInputService.InputEnded:Fire(drag)
assert(globe.yaw~=beforeYaw and not globe.drag)
local touch={UserInputType=Enum.UserInputType.Touch,Position=vec(200,140,0)}
globe.view.InputBegan:Fire(touch)
touch.Position=vec(180,160,0);services.UserInputService.InputChanged:Fire(touch)
services.UserInputService.InputEnded:Fire(touch);assert(not globe.drag)
globe:zoom(1000);assert(globe.distance==60);globe:zoom(-1000);assert(globe.distance==23)
local position=returnRoot.Position
hud.map.content:FindFirstChild('SetWaypoint',true).Activated:Fire()
assert(hud.map.waypoint.active and hud.map.globe.markers.Waypoint)
assert(hud.guidance and hud.guidance:find('STUDS',1,true) and (returnRoot.Position-position).Magnitude==0)
local collector=Instance.new('Part');collector.Name='CollectorControl';collector.CFrame=CFrame.new(vec(25,600,0));collector.Parent=base
advance(1.3);hud.map:tick()
assert(#hud.map.markers==2 and hud.map.destinationHost:FindFirstChild('DestinationBase_1Collector'))
collector:Destroy();advance(1.3);hud.map:tick()
assert(#hud.map.markers==1 and not hud.map.destinationHost:FindFirstChild('DestinationBase_1Collector'))
hud.map.tab='STATISTICS';hud.map:contents()
assert(hud.map.stats.Text:find('CLEAN SCORE',1,true) and hud.map.stats.Text:find('HISTORICAL',1,true)==nil)
hud.map.tab='RADAR';hud.map:contents();hud.map:tick()
assert(hud.map.radar.panel.Visible and hud.map.radar.dots['Base_1Shop'])
assert(hud.map.radar.dots.Waypoint)
-- Opposite hemisphere stations are not shown as nearby radar targets.
shop.CFrame=CFrame.new(vec(0,-600,0));advance(1.3);hud.map:tick()
assert(not hud.map.radar.dots['Base_1Shop'])
shop.CFrame=CFrame.new(vec(20,600,0))
hud.map.content:FindFirstChild('ClearWaypoint',true).Activated:Fire()
assert(not hud.map.waypoint.active and not hud.guidance)
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.M},false)
assert(not hud.selected and not hud.map.globe)
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.M},false);advance(.1)
assert(hud.selected=='Map')
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape},true)
assert(not hud.selected)
-- Force unavailable mesh APIs: a bounded native globe still opens and cleans up.
services.AssetService.FailAfterParts=0
hud.map.tab='GLOBE';hud:open('Map');advance(.2)
local fallback=hud.map.globe
local count=0
for _,list in fallback.parts do count+=#list end
assert(#fallback.meshes==0 and count>0 and count<=864)
local currentWorld=Dust.state.version
hud:close();advance(.05)
assert(Dust.state.version==currentWorld and not hud.map.globe,'Closing map changed actual dust')
local balance=returning:GetAttribute('Coins')
Replicated.DustfallDust.CleaningMilestone:FireClient(returning,1,25,100)
assert(hud.notice:find('25%%') and hud.reward=='+100 COINS · RESTORATION')
assert(returning:GetAttribute('Coins')==balance,'Client notification awarded currency')
hud.gui:Destroy();advance(5)
print('PASS: actual map/score/region/statistics/radar UI, drag/zoom/M/Escape, real landmark add/remove, live marker projection, waypoint/clear/no teleport, antipodal radar exclusion, bounded native fallback and teardown')
-- Automatic server milestone payout through real profile load/restoration and retry.
local achiever=newPlayer(90,0)
store.records.player_90.cleaning=quarterState
Players.PlayerAdded:Fire(achiever);advance(.6)
assert(achiever:GetAttribute('CleaningReady'))
local updateAgain=store.UpdateAsync
local drops=3
function store:UpdateAsync(key,transform)
 local value=updateAgain(self,key,transform)
 if key=='player_90' and value and value.Coins==100 and drops>0 then drops-=1;error('Injected committed milestone response loss') end
 return value
end
Stats.step();advance(2)
assert(store.records.player_90.Coins==100 and achiever:GetAttribute('Coins')==0)
Stats.step();advance(.2);store.UpdateAsync=updateAgain
assert(achiever:GetAttribute('Coins')==100 and State.surface(Economy.cleaning(achiever)).paid['1_25'])
local notices=#Replicated.DustfallDust.CleaningMilestone.messages
for i=1,20 do Stats.step();advance(.1) end
assert(achiever:GetAttribute('Coins')==100 and #Replicated.DustfallDust.CleaningMilestone.messages==notices)
Players.PlayerRemoving:Fire(achiever);achiever.Parent=nil;advance(.1)
local achievementSave=store.records.player_90
local joined=newPlayer(90,0);store.records.player_90=achievementSave
Players.PlayerAdded:Fire(joined);advance(.6);Stats.step();advance(.1)
assert(joined:GetAttribute('Coins')==100 and #Replicated.DustfallDust.CleaningMilestone.messages==notices)
-- Stored counters with an incorrect geographic allocation cannot trigger rewards.
local invalid=newPlayer(91,0)
local bad=State.read(quarterState)
State.surface(bad).regions[1]-=1;State.surface(bad).regions[2]+=1
store.records.player_91.cleaning=bad
Players.PlayerAdded:Fire(invalid);advance(.6);Stats.step();advance(.1)
assert(invalid:GetAttribute('CleaningReady')==false and invalid:GetAttribute('CleaningRestoreFailed')==true and invalid:GetAttribute('Coins')==0)
local _,invalidPoint=modules.DustSurface.sample(vec(-.2,1,-.1).Unit)
assert(#Dust.cleanAt(invalidPoint,3,1,nil,{player=invalid,kind='Manual'})==0)
print('PASS: actual automatic milestone service persists payout/flags once despite three lost responses, does not re-notify/reward on rejoin, and fails closed on inconsistent saved geographic counts')
-- Isolated shared-world audit fixture. Only this test resets the global world.
-- It deliberately documents the current union behavior, not private Moon isolation.
Dust.state=modules.DustState.new()
Stats.world={removed=0,regions={0,0,0,0,0},heat={}}
local ownerA=newPlayer(701,41)
local ownerB=newPlayer(702,52)
local maskA=State.mark(State.read(nil),{{1,70,70}},'Manual')
local maskB=State.mark(State.read(nil),{{1,70,70},{1,71,70}},'Manual')
store.records.player_701.cleaning=maskA
store.records.player_702.cleaning=maskB
local resetCount=0
local restoredReplica
Replicated.DustfallDust.DustRestored.OnClientEvent:Connect(function(data)
 resetCount+=1;restoredReplica=modules.DustState.fromSnapshot(data)
end)
Players.PlayerAdded:Fire(ownerA);advance(.5)
assert(ownerA:GetAttribute('CleaningReady') and Dust.state:removed(1,70,70) and Stats.world.removed==1)
assert(not Dust.state:removed(1,71,70))
local savedA=services.HttpService:JSONEncode(Economy.cleaning(ownerA))
Players.PlayerAdded:Fire(ownerB);advance(.5)
assert(ownerB:GetAttribute('CleaningReady') and resetCount==2)
assert(Dust.state:removed(1,70,70) and Dust.state:removed(1,71,70) and Stats.world.removed==2)
assert(restoredReplica:removed(1,70,70) and restoredReplica:removed(1,71,70))
assert(services.HttpService:JSONEncode(Economy.cleaning(ownerA))==savedA,'Joining B overwrote A profile')
assert(State.surface(Economy.cleaning(ownerA)).units==1 and State.surface(Economy.cleaning(ownerB)).units==2)
local summaryA,summaryB=Stats.summary(ownerA,true),Stats.summary(ownerB,true)
assert(summaryA.World==summaryB.World and summaryA.World==2)
local personalA,personalB=0,0
for i=1,5 do personalA+=summaryA.Personal[i];personalB+=summaryB.Personal[i] end
assert(personalA==1 and personalB==2,'Shared holes must not become personal credit')
local _,pointA=modules.DustSurface.sample(modules.DustGrid.direction(1,70.5,70.5))
assert(#Dust.cleanAt(pointA,.01,1,nil,{player=ownerB,kind='Manual'})==0)
assert(ownerB:GetAttribute('CleanScore')==2 and ownerB:GetAttribute('Dust')==0)
-- Two valid actors compete for one previously untouched physical cell.
local _,freshPoint=modules.DustSurface.sample(modules.DustGrid.direction(1,75.5,70.5))
local won=Dust.cleanAt(freshPoint,.01,1,nil,{player=ownerA,kind='Manual'})
local lost=Dust.cleanAt(freshPoint,.01,1,nil,{player=ownerB,kind='Manual'})
assert(#won==1 and #lost==0)
Inventory.collect(ownerA,1);assert(Dust.confirm(ownerB,won,'Manual')==false)
assert(Dust.confirm(ownerA,won,'Manual') and not Dust.confirm(ownerA,won,'Manual'))
assert(ownerA:GetAttribute('Dust')==1 and ownerA:GetAttribute('CleanScore')==2)
assert(ownerB:GetAttribute('Dust')==0 and ownerB:GetAttribute('CleanScore')==2)
local savedB=services.HttpService:JSONEncode(Economy.cleaning(ownerB))
task.spawn(Economy.save,ownerA);task.spawn(Economy.save,ownerB);advance(.1)
assert(State.surface(store.records.player_701.cleaning).units==2)
assert(State.surface(store.records.player_702.cleaning).units==2)
Players.PlayerRemoving:Fire(ownerA);ownerA.Parent=nil;advance(.2)
assert(Dust.state:removed(1,75,70),'Departure redusted another player’s visible world')
assert(services.HttpService:JSONEncode(Economy.cleaning(ownerB))==savedB)
assert(ownerB:GetAttribute('Coins')==52 and next(State.surface(Economy.cleaning(ownerB)).paid)==nil)
print('PASS: shared-Moon audit reproduces cross-player visible union/blocked recleaning; second join and departure preserve other profiles, overlap counts once, replicas agree, only winning cleaner receives dust/score, no free milestones/Coins')
print('NOT TESTED: native Roblox physics/rendering/input, live persistence, streaming, actual glass/viewport/radar appearance or multiplayer performance')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-exploration-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    result=subprocess.run([str(args.luau_dir/'luau'),str(harness)])
    if result.returncode:Path('/tmp/dustfall-exploration-failed.luau').write_text(harness.read_text())
    result.check_returncode()
