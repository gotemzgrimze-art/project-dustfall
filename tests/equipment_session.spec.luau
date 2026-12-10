local Economy,Inventory,Equipment=modules.EconomyService,modules.VacuumInventory,modules.EquipmentService
local update=store.UpdateAsync
local price=modules.EquipmentDefinitions.ById.MK2.Price
local applied={}
local applying
Equipment.start(function(player,definition)
	if applying then applying(player,definition) end
	applied[player]={character=player.Character,id=definition.Id}
end)
local shared=Replicated.DustfallVacuum
local function request(player,action,id)
	shared.EquipmentRequest.OnServerEvent:Fire(player,action,id)
end
local function response(player)
	for index=#shared.EquipmentResult.messages,1,-1 do
		local message=shared.EquipmentResult.messages[index]
		if message.player==player then return message.args[1] end
	end
end
local function fixture(id,saved)
	local player,root=newPlayer(id,3000)
	local key="player_"..id
	store.records[key]=saved or {
		Coins=3000,
		progression={version=1,totalXP=modules.LevelConfig.threshold(10),collectionXP=0},
		equipment={version=1,equipped="MK1",owned={MK1=true,MK2=false}},
	}
	Inventory.add(player)
	task.spawn(Economy.open,player)
	advance(.01)
	assert(Economy.ready(player))
	local anchor=Instance.new("Part")
	anchor.CFrame=root.CFrame
	anchor.Parent=workspace
	Equipment.registerShop(player,anchor)
	return player,key
end
local function unlocked(player)
	assert(not Inventory.isChanging(player) and not player:GetAttribute("EquipmentChanging"))
	assert(not player:GetAttribute("EquipmentBusy"))
end
local function displace(key)
	local record=table.clone(store.records[key])
	record.sessionId="another-server"
	store.records[key]=record
	return record
end
local function buy(player)
	request(player,"Buy","MK2")
	advance(.01)
	assert(response(player)=="Purchased")
end

local direct,directKey=fixture(9101)
buy(direct)
local other=displace(directKey)
advance(1)
request(direct,"Equip","MK2")
advance(.01)
unlocked(direct)
assert(Economy.sessionLost(direct) and not Economy.ready(direct) and not direct:GetAttribute("CoinsReady"))
assert(direct:GetAttribute("ProfileSessionLost") and response(direct)=="SessionLost")
assert(store.records[directKey]==other and not applied[direct])

local background,backgroundKey=fixture(9102)
buy(background)
Inventory.collect(background,7)
advance(1)
function store:UpdateAsync(key,transform)
	if key==backgroundKey then error("temporary network error before write") end
	return update(self,key,transform)
end
request(background,"Equip","MK2")
advance(2)
assert(Inventory.isChanging(background) and background:GetAttribute("EquipmentBusy"))
assert(Economy.ready(background) and not Economy.sessionLost(background) and response(background)=="Pending")
store.UpdateAsync=update
other=displace(backgroundKey)
local ok,reason=Economy.save(background)
assert(not ok and reason=="SessionLost" and Economy.sessionLost(background))
local writeAttempts=0
function store:UpdateAsync(key,transform)
	if key==backgroundKey then writeAttempts+=1;error("unavailable after confirmed loss") end
	return update(self,key,transform)
end
local equipment,reason=Economy.changeEquipment(background,"MK2",false)
assert(not equipment and reason=="SessionLost")
advance(6)
unlocked(background)
assert(response(background)=="SessionLost" and not applied[background])
assert(store.records[backgroundKey]==other and background:GetAttribute("Dust")==7 and writeAttempts==0)
assert(not Economy.transaction(background,7) and not Economy.collectXP(background,1))
request(background,"Buy","MK3")
advance(.01)
assert(response(background)=="SessionLost" and store.records[backgroundKey]==other)
store.UpdateAsync=update
print("PASS: direct and autosave-first lease loss clear the matching equip job and lock, preserve Dust and reject new writes")

local transient,transientKey=fixture(9103)
local appliedWrites=0
function store:UpdateAsync(key,transform)
	if key==transientKey then error("temporary outage before write") end
	return update(self,key,transform)
end
request(transient,"Buy","MK2")
advance(2)
assert(Economy.ready(transient) and transient:GetAttribute("EquipmentBusy") and response(transient)=="Pending")
assert(store.records[transientKey].Coins==3000 and not Economy.equipment(transient).owned.MK2)
function store:UpdateAsync(key,transform)
	if key~=transientKey then return update(self,key,transform) end
	appliedWrites+=1
	local result=update(self,key,transform)
	if appliedWrites<=modules.EconomyConfig.MaxSaveAttempts then error("response lost after commit") end
	return result
end
advance(7)
assert(transient:GetAttribute("EquipmentBusy") and response(transient)=="Reconciling")
assert(store.records[transientKey].equipment.owned.MK2 and store.records[transientKey].Coins==3000-price)
assert(transient:GetAttribute("Coins")==3000)
request(transient,"Buy","MK3")
request(transient,"Equip","MK1")
advance(6)
assert(response(transient)=="Purchased" and transient:GetAttribute("Coins")==3000-price)
assert(store.records[transientKey].Coins==3000-price and not store.records[transientKey].equipment.owned.MK3)
unlocked(transient)
store.UpdateAsync=update
print("PASS: pre-write outage and committed-but-unacknowledged retries preserve the same operation and deduct only once")

local delayed,delayedKey=fixture(9104)
function store:UpdateAsync(key,transform)
	if key==delayedKey then task.wait(.8) end
	return update(self,key,transform)
end
request(delayed,"Buy","MK2")
advance(.1)
assert(delayed:GetAttribute("EquipmentBusy") and response(delayed)=="Pending")
request(delayed,"Buy","MK2");request(delayed,"Buy","MK3")
advance(1)
assert(response(delayed)=="Purchased" and delayed:GetAttribute("Coins")==3000-price)
request(delayed,"Equip","MK2")
advance(.1)
assert(Inventory.isChanging(delayed))
local reset=Instance.new("Model")
reset.Parent=workspace
delayed.Character=reset
advance(1)
unlocked(delayed)
assert(applied[delayed].character==reset and applied[delayed].id=="MK2")
assert(delayed:GetAttribute("EquippedVacuumId")=="MK2" and store.records[delayedKey].equipment.equipped=="MK2")
store.UpdateAsync=update
print("PASS: delayed purchase is serialized and a delayed swap applies to the current avatar after reset")

local leaving,leavingKey=fixture(9105)
buy(leaving)
advance(1)
Inventory.collect(leaving,9)
function store:UpdateAsync(key,transform)
	if key==leavingKey then task.wait(.75) end
	return update(self,key,transform)
end
request(leaving,"Equip","MK2")
advance(.1)
assert(Inventory.isChanging(leaving) and response(leaving)=="Pending")
Economy.freeze(leaving)
Equipment.remove(leaving)
unlocked(leaving)
leaving.Parent=nil
Inventory.remove(leaving)
task.spawn(Economy.close,leaving)
advance(2)
assert(not applied[leaving] and response(leaving)=="Pending")
local saved=store.records[leavingKey]
assert(not saved.sessionId and saved.equipment.equipped=="MK2" and saved.Coins==3000-price)
store.UpdateAsync=update
local returning=fixture(9105,saved)
Equipment.restore(returning)
assert(returning:GetAttribute("Dust")==9 and returning:GetAttribute("EquippedVacuumId")=="MK2")
assert(returning:GetAttribute("DustCapacity")==modules.EquipmentDefinitions.ById.MK2.Capacity)
unlocked(returning)
print("PASS: leaving releases the transient lock, suppresses stale replies and restores the durable equipment with carried Dust on rejoin")

local denied,deniedKey=fixture(9106)
advance(1)
local persisted=store.records[deniedKey]
request(denied,"Equip","PRISMATIC")
advance(.05)
unlocked(denied)
assert(response(denied)=="PassRequired" and store.records[deniedKey]==persisted)
print("PASS: entitlement preflight denial cancels the swap without a persistent write")

-- Restore can be waiting for entitlement while a newer server-confirmed equip wins.
local premium, premiumKey=fixture(9107,{
	Coins=3000,equipment={version=1,equipped="MK1",preferred="PRISMATIC",owned={MK1=true,MK2=true}},
})
modules.MonetizationConfig.Prismatic.GamePassId=999
marketplace.entitlements[premium.UserId]={Owned=true,Active=true}
marketplace.entitlementDelay=1
task.spawn(Equipment.restore,premium)
advance(.1)
request(premium,"Equip","MK2")
advance(1.1)
marketplace.entitlementDelay=nil
assert(response(premium)=="Equipped" and applied[premium].id=="MK2")
assert(premium:GetAttribute("EquippedVacuumId")=="MK2" and store.records[premiumKey].equipment.preferred=="MK2")

-- A preference write has the same uncertainty rules; it never grants Pass ownership.
advance(1)
local responseLosses=0
function store:UpdateAsync(key,transform)
	local result=update(self,key,transform)
	if key==premiumKey and responseLosses<modules.EconomyConfig.MaxSaveAttempts then
		responseLosses+=1
		error("premium preference response lost")
	end
	return result
end
request(premium,"Equip","PRISMATIC")
advance(2)
assert(Inventory.isChanging(premium) and response(premium)=="Reconciling")
assert(store.records[premiumKey].equipment.preferred=="PRISMATIC")
request(premium,"Equip","MK1")
advance(6)
store.UpdateAsync=update
assert(response(premium)=="Equipped" and applied[premium].id=="PRISMATIC")
assert(not store.records[premiumKey].equipment.owned.PRISMATIC and store.records[premiumKey].Coins==3000)
unlocked(premium)
print("PASS: delayed entitlement restore cannot overwrite a newer equip, and uncertain preference retries confer no saved Pass ownership")
