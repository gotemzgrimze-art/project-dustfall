"""Release policy, production onboarding and loading UI with engine/cloud doubles."""
from pathlib import Path
import subprocess
import tempfile
root=Path(__file__).resolve().parents[1]
bootstrap=(root/'tools/check_exploration.py').read_text().split("parts.append(r'''\nlocal State")[0]
exec(compile(bootstrap,str(root/'tools/check_exploration.py'),'exec'))
parts.append(r'''
local Economy,Ledger,Inventory=modules.EconomyService,modules.CoinLedger,modules.VacuumInventory
local a,rootA=newPlayer(5001,0)
Players.LocalPlayer=a;move(a,rootA,Vector3.yAxis)
''')
entry('dust/server','DustLayer.server')
entry('dust/server','Exploration.server')
entry('vacuum/server','Vacuum.server')
parts.append(r'''
advance(.5)
assert(a:GetAttribute('TutorialStep')==1 and a:GetAttribute('Coins')==0)
local remote=Replicated.DustfallVacuum.TutorialAction
local initialWrites=store.writes
remote.OnServerEvent:Fire(a,'Collect',999)
remote.OnServerEvent:Fire(a,'Complete');advance(.1)
assert(a:GetAttribute('TutorialStep')==1 and store.writes==initialWrites)
equip(a,a.Backpack:FindFirstChildOfClass('Tool'));frames(.1)
assert(a:GetAttribute('TutorialStep')==2)
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(a,true)
for tick=1,900 do
 if a:GetAttribute('Dust')>=10 then break end
 frames(1/60,function()
  move(a,rootA,vec((tick%100)*.001,1,-.05).Unit)
  if tick%10==0 then Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(a,true) end
 end)
end
Replicated.DustfallVacuum.VacuumIntent.OnServerEvent:Fire(a,false)
assert(a:GetAttribute('Dust')==10 and a:GetAttribute('TutorialStep')==3 and a:GetAttribute('TutorialCollected')==10)
assert(a:GetAttribute('CleanScore')==10)
modules.SellService.request(a);advance(.2)
assert(a:GetAttribute('Coins')==10 and a:GetAttribute('Dust')==0 and a:GetAttribute('TutorialStep')==4)
local built
task.spawn(function() built=Economy.build(a,'Floor') end);advance(.1)
assert(built.purchased.FloorBuilt and a:GetAttribute('TutorialStep')==4,'Saved purchase completed unfinished assembly')
-- Assembly boundary: the real Base service sets this flag after geometry finishes.
a:SetAttribute('FloorBuilt',true);Economy.tutorialEvent(a,'Floor')
assert(a:GetAttribute('TutorialStep')==5)
advance(1);remote.OnServerEvent:Fire(a,'Complete');advance(.1)
assert(a:GetAttribute('TutorialStep')==6 and a:GetAttribute('Coins')==10)
Players.PlayerRemoving:Fire(a);a.Parent=nil;advance(.2)
local saved=store.records.player_5001
local returning=newPlayer(5001,0);store.records.player_5001=saved
Players.PlayerAdded:Fire(returning);advance(.5)
assert(returning:GetAttribute('TutorialStep')==6 and returning:GetAttribute('Coins')==10)
local skip=newPlayer(5002,0);Players.PlayerAdded:Fire(skip);advance(.5)
remote.OnServerEvent:Fire(skip,'Skip');advance(.1)
assert(skip:GetAttribute('TutorialStep')==6 and store.records.player_5002.tutorial.skipped and skip:GetAttribute('Coins')==0)
assert(not pcall(Ledger.tutorial,{version=1,step=999,collected=0,skipped=false}))
local legacy=Ledger.claim({Coins=123,OtherField='kept'},'LEGACY',100,123)
assert(legacy.tutorial.step==6 and legacy.tutorial.skipped and legacy.Coins==123 and legacy.OtherField=='kept')
print('PASS: actual equip/10 dust/credit/1:1 sale, assembly boundary, explicit completion, skip, invalid payloads and rejoin; no tutorial rewards')
modules.EconomyConfig.SoloRelease=true
modules.EconomyConfig.AllowStudioMultiplayer=false
local first=newPlayer(6001,27)
local second=newPlayer(6002,35)
local kicked
second.Kick=function(_,message) kicked=message end
Inventory.add(first);task.spawn(Economy.open,first);advance(.1)
assert(Economy.ready(first))
Inventory.add(second);task.spawn(Economy.open,second);advance(.1)
assert(kicked and not Economy.ready(second) and store.records.player_6002.sessionId==nil)
task.spawn(Economy.close,first);advance(.1)
kicked=nil;task.spawn(Economy.open,second);advance(.1)
assert(kicked and not Economy.ready(second),'Used surface handed to another owner')
assert(#modules.DustService.cleanAt(rootA.Position,3,1,nil,{player=second,kind='Manual'})==0)
modules.EconomyConfig.SoloRelease=false
print('PASS: live solo admission precedes data/mask restoration, denies another owner without loading a profile, never reassigns a used shared surface')
local market=services.MarketplaceService
local extended=market.GetPassOwnershipAsync
market.GetPassOwnershipAsync=nil
local ownedId
market.UserOwnsGamePassAsync=function(_,userId,passId) ownedId={userId,passId};return true end
modules.MonetizationConfig.Prismatic.GamePassId=7654321
local verified
task.spawn(function() verified=modules.PassEntitlementService.check(returning) end);advance(.1)
assert(verified and ownedId[1]==returning.UserId and ownedId[2]==7654321)
market.UserOwnsGamePassAsync=function() error('Test outage') end
task.spawn(function() verified=modules.PassEntitlementService.check(returning) end);advance(.1)
assert(not verified and not returning:GetAttribute('PrismaticActive'))
market.GetPassOwnershipAsync=extended
print('PASS: documented UserOwnsGamePassAsync fallback verifies real user/pass identifiers; unavailable verification fails closed')
local UDim={new=function(...) return {...} end}
services.GuiService.PreferredTransparency=1
local Glass={panel=function(parent,name,size,position)
 local p=Instance.new('Frame');p.Name=name;p.Size=size;p.Position=position;p.Parent=parent;return p
end,text=function(parent,name,text,size,position)
 local p=Instance.new('TextLabel');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,button=function(parent,name,text,size,position)
 local p=Instance.new('TextButton');p.Name=name;p.Text=text;p.Size=size;p.Position=position;p.Parent=parent;return p
end,animate=function(object,properties) for key,value in properties do object[key]=value end end}
modules.GlassComponents=Glass

''')
parts.append(r'''
function services.RunService:IsStudio() return true end
local respawnReports={}
local nativePrint=print
local function print(message)
 if message:find("[Dustfall respawn ",1,true)==1 then table.insert(respawnReports,message) else nativePrint(message) end
end
''')
module('moon/client','LiquidGlassTheme')
module('moon/client','HUDLayout')
module('moon/client','ReleaseUI')
parts.append(r'''
local guest=newPlayer(7001,0);Players.LocalPlayer=guest
local pg=Instance.new('PlayerGui');pg.Name='PlayerGui';pg.Parent=guest
local root=guest.Character.HumanoidRootPart
local waypoint={set=function(self,name,position) self.active={Name=name,Position=position} end,clear=function(self) self.active=nil end}
local hud={selected=nil,layout=modules.HUDLayout.calculate(360,640,true,1),interfaceScale={Scale=1},map={waypoint=waypoint},notifyBase=function(self,text) self.message=text end}
local welcome=modules.ReleaseUI.loading();welcome.root.AbsoluteSize=vec(360,640,0);welcome:attach(hud)
advance(.1)
assert(not welcome.loaded and welcome.status.Text:find('saved progress',1,true))
for _,screen in {{320,480},{390,844},{844,350},{768,1024},{1366,768},{1920,1080}} do
 local w,h=table.unpack(screen)
 welcome.root.AbsoluteSize=vec(w,h,0);advance(.3)
 local card,moon,brand=welcome.panel,welcome.moon,welcome.brand
 assert(card.Size[1]<=w-24 and card.Position[4]+card.Size[2]<=h)
 assert(brand.Position[1]>=0 and brand.Position[1]+brand.Size[1]<=w)
 assert(brand.Position[2]+brand.Size[2]<=welcome.subtitle.Position[2])
 local bottom=if welcome.operations.Visible then welcome.operations else welcome.subtitle
 assert(moon.Position[1]>=0 and moon.Position[1]+moon.Size[1]<=w)
 assert(moon.Position[2]+moon.Size[2]<=card.Position[4])
 assert(brand.Position[1]+brand.Size[1]<=moon.Position[1] or bottom.Position[2]+bottom.Size[2]<=moon.Position[2],"Brand overlaps Moon at "..w)
end
welcome.root.AbsoluteSize=vec(360,640,0)
print("PASS: production loading composition fits six phone, tablet and desktop sizes")
advance(46)
assert(welcome.dismiss.Visible and welcome.detail.Text:find('Still waiting',1,true))
welcome.dismiss.Activated:Fire();assert(welcome.panel.Visible~=false and welcome.moon.Visible==false)
workspace:SetAttribute('DustfallBootError','Test terrain failure');advance(.3)
assert(welcome.status.Text:find('failed',1,true))
workspace:SetAttribute('DustfallBootError',nil)
guest:SetAttribute('CoinsReady',true);advance(.3)
assert(welcome.status.Text:find('cleaned ground',1,true))
guest:SetAttribute('CleaningRestoreFailed',true);advance(.3)
assert(not welcome.loaded and welcome.status.Text:find('restoration failed',1,true) and welcome.detail.Text:find('Rejoin',1,true))
guest:SetAttribute('CleaningRestoreFailed',nil)
guest:SetAttribute('AvatarStartupStatus','Recovering');advance(.3)
assert(not welcome.loaded and welcome.status.Text:find('RECOVERING',1,true))
guest:SetAttribute('AvatarStartupStatus','Failed');advance(.3)
assert(not welcome.loaded and welcome.status.Text:find('Avatar setup failed',1,true) and welcome.detail.Text:find('Rejoin',1,true))
guest:SetAttribute('AvatarStartupStatus',nil)
guest:SetAttribute('CleaningReady',true);root:SetAttribute('PlanetControllerReady',true)
guest:SetAttribute('TutorialStep',1);advance(.5)
assert(not welcome.loaded and welcome.status.Text:find('FINALIZING',1,true))
welcome.controllersReady=true;advance(.3)
assert(welcome.loaded and welcome.tutorial.Visible and welcome.status.Text=='READY FOR DEPLOYMENT')
local function timing(character)
 local now=os.clock()
 character:SetAttribute('StudioAvatarStartedAt',now-.5)
 character:SetAttribute('StudioAvatarControllerAt',now-.25)
 character:SetAttribute('StudioAvatarControlsAt',now-.1)
 character:SetAttribute('StudioAvatarVacuumAt',now)
end
timing(guest.Character)
guest:SetAttribute('EquippedVacuumId','MK1')
guest.Character:SetAttribute('StudioAvatarVacuumId','MK2')
advance(.3)
assert(#respawnReports==0,'An old vacuum cannot satisfy playable diagnostics')
guest.Character:SetAttribute('StudioAvatarVacuumId','MK1')
guest:SetAttribute('EquipmentChanging',true);advance(.3)
assert(#respawnReports==0,'An unresolved swap cannot satisfy playable diagnostics')
guest:SetAttribute('EquipmentChanging',false);advance(.8)
assert(#respawnReports==1 and respawnReports[1]:find('playable observed',1,true))
local respawn=Instance.new('Model');respawn.Parent=workspace
local respawnHumanoid=Instance.new('Humanoid');respawnHumanoid.Parent=respawn
local respawnRoot=Instance.new('Part');respawnRoot.Name='HumanoidRootPart';respawnRoot.Parent=respawn
respawnRoot:SetAttribute('PlanetControllerReady',true)
timing(respawn)
respawn:SetAttribute('StudioAvatarVacuumId','MK1')
respawnHumanoid.Health=0
guest.Character=respawn;advance(.3)
assert(#respawnReports==1 and welcome.loaded,'A dead respawn cannot report playable or reopen the initial screen')
respawnHumanoid.Health=100;advance(.8)
assert(#respawnReports==2 and welcome.loaded,'A ready replacement reports playable once')

guest:SetAttribute('AvatarStartupStatus','Failed');advance(.3)
assert(hud.message:find('Rejoin',1,true))
guest:SetAttribute('AvatarStartupStatus',nil)
services.UserInputService.TouchEnabled=true
guest:SetAttribute('TutorialStep',2);guest:SetAttribute('TutorialCollected',4);advance(.3)
assert(welcome.tutorial.Instruction.Text:find('Clean touch button',1,true) and welcome.tutorial.Instruction.Text:find('4 / 10',1,true))
welcome.tutorial.CollapseTutorial.Activated:Fire();advance(.3)
assert(not welcome.tutorial.Instruction.Visible)
welcome.tutorial.CollapseTutorial.Activated:Fire();advance(.3)
assert(welcome.tutorial.Instruction.Visible)
local saleRequests=0
hud.requestDustSale=function() saleRequests+=1;return true end
guest:SetAttribute('TutorialStep',3);advance(.3)
assert(welcome.tutorial.Guide.Text=='SELL DUST')
welcome.tutorial.Guide.Activated:Fire()
assert(saleRequests==1,'Tutorial must delegate to the existing sale controller')
local base=Instance.new('Model');base.Name='TutorialPlot';base:SetAttribute('OwnerUserId',guest.UserId);base.Parent=bases
local pad=Instance.new('Part');pad.Name='PressureSurface';pad.CFrame=CFrame.new(0,603,10);pad.Parent=base
hud.map.snapshot=nil
guest:SetAttribute('TutorialStep',4);advance(.3)
assert(welcome.tutorial.Guide.Text=='MARK FLOOR PAD')
welcome.tutorial.Guide.Activated:Fire()
assert(waypoint.active and waypoint.active.Position==pad.Position,'Floor guidance must work without a radar snapshot')
base:Destroy()
guest:SetAttribute('TutorialStep',6);advance(.3)
assert(waypoint.active==nil and not welcome.tutorial.Visible and hud.message:find('TUTORIAL COMPLETE',1,true))
welcome.gui:Destroy();advance(.4)
local firstWelcome=modules.ReleaseUI.loading()
local secondWelcome=modules.ReleaseUI.loading()
local count=0;for _,child in pg:GetChildren() do if child.Name=='DustfallWelcome' then count+=1 end end
assert(count==1 and firstWelcome.gui.Parent==nil and secondWelcome.gui.ResetOnSpawn==false)
secondWelcome.gui:Destroy()
print('PASS: loading waits for data/restoration/controller, explicit prolonged wait/terrain failure, tutorial shared sale action, local pad waypoint, touch text, collapse and cleanup; no fake percentage')
print('NOT TESTED: native Roblox boot/matchmaking/input, workshop layout/readability, live cloud or physics')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-release-check-') as directory:
    harness=Path(directory)/'check.luau';harness.write_text('\n'.join(parts))
    result=subprocess.run([str(args.luau_dir/'luau'),str(harness)])
    if result.returncode: Path('/tmp/dustfall-release-failed.luau').write_text(harness.read_text())
    result.check_returncode()
