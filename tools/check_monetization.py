"""Production receipt, entitlement, premium cleaning and storefront tests.

Marketplace/engine/DataStore are ISOLATED doubles. Synthetic IDs exist only in
this temporary harness. No live Robux transaction or production test grant.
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
    ('base/shared',['BaseConfig','BaseRules']),('dust/shared',['DustConfig','DustGrid','MapConfig','CleaningSurfaceIndex','CleaningState','DustState','DustPlanner','DustSurface']),
    ('vacuum/shared',['CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','VacuumConfig','CollectionBudget','EconomyConfig'])]:
    for name in names: module(directory,name)
for pattern in ('MK1Geometry_*.luau','PrismaticGeometry_*.luau'):
    for path in sorted((root/'src/vacuum/shared').glob(pattern)): module('vacuum/shared',path.stem)
for name in ('MK1Geometry','PrismaticGeometry'):module('vacuum/shared',name)
for directory,names in [('dust/server',['DustService']),('vacuum/server',['VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','ReceiptService','MissionService','ProgressionService']),
    ('vacuum/client',['VacuumVisuals']),('moon/client',['MarketplaceCatalog'])]:
    for name in names:module(directory,name)
parts.append(r'''
local a,rootA=newPlayer(1,300)
Players.LocalPlayer=a
move(a,rootA,Vector3.yAxis)
local Config=modules.MonetizationConfig
local Ledger=modules.CoinLedger
local Economy=modules.EconomyService
local Inventory=modules.VacuumInventory
local Entitlements=modules.PassEntitlementService
local Receipt=modules.ReceiptService
local Market=services.MarketplaceService
local shared=Replicated.DustfallVacuum
assert(Config.Prismatic.GamePassId==0)
for _,pack in Config.CoinPacks do assert(pack.ProductId==0) end
''')
entry('vacuum/server','Monetization.server')
parts.append(r'''
advance(.05)
assert(Market.ProcessReceipt==Receipt.process and a:GetAttribute("Coins")==300)
local catalog=modules.MarketplaceCatalog.new(Market)
assert(catalog:query(0,Enum.InfoType.Product).status=="Unconfigured")
-- Test-fixture IDs only. Source config remains zero/unconfigured on disk.
for index,pack in Config.CoinPacks do pack.ProductId=900000+index end
Config.Prismatic.GamePassId=900100
local small,medium,large=table.unpack(Config.CoinPacks)
assert(small.Coins==500 and medium.Coins==2500 and large.Coins==6500)
local function deliver(id,product,playerId)
 local initialXP=a:GetAttribute("TotalXP")
 local result
 task.spawn(function() result=Market.ProcessReceipt({PurchaseId=id,ProductId=product,PlayerId=playerId or 1,CurrencySpent=17}) end)
 advance(.05)
 assert(a:GetAttribute("TotalXP")==initialXP,"Coin receipt granted XP")
 return result
end
assert(deliver("medium-1",medium.ProductId)==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(a:GetAttribute("Coins")==2800 and store.records.player_1.Coins==2800)
for i=1,20 do assert(deliver("medium-1",medium.ProductId)==Enum.ProductPurchaseDecision.PurchaseGranted) end
assert(a:GetAttribute("Coins")==2800)
assert(deliver("unknown",123)==Enum.ProductPurchaseDecision.NotProcessedYet)
assert(deliver("offline",small.ProductId,999)==Enum.ProductPurchaseDecision.NotProcessedYet)
assert(deliver("",small.ProductId)==Enum.ProductPurchaseDecision.NotProcessedYet)
-- A write can commit but its response be lost. Retries must not add again.
local update=store.UpdateAsync
local drops=3
function store:UpdateAsync(key,transform)
 local value=update(self,key,transform)
 if drops>0 then drops-=1;error("Injected committed response loss") end
 return value
end
local outcome
task.spawn(function() outcome=Market.ProcessReceipt({PurchaseId="small-drop",ProductId=small.ProductId,PlayerId=1}) end)
advance(4)
assert(outcome==Enum.ProductPurchaseDecision.PurchaseGranted and a:GetAttribute("Coins")==3300)
store.UpdateAsync=update
local snapshot=store.records.player_1
local claimed=Ledger.claim(snapshot,"OTHER",os.time()+1000,1)
assert(Ledger.receipt(claimed,"STALE","medium-1",medium.ProductId,os.time()+1001)==nil)
local again=Ledger.receipt(claimed,"OTHER","medium-1",medium.ProductId,os.time()+1001)
assert(again.Coins==3300 and snapshot.receipts["medium-1"].coins==2500)
-- Unknown-outcome outages never get acknowledged until a durable read succeeds.
local failing=newPlayer(2,10)
Players.PlayerAdded:Fire(failing);advance(.05)
function store:UpdateAsync() error("Injected save outage") end
local rejected
task.spawn(function() rejected=Market.ProcessReceipt({PurchaseId="outage",ProductId=large.ProductId,PlayerId=2}) end)
advance(31)
assert(rejected==Enum.ProductPurchaseDecision.NotProcessedYet and store.records.player_2.Coins==10)
store.UpdateAsync=update
print("PASS: actual sole receipt callback, 300+2500=2800, duplicate/reordered/unknown/offline receipt safety, lost committed responses, stale-session rejection and durable failure returns NotProcessedYet")
''')
entry('dust/server','DustLayer.server')
entry('vacuum/server','Vacuum.server')
module('dust/shared','SurfaceCoordinates')
module('dust/shared','MapLandmarks')
module('dust/server','CleaningStatisticsService')
entry('dust/server','Exploration.server')
entry('vacuum/client','Vacuum.client')
parts.append(r'''
advance(.1)
local Equipment=modules.EquipmentService
local definition=modules.EquipmentDefinitions.ById.PRISMATIC
assert(definition.Capacity==1200 and definition.Rate==65 and definition.Radius==6 and definition.Premium)
shared.EquipmentRequest.OnServerEvent:Fire(a,"Buy","PRISMATIC");advance(.4)
assert(a:GetAttribute("EquippedVacuumId")=="MK1" and a:GetAttribute("Coins")==3300)
shared.EquipmentRequest.OnServerEvent:Fire(a,"Equip","PRISMATIC");advance(.4)
assert(a:GetAttribute("EquippedVacuumId")=="MK1")
Market.entitlements[1]={Owned=false,Active=true,EndTime=os.time()+100}
Market.PromptGamePassPurchaseFinished:Fire(a,Config.Prismatic.GamePassId,true);advance(.1)
assert(a:GetAttribute("PrismaticActive") and not a:GetAttribute("PrismaticOwned"))
shared.EquipmentRequest.OnServerEvent:Fire(a,"Equip","PRISMATIC");advance(.5)
assert(a:GetAttribute("EquippedVacuumId")=="PRISMATIC" and a:GetAttribute("DustCapacity")==1200)
assert(not store.records.player_1.equipment.owned.PRISMATIC and store.records.player_1.equipment.equipped=="MK1")
local tool=a.Character:FindFirstChildOfClass("Tool")
assert(tool and tool:GetAttribute("EquipmentId")=="PRISMATIC")
local visual
task.spawn(function() visual=modules.VacuumVisuals.create(tool) end);advance(.1)
assert(visual and not visual.fallback and #visual.records==#modules.PrismaticGeometry.parts)
modules.VacuumVisuals.update(visual,.2,.5,true)
assert(visual.fill==.5 and visual.spin>0)
local hue=visual.rgbHue
modules.VacuumVisuals.update(visual,1,.5,true)
assert(visual.rgbHue~=hue)
services.GuiService.ReducedMotionEnabled=true
modules.VacuumVisuals.update(visual,1,.5,true)
assert(visual.rgbHue==.48)
services.GuiService.ReducedMotionEnabled=false
modules.VacuumVisuals.destroy(visual)
definition.Sound.LoopId="fixture://motor" -- Isolated hook exercise, not an uploaded Roblox ID.
-- Recreate effects after configuring fixture audio.
tool.Parent=a.Backpack;frames(.3);equip(a,tool);frames(.5)
tool.Activated:Fire()
assert(a:GetAttribute("TotalXP")==0,"Pass purchase/equip granted XP")
local before=modules.DustService.state.version
frames(2,function(i) move(a,rootA,vec(-.1+i*.0015,1,0).Unit) end)
local collected=a:GetAttribute("Dust")
assert(collected>60 and collected<=130,"Premium did not clean real nearby dust at its configured rate: "..collected)
assert(modules.DustService.state.version-before==collected)
local sound=tool.Handle.VacuumNozzle:FindFirstChildOfClass("Sound")
assert(sound and sound.IsPlaying)
tool.Deactivated:Fire();assert(not sound.IsPlaying)
local balance=a:GetAttribute("Coins")
modules.SellService.request(a);advance(1)
assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==balance+collected)
Inventory.collect(a,1100)
Market.entitlements[1]={Owned=false,Active=false}
frames(5.6) -- No expiry event: the production periodic query must discover revocation.
assert(a:GetAttribute("EquippedVacuumId")=="MK1" and a:GetAttribute("Dust")==1100 and Inventory.room(a)==0)
balance=a:GetAttribute("Coins")
modules.SellService.request(a);advance(1)
assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==balance+1100)
-- Permanent owners and temporary service failure both use the current API.
Market.entitlements[1]={Owned=true,Active=true}
task.spawn(Entitlements.check,a);advance(.1)
assert(a:GetAttribute("PrismaticOwned") and a:GetAttribute("PrismaticActive"))
Market.failEntitlement=true
task.spawn(Entitlements.check,a);advance(.1)
assert(not Entitlements.allowed(a) and a:GetAttribute("PrismaticStatus")=="Unavailable")
Market.failEntitlement=false
print("PASS: nonowners rejected, trial vs permanent access, no persisted premium unlock, actual Prismatic mesh/RGB/fill/motor hooks, real dust removal, exact 1:1 sale and revocation preserves 1100 overfull dust")
for _,up in {Vector3.yAxis,-Vector3.yAxis,Vector3.xAxis,vec(1,-2,3).Unit} do
 local frame=modules.PlanetSurfaceUtilities.frame(up*603,up)
 local nozzle=frame*modules.VacuumConfig.HoldOffset*definition.NozzleOffset
 assert((nozzle.Position-frame.Position).Magnitude<modules.VacuumConfig.MaxNozzleDistance)
 assert(nozzle.LookVector:Dot(up)<0)
end
for _,fps in {30,60,144} do
 local credit,total,elapsed=0,0,0
 for i=1,fps*6 do
  elapsed+=1/fps
  if elapsed>=.1 then
   credit=modules.CollectionBudget.advance(credit,elapsed,65,true,.15);elapsed=0
   local units=math.floor(credit);credit-=units;total+=units
  end
 end
 assert(total>=385 and total<=390)
end
print("PASS: premium radial nozzle frames and bounded 65/s limiter at 30/60/144 Hz")
Inventory.collect(a,7)
local raceBalance=a:GetAttribute("Coins")
function store:UpdateAsync(key,transform) task.wait(.05);return update(self,key,transform) end
local first,duplicate,second
modules.SellService.request(a)
task.spawn(function() first=Market.ProcessReceipt({PurchaseId="race-small",ProductId=small.ProductId,PlayerId=1}) end)
task.spawn(function() duplicate=Market.ProcessReceipt({PurchaseId="race-small",ProductId=small.ProductId,PlayerId=1}) end)
task.spawn(function() second=Market.ProcessReceipt({PurchaseId="race-large",ProductId=large.ProductId,PlayerId=1}) end)
advance(3)
store.UpdateAsync=update
assert(first==Enum.ProductPurchaseDecision.PurchaseGranted and duplicate==Enum.ProductPurchaseDecision.NotProcessedYet and second==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(a:GetAttribute("Coins")==raceBalance+7007 and a:GetAttribute("Dust")==0)
assert(deliver("race-small",small.ProductId)==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(a:GetAttribute("Coins")==raceBalance+7007)
print("PASS: concurrent same/different receipts serialize with ordinary dust selling; duplicate in-flight returns retry and a later delivery never grants twice")
''')
parts.append(r'''
local UDim={new=function(...) return {...} end}
local Theme={Colors={Coins=color(255,213,138),Secondary=color(173,197,212),Cyan=color(131,241,230),Warning=color(246,184,93),White=color(243,250,255),Deep=color(38,60,82)},preferences=function() return {reducedMotion=false} end}
local Glass={panel=function(parent,name,size,position)
 local p=Instance.new("Frame");p.Name=name;p.Size=size;p.Position=position;p.Parent=parent;return p
end,text=function(parent,name,text,size,position)
 local p=Instance.new("TextLabel");p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new("TextButton");p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p,function(value) p.selected=value end
end}
modules.LiquidGlassTheme,modules.GlassComponents=Theme,Glass
local scripts=Instance.new("Folder");scripts.Name="PlayerScripts";scripts.Parent=a
local runtime=Instance.new("Folder");runtime.Name="VacuumRuntime";runtime.properties.VacuumVisuals="VacuumVisuals";runtime.Parent=scripts
local hud={gui=Instance.new("ScreenGui"),menu=Instance.new("Frame"),connections={},selected="Shop",notifications=0}
hud.gui.Parent=workspace
function hud:notifySale(text) self.notifications+=1;self.notification=text end
function hud:notifyBase(text) self.notification=text end
function hud:close() self.selected=nil;self.store:clear() end
hud.shop={viewport=function(_,parent)
 local world=Instance.new("WorldModel");world.Parent=parent;return world
end}
''')
module('moon/client','CosmeticShop')
module('moon/client','MonetizationShop')
parts.append(r'''
hud.store=modules.MonetizationShop.new(hud);advance(.1)
local body=Instance.new("Frame");body.AbsoluteSize=vec(480,340,0);body.Parent=hud.menu
hud.store:render(body);advance(.1)
hud.store:switch("COINS");advance(.1)
assert(#hud.store.cards==3)
for index,record in hud.store.cards do assert(record.button.Text=="UNAVAILABLE" and not record.button.Active) end
local prompts=#Market.prompts
hud.store.cards[1].button.Activated:Fire();advance(.1)
assert(#Market.prompts==prompts)
-- Different regional/personalized price, never the configured proposed price.
Market.products[tostring(Enum.InfoType.Product)..":"..small.ProductId]={IsForSale=true,PriceInRobux=17,Name="Small Coin Pack"}
Market.products[tostring(Enum.InfoType.GamePass)..":"..Config.Prismatic.GamePassId]={IsForSale=true,PriceInRobux=199,Name="PRISMATIC CYCLONE X"}
hud.store.catalog.cache={}
hud.store:switch("COINS");advance(.1)
assert(hud.store.cards[1].button.Text=="BUY · 17 ROBUX")
balance=a:GetAttribute("Coins")
hud.store.cards[1].button.Activated:Fire();advance(.1)
assert(Market.prompts[#Market.prompts].kind=="Product" and Market.prompts[#Market.prompts].id==small.ProductId)
Market.PromptProductPurchaseFinished:Fire(1,small.ProductId,true);advance(.1)
assert(a:GetAttribute("Coins")==balance,"Prompt completion must NEVER grant currency")
assert(deliver("small-ui",small.ProductId)==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(a:GetAttribute("Coins")==balance+500 and hud.notification=="+500 COINS")
local notifications=hud.notifications
assert(deliver("small-ui",small.ProductId)==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(hud.notifications==notifications)
Market.entitlements[1]={Owned=false,Active=false}
task.spawn(Entitlements.check,a);advance(2.1)
hud.store:switch("PREMIUM VACUUMS");advance(.3)
assert(hud.store.preview and not hud.store.preview.fallback)
local premium=hud.store.cards[1]
assert(premium.button.Text=="BUY · 199 ROBUX")
premium.button.Activated:Fire();advance(.1)
assert(Market.prompts[#Market.prompts].kind=="GamePass" and Market.prompts[#Market.prompts].id==Config.Prismatic.GamePassId)
Market.PromptGamePassPurchaseFinished:Fire(a,Config.Prismatic.GamePassId,false);advance(.1)
assert(a:GetAttribute("EquippedVacuumId")~="PRISMATIC")
Market.entitlements[1]={Owned=true,Active=true}
Market.PromptGamePassPurchaseFinished:Fire(a,Config.Prismatic.GamePassId,true);advance(.2)
assert(premium.button.Text=="OWNED" and premium.equip.Text=="EQUIP")
premium.equip.Activated:Fire();advance(.5)
assert(a:GetAttribute("EquippedVacuumId")=="PRISMATIC" and premium.equip.Text=="EQUIPPED")
for _,tab in {"CODES","MORE"} do
 hud.store:switch(tab)
 assert(#hud.store.cards==0 and not hud.store.preview)
 for _,child in hud.store.content:GetDescendants() do assert(not child:IsA("TextBox"),"No fake redemption backend") end
end
hud.store:switch("PREMIUM VACUUMS");hud:close();advance(.5)
body:GetPropertyChangedSignal("AbsoluteSize"):Fire() -- Closed panes must release resize callbacks.
assert(not hud.store.preview and #hud.store.cards==0)
-- Durable receipt history survives session replacement alongside ordinary progress.
local saved=store.records.player_1
local previous=saved.Coins
local released=Ledger.release(saved,saved.sessionId)
local loaded=Ledger.claim(released,"REJOIN",os.time()+1,1)
local replay=Ledger.receipt(loaded,"REJOIN","small-ui",small.ProductId,os.time()+2)
assert(replay.Coins==previous and replay.equipment.equipped~="PRISMATIC")
for _,pack in Config.CoinPacks do pack.ProductId=0 end
Config.Prismatic.GamePassId=0
hud.store:render(body);advance(.1)
hud.store:switch("COINS");advance(.1)
assert(#hud.store.cards==0 and hud.store.content:FindFirstChild("Unavailable"))
hud.store:switch("PREMIUM VACUUMS");advance(.1)
assert(#hud.store.cards==0 and not hud.store.preview)
print("PASS: unconfigured paid offers are hidden behind an unavailable message; no buy cards or premium advertisement/preview")
print("PASS: actual storefront tabs/close/preview cleanup, real-price query states, Product vs GamePass prompts, cancellation/finished events grant nothing, confirmed receipt notification, owned/equipped states and receipt reload")
''')
# Exercise the real HUD shell; storefront internals above were run unmodified.
module('moon/client','HUDModel')
module('moon/client','HUDLayout')
module('moon/shared','SettingsModel')
parts.append(r'''
local newInstance=Instance.new
Instance.new=function(class)
 local value=newInstance(class)
 if class=="BindableEvent" then
  value.Event=signal()
  value.Fire=function(self,...) self.Event:Fire(...) end
 end
 return value
end
''')
module('moon/client','ClientPreferences')
parts.append(r'''
services.SoundService=Instance.new("SoundService")
local menuMusic=Instance.new("Sound");menuMusic.Name="MenuMusic"
local motorAudio=Instance.new("Sound");motorAudio.Name="Drive"
function game:GetDescendants() return {menuMusic,motorAudio} end
game.DescendantAdded=signal()
''')
module('moon/client','AmbientMusic')
module('moon/client','AudioSettingsController')
parts.append(r'''
local constructor=Instance.new
Instance.new=function(class)
 local value=constructor(class);value.AbsoluteSize=vec(1280,720,0);return value
end
Glass.animate=function(object,properties) for key,value in properties do object[key]=value end end
Glass.progress=function(parent,name)
 local track=Instance.new("Frame");track.Name=name;track.Parent=parent;return function() end
end
local panelButton=Glass.button
Glass.button=function(...) local button=panelButton(...);button.InputBegan=signal();return button,function() end end
Theme.duration=function() return 0 end
Theme.Animation={Menu=.2}
Theme.preferences=function() return {reducedMotion=false,simple=false,transparency=1} end
modules.EquipmentShop={new=function() return {clear=function() end,render=function() end} end}
modules.MonetizationShop={new=function() return {clear=function() end,render=function(self) self.renders=(self.renders or 0)+1 end} end}
modules.StorageFeedback={new=function() return {update=function() end} end}
modules.MoonMapController={new=function() return {clear=function() end,render=function() end,refresh=function() end,guidance=function() end,radar={resize=function() end}} end}
modules.RobotUIController={new=function() return {clear=function() end,render=function() end} end}
modules.ProgressionUIController={new=function() return {clear=function() end,render=function() end,refresh=function() end} end}
modules.MissionUIController={new=function() return {clear=function() end,render=function() end} end}
modules.SellButtonController={start=function() end}
Enum.UserInputType=enum()
Enum.ScrollingDirection=enum()
local lastInput=Enum.UserInputType.Keyboard
function services.UserInputService:GetLastInputType() return lastInput end
local playerGui=Instance.new("PlayerGui");playerGui.Name="PlayerGui";playerGui.Parent=a
''')
module('moon/client','HUDIcons')
module('moon/client','WorkshopPrompts')
module('moon/client','WorkshopBasePreview')
module('moon/client','LiquidGlassHUD')
parts.append(r'''
services.UserInputService.TouchEnabled=true
local shell=modules.LiquidGlassHUD.get()
local current=a.Character:FindFirstChildOfClass("Tool")
if not current then current=Instance.new("Tool");current:SetAttribute("DustfallVacuum",true);current.Parent=a.Character end
local starts,stops=0,0
function current:Activate() starts+=1 end
function current:Deactivate() stops+=1 end
local finger=Instance.new("InputObject")
finger.UserInputType=Enum.UserInputType.Touch
assert(shell.clean.Visible)
for _,state in {Enum.UserInputState.End,Enum.UserInputState.Cancel} do
 finger.UserInputState=Enum.UserInputState.Begin
 shell.clean.InputBegan:Fire(finger)
 shell.clean.InputBegan:Fire(finger)
 assert(starts==stops+1)
 finger.UserInputState=state
 finger:GetPropertyChangedSignal("UserInputState"):Fire()
 assert(starts==stops)
end
shell.clean.InputBegan:Fire(finger)
services.UserInputService.WindowFocusReleased:Fire()
assert(starts==3 and stops==3)
print("PASS: touch Clean activates one equipped tool and releases on end, cancel and focus loss")
assert(menuMusic.SoundGroup.Volume==.8 and motorAudio.SoundGroup.Volume==1)
modules.ClientPreferences.set("MusicVolume",.4)
modules.ClientPreferences.set("EffectsVolume",.6)
assert(math.abs(menuMusic.SoundGroup.Volume-.4)<1e-6 and math.abs(motorAudio.SoundGroup.Volume-.6)<1e-6)
local lateMusic=Instance.new("Sound")
lateMusic:SetAttribute("DustfallAudioType","Music")
game.DescendantAdded:Fire(lateMusic)
assert(lateMusic.SoundGroup==menuMusic.SoundGroup)
print("PASS: actual AudioSettings grouping and independent volume updates, including a late sound")
assert(modules.LiquidGlassHUD.get()==shell and shell.gui.ResetOnSpawn==false,"HUD singleton/reset policy")
local icons=0
for _,object in shell.root:GetDescendants() do if object:IsA("TextButton") and object.Name=="Shop" then icons+=1 end end
assert(icons==1,"Expected one shop icon, found "..icons)
shell.shopIcon.Activated:Fire()
assert(shell.selected=="Shop" and shell.menu.Visible and shell.monetization.renders==1)
shell.shopIcon.Activated:Fire();advance(.01)
assert(shell.selected==nil and not shell.menu.Visible)
shell.shopIcon.Activated:Fire();a.CharacterAdded:Fire(a.Character)
assert(modules.LiquidGlassHUD.get()==shell)
shell:close()
lastInput=Enum.UserInputType.Gamepad1
services.GuiService.SelectedObject=shell.shopIcon
shell:open("Planets")
assert(services.GuiService.SelectedObject==shell.closeButton,"Menu did not move gamepad focus inside")
services.UserInputService.InputBegan:Fire({KeyCode=Enum.KeyCode.ButtonB})
assert(services.GuiService.SelectedObject==shell.shopIcon and shell.selected==nil,"Back did not restore gamepad focus")
print("PASS: actual HUD constructs exactly one bag button, same window toggles open/closed, singleton and ResetOnSpawn=false survive a character reset")
print("NOT TESTED: live Robux transactions, actual product IDs/regional offers, live refunds/trial expiry, native Studio GUI/input/mesh/audio/physics or cloud outages")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-monetization-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
