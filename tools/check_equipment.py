"""Execute production equipment, terminal, shop UI and cleaning with engine doubles.

No native Roblox physics, rendering, audio or cloud persistence is tested here.
"""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
parser.add_argument('--layout-trace', action='store_true')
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
    ('base/shared',['BaseConfig','BaseRules','BaseRecipes']),('dust/shared',['DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','DustState','DustPlanner','DustSurface']),
    ('vacuum/shared',['CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','EquipmentShopModel','VacuumShopRecipe','VacuumConfig','CollectionBudget','EconomyConfig'])]:
    for name in names: module(directory,name)
for path in sorted((root/'src/vacuum/shared').glob('MK*Geometry_*.luau')): module('vacuum/shared',path.stem)
for tier in range(1,6): module('vacuum/shared',f'MK{tier}Geometry')
for directory,names in [('dust/server',['DustService']),('dust/client',['DustVisualIndex','DustContour','DustBackend','DustRenderer']),
    ('vacuum/server',['VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','MissionService','ProgressionService']),
    ('vacuum/client',['VacuumVisuals']),('base/server',['BasePlacementUtils','BaseModelFactory']),('vacuum/server',['VacuumShopTerminal'])]:
    for name in names: module(directory,name)
parts.append(r'''
local a,rootA= newPlayer(1,74)
local b,rootB= newPlayer(2,6000)
-- Eligible fixtures isolate the existing equipment purchase/rate tests.
store.records.player_1.progression={version=1,totalXP=modules.LevelConfig.threshold(10),collectionXP=modules.LevelConfig.threshold(10)}
store.records.player_2.progression={version=1,totalXP=modules.LevelConfig.threshold(41),collectionXP=modules.LevelConfig.threshold(41)}
Players.LocalPlayer=a
move(a,rootA,Vector3.yAxis);move(b,rootB,Vector3.yAxis)
''')
entry('dust/server','DustLayer.server')
entry('vacuum/server','Vacuum.server')
module('dust/shared','SurfaceCoordinates')
module('dust/shared','MapLandmarks')
module('dust/server','CleaningStatisticsService')
entry('dust/server','Exploration.server')
entry('vacuum/client','Vacuum.client')
parts.append(r'''
advance(.02)
local Equipment=modules.EquipmentService
local Definitions=modules.EquipmentDefinitions
local Inventory=modules.VacuumInventory
local Economy=modules.EconomyService
local Sell=modules.SellService
local shared=Replicated.DustfallVacuum
assert(a:GetAttribute("VacuumOwned_MK1") and a:GetAttribute("EquippedVacuumId")=="MK1")
assert(a.Backpack:FindFirstChild(Definitions.ById.MK1.Name))
local placement=modules.BasePlacementUtils
local shopA=modules.VacuumShopTerminal.create(bases,placement.ground(placement.frame(1),vec(10,0,-25)),a)
local shopB=modules.VacuumShopTerminal.create(bases,placement.ground(placement.frame(2),vec(10,0,-25)),b)
local promptA=shopA:FindFirstChild("VacuumShopPrompt",true)
assert(promptA and promptA.KeyboardKeyCode==Enum.KeyCode.E and promptA.GamepadKeyCode==Enum.KeyCode.ButtonX)
assert(not a:GetAttribute("FloorBuilt"),"Shop must be reachable before station construction")
local results=shared.EquipmentResult
local count=#results.messages
promptA.Triggered:Fire(b)
assert(#results.messages==count,"Visitor opened another owner's shop")
rootA.CFrame=promptA.Parent.CFrame*CFrame.new(0,0,-30)
promptA.Triggered:Fire(a); assert(#results.messages==count)
rootA.CFrame=promptA.Parent.CFrame*CFrame.new(0,0,-3)
promptA.Triggered:Fire(a)
assert(results.messages[#results.messages].args[1]=="Open")
shared.EquipmentRequest.OnServerEvent:Fire(a,"Buy","MK2",0) -- forged client price/payload
advance(.01);assert(a:GetAttribute("Coins")==74)
shared.EquipmentRequest.OnServerEvent:Fire(a,"Buy","MK2")
advance(.01); assert(a:GetAttribute("Coins")==74 and not a:GetAttribute("VacuumOwned_MK2"))
Inventory.collect(a,1); Sell.request(a);advance(.5)
assert(a:GetAttribute("Coins")==75)
for i=1,100 do shared.EquipmentRequest.OnServerEvent:Fire(a,"Buy","MK2") end
advance(.5)
assert(a:GetAttribute("Coins")==0 and a:GetAttribute("VacuumOwned_MK2") and store.records.player_1.Coins==0)
shared.EquipmentRequest.OnServerEvent:Fire(a,"Buy","MK2"); advance(.5)
assert(a:GetAttribute("Coins")==0)
shared.EquipmentRequest.OnServerEvent:Fire(a,"Equip","MK2");advance(.5)
assert(a:GetAttribute("DustCapacity")==75 and a.Character:FindFirstChild(Definitions.ById.MK2.Name))
print("PASS: actual pre-construction terminal E callback, owner/distance validation, forged payload rejection, insufficient funds, exactly 75 Coins and rapid duplicate purchase safety")

local states={modules.DustState.new(),modules.DustState.new()}
Replicated.DustfallDust.DustChanges.OnClientEvent:Connect(function(version,cells)
 for _,state in states do
  modules.DustGrid.eachChange(cells,function(face,x,y,mask) state:cover(face,x,y,mask) end)
  state.version=version
 end
end)
local totalPrice=0
for _,item in Definitions.Ordered do
 local control=shopB:FindFirstChild("ShopControl",true)
 rootB.CFrame=control.CFrame*CFrame.new(0,0,-3)
 if item.Id~="MK1" then
  local balance=b:GetAttribute("Coins")
  shared.EquipmentRequest.OnServerEvent:Fire(b,"Buy",item.Id);advance(.5)
  assert(b:GetAttribute("Coins")==balance-item.Price and b:GetAttribute("VacuumOwned_"..item.Id))
  totalPrice+=item.Price
 end
 shared.EquipmentRequest.OnServerEvent:Fire(b,"Equip",item.Id);advance(.5)
 local tool=b.Character:FindFirstChildOfClass("Tool")
 assert(tool and tool:GetAttribute("EquipmentId")==item.Id and b:GetAttribute("DustCapacity")==item.Capacity)
 assert(tool.Handle.VacuumNozzle.CFrame.Position==item.NozzleOffset.Position)
 local active=0
 for _,container in {b.Character,b.Backpack} do
  for _,child in container:GetChildren() do if child:IsA("Tool") and child:GetAttribute("DustfallVacuum") then active+=1 end end
 end
 assert(active==1,"Equipment swap duplicated Tools")
 -- Verify actual mesh selection, not simply a different Tool name.
 local visual
 task.spawn(function() visual=modules.VacuumVisuals.create(tool) end);advance(.1)
 assert(not visual.fallback and #visual.records==#modules[item.Geometry].parts)
 local mesh=visual.records[1].part.Mesh
 local expected=modules[item.Geometry].parts[1]
 assert((mesh.vertices[1]-(vec(expected.vertices[1],expected.vertices[2],expected.vertices[3])-vec(table.unpack(expected.center)))).Magnitude<1e-9,"Wrong tier mesh selected")
 modules.VacuumVisuals.update(visual,.1,.5,true)
 assert(visual.spin>0 and visual.fill==.5)
 modules.VacuumVisuals.destroy(visual)
 local before=modules.DustService.state.version
 local dust=b:GetAttribute("Dust")
 shared.VacuumIntent.OnServerEvent:Fire(b,true)
 frames(2,function(i)
  -- Fresh narrow tracks in the smooth region; the server still validates the actual nozzle.
  move(b,rootB,vec(-.1+i*.0015,1,.02*(item.Tier-3)).Unit)
  if i%10==0 then shared.VacuumIntent.OnServerEvent:Fire(b,true) end
 end)
 shared.VacuumIntent.OnServerEvent:Fire(b,false)
 local collected=b:GetAttribute("Dust")-dust
 assert(collected>0 and collected<=math.ceil(2*item.Rate*Economy.progression(b).strength),item.Id.." unexpected actual collection "..collected)
 assert(modules.DustService.state.version-before==collected)
 for _,state in states do assert(state.version==modules.DustService.state.version) end
 local coins=b:GetAttribute("Coins")
 Sell.request(b);advance(.5)
 assert(b:GetAttribute("Dust")==0 and b:GetAttribute("Coins")==coins+collected)
 print("PASS: "..item.Id.." actual distinct mesh, one active Tool, nozzle validation, "..collected.." real dust removed/replicated in 2 seconds and exact 1:1 sale")
end
assert(totalPrice==5375)
Inventory.collect(b,100)
shared.EquipmentRequest.OnServerEvent:Fire(b,"Equip","MK1");advance(.5)
assert(b:GetAttribute("EquippedVacuumId")=="MK5" and b:GetAttribute("Dust")==100 and b:GetAttribute("DustCapacity")==650)
assert(results.messages[#results.messages].args[1]=="SellFirst")
Inventory.collect(b,550)
local before=modules.DustService.state.version
shared.VacuumIntent.OnServerEvent:Fire(b,true);frames(.5);shared.VacuumIntent.OnServerEvent:Fire(b,false)
assert(b:GetAttribute("Dust")==650 and modules.DustService.state.version==before)
Sell.request(b);advance(.5)
assert(b:GetAttribute("Dust")==0 and Inventory.room(b)==650)
-- A repeated character spawn restores the selected model, never a second Tool.
for cycle=1,2 do b.CharacterAdded:Fire(b.Character);advance(.02) end
assert(b.Backpack:FindFirstChild(Definitions.ById.MK5.Name) and b:GetAttribute("DustCapacity")==650)
local issued=0
for _,child in b.Backpack:GetChildren() do if child:GetAttribute("DustfallVacuum") then issued+=1 end end
assert(issued==1)
Players.PlayerRemoving:Fire(b); b.Parent=nil;advance(.1)
local saved=store.records.player_2
local returning=newPlayer(2,0);store.records.player_2=saved
Players.PlayerAdded:Fire(returning);advance(.1)
assert(returning:GetAttribute("EquippedVacuumId")=="MK5" and returning:GetAttribute("VacuumOwned_MK5") and returning:GetAttribute("DustCapacity")==650)
assert(returning:GetAttribute("Coins")==saved.Coins and returning:GetAttribute("Dust")==0)
assert(returning.Backpack:FindFirstChild(Definitions.ById.MK5.Name))
print("PASS: safe smaller-capacity rejection, full-capacity stop, respawn uniqueness and durable equipped/owned/Coins restoration through actual services")

for _,item in Definitions.Ordered do
 for _,fps in {30,60,144} do
  local tokens,elapsed,collected=0,0,0
  for i=1,fps*6 do
   elapsed+=1/fps
   if elapsed>=.1 then
    tokens=modules.CollectionBudget.advance(tokens,elapsed,item.Rate,true,.15);elapsed=0
    local amount=math.floor(tokens);tokens-=amount;collected+=amount
   end
  end
  assert(collected>=item.Rate*6-4 and collected<=item.Rate*6,item.Id.." collection limiter lost configured throughput")
 end
 for _,up in {Vector3.yAxis,-Vector3.yAxis,Vector3.xAxis,vec(1,2,3).Unit} do
  local frame=modules.PlanetSurfaceUtilities.frame(up*603,up)
  local nozzle=frame*modules.VacuumConfig.HoldOffset*item.NozzleOffset
  assert((nozzle.Position-frame.Position).Magnitude<modules.VacuumConfig.MaxNozzleDistance)
  assert((frame.Position-modules.PlanetConfig.Center):Dot(nozzle.LookVector)<0)
 end
end
print("PASS: all five configured rates at 30/60/144 Hz; root-relative nozzles around the Moon")
''')
# Test the actual shop controller/view with UI boundary doubles, not copied callbacks.
parts.append(r'''
local UDim={new=function(...) return {...} end}
Enum.TextTruncate={None="None"}
local Theme={Colors={Coins=color(255,213,138),Secondary=color(173,197,212),Cyan=color(131,241,230),Warning=color(246,184,93)}}
local Glass={panel=function(parent,name,size,position)
 local p=Instance.new("Frame");p.Name=name;p.Size=size;p.Position=position;p.Parent=parent;return p
end,text=function(parent,name,text,size,position)
 local p=Instance.new("TextLabel");p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new("TextButton");p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end}
modules.LiquidGlassTheme,modules.GlassComponents=Theme,Glass
local scripts=Instance.new("Folder");scripts.Name="PlayerScripts";scripts.Parent=a
local runtime=Instance.new("Folder");runtime.Name="VacuumRuntime";runtime.properties.VacuumVisuals="VacuumVisuals";runtime.Parent=scripts
local hud={gui=Instance.new("ScreenGui"),menu=Instance.new("Frame"),connections={},selected="Tools"}
hud.gui.Parent=workspace
hud.menu.Visible=true
function hud:close() self.menu.Visible=false;self.shop:clear() end
function hud:open(name) self.selected=name;self.menu.Visible=true end
''')
module('moon/client','HUDIcons')
module('moon/client','HUDLayout')
module('moon/client','EquipmentShop')
parts.append('local traceLayout='+str(args.layout_trace).lower())
parts.append(r'''
hud.shop=modules.EquipmentShop.new(hud);advance(.02)
local body=Instance.new("Frame");body.Parent=hud.menu
hud.shop:render(body);advance(.5)
local cards=hud.shop.cards
do
 local state={CoinsReady=true,PlayerLevel=10,Coins=1499}
 local player={GetAttribute=function(_,key) return state[key] end}
 local config=modules.BaseConfig
 local overview=config.overview(player)
 assert(overview:find("Next · FLOOR",1,true) and overview:find("Build first · SOLAR POWER STATION",1,true))
 for _,item in config.Buildings do
  if item.Id=="DustSilo" then break end
  state[item.SaveKey]=true
 end
 overview=config.overview(player)
 assert(overview:find("Next · DUST STORAGE SILO",1,true) and overview:find("Short by 1 Coin",1,true))
 assert(overview:find("+30% handheld storage",1,true))
 for _,item in config.Buildings do state[item.SaveKey]=true end
 assert(config.overview(player):find("All buildings complete",1,true))
end
assert(cards.MK1.button.Text=="EQUIP" and cards.MK2.button.Text=="EQUIPPED" and cards.MK3.button.Text=="NEED 300 MORE COINS")
assert(#hud.shop.previews==5 and hud.shop.largeModel,"All cards and selected tool have actual 3D previews")
''')
parts.append((root/'tests/shop_layout.spec.luau').read_text())
parts.append(r'''
for i=1,4 do Inventory.collect(a,75);Sell.request(a);advance(1) end
assert(a:GetAttribute("Coins")==300 and cards.MK3.button.Text=="BUY — 300 COINS")
rootA.CFrame=promptA.Parent.CFrame*CFrame.new(0,0,-3)
cards.MK3.button.Activated:Fire();advance(.5)
assert(a:GetAttribute("Coins")==0 and cards.MK3.button.Text=="EQUIP")
cards.MK3.button.Activated:Fire();advance(.5)
assert(a:GetAttribute("EquippedVacuumId")=="MK3" and cards.MK3.button.Text=="EQUIPPED" and a:GetAttribute("DustCapacity")==150)
Inventory.collect(a,100)
hud.shop:select("MK1")
assert(cards.MK1.button.Text=="SELL DUST FIRST" and not cards.MK1.button.Active)
assert(hud.shop.status.Text=="SELL DUST BEFORE EQUIPPING THIS VACUUM.")
Sell.request(a);advance(.5)
assert(cards.MK1.button.Text=="EQUIP" and hud.shop.balance.Text=="VACUUM SHOP · 100 COINS")
-- Match the authoritative projection after a silo build, with a
-- held amount above starter capacity but below the installed limit.
Inventory.collect(a,35)
assert(cards.MK1.button.Text=="SELL DUST FIRST")
a:SetAttribute("DustSiloBuilt",true)
a:SetAttribute("StrengthMultiplier",1.2)
hud.shop:select("MK1")
assert(cards.MK1.button.Text=="EQUIP" and cards.MK1.button.Active)
assert(cards.MK1.stats.Text:find("CAPACITY · 39",1,true) and cards.MK1.stats.Text:find("RATE · 6 ",1,true))
assert(hud.shop.comparison.Text:find("195 → 39",1,true))
hud.shop:clear();advance(.5)
assert(#hud.shop.previews==0 and not hud.shop.largeModel)
hud.shop:render(body);services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape},true);advance(.5)
assert(#hud.shop.previews==0 and not hud.shop.largeModel,"Async previews survived closing the menu")
hud.shop:render(body);advance(.5)
local displaced=table.clone(store.records.player_1)
displaced.sessionId="other-session";store.records.player_1=displaced
assert(not Economy.save(a) and a:GetAttribute("ProfileSessionLost"))
assert(hud.shop.status.Text:find("PLEASE REJOIN",1,true) and not hud.shop.cards.MK1.button.Active)
hud.shop:select("MK1");advance(.5)
assert(hud.shop.status.Text:find("PLEASE REJOIN",1,true),"A preview must not overwrite the lost-session message")
print("PASS: actual shop UI real Coins/ownership updates, all five previews, Buy/Equip callbacks, capacity explanation and close-during-load cleanup")
print("NOT TESTED: native Studio input, ProximityPrompt/mobile visibility, glass/text/viewport rendering, collisions, grip, sound playback or live cloud DataStores")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-equipment-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
