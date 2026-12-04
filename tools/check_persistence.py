"""Production profile autosave/final-save/reconciliation tests with explicit engine doubles.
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
 ('base/shared',['RobotDefinitions','RobotState','BaseConfig']),('vacuum/shared',['CosmeticDefinitions','EquipmentDefinitions','MonetizationConfig','MissionDefinitions','MissionState','VacuumConfig','EconomyConfig','CollectionBudget']),
 ('events/shared',['EventDefinitions'])]:
    for name in names:module(folder,name)
for kind in ['MK1','MK3','Prismatic']:
 for path in sorted((root/'src/vacuum/shared').glob(kind+'Geometry_*.luau')):module('vacuum/shared',path.stem)
 module('vacuum/shared',kind+'Geometry')
for folder,names in [('dust/server',['DustService']),('vacuum/server',['VacuumInventory','CoinLedger','EconomyService','CosmeticPassConfig','CosmeticService','SellService','VacuumModel','PassEntitlementService','EquipmentService','MissionService','ProgressionService']),('dust/server',['CleaningStatisticsService'])]:
    for name in names:module(folder,name)
parts.append(r'''
local Economy,Inventory,Ledger=modules.EconomyService,modules.VacuumInventory,modules.CoinLedger
local State,Index=modules.CleaningState,modules.CleaningSurfaceIndex
local Config=modules.EconomyConfig
assert(Config.AutosaveSeconds==60 and Config.RefreshSeconds<Config.LeaseSeconds)
local a,rootA=newPlayer(101,123)
local b,rootB=newPlayer(810,50)
local profile=store.records.player_101
profile.Extra={kept='old field'}
profile.equipment={version=1,equipped='MK3',owned={MK1=true,MK3=true}}
profile.progression={version=1,totalXP=1000,collectionXP=900}
profile.robots={version=1,owned={R1={level=1,collected=12,delivered=0}}}
profile.base={version=1,ownerId=101,purchased={FloorBuilt=true},levels={Floor=1},expansions={}}
Players.LocalPlayer=a
''')
entry('dust/server','DustLayer.server')
entry('dust/server','Exploration.server')
entry('vacuum/server','Vacuum.server')
parts.append(r'''
advance(.6)
assert(a:GetAttribute('CoinsReady') and a:GetAttribute('Dust')==0 and a:GetAttribute('DustCapacity')==150)
assert(a:GetAttribute('TotalXP')==1000 and Economy.base(a).purchased.FloorBuilt)
assert(a:GetAttribute('RobotCargo')==12 and a:GetAttribute('CleanScore')==912)
local Dust=modules.DustService
local function collect(player,direction,count)
 local _,point=modules.DustSurface.sample(direction.Unit)
 local cells=Dust.cleanAt(point,7,count,nil,{player=player,kind='Manual'})
 assert(#cells==count)
 Inventory.collect(player,#cells)
 Economy.collectXP(player,#cells)
 Economy.collectMission(player,#cells)
 assert(Dust.confirm(player,cells,'Manual'))
 return cells
end
local writes=store.writes
local cells=collect(a,vec(.12,1,.03),10)
collect(b,vec(-.1,1,.05),4)
assert(store.writes==writes and a:GetAttribute('Dust')==10)
advance(58)
assert(store.writes==writes,'Collection generated per-cell saves')
advance(4)
assert(store.records.player_101.inventory.collected==10 and store.records.player_810.inventory.collected==0)
assert(store.records.player_101.inventory.sold==0 and store.records.player_101.progression.totalXP==1010)
assert(State.surface(store.records.player_101.cleaning).units==10 and store.records.player_101.Extra.kept=='old field')
advance(10)
assert(store.records.player_810.inventory.collected==4,'Staggered second autosave missing')
print('PASS: actual 60-second staggered dirty saves, no per-dust writes, legacy migration preserves Coins/XP/equipment/base/robots/unknown fields, atomic masks + inventory + XP')

-- Two saves cannot overlap; collection arriving during a yield remains dirty.
local update=store.UpdateAsync
local inflight,peak=0,0
function store:UpdateAsync(key,transform)
 inflight+=1;peak=math.max(peak,inflight);task.wait(.2)
 local result=update(self,key,transform);inflight-=1;return result
end
local first,second,why
collect(a,vec(.15,1,.09),3)
task.spawn(function() first=Economy.save(a) end);advance(.05)
task.spawn(function() second,why=Economy.save(a) end)
collect(a,vec(.17,1,.12),2);advance(.3)
assert(first and second==false and why=='Busy' and peak==1)
assert(store.records.player_101.inventory.collected==13 and a:GetAttribute('Dust')==15)
store.UpdateAsync=update
task.spawn(Economy.save,a);advance(.1)
assert(store.records.player_101.inventory.collected==15 and store.records.player_101.progression.totalXP==1015)

-- Budget starvation defers writes, bounded failure stays dirty, later retry saves.
local budgets=services.DataStoreService.GetRequestBudgetForRequestType
services.DataStoreService.GetRequestBudgetForRequestType=function() return 0 end
collect(a,vec(.2,1,.15),1)
writes=store.writes
local success
task.spawn(function() success=Economy.save(a) end);advance(13)
assert(success==false and store.writes==writes and a:GetAttribute('SaveStatus')~='Saved')
services.DataStoreService.GetRequestBudgetForRequestType=budgets
task.spawn(Economy.save,a);advance(.1)
assert(store.records.player_101.inventory.collected==16 and a:GetAttribute('SaveStatus')=='Saved')
print('PASS: per-profile save lock, concurrent collection retention, both request budgets, bounded budget timeout and dirty retry')

-- Leave while a sale committed but all three responses were lost. Final save
-- must not restore that sold dust even though the live inventory still shows it.
local Sell=modules.SellService
local lost=3
function store:UpdateAsync(key,transform)
 local result=update(self,key,transform)
 if lost>0 then lost-=1;error('Injected committed response lost') end
 return result
end
Sell.request(a);advance(1.6)
assert(store.records.player_101.Coins==139 and a:GetAttribute('Dust')==16 and a:GetAttribute('SellingDust'))
assert(store.records.player_101.inventory.sold==16)
Players.PlayerRemoving:Fire(a);a.Parent=nil;advance(.5)
assert(store.records.player_101.sessionId==nil and store.records.player_101.inventory.sold==16)
store.UpdateAsync=update
local saved=store.records.player_101
local returning,newRoot=newPlayer(101,0);store.records.player_101=saved
Players.PlayerAdded:Fire(returning);advance(.5)
assert(returning:GetAttribute('Coins')==139 and returning:GetAttribute('Dust')==0)
assert(returning:GetAttribute('EquippedVacuumId')=='MK3' and returning:GetAttribute('CleanScore')==928)
Sell.request(returning);advance(.1);assert(returning:GetAttribute('Coins')==139)

-- Unsold dust survives normal leave/rejoin (and respawn retains the same record).
collect(returning,vec(.24,1,.18),7)
local dustBefore=returning:GetAttribute('Dust')
returning.CharacterAdded:Fire(returning.Character);advance(.1)
assert(returning:GetAttribute('Dust')==dustBefore)
Players.PlayerRemoving:Fire(returning);returning.Parent=nil;advance(.5)
saved=store.records.player_101
assert(saved.inventory.collected-saved.inventory.sold==7)
local again,againRoot=newPlayer(101,0);store.records.player_101=saved
Players.PlayerAdded:Fire(again);advance(.5)
assert(again:GetAttribute('Dust')==7 and again:GetAttribute('Coins')==139)
print('PASS: lost sale responses + leave/reconnect cannot resell cargo, unsold handheld dust persists, respawn preserves it, premium/regular selection data remain separate from pass ownership')

-- A final release response can be lost, too. Retrying it is idempotent.
lost=1
function store:UpdateAsync(key,transform)
 local result=update(self,key,transform)
 if lost>0 then lost-=1;error('Lost final release response') end
 return result
end
local closed,closedTogether
task.spawn(function() closed=Economy.close(b) end);advance(.1)
task.spawn(function() closedTogether=Economy.close(b) end);advance(1)
assert(closed and closedTogether and store.records.player_810.sessionId==nil)
store.UpdateAsync=update

-- Another server cannot claim before the lease; stale writers cannot save after takeover.
local old=store.records.player_101
local rejected,reason=Ledger.claim(old,'OTHER',os.time(),101)
assert(not rejected and reason=='SessionBusy')
local nextSession=Ledger.claim(old,'OTHER',old.leaseUntil+1,101)
store.records.player_101=nextSession
collect(again,vec(.27,1,.2),1)
task.spawn(function() success=Economy.save(again) end);advance(.1)
assert(not success and not Economy.ready(again) and store.records.player_101.sessionId=='OTHER')
assert(store.records.player_101.inventory.collected==23,'Stale session overwrote newer profile')
print('PASS: final release response-loss retry, lease exclusion/takeover and stale-writer rejection')

-- Corrupt and future schemas are never replaced with defaults.
local corrupt,corruptRoot=newPlayer(999,444)
store.records.player_999.inventory={version=1,collected=1,sold=2}
Players.PlayerAdded:Fire(corrupt);advance(2)
assert(not corrupt:GetAttribute('CoinsReady') and store.records.player_999.Coins==444)
assert(store.records.player_999.inventory.sold==2)

-- Native JSONEncode is enforced before each production commit. Measure a full
-- Moon fixture through the test encoder and emit JSON for independent Python sizing.
local full=Ledger.claim({Coins=1},'FULL',100,1)
local mask={};for id=1,6144 do mask[tostring(id)]=string.rep('f',64) end
full.cleaning.manual=Index.Total
full.cleaning.surfaces[Index.Key]={masks=mask,regions=table.clone(Index.Totals),units=Index.Total,exempt=0,paid={}}
local encoded=services.HttpService:JSONEncode(full)
assert(#encoded<500000 and #encoded<Config.MaxProfileBytes)
print('FULL_MOON_PROFILE_JSON='..encoded)
local encode=services.HttpService.JSONEncode
services.HttpService.JSONEncode=function() return string.rep('x',Config.MaxProfileBytes+1) end
local sized,szroot=newPlayer(1001,89)
Players.PlayerAdded:Fire(sized);advance(2)
assert(not sized:GetAttribute('CoinsReady') and store.records.player_1001.Coins==89 and store.records.player_1001.sessionId==nil)
services.HttpService.JSONEncode=encode
print('PASS: corrupt-profile fail-closed, measured complete-Moon profile fits one atomic key, oversized updates rejected without truncating/overwriting data')

-- Premium preferences are persisted without trusting saved ownership. A current
-- denial restores the ordinary vacuum and preserves overfull earned inventory.
local premiumConfig=modules.MonetizationConfig
premiumConfig.Prismatic.GamePassId=7654321 -- isolated test ID, never production config.
local trial,trialRoot=newPlayer(1003,0)
store.records.player_1003.equipment={version=1,equipped='MK1',preferred='PRISMATIC',owned={MK1=true}}
store.records.player_1003.inventory={version=1,collected=100,sold=0}
services.MarketplaceService.entitlements[1003]={Owned=false,Active=true}
Players.PlayerAdded:Fire(trial);advance(.5)
assert(trial:GetAttribute('EquippedVacuumId')=='PRISMATIC' and trial:GetAttribute('DustCapacity')==1200 and trial:GetAttribute('Dust')==100)
assert(not store.records.player_1003.equipment.owned.PRISMATIC)
local denied,deniedRoot=newPlayer(1004,0)
store.records.player_1004.equipment={version=1,equipped='MK1',preferred='PRISMATIC',owned={MK1=true,PRISMATIC=true}}
store.records.player_1004.inventory={version=1,collected=100,sold=0}
services.MarketplaceService.entitlements[1004]={Owned=false,Active=false}
Players.PlayerAdded:Fire(denied);advance(.5)
assert(denied:GetAttribute('EquippedVacuumId')=='MK1' and denied:GetAttribute('DustCapacity')==30 and denied:GetAttribute('Dust')==100)
assert(not store.records.player_1004.equipment.owned.PRISMATIC and Inventory.room(denied)==0)
Sell.request(denied);advance(.1)
assert(denied:GetAttribute('Dust')==0 and denied:GetAttribute('Coins')==100)
print('PASS: preferred premium reload rechecks current pass/trial entitlement, saved premium-owned flags confer nothing, denied entitlement preserves overfull dust for a legitimate 1:1 sale')

-- A confirmed event grant uses the live profile, updates visible balances and
-- cannot pay again when its durable instance/tier identifier is retried.
local rewarded,rewardedRoot=newPlayer(1008,5)
Players.PlayerAdded:Fire(rewarded);advance(.5)
assert(Economy.queueEventReward(rewarded,'event-instance-live-1008','SupplyPod','Complete',200,100))
assert(Economy.eventReward(rewarded,'event-instance-live-1008','SupplyPod','Complete',200,100))
assert(rewarded:GetAttribute('Coins')==205 and rewarded:GetAttribute('TotalXP')==100)
assert(Economy.eventReward(rewarded,'event-instance-live-1008','SupplyPod','Complete',200,100))
assert(rewarded:GetAttribute('Coins')==205 and rewarded:GetAttribute('TotalXP')==100)
assert(store.records.player_1008.events.completed.SupplyPod==1)
assert(Economy.close(rewarded)==true)
print('PASS: live event reward changes Coins/XP once, clears pending grant, survives close and rejects replay credit')

-- The owner dispatcher calls these existing profile transactions only after
-- authorization. Exercise their durable transforms and conservation rules.
local adminPlayer,adminRoot=newPlayer(1009,10)
Players.PlayerAdded:Fire(adminPlayer);advance(.5)
assert(Economy.adminAction(adminPlayer,'admin-1009-0001','CoinsAdd',100))
assert(Economy.adminAction(adminPlayer,'admin-1009-0001','CoinsAdd',100))
assert(adminPlayer:GetAttribute('Coins')==110)
assert(Economy.adminAction(adminPlayer,'admin-1009-0002','XPAdd',1000))
assert(Economy.adminAction(adminPlayer,'admin-1009-0003','VacuumGrant','MK3'))
assert(Economy.equipment(adminPlayer).owned.MK3)
assert(Economy.adminAction(adminPlayer,'admin-1009-0004','BaseGrant','Walls')==nil)
for index,id in {'Floor','Walls','Roof','Collector','Garage'} do
 assert(Economy.adminAction(adminPlayer,'admin-1009-base-'..index,'BaseGrant',id))
end
assert(Economy.adminAction(adminPlayer,'admin-1009-robot','RobotGrant','R1'))
assert(Economy.robots(adminPlayer).owned.R1)
collect(adminPlayer,vec(.31,1,.2),2)
assert(Economy.adminAction(adminPlayer,'admin-1009-low-xp','XPSet',0)==nil)
assert(Economy.adminAction(adminPlayer,'admin-1009-level','LevelSet',5))
local cleanBefore=adminPlayer:GetAttribute('CleanScore')
local missionBefore=Economy.missions(adminPlayer).progress
assert(Economy.adminDust(adminPlayer,20))
assert(adminPlayer:GetAttribute('Dust')==20 and adminPlayer:GetAttribute('CleanScore')==cleanBefore)
assert(Economy.missions(adminPlayer).progress==missionBefore)
assert(Economy.close(adminPlayer)==true)
local adminSaved=store.records.player_1009
assert(adminSaved.Coins==110 and adminSaved.inventory.collected-adminSaved.inventory.sold==20)
assert(adminSaved.base.purchased.GarageBuilt and adminSaved.robots.owned.R1 and adminSaved.equipment.owned.MK3)
assert(State.surface(adminSaved.cleaning).units==2 and adminSaved.progression.totalXP==modules.LevelConfig.threshold(5))
local adminAgain,adminAgainRoot=newPlayer(1009,0);store.records.player_1009=adminSaved
Players.PlayerAdded:Fire(adminAgain);advance(.5)
assert(adminAgain:GetAttribute('Coins')==110 and adminAgain:GetAttribute('Dust')==20 and adminAgain:GetAttribute('CleanScore')==cleanBefore)
print('PASS: durable admin Coins/XP/equipment/base/robot grants, replay idempotency, prerequisite rejection, earned-XP floor, dust adjustment without Clean Score or mission progress, close/rejoin')

-- Exhausted final-save retries must log failure, preserve the last durable
-- profile and leave its lease intact instead of advertising success.
local doomed,doomedRoot=newPlayer(1005,77)
Players.PlayerAdded:Fire(doomed);advance(.5)
collect(doomed,vec(.35,1,.24),2)
assert(Economy.queueEventReward(doomed,'event-instance-close-1005','DustSurge','Complete',100,50))
function store:UpdateAsync(key,transform)
 if key=='player_1005' then error('Injected prolonged final-save outage') end
 return update(self,key,transform)
end
local finalResult,concurrentResult,finalReason,concurrentReason
local attempts=0
local failingUpdate=store.UpdateAsync
function store:UpdateAsync(key,transform)
 if key=='player_1005' then attempts+=1 end
 return failingUpdate(self,key,transform)
end
task.spawn(function() finalResult,finalReason=Economy.close(doomed) end);advance(.1)
task.spawn(function() concurrentResult,concurrentReason=Economy.close(doomed) end);advance(2)
assert(finalResult==false and store.records.player_1005.Coins==77)
assert(concurrentResult==false and concurrentReason==finalReason)
assert(attempts==Config.MaxSaveAttempts,'Overlapping callers started conflicting saves')
assert(Economy.close(doomed)==false,'A repeated close must retain the failed result')
assert(store.records.player_1005.inventory.collected==0 and store.records.player_1005.sessionId~=nil)
assert(doomed:GetAttribute('SaveStatus')~='Saved')
local logged=false
for _,message in warnings do if message:find('final save NOT confirmed for 1005',1,true) then logged=true end end
assert(logged)
Players.PlayerRemoving:Fire(doomed);doomed.Parent=nil
store.UpdateAsync=update
advance(Config.SaveRetrySeconds+1)
assert(store.records.player_1005.sessionId==nil and store.records.player_1005.inventory.collected==2)
assert(State.surface(store.records.player_1005.cleaning).units==2)
assert(store.records.player_1005.progression.collectionXP==2 and store.records.player_1005.progression.totalXP==52)
assert(store.records.player_1005.Coins==177)
assert(store.records.player_1005.events.grants['event-instance-close-1005:Complete'])
assert(Economy.close(doomed)==true,'Confirmed background retry result was not retained')
assert(finalResult==false and concurrentResult==false,'Later success changed an earlier attempt result')
print('PASS: overlapping/repeated failed closes return false, retain frozen inventory/XP/masks and queued event rewards, then commit each queued reward once during confirmed retry')

-- Terminal loss of the lease differs from a retryable DataStore failure.
local displaced=newPlayer(1015,77)
Players.PlayerAdded:Fire(displaced);advance(.5)
assert(Economy.ready(displaced) and Economy.cleaning(displaced))
store.records.player_1015.sessionId="replacement-session"
local closed,reason=Economy.close(displaced)
assert(closed==false and reason=="SessionLost" and Economy.cleaning(displaced)==nil)
assert(store.records.player_1015.sessionId=="replacement-session" and store.records.player_1015.Coins==77)
local repeated,repeatReason=Economy.close(displaced)
assert(not repeated and repeatReason==reason)
print('PASS: loss of lease preserves replacement profile, frees obsolete snapshot and retains failed close result')

-- Normal shutdown waits for all profiles concurrently and includes unbanked cargo.
local endPlayer,endRoot=newPlayer(1002,17)
Players.PlayerAdded:Fire(endPlayer);advance(.5)
collect(endPlayer,vec(.3,1,.2),3)
local shutdownFailure=newPlayer(1006,91)
Players.PlayerAdded:Fire(shutdownFailure);advance(.5)
collect(shutdownFailure,vec(.4,1,.27),1)
assert(shutdown)
local activeByKey,peakByKey={},{}
function store:UpdateAsync(key,transform)
 activeByKey[key]=(activeByKey[key] or 0)+1
 peakByKey[key]=math.max(peakByKey[key] or 0,activeByKey[key])
 task.wait(.2)
 activeByKey[key]-=1
 if key=='player_1006' then error('Injected shutdown outage') end
 return update(self,key,transform)
end
local removalResult,failedRemoval
Players.PlayerRemoving:Fire(endPlayer)
Players.PlayerRemoving:Fire(shutdownFailure)
task.spawn(function() removalResult=Economy.close(endPlayer) end)
task.spawn(function() failedRemoval=Economy.close(shutdownFailure) end)
task.spawn(shutdown);advance(25)
assert(removalResult==true and Economy.close(endPlayer)==true)
assert(failedRemoval==false and Economy.close(shutdownFailure)==false)
assert(store.records.player_1006.sessionId~=nil and store.records.player_1006.inventory.collected==0)
assert(store.records.player_1006.Coins==91)
for _,peak in peakByKey do assert(peak==1,'Shutdown/removal started conflicting profile writes') end
assert(store.records.player_1002.sessionId==nil and store.records.player_1002.inventory.collected==3)
assert(store.records.player_1002.Coins==17)
assert(store.records.player_1002.progression.collectionXP==3 and State.surface(store.records.player_1002.cleaning).units==3)
print('PASS: PlayerRemoving overlaps actual BindToClose with one write per profile, consistent true/false outcomes under success/outage, durable inventory/XP/masks, no offline Coins')
print('NOT TESTED: native Roblox DataStore/JSON serialization, live server handoff/shutdown timing, service outages, Studio visuals/physics or real Marketplace transactions')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-persistence-check-') as directory:
    harness=Path(directory)/'check.luau'
    harness.write_text('\n'.join(parts))
    result=subprocess.run([str(args.luau_dir/'luau'),str(harness)],capture_output=True,text=True)
    lines=[]
    for line in result.stdout.splitlines():
        if line.startswith('FULL_MOON_PROFILE_JSON='):
            import json
            value=json.loads(line.split('=',1)[1])
            compact=json.dumps(value,separators=(',',':'),ensure_ascii=True).encode('utf-8')
            print(f'PASS: independently serialized full-Moon profile = {len(compact):,} bytes; 6,144 masks, 1,572,864 cells; limit 4,194,304')
            assert len(compact)<500000
        else: print(line)
    if result.stderr: print(result.stderr)
    if result.returncode:
        Path('/tmp/dustfall-persistence-failed.luau').write_text(harness.read_text())
        raise SystemExit(result.returncode)
