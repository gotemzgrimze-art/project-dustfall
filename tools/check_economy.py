"""Execute production inventory, ledger, economy and selling modules.

The scheduler, remotes and DataStore below are test doubles, not Roblox Studio.
They deliberately replay UpdateAsync callbacks and drop committed responses.
"""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument('--luau-dir', type=Path, required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
tree = ast.parse((root/'tools/check_moon.py').read_text())
prefix = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
              and any(isinstance(t, ast.Name) and t.id == 'prefix' for t in n.targets))
parts = [prefix, '''
game.GetService=function() return {DustfallVacuum=script.Parent,DustfallBase=script.Parent,DustfallDust=script.Parent,DustfallMoon=script.Parent} end
local vectorFrame=CFrame.new
CFrame.new=function(x,y,z) return vectorFrame(if type(x)=="number" then vec(x,y or 0,z or 0) else x) end
''']
for name, folder, directory in [('PlanetConfig','moon','shared'),('PlanetSurfaceUtilities','moon','shared'),('PlanetRegionGenerator','moon','shared'),('DustConfig','dust','shared'),('DustGrid','dust','shared'),('MapConfig','dust','shared'),('CleaningSurfaceIndex','dust','shared'),('CleaningState','dust','shared'),('ProgressionUnlocks','vacuum','shared'),('LevelConfig','vacuum','shared'),('RobotDefinitions','base','shared'),('RobotState','base','shared'),('BaseConfig','base','shared'), ('BaseRules','base','shared'),
                        ('CosmeticDefinitions','vacuum','shared'), ('EquipmentDefinitions','vacuum','shared'), ('MonetizationConfig','vacuum','shared'), ('MissionDefinitions','vacuum','shared'), ('MissionState','vacuum','shared'), ('VacuumConfig','vacuum','shared'), ('EconomyConfig','vacuum','shared'),
                        ('CoinLedger','vacuum','server'), ('VacuumInventory','vacuum','server')]:
    source = (root/f'src/{folder}/{directory}/{name}.luau').read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
-- JSON double for data-only ASCII fixtures, not native HttpService verification.
local function jsonEncode(value)
 local kind=type(value)
 if kind=="nil" then return "null" end
 if kind=="string" then return string.format('%q',value) end
 if kind~="table" then return tostring(value) end
 local array=#value>0
 local result={}
 if array then for i=1,#value do table.insert(result,jsonEncode(value[i])) end
 else for key,item in value do table.insert(result,jsonEncode(tostring(key))..":"..jsonEncode(item)) end end
 return (if array then "[" else "{")..table.concat(result,",")..(if array then "]" else "}")
end

Enum.DataStoreRequestType={StandardRead="Read",StandardWrite="Write"}
local Ledger,Inventory,Config=modules.CoinLedger,modules.VacuumInventory,modules.EconomyConfig
assert(Config.DUST_TO_COIN_RATE==1 and modules.VacuumConfig.Capacity==30)
local record=Ledger.claim(nil,"A",100)
assert(record.Coins==0 and record.schemaVersion==1)
local saved={Coins=125,OtherProgress={level=4}}
record=Ledger.claim(saved,"A",100)
assert(saved.sessionId==nil and saved.Coins==125 and record.OtherProgress.level==4)
record=Ledger.inventoryProgress(record,"A",{version=1,collected=24,sold=0})
local sold=Ledger.sell(record,"A",1,24,101)
assert(sold.Coins==149 and record.Coins==125)
assert(Ledger.sell(sold,"A",1,24,102).Coins==149)
assert(not pcall(Ledger.sell,sold,"A",1,23,102))
local rejected,why=Ledger.sell(sold,"A",3,24,102)
assert(not rejected and why=="SequenceMismatch")
rejected,why=Ledger.claim(sold,"B",102)
assert(not rejected and why=="SessionBusy")
local taken=Ledger.claim(sold,"B",1000)
rejected,why=Ledger.sell(taken,"A",1,24,1001)
assert(not rejected and why=="SessionLost" and taken.Coins==149)
taken=Ledger.inventoryProgress(taken,"B",{version=1,collected=25,sold=24})
assert(Ledger.sell(taken,"B",1,1,1002).Coins==150)
local released=Ledger.release(sold,"A")
assert(released.Coins==149 and released.sessionId==nil)
for _,amount in {0,-1,.5,math.huge,0/0} do assert(not pcall(Ledger.sell,record,"A",1,amount,101)) end
for _,value in {{Coins=-1},{Coins="125"},{Coins=0/0},{Coins=125,schemaVersion=999}} do
 assert(not pcall(Ledger.claim,value,"A",100))
end
local maximum=Ledger.claim({Coins=Config.MaxCoins},"A",100)
maximum=Ledger.inventoryProgress(maximum,"A",{version=1,collected=1,sold=0})
assert(not pcall(Ledger.sell,maximum,"A",1,1,101))
print("PASS: exact 1:1 ledger, pure callback replay, session locks/takeover, stale retry rejection, schema/quantity/overflow protection")

local definitions=modules.EquipmentDefinitions
local equipment=Ledger.equipment({})
assert(equipment.owned.MK1 and equipment.equipped=="MK1")
equipment=Ledger.equipment({equipment={version=1,owned={MK2=true,Unknown=true,MK3="yes"},equipped="Unknown"}})
assert(equipment.owned.MK1 and equipment.owned.MK2 and not equipment.owned.Unknown and not equipment.owned.MK3 and equipment.equipped=="MK1")
local buyer=Ledger.claim({Coins=74,OtherProgress={level=9}},"SHOP",100,7)
assert(Ledger.equip(buyer,"SHOP","MK2",true,101)==nil)
buyer.Coins=75
buyer.progression={version=1,totalXP=235,collectionXP=235} -- Level 3 shop fixture.
local purchased=Ledger.equip(buyer,"SHOP","MK2",true,101)
assert(purchased.Coins==0 and purchased.equipment.owned.MK2 and purchased.OtherProgress.level==9 and buyer.Coins==75)
assert(Ledger.equip(purchased,"SHOP","MK2",true,102).Coins==0)
assert(Ledger.equip(purchased,"SHOP","MK3",false,102)==nil)
local equipped=Ledger.equip(purchased,"SHOP","MK2",false,102)
assert(equipped.equipment.equipped=="MK2")
assert(Ledger.equipment(Ledger.claim(Ledger.release(equipped,"SHOP"),"REJOIN",103,7)).equipped=="MK2")
assert(Ledger.equip(equipped,"OTHER","MK2",true,102)==nil)
local specs={{0,30,5,2.5},{75,75,8,3},{300,150,12,3.5},{1000,300,20,4},{4000,650,35,5}}
for index,item in definitions.Ordered do
 local expected=specs[index]
 assert(item.Price==expected[1] and item.Capacity==expected[2] and item.Rate==expected[3] and item.Radius==expected[4])
end
print("PASS: five exact equipment definitions, starter migration, unknown-ID filtering, fixed-price atomic/idempotent purchase, ownership validation and equipped selection round-trip")
local cosmetic=Ledger.claim({Coins=15,cosmetics={version=1,equipped={VacuumSkin="RemovedFutureSkin",Astronaut="ResearcherAccents"}}},"COS",100)
assert(cosmetic.Coins==15 and cosmetic.cosmetics.equipped.VacuumSkin==nil and cosmetic.cosmetics.equipped.Astronaut=="ResearcherAccents")
local selected=Ledger.cosmeticEquip(cosmetic,"COS","VacuumSkin","StarterMoon",101)
assert(selected and selected.cosmetics.equipped.VacuumSkin=="StarterMoon" and selected.Coins==15)
assert(Ledger.cosmeticEquip(selected,"COS","VacuumSkin","UnknownSkin",101)==nil)
assert(Ledger.cosmeticEquip(selected,"OTHER","VacuumSkin","StarterMoon",101)==nil)
assert(Ledger.claim(Ledger.release(selected,"COS"),"COS2",102).cosmetics.equipped.VacuumSkin=="StarterMoon")
print("PASS: cosmetic selection migration, unknown-ID removal, lease-checked equip, rejected spoofed ID and durable round-trip")

local clockTime=0
local queue={}
local fakeTask={}
function fakeTask.spawn(callback,...)
 local args=table.pack(...)
 local thread=coroutine.create(function() callback(table.unpack(args,1,args.n)) end)
 table.insert(queue,{thread=thread,at=clockTime})
 return thread
end
function fakeTask.wait(seconds) return coroutine.yield(seconds or .01) end
local function runFor(seconds)
 local target=clockTime+seconds
 local steps=0
 while true do
  local index
  for i,job in queue do if job.at<=target and (not index or job.at<queue[index].at) then index=i end end
  if not index then break end
  local job=table.remove(queue,index)
  clockTime=job.at
  local ok,delay=coroutine.resume(job.thread)
  assert(ok,tostring(delay))
  if coroutine.status(job.thread)~="dead" then job.at=clockTime+(delay or .01); table.insert(queue,job) end
  steps+=1; assert(steps<10000,"Scheduler hung")
 end
 clockTime=target
end
local fakeOS={clock=function() return clockTime end,time=function() return 1000+math.floor(clockTime) end}
local function signal()
 local callbacks={}
 return {Connect=function(_,callback) table.insert(callbacks,callback); return {Disconnect=function() end} end,
 Fire=function(_,...) for _,callback in callbacks do callback(...) end end}
end
local shared=table.clone(script.Parent)
-- script.Parent has an __index; clone retains it for module lookup.
local notifications={}
local Instance={new=function(class)
 assert(class=="RemoteEvent")
 return setmetatable({OnServerEvent=signal(),FireClient=function(self,player,status,amount)
  table.insert(notifications,{player=player,status=status,amount=amount})
 end},{__newindex=function(self,key,value)
  rawset(self,key,value)
  if key=="Parent" then value[self.Name]=self end
 end})
end}
local Players={PlayerRemoving=signal()}
local function player(id)
 return {UserId=id,Parent=Players,attrs={},SetAttribute=function(self,k,v) self.attrs[k]=v end}
end
local records={player_1={Coins=125,Extra="retained"},player_2={Coins=77}}
local store={failRead=0,dropResponse=0,writes=0,calls=0}
function store:UpdateAsync(key,transform)
 self.calls+=1
 if self.failRead>0 then self.failRead-=1; error("Simulated read outage") end
 local old=records[key]
 local preview=transform(old)
 local nextValue=transform(old) -- Roblox may rerun pure callbacks.
 assert((preview==nil)==(nextValue==nil))
 if nextValue then
  assert(preview.Coins==nextValue.Coins)
  records[key]=nextValue
  self.writes+=1
 end
 if self.dropResponse>0 then self.dropResponse-=1; error("Committed response lost") end
 return nextValue
end
local guid=0
local getStoreFailures=1
local fakeGame={GetService=function(_,name)
 if name=="ReplicatedStorage" then return {DustfallVacuum=shared,DustfallBase=shared,DustfallDust=shared}
 elseif name=="Players" then return Players
 elseif name=="RunService" then return {IsStudio=function() return true end}
 elseif name=="HttpService" then return {JSONEncode=function(_,value) return jsonEncode(value) end,GenerateGUID=function() guid+=1; return "session_"..guid end}
 elseif name=="DataStoreService" then return {GetRequestBudgetForRequestType=function() return 100 end,GetDataStore=function(_,name)
  if getStoreFailures>0 then getStoreFailures-=1; error("Unpublished place / GetDataStore unavailable") end
  assert(name==Config.StoreName..Config.StudioSuffix); return store
 end}
 else error("Unexpected service "..name) end
end,BindToClose=function() end}
''')
source = (root/'src/vacuum/server/EconomyService.luau').read_text()
parts.append(f'modules.EconomyService=(function()\nlocal game,task,os=fakeGame,fakeTask,fakeOS\nlocal function warn() end -- expected injected outages\n{source}\nend)()')
source = (root/'src/vacuum/server/SellService.luau').read_text()
parts.append(f'local Sell=(function()\nlocal game,task,os=fakeGame,fakeTask,fakeOS\n{source}\nend)()')
parts.append(r'''
local Economy=modules.EconomyService
Sell.start()
local a,b=player(1),player(2)
Inventory.add(a)
assert(a.attrs.Dust==0 and a.attrs.DustCapacity==30)
fakeTask.spawn(Economy.open,a); runFor(1)
assert(a.attrs.CoinsReady and a.attrs.Coins==125 and records.player_1.Extra=="retained")
Inventory.collect(a,24)
shared.SellDust.OnServerEvent:Fire(a,999999)
assert(not a.attrs.SellingDust and a.attrs.Dust==24 and a.attrs.Coins==125)
store.dropResponse=3
shared.SellDust.OnServerEvent:Fire(a)
for i=1,100 do shared.SellDust.OnServerEvent:Fire(a) end
assert(a.attrs.SellingDust and Inventory.room(a)==0 and not pcall(Inventory.collect,a,1))
runFor(2)
assert(records.player_1.Coins==149 and a.attrs.Coins==125 and a.attrs.Dust==24 and a.attrs.SellingDust)
assert(notifications[#notifications].status=="Pending")
local interleaved
fakeTask.spawn(function() interleaved=Economy.build(a,"Floor") end); runFor(0)
assert(interleaved.purchased.FloorBuilt and records.player_1.Coins==149 and a.attrs.Dust==24)
shared.SellDust.OnServerEvent:Fire(a)
runFor(6)
assert(a.attrs.Coins==149 and a.attrs.Dust==0 and not a.attrs.SellingDust and Inventory.room(a)==30)
local earned=0
for _,n in notifications do if n.status=="Sold" then earned+=n.amount end end
assert(earned==24 and records.player_1.Coins==149)
assert(records.player_1.base.purchased.FloorBuilt,"Selling must preserve concurrent base progress")
for i=1,100 do shared.SellDust.OnServerEvent:Fire(a) end
runFor(1)
assert(records.player_1.Coins==149 and a.attrs.Dust==0)
Inventory.collect(a,30)
shared.SellDust.OnServerEvent:Fire(a)
runFor(0)
assert(a.attrs.Dust==0 and a.attrs.Coins==179 and records.player_1.Coins==179)
print("PASS: production SellService and EconomyService with mocked DataStore/remotes; 24+125=149, empty/full, forged payloads, rapid clicks and committed-response-loss retries")

-- A load outage must not replace saved Coins with defaults.
Inventory.add(b)
store.failRead=3
fakeTask.spawn(Economy.open,b); runFor(2)
assert(not b.attrs.CoinsReady and b.attrs.Coins==nil and records.player_2.Coins==77)
shared.SellDust.OnServerEvent:Fire(b)
assert(not b.attrs.SellingDust and b.attrs.Dust==0)
runFor(6)
assert(b.attrs.CoinsReady and b.attrs.Coins==77)
Inventory.collect(b,5)
local newcomer=player(3)
Inventory.add(newcomer); fakeTask.spawn(Economy.open,newcomer); runFor(0)
assert(newcomer.attrs.Dust==0 and newcomer.attrs.Coins==0 and newcomer.attrs.CoinsReady)

-- Leaving with an uncertain committed sale cannot replay it after reconnect.
Inventory.collect(a,7)
store.dropResponse=1
shared.SellDust.OnServerEvent:Fire(a); runFor(0)
assert(records.player_1.Coins==186 and a.attrs.Dust==7 and a.attrs.SellingDust)
Sell.remove(a); Inventory.remove(a); a.Parent=nil
runFor(2)
local rejoined=player(1)
Inventory.add(rejoined); fakeTask.spawn(Economy.open,rejoined); runFor(0)
assert(rejoined.attrs.Coins==186 and rejoined.attrs.Dust==0 and rejoined.attrs.CoinsReady)
shared.SellDust.OnServerEvent:Fire(rejoined); runFor(1)
assert(records.player_1.Coins==186 and rejoined.attrs.Dust==0)
assert(b.attrs.Dust==5 and b.attrs.Coins==77)
print("PASS: production failed-load safety, new player zero, player isolation, leave during pending save, durable balance on reconnect and persisted inventory reconciliation")
local BaseConfig,Rules=modules.BaseConfig,modules.BaseRules
local state=Economy.base(newcomer)
assert(state.ownerId==3 and next(state.purchased)==nil)
local rejected,why
fakeTask.spawn(function() rejected,why=Economy.build(newcomer,"Roof") end); runFor(0)
assert(rejected==nil and why=="Prerequisite")
for _,definition in BaseConfig.Buildings do
 if definition.Id~="Floor" and definition.Id~="Walls" and definition.Id~="Roof" and definition.Id~="Collector" then continue end
 assert(definition.Price==0 and Rules.available(definition,state.purchased))
 assert(Rules.color(definition,state.purchased,0,true,true)=="Green")
 if definition.Id=="Floor" then
  store.dropResponse=3
  fakeTask.spawn(function() state=Economy.build(newcomer,definition.Id) end); runFor(2)
  assert(state==nil and records.player_3.base.purchased.FloorBuilt and records.player_3.Coins==0)
 end
 fakeTask.spawn(function() state=Economy.build(newcomer,definition.Id) end); runFor(0)
 assert(state.purchased[definition.SaveKey] and state.levels[definition.Id]==1 and newcomer.attrs.Coins==0)
 fakeTask.spawn(function() state=Economy.build(newcomer,definition.Id) end); runFor(0)
 assert(newcomer.attrs.Coins==0)
end
assert(records.player_3.base.purchased.DustCollectorBuilt)
-- Expansion purchase definitions are server authoritative and preserve progression order.
local expectedExpansion={Solar={5,500,"DustCollectorBuilt"},DustSilo={10,1500,"SolarBuilt"},ResearchLab={15,3000,"SolarBuilt"},ProcessingFacility={20,6000,"ResearchLabBuilt"}}
for id,expected in expectedExpansion do
 local definition
 for _,candidate in BaseConfig.Buildings do if candidate.Id==id then definition=candidate end end
 assert(definition and definition.MinLevel==expected[1] and definition.Price==expected[2])
 assert(table.find(definition.Prerequisites,expected[3]),"Missing expansion prerequisite "..id)
end
local paid={Id="Storage",Price=250,SaveKey="StorageBuilt",Prerequisites={"DustCollectorBuilt"}}
local profile=Ledger.claim({Coins=249,base=state},"PAY",100)
assert(Rules.color(paid,state.purchased,249,true,true)=="Red")
assert(Ledger.build(profile,"PAY",3,paid,101)==nil)
profile.Coins=250
assert(Rules.color(paid,state.purchased,250,true,true)=="Green")
assert(Rules.color(paid,state.purchased,999,false,true)=="Grey")
local bought=Ledger.build(profile,"PAY",3,paid,101)
assert(bought.Coins==0 and bought.base.purchased.StorageBuilt)
assert(Ledger.build(bought,"PAY",3,paid,102).Coins==0)
assert(not pcall(Ledger.build,profile,"PAY",999,paid,101))
local entry={armed=false}
assert(not Rules.entry(entry,true,true))
assert(not Rules.entry(entry,false,true))
assert(Rules.entry(entry,true,true))
for i=1,100 do assert(not Rules.entry(entry,true,true)) end
assert(not Rules.entry(entry,false,false))
assert(not Rules.entry(entry,true,false))
assert(not Rules.entry(entry,true,true),"Becoming affordable while standing must not cause a purchase")
Sell.request(b); runFor(0) -- Collector uses exactly this same production entry point.
assert(b.attrs.Dust==0 and b.attrs.Coins==82 and records.player_2.Coins==82)
shared.SellDust.OnServerEvent:Fire(b); runFor(1)
assert(records.player_2.Coins==82)
print("PASS: saved owner/stages/levels, prerequisite rejection, four zero-price purchases, paid affordability, atomic debit/idempotent retry and no chain activation")
for index,example in {{10,0,10},{20,50,70},{30,100,130},{0,100,100}} do
 local customer=player(100+index)
 records["player_"..customer.UserId]={Coins=example[2]}
 Inventory.add(customer); fakeTask.spawn(Economy.open,customer); runFor(0)
 Inventory.collect(customer,example[1])
 Sell.request(customer); runFor(0)
 assert(customer.attrs.Dust==0 and customer.attrs.Coins==example[3])
 Sell.request(customer); runFor(1)
 assert(customer.attrs.Coins==example[3])
end
local corrupt={version=1,ownerId=3,purchased={FloorBuilt="yes"},levels={},expansions={}}
assert(not pcall(Ledger.base,{base=corrupt},3))
print("PASS: all four requested selling examples execute through production inventory/selling/persistence; malformed saved construction flags are rejected")

-- Processing contracts advance only in the same committed sale transaction.
local contractProfile=Ledger.claim({Coins=0,base={version=1,ownerId=404,purchased={ProcessingFacilityBuilt=true},levels={},expansions={}}},"CONTRACT",100,404)
contractProfile=Ledger.inventoryProgress(contractProfile,"CONTRACT",{version=1,collected=100,sold=0})
contractProfile=Ledger.sell(contractProfile,"CONTRACT",1,100,101)
assert(Ledger.processingState(contractProfile.processing).progress==0,"Pre-accept sale counted")
local state=Ledger.processingAction(contractProfile,"CONTRACT",404,"Accept","Process250","accept-op-001",102)
assert(state.processing.active=="Process250" and state.processing.progress==0)
state=Ledger.inventoryProgress(state,"CONTRACT",{version=1,collected=350,sold=100})
state=Ledger.sell(state,"CONTRACT",2,250,103)
assert(Ledger.processingState(state.processing).progress==250 and state.Coins==350)
local paid=Ledger.processingAction(state,"CONTRACT",404,"Claim","Process250","claim-op-001",104)
assert(paid.Coins==450 and paid.processing.active==nil and paid.processing.completed==1)
assert(Ledger.processingAction(paid,"CONTRACT",404,"Claim","Process250","claim-op-001",105).Coins==450,"Claim retry duplicated payout")
local repeated,repeatReason=Ledger.processingAction(paid,"CONTRACT",404,"Claim","Process250","claim-op-002",105)
assert(not repeated and repeatReason=="Incomplete")
local cooldown,cooldownReason=Ledger.processingAction(paid,"CONTRACT",404,"Accept","Process600","accept-op-002",105)
assert(not cooldown and cooldownReason=="Cooldown")
local rejoined=Ledger.claim(Ledger.release(paid,"CONTRACT"),"CONTRACT-2",paid.leaseUntil+1,404)
assert(Ledger.processingState(rejoined.processing).completed==1 and rejoined.Coins==450)
print("PASS: expansion requirements, only post-acceptance committed sales advance contracts, claim retries are idempotent, cooldown and rejoin state persist")
local shopper=player(200)
records.player_200={Coins=500,LegacyResearch={level=4},progression={version=1,totalXP=235,collectionXP=235}}
Inventory.add(shopper); fakeTask.spawn(Economy.open,shopper); runFor(0)
assert(shopper.attrs.VacuumOwned_MK1 and not shopper.attrs.VacuumOwned_MK2)
store.dropResponse=3
local purchasedEquipment
fakeTask.spawn(function() purchasedEquipment=Economy.changeEquipment(shopper,"MK2",true) end); runFor(2)
assert(not purchasedEquipment and records.player_200.Coins==425)
fakeTask.spawn(function() purchasedEquipment=Economy.changeEquipment(shopper,"MK2",true) end); runFor(0)
assert(purchasedEquipment.owned.MK2 and shopper.attrs.Coins==425 and shopper.attrs.VacuumOwned_MK2)
assert(records.player_200.LegacyResearch.level==4)
Inventory.collect(shopper,20)
assert(Inventory.beginEquipment(shopper,75))
assert(Inventory.room(shopper)==0 and Inventory.beginSale(shopper)==nil)
Inventory.finishEquipment(shopper,75)
Inventory.collect(shopper,55)
local ok,reason=Inventory.beginEquipment(shopper,30)
assert(not ok and reason=="SellFirst" and shopper.attrs.Dust==75 and shopper.attrs.DustCapacity==75)
Sell.request(shopper); runFor(0)
assert(shopper.attrs.Dust==0 and shopper.attrs.Coins==500 and Inventory.room(shopper)==75)
assert(Inventory.beginEquipment(shopper,30)); Inventory.finishEquipment(shopper,30)
fakeTask.spawn(function() purchasedEquipment=Economy.changeEquipment(shopper,"MK2",false) end); runFor(0)
assert(purchasedEquipment.equipped=="MK2")
fakeTask.spawn(Economy.close,shopper); runFor(0)
local returning=player(200); fakeTask.spawn(Economy.open,returning); runFor(0)
assert(Economy.equipment(returning).equipped=="MK2" and returning.attrs.Coins==500)
print("PASS: equipment response-loss retry charges once, publishes real ownership/Coins, preserves old data, capacity/sale lock prevents overflow, one-to-one selling and selection reload")
print("NOT TESTED: live Roblox DataStore, native remotes/replication, UI clicks, chamber animation or cross-server outages")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-economy-check-') as directory:
    harness = Path(directory)/'check.luau'
    harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'), str(harness)], check=True)
