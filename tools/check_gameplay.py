"""Trace production server/client scripts across an explicit engine boundary double.

This is headless integration testing. No native input, rendering or physics is run.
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
    source=(root/f'src/{folder}/{name}.luau').read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
def entry(folder,name):
    source=(root/f'src/{folder}/{name}.luau').read_text()
    parts.append(f'do local function runEntry()\n{source}\nend\nrunEntry()\nend')
module('vacuum/shared','ProgressionUnlocks')
module('vacuum/shared','LevelConfig')
module('base/shared','RobotDefinitions')
module('base/shared','RobotState')
for name in ('PlanetConfig','PlanetSurfaceUtilities','PlanetRegionGenerator','CraterGenerator','PlanetHeight'):
    module('moon/shared',name)
for name in ('BaseConfig','BaseRules','BaseRecipes','BaseExpansionRecipes'):
    module('base/shared',name)
for name in ('DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','DustState','DustPlanner','DustSurface'):
    module('dust/shared',name)
for name in ('CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','MissionTerminalRecipe','EquipmentShopModel','VacuumShopRecipe','VacuumConfig','CollectionBudget','EconomyConfig'):
    module('vacuum/shared',name)
for path in sorted((root/'src/vacuum/shared').glob('MK*Geometry_*.luau')):
    module('vacuum/shared',path.stem)
for tier in range(1,6):
    module('vacuum/shared',f'MK{tier}Geometry')
module('dust/server','DustService')
module('dust/client','DustVisualIndex')
module('dust/client','DustContour')
module('dust/client','DustBackend')
module('dust/client','DustRenderer')
for name in ('VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','MissionService','ProgressionService'):
    module('vacuum/server',name)
module('vacuum/client','VacuumVisuals')
module('moon/client','HUDModel')
module('moon/client','SellButtonController')
parts.append('local nativeTypeof=typeof; local function typeof(value) return if getmetatable(value)==mt then "Vector3" else nativeTypeof(value) end')
for name in ('PlanetGravityController','PlanetSpawnService','PlanetMovementController'):
    module('moon/server',name)
for name in ('BasePlacementUtils','BaseModelFactory','ConstructionAnimationController','PurchasePadController'):
    module('base/server',name)
module('vacuum/server','VacuumShopTerminal')
module('vacuum/server','MissionTerminal')
module('base/shared','RobotRecipes')
module('base/server','StudioMeshImport')
module('events/shared','EventDefinitions')
for name in ('RobotGarage','RobotNavigation','RobotMachine','RobotService','BaseExpansionService','BaseConstructionService'):module('base/server',name)
base_client=(root/'src/base/client/Base.client.luau').read_text()
parts.append(f'local function startBaseClient()\n{base_client}\nend')
parts.append(r'''
local a,rootA,healthA=newPlayer(1,0)
local b,rootB,healthB=newPlayer(2,50)
Players.LocalPlayer=a
move(a,rootA,Vector3.yAxis); move(b,rootB,Vector3.yAxis)
-- Supply a fixture URI only to exercise existing Sound Play/Stop hooks.
-- Production config is untouched; this does not test licensed audio playback.
modules.VacuumConfig.SuctionSoundId="test-fixture://suction"
''')
entry('dust/server','DustLayer.server')
entry('vacuum/server','Vacuum.server')
module('dust/shared','SurfaceCoordinates')
module('dust/shared','MapLandmarks')
module('dust/server','CleaningStatisticsService')
entry('dust/server','Exploration.server')
entry('vacuum/client','Vacuum.client')
parts.append(r'''
advance(.01)
local tool=a.Backpack:FindFirstChild(modules.VacuumConfig.Name)
local toolB=b.Backpack:FindFirstChild(modules.VacuumConfig.Name)
assert(tool and toolB and a:GetAttribute("Dust")==0 and a:GetAttribute("DustCapacity")==30)
assert(a:GetAttribute("Coins")==0 and b:GetAttribute("Coins")==50)
equip(a,tool); equip(b,toolB)
frames(.25)
local Shared=Replicated.DustfallDust
local Renderer=modules.DustRenderer
local State=modules.DustState
local first=Renderer.new(State.fromSnapshot(Shared.DustSnapshot.OnServerInvoke(a)))
local second=Renderer.new(State.fromSnapshot(Shared.DustSnapshot.OnServerInvoke(b)))
local countA,countB=0,0
Shared.DustChanges.OnClientEvent:Connect(function(version,cells)
 local ok=Renderer.changes(first,version,cells); assert(ok)
 ok=Renderer.changes(second,version,cells); assert(ok)
 countA+=#cells; countB+=#cells
end)
local function build(renderer)
 local finished=false
 task.spawn(function() assert(Renderer.face(renderer,3,rootA.Position)); finished=true end)
 advance(.5); assert(finished)
end
build(first); build(second)
local serverDust=modules.DustService
local stopBrokenObserver=serverDust.subscribe(function() error("Injected observer failure") end)
local before=serverDust.state.version
tool.Activated:Fire()
local finished=0
local sawBrushHint=false
frames(2.5,function(i)
 -- Move through new dust instead of repeatedly aiming at an exhausted cell.
 sawBrushHint=sawBrushHint or tool:GetAttribute("BrushBudgetLimited")==true
 move(a,rootA,vec((i%120)*.002,1,0).Unit)
end)
finished=a:GetAttribute("Dust")
stopBrokenObserver()
assert(finished>=10 and finished<=13,"Configured 5/s collection lost progress across frame ticks: "..finished)
assert(serverDust.state.version-before==finished and countA==finished and countB==finished)
assert(first.state.version==serverDust.state.version and second.state.version==serverDust.state.version)
for id,chunk in serverDust.state.chunks do
 assert(buffer.tostring(first.state.chunks[id])==buffer.tostring(chunk))
 assert(buffer.tostring(second.state.chunks[id])==buffer.tostring(chunk))
end
for id,chunk in serverDust.state.partial do
 assert(modules.DustGrid.packPartial(first.state.partial[id])==modules.DustGrid.packPartial(chunk))
 assert(modules.DustGrid.packPartial(second.state.partial[id])==modules.DustGrid.packPartial(chunk))
end
assert(first.state.coverage==serverDust.state.coverage and second.state.coverage==serverDust.state.coverage)
assert(next(first.dirty)==nil,"Fine-cell collection should not rebuild a whole face")
assert(sawBrushHint,"Fast budget-limited cleaning should explain why the cut may narrow")
tool.Deactivated:Fire()
assert(tool:GetAttribute("BrushBudgetLimited")~=true)
before=serverDust.state.version; frames(.5)
assert(serverDust.state.version==before)
local sound=tool.Handle.VacuumNozzle:FindFirstChildOfClass("Sound")
assert(sound and not sound.IsPlaying)
local beforeA,beforeB=a:GetAttribute("Dust"),b:GetAttribute("Dust")
local xpA,xpB=a:GetAttribute("TotalXP"),b:GetAttribute("TotalXP")
before=serverDust.state.version
move(a,rootA,vec(.6,1,0).Unit); move(b,rootB,vec(.6,1,0).Unit)
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(b,"true")
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(b,true,a)
frames(.3)
assert(toolB:GetAttribute("SuctionActive")~=true and b:GetAttribute("Dust")==beforeB and serverDust.state.version==before,
 "Malformed vacuum requests started suction")
tool.Activated:Fire()
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(b,true)
frames(.3)
tool.Deactivated:Fire(); Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(b,false)
assert(serverDust.state.version-before==(a:GetAttribute("Dust")-beforeA)+(b:GetAttribute("Dust")-beforeB))
assert(serverDust.state.version-before==(a:GetAttribute("TotalXP")-xpA)+(b:GetAttribute("TotalXP")-xpB),"Shared dust awarded duplicate XP")
tool.Activated:Fire(); frames(.3)
obstruction=Instance.new("Part")
before=serverDust.state.version; frames(.5,function(i) move(a,rootA,vec(.3+i*.002,1,0).Unit) end)
assert(serverDust.state.version==before,"Vacuum collected through base collision")
obstruction=nil
print("PASS: actual vacuum input/server scripts -> nozzle/rate/occlusion validation -> dust ledger -> two client renderer states -> authoritative inventory")
local meshCount=#meshObjects
local liveBefore={}
for i,mesh in meshObjects do if not mesh.destroyed then liveBefore[i]=true end end
local extra=table.clone(modules.MK1Geometry.parts[1]); extra.name="AuditOnlyUnusedSource"
table.insert(modules.MK1Geometry.parts,extra)
local temporaryTool=modules.VacuumModel.create()
services.AssetService.FailAfterParts=#modules.MK1Geometry.parts-1
local failedVisual
task.spawn(function() failedVisual=modules.VacuumVisuals.create(temporaryTool) end)
advance(.1)
assert(failedVisual and failedVisual.fallback)
assert(#meshObjects==meshCount+1 and meshObjects[#meshObjects].destroyed)
for i in liveBefore do assert(not meshObjects[i].destroyed,"A failed build invalidated another active mesh") end
modules.VacuumVisuals.destroy(failedVisual); temporaryTool:Destroy()
table.remove(modules.MK1Geometry.parts)
print("PASS: actual partial mesh-allocation failure releases its orphaned source and keeps other tools' referenced sources alive")
tool.Deactivated:Fire()
for _,axis in {Vector3.yAxis,Vector3.xAxis,-Vector3.yAxis} do
 for _,scale in {.5,1,1.5} do
  rootA.Size=vec(2,2*scale,1); healthA.HipHeight=2*scale
  local offset=modules.PlanetSurfaceUtilities.characterOffset(a.Character,rootA,healthA)
  rootA.CFrame=modules.PlanetSurfaceUtilities.frame(axis*(600+offset),axis)
  a.Character.RightHand.CFrame=rootA.CFrame*CFrame.new(1,0,0)
  local state={}
  modules.VacuumModel.pose(a.Character,tool,rootA,state)
  local nozzle=tool.Handle.VacuumNozzle
  local ray=RaycastParams.new(); ray.FilterDescendantsInstances={terrain}
  local direction=(nozzle.WorldCFrame.LookVector*1.1-axis*2).Unit
  local hit=workspace:Raycast(nozzle.WorldPosition,direction*2.5,ray)
  assert(hit,"Scaled avatar's real nozzle cannot reach ground")
  assert((nozzle.WorldPosition-rootA.Position).Magnitude<=modules.VacuumConfig.MaxNozzleDistance)
  modules.VacuumModel.releasePose(state)
 end
end
rootA.Size=vec(2,2,1); healthA.HipHeight=2; move(a,rootA,Vector3.yAxis)
print("PASS: actual grip/nozzle pose reaches terrain for 0.5x/1x/1.5x rigs on top, side and underside using the same ground-offset calculation")

-- Use the actual station constructor and actual prompt callback, not a copied sell function.
local service=modules.BaseConstructionService
local notices=Instance.new("RemoteEvent"); notices.Name="BaseNotice"; notices.Parent=Replicated.DustfallBase
service.start(bases,notices)
service.add(a); advance(.01)
local plot=service.plots[a]
assert(plot and plot.pad and plot.definition.Id=="Floor")
local scripts=Instance.new("Folder"); scripts.Name="PlayerScripts"; scripts.Parent=a
local moon=Instance.new("Folder"); moon.Name="MoonRuntime"; moon.Parent=scripts
moon.properties.LiquidGlassHUD="LiquidGlassHUD"
modules.LiquidGlassHUD={get=function() return {notifyBase=function() end} end}
startBaseClient(); frames(.26)
local disc=plot.pad:FindFirstChild("Green_3",true)
assert(disc.Color==modules.BaseConfig.Colors.Green)
local definition=plot.definition
definition.Price=5
a:SetAttribute("Coins",4)
assert(disc.Color==modules.BaseConfig.Colors.Red)
a:SetAttribute("Coins",5)
assert(disc.Color==modules.BaseConfig.Colors.Green)
definition.Price=0; a:SetAttribute("Coins",0)
print("PASS: actual pad client updates owner affordability color immediately on Coins signals without reopening UI")
-- Validated entry is exercised separately; here buy starts from an owned plot.
for index=1,4 do
 assert(plot.definition.Price==0)
 service.buy(plot)
 service.buy(plot)
 advance(2.1)
end
assert(plot.purchased.DustCollectorBuilt and plot.pad~=nil and plot.definition.Id=="Garage")
assert(plot.expansion and plot.expansion.pad and plot.expansion.definition.Id=="Solar")
local prompt=plot.model:FindFirstChild("SellDust",true)
assert(prompt and prompt.KeyboardKeyCode==Enum.KeyCode.E and prompt.HoldDuration==0 and prompt.Enabled)
rootA.CFrame=prompt.Parent.CFrame*CFrame.new(0,0,-3)
tool.Deactivated:Fire()
local dust=a:GetAttribute("Dust")
local coins=a:GetAttribute("Coins")
assert(dust>0)
local near= rootA.CFrame
rootA.CFrame=near*CFrame.new(0,0,-20)
prompt.Triggered:Fire(a); advance(.01)
assert(a:GetAttribute("Dust")==dust and a:GetAttribute("Coins")==coins)
rootA.CFrame=near
prompt.Triggered:Fire(b); advance(0)
assert(a:GetAttribute("Dust")==dust and b:GetAttribute("Coins")==50)
prompt.Triggered:Fire(a)
prompt.Triggered:Fire(a)
Replicated.DustfallVacuum.SellDust.OnServerEvent:Fire(a)
advance(.01)
assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==coins+dust)
assert(store.records.player_1.Coins==coins+dust)
frames(.7)
local modelParts=tool:GetDescendants()
for _,part in modelParts do if part:IsA("MeshPart") and part.Name=="DustFill" then assert(part.Transparency==1) end end
local hud=modules.HUDModel.values(a:GetAttributes(),tool.Name,nil,1)
assert(hud.storage=="0 / 30" and hud.coins==tostring(coins+dust) and not hud.canSell)
prompt.Triggered:Fire(a); advance(.01)
assert(a:GetAttribute("Coins")==coins+dust)
print("PASS: actual constructor creates E prompt; owner/range checks feed the same production SellService as UI; exactly one durable payout, empty chamber and real HUD projection")

local assets=Instance.new("Folder"); assets.Name="DustfallAssets"; assets.Parent=services.ServerStorage
local template=Instance.new("Model"); template.Name="VacuumMK1"; template.Parent=assets
for _,record in modules.MK1Geometry.parts do
 local part=Instance.new("MeshPart"); part.Name=record.name
 part.Size=vec(table.unpack(record.size)); part.Parent=template
end
local previews=Instance.new("Folder")
previews.Name="ImportedPreviews"; previews.Parent=Replicated.DustfallVacuum
template:Clone().Parent=previews
local preview=modules.VacuumVisuals.preview("MK1",workspace)
assert(preview.folder and preview.folder:IsA("Model") and not preview.fallback and not preview.leases)
assert(preview.folder.DustFill.Transparency==1)
modules.VacuumVisuals.update(preview,1,.5,true)
assert(math.abs(preview.folder.DustFill.Size.Y-template.DustFill.Size.Y*.5)<.001)
modules.VacuumVisuals.destroy(preview)
assert(previews.VacuumMK1.DustFill.Size.Y==template.DustFill.Size.Y)
print("PASS: Viewport preview clones installed visual and animates its fill independently")
local imported=modules.VacuumModel.create()
assert(imported:GetAttribute("ImportedVacuumVisual"))
local sourceHeight=imported.DustFill.Size.Y
for cycle=1,5 do
 local visual=modules.VacuumVisuals.create(imported)
 modules.VacuumVisuals.update(visual,1,.5,false)
 assert(math.abs(imported.DustFill.Size.Y-sourceHeight*.5)<1e-7,"Re-equip compounded imported chamber scale")
 modules.VacuumVisuals.destroy(visual)
end
imported:Destroy()
print("PASS: imported tool chamber remains half-full after repeated visual recreation; its original size comes from mesh metadata")

-- The glTF importer may wrap single primitives under named *_Node models.
local missionRecipe=modules.MissionTerminalRecipe
local selectedRoot=Instance.new("Model")
for name in missionRecipe.bounds do
 local wrapper=Instance.new("Model"); wrapper.Name=name.."_Node"; wrapper.Parent=selectedRoot
 local primitive=Instance.new("MeshPart"); primitive.Name="Primitive"; primitive.Parent=wrapper
end
services.Selection={Get=function() return {selectedRoot} end}
services.RunService.IsRunning=function() return false end
local importer=modules.StudioMeshImport
local duplicate=selectedRoot:GetChildren()[1]:Clone(); duplicate.Parent=selectedRoot
assert(not pcall(importer.components,missionRecipe))
duplicate:Destroy()
importer.components(missionRecipe)
local assetFolder=services.ServerStorage.DustfallBaseAssets
local model=assetFolder.MissionTerminal
for name,bounds in missionRecipe.bounds do
 local mesh=model:FindFirstChild(name)
 assert(mesh and mesh:IsA("MeshPart") and not mesh.CanCollide and not mesh.CanQuery)
 assert((mesh.CFrame.Position-vec(table.unpack(bounds.center))).Magnitude<1e-6)
end
assert(not pcall(importer.components,missionRecipe) and assetFolder.MissionTerminal==model)
local built=modules.BaseModelFactory.component(workspace,"MissionTerminal",plot.frame,0,missionRecipe)
assert(not built:GetAttribute("NativeGeometryFallback") and built:FindFirstChildWhichIsA("MeshPart",true))
built:Destroy()
print("PASS: nested GLB selection, duplicate rejection, imported placements and live factory lookup on doubles")

-- Real silo proxy and empty fill must follow the local vertical even on a tilted plot.
local tilted=plot.frame*CFrame.Angles(1,0,.7)
local silo=modules.BaseModelFactory.stage(bases,{Id="DustSilo",Model="DustStorageSilo"},tilted)
local proxy=silo.SiloTankCollision
assert(proxy.Size.X>proxy.Size.Y and proxy.CFrame.RightVector:Dot(tilted.UpVector)>.999)
local empty=Instance.new("Folder")
local displayPlot={model=silo,owner=empty}
modules.BaseExpansionService.attach(displayPlot,{Id="DustSilo"},tilted)
local fill=silo.Silo_LiveInventoryFill
assert(fill.Transparency==1 and (fill.Position-tilted.Position).Magnitude<4)
empty:SetAttribute("DustCapacity",1000)
empty:SetAttribute("Dust",1)
services.RunService.Heartbeat:Fire(.8)
assert(fill.Transparency<1 and silo:GetAttribute("SiloFillHeight")==.001)
displayPlot.siloUpdater:Disconnect()
silo:Destroy()
local solar=Instance.new("Model")
solar.Parent=bases
local plate,grid=Instance.new("MeshPart"),Instance.new("MeshPart")
plate.Name,plate.Parent,plate.CFrame="SolarPanel_Left",solar,tilted*CFrame.new(-9,6.35,0)
grid.Name,grid.Parent,grid.CFrame="Solar_CellGrid",solar,tilted*CFrame.new(0,6.71,0)
local rest,gridRest=plate.Position,grid.Position
local hinge=(tilted*CFrame.new(-3.8,4.8,0)).Position
task.spawn(modules.ConstructionAnimationController.play,solar,tilted,"SolarDeploy")
advance(.01)
assert((plate.Position-rest).Magnitude>1 and math.abs((plate.Position-hinge).Magnitude-(rest-hinge).Magnitude)<.001)
advance(1.3)
assert(grid.Transparency==1 and (grid.Position-gridRest).Magnitude<.001)
advance(1)
assert(grid.Transparency==0 and (plate.Position-rest).Magnitude<.001)
solar:Destroy()
local temporary=modules.BaseModelFactory.stage(bases,modules.BaseConfig.Buildings[1],plot.frame)
task.spawn(modules.ConstructionAnimationController.play,temporary,plot.frame,"Rise")
advance(.01)
for _,part in temporary:GetDescendants() do if part:IsA("BasePart") then assert(not part.CanCollide and not part.CanQuery) end end
advance(2.1)
assert(temporary:FindFirstChild("FloorCollision").CanCollide and temporary.FloorCollision.CanQuery)
temporary:Destroy()
local tweenCount=notices.messages and #notices.messages or 0
service.remove(a); service.add(a); advance(.01)
plot=service.plots[a]
assert(plot.model:GetAttribute("DustCollectorBuilt") and plot.pad~=nil and plot.definition.Id=="Garage")
assert(#notices.messages==tweenCount,"Restoring must not replay purchase/assembly notifications")
assert(plot.expansion and plot.expansion.definition.Id=="Solar" and plot.expansion.pad)
local solarPrice=modules.BaseConfig.Buildings[5].Price
assert(solarPrice==500 and modules.BaseConfig.Buildings[5].MinLevel==5)
modules.EconomyService.collectXP(a,modules.LevelConfig.threshold(5)-a:GetAttribute("TotalXP"))
assert(modules.EconomyService.adminAction(a,"solar-pad-test-1","CoinsAdd",solarPrice))
local beforeSolar=a:GetAttribute("Coins")
service.buy(plot,plot.expansion);service.buy(plot,plot.expansion);advance(3.2)
assert(plot.purchased.SolarBuilt and a:GetAttribute("Coins")==beforeSolar-solarPrice)
assert(plot.definition.Id=="Garage" and plot.pad and plot.expansion.definition.Id=="DustSilo")
assert(store.records.player_1.base.purchased.SolarBuilt)
print("PASS: independent spherical expansion pad buys Solar once at Level 5 without hiding the Garage pad; Dust Silo becomes next expansion")

-- Eligible fixture isolates spherical gameplay from the new region gates.
modules.EconomyService.collectXP(a,modules.LevelConfig.threshold(35)-a:GetAttribute("TotalXP"))
-- Continue on a fresh side/underside patch with the same tool/inventory.
for _,axis in {Vector3.xAxis,-Vector3.yAxis,Vector3.zAxis} do
 move(a,rootA,axis)
 tool.Activated:Fire()
 local initial=a:GetAttribute("Dust")
 frames(.6,function(i)
  local tangent=modules.PlanetSurfaceUtilities.forward(Vector3.zAxis,axis)
  move(a,rootA,(axis+tangent*i*.001).Unit)
 end)
 assert(a:GetAttribute("Dust")>initial)
 tool.Deactivated:Fire()
end
move(a,rootA,-Vector3.zAxis)
tool.Activated:Fire()
local starting=a:GetAttribute("Dust")
before=serverDust.state.version
frames(5.5,function(i) move(a,rootA,vec(i*.002,0,-1).Unit) end)
assert(a:GetAttribute("Dust")==30 and serverDust.state.version-before==30-starting)
before=serverDust.state.version
frames(.7,function(i) move(a,rootA,vec(.9+i*.002,0,-1).Unit) end)
assert(serverDust.state.version==before and not tool:GetAttribute("SuctionActive"))
local hud={gui={Parent=true},sell={Activated=signal()},connections={}}
function hud:refresh()
 self.values=modules.HUDModel.values(a:GetAttributes(),tool.Name,nil,1)
 self.sellEnabled=self.sellConnected and self.values.canSell and not self.sellPending
end
function hud:notifySale(text) self.notification=text end
modules.SellButtonController.start(hud); advance(.01)
local balance=a:GetAttribute("Coins")
hud.sell.Activated:Fire(); advance(.01)
assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==balance+30 and hud.notification=="+30 COINS")
assert(hud.values.storage=="0 / 30" and hud.values.coins==tostring(balance+30))
tool.Deactivated:Fire()
print("PASS: full 30/30 stops real server collection; actual HUD sell-button controller shares the E backend; completed stages restore without repurchasing")
tool.Parent=a.Backpack
frames(.02)
assert(not tool.Handle.VacuumNozzle:FindFirstChildOfClass("Sound"))
assert(not tool:FindFirstChild("ActualMK1MeshVisuals"))
equip(a,tool); frames(.3)
move(a,rootA,vec(-.8,1,-.2).Unit)
tool.Activated:Fire(); frames(.25)
healthA.Health=0; frames(.02)
assert(not tool.Handle.VacuumNozzle:FindFirstChildOfClass("Sound"))
assert(not tool:GetAttribute("SuctionActive"))
print("PASS: resumed cleaning on side/bottom, standard unequip/re-equip, death and sound/effect cleanup in actual client/server scripts")
local retainedDust,retainedCoins=a:GetAttribute("Dust"),a:GetAttribute("Coins")
assert(retainedDust>0)
for cycle=1,2 do
 local previous=a.Character
 local character=Instance.new("Model"); character.Name="Character"; character.Parent=workspace
 local humanoid=Instance.new("Humanoid"); humanoid.Parent=character
 local root=Instance.new("Part"); root.Name="HumanoidRootPart"; root.Size=vec(2,2,1); root.Parent=character
 for _,name in {"RightHand","RightUpperArm"} do local arm=Instance.new("Part"); arm.Name=name; arm.Parent=character end
 a.Character=character; move(a,root,Vector3.yAxis)
 previous:Destroy(); a.CharacterAdded:Fire(character); advance(.01)
 local issued=0
 for _,child in a.Backpack:GetChildren() do if child:GetAttribute("DustfallVacuumMK1") then issued+=1 end end
 assert(issued==1 and a:GetAttribute("Dust")==retainedDust and a:GetAttribute("Coins")==retainedCoins)
end
print("PASS: actual spawn handlers replace old tools on two character resets while preserving the same inventory and Coins")
local movement=modules.PlanetMovementController
a.Character.HumanoidRootPart.NetworkOwner=a
movement.attach(a,a.Character); movement.attach(a,a.Character)
assert(a.Character.HumanoidRootPart.NetworkOwner==nil,"Movement root must remain server-owned")
local activeRoot=a.Character.HumanoidRootPart
local motionHumanoid=a.Character:FindFirstChildOfClass("Humanoid")
Enum.HumanoidStateType={Running="Running",Jumping="Jumping",Freefall="Freefall",Landed="Landed"}
local phases={}
function motionHumanoid:ChangeState(state) table.insert(phases,state) end
function activeRoot:ApplyImpulse(impulse) self.AssemblyLinearVelocity+=impulse/self.AssemblyMass end
local forces,sensors,managers=0,0,0
for _,child in activeRoot:GetChildren() do
 if child.Name=="RadialGravity" then forces+=1 end
 if child.Name=="PlanetGroundSensor" then sensors+=1 end
end
for _,child in a.Character:GetChildren() do if child:IsA("ControllerManager") then managers+=1 end end
assert(forces==1 and sensors==1 and managers==1)
assert(activeRoot:GetAttribute("Grounded") and activeRoot:GetAttribute("PlanetMotion")=="Running")
assert(activeRoot.AssemblyLinearVelocity.Magnitude==0 and activeRoot.AssemblyAngularVelocity.Magnitude==0)
-- Exercise the real spawn position. Manually moving to standing height here would mask a fall on spawn.
movement.step(1/60)
assert(activeRoot:GetAttribute("Grounded") and activeRoot.PlanetGroundSensor.SensedMaterial==Enum.Material.Rock)
assert(#phases==1 and phases[1]=="Running","Unexpected airborne or landing phase at spawn")
assert(activeRoot.RadialGravity.Force:Dot(Vector3.yAxis)<0)
local manager=a.Character.PlanetLocomotion
assert(activeRoot:GetAttribute("PlanetMotion")=="Running")
movement.input(a,"Move",vec(.4,0,0)); movement.step(1/60)
assert(math.abs(manager.MovingDirection.Magnitude-.4)<1e-6)
movement.input(a,"Move",Vector3.zero); movement.step(1/60)
assert(manager.MovingDirection.Magnitude==0 and manager.ActiveController.Name=="PlanetGround")
local raycast=workspace.Raycast
local groundRay,floorFilter,terrainRay
function workspace:Raycast(origin,direction,params)
 local hit=raycast(self,origin,direction,params)
 if origin==activeRoot.Position then
  if groundRay then assert(params==groundRay and params.FilterDescendantsInstances==floorFilter) end
  groundRay,floorFilter=params,params.FilterDescendantsInstances
  if hit then hit.Normal=vec(.6,.8,0) end
 else
  if terrainRay then assert(params==terrainRay) end
  terrainRay=params
  assert(#params.FilterDescendantsInstances==1 and params.FilterDescendantsInstances[1]==terrain)
 end
 return hit
end
activeRoot.AssemblyLinearVelocity=vec(10,0,0)
movement.step(1/144)
movement.step(1/144)
assert(activeRoot:GetAttribute("Grounded"),"A voxel-normal change detached an uphill mover")
-- Transition from level travel to a 37 degree uphill tangent. The old
-- normal lags behind the velocity at precisely this point.
activeRoot.AssemblyLinearVelocity=vec(-14.4,10.8,0)
movement.step(1/144)
assert(activeRoot:GetAttribute("Grounded"),"New ramp tangent was treated as a jump")
movement.input(a,"Move",vec(-1,0,1).Unit)
movement.step(1/60)
local rampMove=manager.MovingDirection
assert(math.abs(rampMove.X+rampMove.Z)<.001 and rampMove.Y>0,"Uphill diagonal steered sideways")
movement.input(a,"Move",Vector3.zero)
activeRoot.AssemblyLinearVelocity=vec(0,12,0)
movement.step(1/60)
assert(not activeRoot:GetAttribute("Grounded"),"True separation was suppressed")
assert(groundRay and floorFilter[2]==bases)
assert(modules.PlanetSurfaceUtilities.raycast(Vector3.yAxis) and modules.PlanetSurfaceUtilities.raycast(Vector3.xAxis))
assert(terrainRay and terrainRay~=groundRay)
workspace.Raycast=raycast
activeRoot.AssemblyLinearVelocity=Vector3.zero
movement.step(1/60)
workspace.Gravity=196.2
movement.step(1/60)
assert(math.abs(activeRoot.RadialGravity.Force.Y/activeRoot.AssemblyMass-workspace.Gravity+modules.PlanetConfig.Movement.Gravity)<1e-6)
workspace.Gravity=0
advance(.04)
movement.input(a,"Move",vec(1,0,0));movement.step(1/60)
assert(a.Character.PlanetLocomotion.MovingDirection.Magnitude>0)
advance(.023)
movement.input(a,"Move",Vector3.zero);movement.step(1/60)
assert(a.Character.PlanetLocomotion.MovingDirection.Magnitude==0)
movement.input(a,"Move",vec(-1,0,0));movement.step(1/60)
assert(a.Character.PlanetLocomotion.MovingDirection.X<0,"Stop incorrectly rate-limited the next accepted move")
movement.input(a,"Jump");movement.step(1/60)
assert(activeRoot:GetAttribute("PlanetMotion")=="Jumping" and not activeRoot:GetAttribute("Grounded"))
assert(activeRoot.PlanetGroundSensor.SensedPart==nil and activeRoot.PlanetGroundSensor.SensedMaterial==Enum.Material.Air)
assert(math.abs(activeRoot.AssemblyLinearVelocity.Y-modules.PlanetConfig.Movement.JumpVelocity)<1e-6)
activeRoot.CFrame=modules.PlanetSurfaceUtilities.frame(vec(0,607,0),Vector3.yAxis)
activeRoot.AssemblyLinearVelocity=vec(5,10,0)
advance(.25);movement.step(1/60)
assert(activeRoot:GetAttribute("PlanetMotion")=="Jumping","Jump animation ended during radial ascent")
activeRoot.AssemblyLinearVelocity=vec(5,-1,0)
advance(.2);movement.step(1/60)
assert(activeRoot:GetAttribute("PlanetMotion")=="Freefall")
activeRoot.CFrame=modules.PlanetSurfaceUtilities.frame(vec(0,603,0),Vector3.yAxis)
activeRoot.AssemblyLinearVelocity=vec(5,-50,0)
movement.step(1/60)
assert(activeRoot.AssemblyLinearVelocity.X==5 and activeRoot.AssemblyLinearVelocity.Y==-modules.PlanetConfig.Movement.MaxLandingSpeed)
assert(phases[#phases-1]=="Landed" and phases[#phases]=="Running")
activeRoot.CFrame=modules.PlanetSurfaceUtilities.frame(vec(0,606,0),Vector3.yAxis)
activeRoot.AssemblyLinearVelocity=vec(10,5,0)
movement.step(1/60)
assert(activeRoot:GetAttribute("PlanetMotion")=="Freefall","Leaving an uphill edge incorrectly replayed a jump")
activeRoot.CFrame=modules.PlanetSurfaceUtilities.frame(vec(603,0,0),Vector3.xAxis)
activeRoot.AssemblyLinearVelocity=Vector3.zero
movement.step(1/60)
movement.input(a,"Jump");movement.step(1/60)
activeRoot.CFrame=modules.PlanetSurfaceUtilities.frame(vec(607,0,0),Vector3.xAxis)
activeRoot.AssemblyLinearVelocity=vec(10,-5,0)
advance(.25);movement.step(1/60)
assert(activeRoot:GetAttribute("PlanetMotion")=="Jumping","Equatorial jump used world Y for ascent")
movement.checkpoint(a,Vector3.xAxis)
activeRoot.AssemblyLinearVelocity=vec(10,0,0)
movement.step(1/60)
assert(activeRoot:GetAttribute("PlanetMotion")=="Freefall","Checkpoint inherited a previous jump")
print("PASS: actual spawn contact, radial ascent, descent, landing, edge walk-off and checkpoint reset")
movement.remove(a)
assert(not activeRoot:FindFirstChild("RadialGravity") and not a.Character:FindFirstChild("PlanetLocomotion"))
print("PASS: actual movement attachment is idempotent, retains one radial force/controller/sensor, supplies ground material and cleans up on removal")
print("PASS: ground and terrain raycasts reuse separate filters and keep base collisions out of terrain sampling")
print("NOT TESTED: native Tool grip/IK/input, mesh rendering, real E interaction, physical gravity or live DataStore persistence")
''')
parts.append(r'''
-- Run the actual startup coordinator with generated-world/lighting boundaries
-- already ready, and inject one transient LoadCharacterAsync failure.
local server=Instance.new("Folder")
server.VacuumRuntime=script.Parent; server.DustRuntime=script.Parent
services.ServerScriptService=server
services.StarterPlayer={StarterPlayerScripts=Instance.new("Folder")}
modules.PlanetGenerator={build=function() return world end}
modules.PlanetLighting={apply=function() end}
a.Character:Destroy(); a.Character=nil
local attempts=0
function a:LoadCharacterAsync()
 attempts+=1
 if attempts==1 then error("Injected transient avatar load failure") end
 local character=Instance.new("Model"); character.Name="Character"; character.Parent=workspace
 local humanoid=Instance.new("Humanoid"); humanoid.Parent=character
 local root=Instance.new("Part"); root.Name="HumanoidRootPart"; root.Size=vec(2,2,1); root.Parent=character
 for _,name in {"RightHand","RightUpperArm"} do local arm=Instance.new("Part"); arm.Name=name; arm.Parent=character end
 self.Character=character; move(self,root,Vector3.yAxis); self.CharacterAdded:Fire(character)
end
function b:LoadCharacterAsync() end
''')
entry('moon/server','Moon.server')
parts.append(r'''
advance(2.2)
assert(attempts==2 and a.Character and a.Character.HumanoidRootPart:GetAttribute("PlanetControllerReady"))
assert(workspace.Gravity==0)
local count=0
for _,part in a.Character.HumanoidRootPart:GetChildren() do if part.Name=="RadialGravity" then count+=1 end end
assert(count==1)
Players.PlayerAdded:Fire(a); advance(.01)
assert(attempts==2,"Duplicate player startup must not load/attach another character")
print("PASS: actual Moon startup retries a failed initial character load, leaves global gravity zero, and ignores duplicate player initialization")
''')
parts.append(r'''
local rig=a.Character
Players.LocalPlayer=a
local animationRoot=rig.HumanoidRootPart
local animationHumanoid=rig:FindFirstChildOfClass("Humanoid")
animationHumanoid.RigType={Name="R15"}
Enum.AnimationPriority={Core="Core",Idle="Idle",Movement="Movement"}
local animate=Instance.new("LocalScript"); animate.Name="Animate";animate.Enabled=true;animate.Parent=rig
local idle=Instance.new("Folder");idle.Name="idle";idle.Parent=animate
local avatarClip=Instance.new("Animation");avatarClip.AnimationId="fixture://avatar-idle";avatarClip.Parent=idle
local animator=animationHumanoid:FindFirstChildOfClass("Animator")
local tracks={}
function animator:GetPlayingAnimationTracks() return {} end
local failWalk=true
local rejectAvatarIdle=false
local attemptsAtLoad=0
function animator:LoadAnimation(clip)
 attemptsAtLoad+=1
 if rejectAvatarIdle and clip.AnimationId=="fixture://avatar-idle" then error("Unavailable avatar animation") end
 if failWalk and clip.AnimationId=="rbxassetid://507777826" then error("Transient animator failure") end
 local track={id=clip.AnimationId,plays=0,stops=0,dead=false}
 function track:Play() self.plays+=1 end
 function track:Stop() self.stops+=1 end
 function track:Destroy() self.dead=true end
 function track:AdjustSpeed(speed) self.speed=speed end
 table.insert(tracks,track)
 return track
end
local avatarScript=Instance.new("LocalScript")
''')
source=(root/'src/moon/client/PlanetAvatarAnimation.client.luau').read_text()
parts.append("do local script=avatarScript\n"+source+"\nend")
parts.append(r'''
local heartbeat=services.RunService.Heartbeat
animationRoot:SetAttribute("PlanetMotion","Running")
animationRoot.AssemblyLinearVelocity=Vector3.zero
heartbeat:Fire(1/60);heartbeat:Fire(1/60)
assert(animate.Enabled and #tracks==1 and tracks[1].dead and attemptsAtLoad==2,"Failed load disabled Animate, leaked tracks or retried every heartbeat")
tracks={};failWalk=false;advance(2.1)
heartbeat:Fire(1/60);heartbeat:Fire(1/60)
assert(#tracks==5 and tracks[1].id=="fixture://avatar-idle" and tracks[1].plays==1 and not animate.Enabled)
animationRoot.AssemblyLinearVelocity=vec(5,0,0)
heartbeat:Fire(1/60);heartbeat:Fire(1/60)
assert(tracks[2].plays==1 and tracks[2].speed>0 and tracks[1].stops==1)
animationRoot.AssemblyLinearVelocity=vec(16,0,0)
heartbeat:Fire(1/60)
assert(tracks[3].plays==1 and tracks[2].stops==1)
animationRoot.AssemblyLinearVelocity=vec(9,0,0)
heartbeat:Fire(1/60)
assert(tracks[3].stops==0,"Near-threshold speed churn restarted the run track")
animationRoot:SetAttribute("PlanetMotion","Jumping");heartbeat:Fire(1/60)
animationRoot:SetAttribute("PlanetMotion","Freefall");heartbeat:Fire(1/60)
assert(tracks[4].plays==1 and tracks[5].plays==1)
animationRoot:SetAttribute("PlanetControllerReady",false);heartbeat:Fire(1/60)
assert(animate.Enabled and #tracks==5)
for _,track in tracks do assert(track.dead) end
animationRoot:SetAttribute("PlanetControllerReady",true)
animationRoot:SetAttribute("PlanetMotion","Running")
animationRoot.AssemblyLinearVelocity=Vector3.zero
rejectAvatarIdle=true
tracks={}
heartbeat:Fire(1/60)
assert(#tracks==5 and tracks[1].id=="rbxassetid://507766666" and tracks[1].plays==1)
avatarScript:Destroy()
assert(animate.Enabled and tracks[1].dead)
print("PASS: failed custom avatar clip uses the same rig's default and releases on shutdown")
print("PASS: actual avatar bridge retains avatar idle, switches walk/run/jump/fall once per transition and releases tracks when character readiness ends")
''')
parts.append(r'''
-- Production client sender with virtual raw input and RemoteEvent capture.
local scripts=a.PlayerScripts
local raw=Vector3.zero
Enum.UserInputType={Gamepad1="Gamepad1"}
local keys={}
local userInput=services.UserInputService
userInput.TouchStarted=signal()
userInput.TouchMoved=signal()
userInput.TouchEnded=signal()
function userInput:IsKeyDown(key) return keys[key]==true end
services.StarterPlayer=Instance.new("StarterPlayer")
Enum.RenderPriority={Camera={Value=200}}
local sendFrame
function services.RunService:BindToRenderStep(_,_,callback) sendFrame=callback end
function services.ContextActionService:BindActionAtPriority(name,callback,touch,_,...)
 self:BindAction(name,callback,touch,...)
end
services.UserInputService.WindowFocused=signal()
workspace.CurrentCamera={CFrame=animationRoot.CFrame}
local sent={}
local moveRemote={FireServer=function(_,name,value) table.insert(sent,{name,value}) end}
animationRoot:SetAttribute("PlanetControllerReady",true)
''')
module('moon/client','PlanetMoveInput')
source=(root/'src/moon/client/PlanetMovementController.luau').read_text()
parts.append('local inputClient=(function()\n'+source+'\nend)()')
parts.append(r'''
assert(not scripts:FindFirstChild("PlayerModule"))
assert(inputClient.start({step=function() end},moveRemote)==true and sendFrame)
keys.W=true;sendFrame(.001)
assert(#sent==1 and sent[1][2].Magnitude>.99,"No PlayerModule: W failed")
keys.W=false;sendFrame(.001)
assert(#sent==2 and sent[2][2].Magnitude==0)
local candidate=Instance.new("ModuleScript"); candidate.Name="PlayerModule"
modules[candidate]={ControlModule={Enabled=true}} -- Modern API has no GetControls.
candidate.Parent=scripts;advance(.6);sendFrame(.001);advance(.01)
workspace.CurrentCamera.ViewportSize=Vector2.new(800,600)
local finger={Position=vec(80,300,0)}
userInput.TouchStarted:Fire(finger,false)
finger.Position=vec(110,300,0);userInput.TouchMoved:Fire(finger);sendFrame(.001)
assert(math.abs(sent[#sent][2].Magnitude-.5)<1e-6,"Missing GetControls: touch drag failed")
userInput.TouchEnded:Fire(finger);sendFrame(.001)
assert(sent[#sent][2].Magnitude==0)
userInput.GamepadEnabled=true
function userInput:GetGamepadState() return {{KeyCode=Enum.KeyCode.Thumbstick1,Position=vec(.6,0,0)}} end
sendFrame(.001);assert(math.abs(sent[#sent][2].Magnitude-.6)<1e-6)
userInput.GamepadEnabled=false;sendFrame(.001)
local contexts=Instance.new("Folder");contexts.Name="InputContexts";contexts.Parent=a
local context=Instance.new("InputContext");context.Name="CharacterContext";context.Enabled=true;context.Parent=contexts
local action=Instance.new("InputAction");action.Name="MoveAction";action.Enabled=true
Enum.InputActionType={Direction2D="Direction2D"};action.Type=Enum.InputActionType.Direction2D
function action:GetState() return Vector2.new(0,.75) end
action.Parent=context;advance(.6);sendFrame(.001)
assert((sent[#sent][2]-modules.PlanetSurfaceUtilities.forward(workspace.CurrentCamera.CFrame.LookVector,modules.PlanetSurfaceUtilities.up(animationRoot.Position))*.75).Magnitude<1e-6)
contexts:Destroy();candidate:Destroy()
local legacy=Instance.new("ModuleScript"); legacy.Name="PlayerModule";legacy.Parent=scripts
modules[legacy]={GetControls=function() task.wait(.2);return {GetMoveVector=function() return raw end} end}
advance(.6);sendFrame(.001)
keys.D=true;advance(.05);sendFrame(.001)
assert(sent[#sent][2].Magnitude>.99,"Delayed GetControls blocked fallback")
keys.D=false;advance(.3);sendFrame(.001)
table.clear(sent)
print("PASS: missing PlayerModule, missing GetControls, native MoveAction, keyboard, touch, gamepad and delayed legacy controls")
raw=vec(.4,0,0);sendFrame(.001)
assert(#sent==1 and math.abs(sent[1][2].Magnitude-.4)<1e-6)
raw=Vector3.zero;sendFrame(.001)
assert(#sent==2 and sent[2][2].Magnitude==0,"W release waited for the 30 Hz accumulator")
sendFrame(.04);assert(#sent==2,"Idle emitted repeated stop packets")
raw=vec(1,0,0);sendFrame(.04)
services.UserInputService.WindowFocusReleased:Fire()
sendFrame(.04)
assert(#sent==4 and sent[4][2].Magnitude==0,"Focus release emitted zero or multiple stops")
services.UserInputService.WindowFocused:Fire()
sendFrame(.04);assert(#sent==5)
animationRoot:SetAttribute("PlanetControllerReady",false);sendFrame(.04)
assert(#sent==5)
animationRoot:SetAttribute("PlanetControllerReady",true)
raw=Vector3.zero;sendFrame(.001);assert(#sent==5,"Stale movement survived character readiness")
raw=vec(.4,0,0);sendFrame(.04)
local originalCamera=workspace.CurrentCamera
workspace.CurrentCamera=nil;sendFrame(.001);sendFrame(.04)
assert(#sent==7 and sent[7][2].Magnitude==0)
workspace.CurrentCamera=originalCamera;sendFrame(.04)
assert(#sent==8 and math.abs(sent[8][2].Magnitude-.4)<1e-6)
local jump=services.ContextActionService.bindings.DustfallNormalJump.callback
local begin=Enum.UserInputState.Begin
local buttonA={KeyCode=Enum.KeyCode.ButtonA}
services.GuiService.SelectedObject=Instance.new("TextButton")
assert(jump(nil,begin,buttonA)==Enum.ContextActionResult.Pass and #sent==8)
services.GuiService.SelectedObject=nil
assert(jump(nil,begin,buttonA)==Enum.ContextActionResult.Sink and #sent==9 and sent[9][1]=="Jump")
jump(nil,begin,buttonA)
assert(#sent==9,"Held jump sent another press")
jump(nil,Enum.UserInputState.End,buttonA)
animationRoot:SetAttribute("PlanetControllerReady",false)
jump(nil,begin,buttonA)
assert(#sent==9,"Jump request escaped while character was unready")
print("PASS: first-frame movement, focused gamepad buttons, and readiness-gated jump")
print("PASS: production input sender preserves analog magnitude, releases immediately, sends one focus stop and clears stale input on avatar unavailability")
''')
parts.append((root/"tests/locomotion_input.spec.luau").read_text())
parts.append(r'''
local playerGui=Instance.new("PlayerGui");playerGui.Name="PlayerGui";playerGui.Parent=a
local diagnosticsScript=Instance.new("LocalScript")
''')
source=(root/'src/moon/client/PlanetDiagnostics.client.luau').read_text()
parts.append('local function runDiagnostics(script)\n'+source+'\nend')
parts.append(r'''
runDiagnostics(diagnosticsScript)
assert(not playerGui:FindFirstChild("DustfallStudioDiagnostics"),"Diagnostics leaked into published mode")
assert(animationRoot:GetAttribute("PlanetPhysicsOwner")==nil,"Studio owner readout leaked into published mode")
modules.PlanetMovementController.remove(a)
function services.RunService:IsStudio() return true end
''')
source=(root/'src/moon/server/PlanetMovementController.luau').read_text()
parts.append('local studioMovement=(function()\n'+source+'\nend)()')
parts.append(r'''
studioMovement.attach(a,rig)
function animationHumanoid:ChangeState() end
function animationHumanoid:GetState() return {Name="Running"} end
studioMovement.step(1/60)
assert(animationRoot:GetAttribute("PlanetPhysicsOwner")=="Server")
animationRoot:SetAttribute("RecoveryCount",2)
a:SetAttribute("SaveStatus","Saved")
a:SetAttribute("ProfileBytes",1234)
a:SetAttribute("StudioDustReadout","chunk 17")
runDiagnostics(diagnosticsScript)
local gui=playerGui:FindFirstChild("DustfallStudioDiagnostics")
assert(gui and not gui.Enabled)
local label=gui:FindFirstChildOfClass("TextLabel")
local press={KeyCode=Enum.KeyCode.F7}
services.UserInputService.InputBegan:Fire(press,false)
heartbeat:Fire(.125);heartbeat:Fire(.125)
assert(gui.Enabled and label.Text:find("Physics owner Server",1,true) and label.Text:find("recoveries 2",1,true))
assert(label.Text:find("client step 125.0 ms",1,true))
animationRoot:SetAttribute("Grounded",true)
animationRoot:SetAttribute("StudioMoveHeld",true)
heartbeat:Fire(.02)
heartbeat:Fire(.02)
local across=modules.PlanetSurfaceUtilities.forward(Vector3.xAxis,modules.PlanetSurfaceUtilities.up(animationRoot.Position))
local originalFrame=animationRoot.CFrame
animationRoot.AssemblyLinearVelocity=across*10
animationRoot.CFrame=CFrame.new(originalFrame.Position+across*.2)
heartbeat:Fire(.02)
animationRoot:SetAttribute("StudioMoveHeld",false)
heartbeat:Fire(.02)
animationRoot.CFrame=CFrame.new(originalFrame.Position+across*.4)
heartbeat:Fire(.02)
animationRoot.AssemblyLinearVelocity=Vector3.zero
for i=1,18 do heartbeat:Fire(.02) end
assert(label.Text:find("Onset 40.00 ms · stop 20.00 ms / 0.20 studs",1,true),label.Text)
animationRoot.CFrame=originalFrame
print("PASS: F7 timings and path distance on a scripted move/stop trace")
services.UserInputService.InputBegan:Fire(press,false)
heartbeat:Fire(.25)
assert(a:GetAttribute("StudioDustDiagnostics") and label.Text:find("chunk 17",1,true))
assert(label.Text:find("Saved · 1234 bytes",1,true))
services.UserInputService.InputBegan:Fire(press,false)
assert(not gui.Enabled and a:GetAttribute("StudioDustDiagnostics")==false)
diagnosticsScript:Destroy()
services.UserInputService.InputBegan:Fire(press,false)
assert(not gui.Parent and a:GetAttribute("StudioDustDiagnostics")==nil,"Diagnostic connections survived destruction")
studioMovement.remove(a)
print("PASS: production F7 diagnostics are Studio-only, display the server owner and save metrics, and clean up on destruction")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-gameplay-check-') as directory:
    harness=Path(directory)/'check.luau'
    harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
