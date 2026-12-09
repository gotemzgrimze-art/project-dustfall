-- Pure DataStore transformations. No callback mutates the input, yields,
-- assigns defaults to failed reads, or overwrites unknown future player fields.
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.EconomyConfig)
local Equipment=require(game:GetService("ReplicatedStorage").DustfallVacuum.EquipmentDefinitions)
local Monetization=require(game:GetService("ReplicatedStorage").DustfallVacuum.MonetizationConfig)
local Missions=require(game:GetService("ReplicatedStorage").DustfallVacuum.MissionDefinitions)
local MissionState=require(game:GetService("ReplicatedStorage").DustfallVacuum.MissionState)
local Levels=require(game:GetService("ReplicatedStorage").DustfallVacuum.LevelConfig)
local RobotState=require(game:GetService("ReplicatedStorage").DustfallBase.RobotState)
local Robots=require(game:GetService("ReplicatedStorage").DustfallBase.RobotDefinitions)
local Cleaning=require(game:GetService("ReplicatedStorage").DustfallDust.CleaningState)
local BaseConfig=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local Cosmetics=require(game:GetService("ReplicatedStorage").DustfallVacuum.CosmeticDefinitions)
local Ledger={}
assert(Config.DUST_TO_COIN_RATE==1,"This economy requires exactly 1 Dust = 1 Coin")

-- Accept any load that could have been collected legitimately, even after
-- changing equipment or losing access to a larger vacuum.
local maxStoredDust=Config.MaxStoredDust
for _,definition in Equipment.ById do
	maxStoredDust=math.max(maxStoredDust,BaseConfig.handheldCapacity(definition.Capacity,true))
end

local function integer(value)
	return type(value)=="number" and value==value and value>=0 and value%1==0 and value<=Config.MaxCoins
end

local function processingState(source)
	if source==nil then return {version=1,nextIndex=1,active=nil,progress=0,claimed=false,nextAcceptAt=0,completed=0,operations={},operationOrder={}} end
	assert(type(source)=="table" and source.version==1 and integer(source.nextIndex) and source.nextIndex>=1
		and (source.active==nil or type(source.active)=="string") and integer(source.progress)
		and type(source.claimed)=="boolean" and integer(source.nextAcceptAt) and integer(source.completed)
		and type(source.operations)=="table" and type(source.operationOrder)=="table","Invalid saved processing contract data")
	local state=table.clone(source)
	state.operations=table.clone(source.operations);state.operationOrder=table.clone(source.operationOrder)
	return state
end
Ledger.processingState=processingState

local function read(value)
	if value==nil then return {schemaVersion=1,Coins=0,saleSequence=0,saleAmount=0} end
	assert(type(value)=="table" and integer(value.Coins),"Invalid saved Coins data; refusing default overwrite")
	assert(value.schemaVersion==nil or value.schemaVersion==1,"Unsupported saved data schema")
	local record=table.clone(value)
	record.schemaVersion=1
	record.saleSequence=record.saleSequence or 0
	record.saleAmount=record.saleAmount or 0
	assert(integer(record.saleSequence) and integer(record.saleAmount),"Invalid transaction sequence")
	record.processing=processingState(record.processing)
	if record.sessionId~=nil then
		assert(type(record.sessionId)=="string" and integer(record.leaseUntil),"Invalid saved session lock")
	end
	return record
end

function Ledger.processingAction(value,session,owner,action,contractId,operationId,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	if type(operationId)~="string" or #operationId<8 or #operationId>96 then return nil,"InvalidOperation" end
	local base=Ledger.base(record,owner)
	if not base.purchased.ProcessingFacilityBuilt then return nil,"FacilityRequired" end
	local state=processingState(record.processing)
	local prior=state.operations[operationId]
	local fingerprint=action..":"..tostring(contractId or "")
	if prior then
		if prior~=fingerprint then return nil,"OperationMismatch" end
		return record
	end
	if action=="Accept" then
		if state.active then return nil,"ContractActive" end
		if now<state.nextAcceptAt then return nil,"Cooldown" end
		local expected=BaseConfig.ProcessingContracts[state.nextIndex]
		if not expected or expected.Id~=contractId then return nil,"UnavailableContract" end
		state.active=expected.Id;state.progress=0;state.claimed=false
	elseif action=="Claim" then
		local definition
		for _,candidate in BaseConfig.ProcessingContracts do if candidate.Id==contractId then definition=candidate;break end end
		if not definition or state.active~=contractId or state.claimed or state.progress<definition.Required then return nil,"Incomplete" end
		if record.Coins>Config.MaxCoins-definition.Reward then return nil,"CoinsOverflow" end
		record.Coins+=definition.Reward
		state.claimed=true;state.completed+=1;state.active=nil;state.progress=0
		state.nextIndex=state.nextIndex%#BaseConfig.ProcessingContracts+1
		state.nextAcceptAt=now+BaseConfig.ProcessingCooldownSeconds
	else return nil,"InvalidAction" end
	state.operations[operationId]=fingerprint
	table.insert(state.operationOrder,operationId)
	if #state.operationOrder>64 then state.operations[table.remove(state.operationOrder,1)]=nil end
	record.processing=state;record.leaseUntil=now+Config.LeaseSeconds
	return record
end

-- Lifetime collection/sale counters make checkpoint retries monotonic. A sale
-- advances `sold` in the SAME atomic record as Coins and mission delivery.
function Ledger.inventory(value)
 local source=value.inventory
 if source==nil then return {version=1,collected=0,sold=0} end
 assert(type(source)=="table" and source.version==1 and integer(source.collected) and integer(source.sold)
  and source.sold<=source.collected and source.collected-source.sold<=maxStoredDust,"Invalid saved dust inventory; refusing reset")
 return table.clone(source)
end
function Ledger.inventoryProgress(value,session,snapshot)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 local inventory=Ledger.inventory(record)
 local incoming=Ledger.inventory({inventory=snapshot})
 inventory.collected=math.max(inventory.collected,incoming.collected)
 inventory.sold=math.max(inventory.sold,incoming.sold)
 record.inventory=Ledger.inventory({inventory=inventory})
 return record
end

function Ledger.base(value,owner)
	local source=value.base
	if source==nil then return {version=1,ownerId=owner,purchased={},levels={},expansions={}} end
	assert(type(source)=="table" and source.version==1 and source.ownerId==owner,"Invalid base ownership/schema")
	assert(type(source.purchased)=="table" and type(source.levels)=="table" and type(source.expansions)=="table","Invalid saved base")
	for key,value in source.purchased do assert(type(key)=="string" and type(value)=="boolean","Invalid saved construction flag") end
	for key,value in source.levels do assert(type(key)=="string" and integer(value),"Invalid saved building level") end
	local base=table.clone(source)
	base.purchased,base.levels,base.expansions=table.clone(source.purchased),table.clone(source.levels),table.clone(source.expansions)
	return base
end

-- Tutorial progress has no rewards. Clients can only skip or acknowledge the
-- final explanation; equip/collection/sale/construction are server observations.
function Ledger.tutorial(source)
 if source==nil then return {version=1,step=1,collected=0,skipped=false} end
 assert(type(source)=="table" and source.version==1 and integer(source.step) and source.step>=1 and source.step<=6
  and integer(source.collected) and source.collected<=10 and type(source.skipped)=="boolean","Invalid tutorial data; refusing reset")
 return table.clone(source)
end
function Ledger.tutorialEvent(source,event,units,floorBuilt)
 local state=Ledger.tutorial(source)
 if event=="Equip" and state.step==1 then state.step=2
 elseif event=="Collect" and state.step==2 then
  assert(integer(units),"Invalid tutorial collection")
  state.collected=math.min(10,state.collected+units)
  if state.collected==10 then state.step=3 end
 elseif event=="Sell" and state.step==3 then state.step=4
 elseif event=="Floor" and state.step==4 then state.step=5
 elseif event=="Complete" and state.step==5 then state.step=6
 elseif event=="Skip" then state.step=6;state.skipped=true end
 if state.step==4 and floorBuilt then state.step=5 end
 return state
end
function Ledger.tutorialProgress(value,session,snapshot)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 local state,incoming=Ledger.tutorial(record.tutorial),Ledger.tutorial(snapshot)
 if incoming.step>state.step then state.step=incoming.step end
 state.collected=math.max(state.collected,incoming.collected)
 state.skipped=state.skipped or incoming.skipped
 record.tutorial=state
 return record
end
function Ledger.tutorialAction(value,session,action,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 if action~="Skip" and action~="Complete" then return nil,"InvalidAction" end
 record.tutorial=Ledger.tutorialEvent(record.tutorial,action,0,record.base and record.base.purchased.FloorBuilt)
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end

function Ledger.equipment(value)
	local source=value.equipment
	if source~=nil then assert(type(source)=="table" and source.version==1 and type(source.owned)=="table","Invalid saved equipment") end
	local owned={[Equipment.Starter]=true}
	for id,definition in Equipment.ById do if not definition.Premium and source and source.owned[id]==true then owned[id]=true end end
	local equipped=if source and owned[source.equipped] then source.equipped else Equipment.Starter
	local preferred=if source and Equipment.ById[source.preferred] then source.preferred else equipped
	return {version=1,owned=owned,equipped=equipped,preferred=preferred}
end

function Ledger.cosmetics(value)
	local source=value.cosmetics
	if source==nil then return {version=1,equipped={}} end
	assert(type(source)=="table" and source.version==1 and type(source.equipped)=="table","Invalid saved cosmetics")
	local equipped={}
	for _,group in Cosmetics.Groups do
		local id=source.equipped[group]
		if type(id)=="string" and Cosmetics.ById[id] and Cosmetics.ById[id].Group==group then equipped[group]=id end
	end
	return {version=1,equipped=equipped}
end
function Ledger.cosmeticEquip(value,session,group,id,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	if type(group)~="string" or (id~=nil and (type(id)~="string" or not Cosmetics.ById[id] or Cosmetics.ById[id].Group~=group)) then return nil,"InvalidCosmetic" end
	local known=false;for _,candidate in Cosmetics.Groups do if candidate==group then known=true;break end end
	if not known then return nil,"InvalidGroup" end
	local state=Ledger.cosmetics(record);state.equipped[group]=id
	record.cosmetics=state;record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.equip(value,session,id,buy,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local definition=Equipment.ById[id]
	if not definition then return nil,"UnknownEquipment" end
	if definition.Premium then return nil,"PassRequired" end -- Never persist pass/trial ownership.
	local equipment=Ledger.equipment(record)
	if buy then
		if not equipment.owned[id] then
			if Levels.level(Levels.read(record.progression).totalXP)<(definition.MinLevel or 1) then return nil,"LevelRequired" end
			if record.Coins<definition.Price then return nil,"InsufficientCoins" end
			record.Coins-=definition.Price
			equipment.owned[id]=true
		end -- Ownership is the durable idempotency key, including response-loss retries.
	else
		if not equipment.owned[id] then return nil,"NotOwned" end
		equipment.equipped=id
		equipment.preferred=id
	end
	record.equipment=equipment
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

-- Owner-console changes share the existing atomic profile and session lease.
-- Operation IDs make response-loss retries idempotent; the client cannot call
-- this transform and the dispatcher authorizes the real Player.UserId first.
function Ledger.adminAction(value,session,owner,opId,kind,amount,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 if type(opId)~="string" or #opId<8 or #opId>96 then return nil,"InvalidOperation" end
 local operations=record.adminOperations
 if operations==nil then operations={version=1,ids={},order={}} end
 assert(type(operations)=="table" and operations.version==1 and type(operations.ids)=="table" and type(operations.order)=="table","Invalid admin history")
 operations={version=1,ids=table.clone(operations.ids),order=table.clone(operations.order)}
 if operations.ids[opId] then
  if operations.ids[opId]~=kind..":"..tostring(amount) then return nil,"OperationMismatch" end
  return record
 end
 if kind=="CoinsAdd" or kind=="CoinsSet" or kind=="CoinsRemove" then
  if not integer(amount) then return nil,"InvalidAmount" end
  if kind=="CoinsAdd" then
   if record.Coins>Config.MaxCoins-amount then return nil,"CoinsOverflow" end
   record.Coins+=amount
  elseif kind=="CoinsSet" then record.Coins=amount
  else
   if amount>record.Coins then return nil,"InsufficientCoins" end
   record.Coins-=amount
  end
 elseif kind=="XPAdd" or kind=="XPSet" or kind=="LevelSet" then
  local progression=Levels.read(record.progression)
  if kind=="LevelSet" then
   if type(amount)~="number" or amount%1~=0 or amount<1 or amount>Levels.MaxLevel then return nil,"InvalidLevel" end
   amount=Levels.threshold(amount)
  elseif not Levels.valid(amount) then return nil,"InvalidXP" end
  if kind=="XPAdd" then progression=Levels.reward(progression,amount)
  else
   if amount<progression.collectionXP then return nil,"BelowEarnedXP" end
   progression.totalXP=amount
  end
  record.progression=progression
 elseif kind=="VacuumGrant" then
  local definition=Equipment.ById[amount]
  if not definition or definition.Premium then return nil,"InvalidEquipment" end
  local equipment=Ledger.equipment(record)
  equipment.owned[amount]=true
  record.equipment=equipment
 elseif kind=="BaseGrant" then
  local BaseConfig=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
  local definition
  for _,candidate in BaseConfig.Buildings do if candidate.Id==amount then definition=candidate;break end end
  if not definition then return nil,"InvalidBuilding" end
  local base=Ledger.base(record,owner)
  for _,key in definition.Prerequisites do if not base.purchased[key] then return nil,"Prerequisite" end end
  base.purchased[definition.SaveKey]=true;base.levels[definition.Id]=1
  record.base=base
 elseif kind=="RobotGrant" then
  if amount~="R1" then return nil,"InvalidRobot" end
  if not Ledger.base(record,owner).purchased.GarageBuilt then return nil,"GarageRequired" end
  local robots=RobotState.read(record.robots)
  if not robots.owned.R1 then robots.owned.R1={level=1,collected=0,delivered=0} end
  record.robots=robots
 else return nil,"InvalidAction" end
 operations.ids[opId]=kind..":"..tostring(if kind=="LevelSet" then Levels.level(amount) else amount)
 table.insert(operations.order,opId)
 if #operations.order>256 then operations.ids[table.remove(operations.order,1)]=nil end
 record.adminOperations=operations
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end

-- Preference is not entitlement. Only the server, after a live pass check,
-- calls this; the next join must verify Roblox again before applying benefits.
function Ledger.preferPremium(value,session,id,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 if not Equipment.ById[id] or not Equipment.ById[id].Premium then return nil,"InvalidEquipment" end
 record.equipment=Ledger.equipment(record)
 record.equipment.preferred=id
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end

function Ledger.claim(value,session,now,owner)
	local record=read(value)
	if record.sessionId and record.sessionId~=session and record.leaseUntil>now then return nil,"SessionBusy" end
	if record.sessionId~=session then record.saleSequence,record.saleAmount=0,0 end
	record.sessionId,record.leaseUntil=session,now+Config.LeaseSeconds
	if owner then record.base=Ledger.base(record,owner) end
	record.inventory=Ledger.inventory(record)
	record.tutorial=Ledger.tutorial(record.tutorial)
	record.equipment=Ledger.equipment(record)
	record.cosmetics=Ledger.cosmetics(record)
	record.missions=MissionState.read(record.missions)
	record.progression=Levels.read(record.progression)
 -- Existing established profiles predate onboarding. Preserve their gameplay
 -- and mark the optional guide skipped rather than replaying a first-join flow.
 if value and value.tutorial==nil and (record.Coins>0 or record.progression.collectionXP>0
  or record.base and next(record.base.purchased)~=nil) then
  record.tutorial={version=1,step=6,collected=0,skipped=true}
 end
	record.robots=RobotState.read(record.robots)
	local robot=record.robots.owned.R1
	record.cleaning=Cleaning.read(record.cleaning,record.progression.collectionXP,if robot then robot.collected else 0)
	record.events=Ledger.events(record.events)
	return record
end

function Ledger.events(source)
 if source==nil then return {version=1,grants={},grantOrder={},discoveries={},completed={},unlocks={}} end
 assert(type(source)=="table" and source.version==1 and type(source.grants)=="table"
  and type(source.discoveries)=="table" and type(source.completed)=="table","Invalid saved event data")
 assert(source.unlocks==nil or type(source.unlocks)=="table","Invalid saved event unlocks")
 assert(source.grantOrder==nil or type(source.grantOrder)=="table","Invalid saved event grant order")
 local result=table.clone(source)
 result.grants=table.clone(source.grants);result.discoveries=table.clone(source.discoveries);result.completed=table.clone(source.completed)
 result.unlocks=table.clone(source.unlocks or {})
 result.grantOrder=table.clone(source.grantOrder or {})
 return result
end

-- Reward and idempotency key are committed in the same UpdateAsync profile.
-- The server selects a tier and bonus once; clients cannot request this action.
function Ledger.eventReward(value,session,instanceId,eventId,tier,coins,xp,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 local definitions=require(game:GetService("ReplicatedStorage").DustfallEvents.EventDefinitions)
 local definition=definitions.ById[eventId]
 if not definition or type(instanceId)~="string" or #instanceId>80 or #instanceId<8 then return nil,"InvalidEvent" end
 if type(tier)~="string" or #tier>24 or not integer(coins) or not Levels.valid(xp) then return nil,"InvalidReward" end
 local state=Ledger.events(record.events)
 local key=instanceId..":"..tier
 local previous=state.grants[key]
 if previous then
  if previous.eventId~=eventId or previous.coins~=coins or previous.xp~=xp then return nil,"RewardMismatch" end
  return record
 end
 if record.Coins>Config.MaxCoins-coins then return nil,"CoinsOverflow" end
 record.Coins+=coins
 record.progression=Levels.reward(record.progression,xp)
 state.grants[key]={eventId=eventId,coins=coins,xp=xp}
 table.insert(state.grantOrder,key)
 if #state.grantOrder>256 then
  local oldest=table.remove(state.grantOrder,1)
  state.grants[oldest]=nil -- Old session event IDs cannot be submitted by clients.
 end
 if tier=="Complete" then
  state.completed[eventId]=(state.completed[eventId] or 0)+1
  if definition.Discovery then state.discoveries[definition.Discovery]=true end
  for _,unlock in definitions.Unlocks[eventId] or {} do state.unlocks[unlock]=true end
 end
 record.events=state
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end

function Ledger.cleaningProgress(value,session,snapshot)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 record.cleaning=Cleaning.merge(record.cleaning,snapshot)
 return record
end
function Ledger.cleaningMilestones(value,session,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 local state,awards=Cleaning.milestones(record.cleaning)
 local amount=0
 for _,award in awards do amount+=award.Coins end
 assert(record.Coins<=Config.MaxCoins-amount,"Milestone Coins overflow")
 record.Coins+=amount
 record.cleaning=state
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end

function Ledger.robotProgress(value,session,snapshot)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 record.robots=RobotState.merge(record.robots,snapshot)
 return record
end
function Ledger.robotBuy(value,session,owner,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 local state=RobotState.read(record.robots)
 if not state.owned.R1 then
  if not Ledger.base(record,owner).purchased.GarageBuilt then return nil,"GarageRequired" end
  if Levels.level(Levels.read(record.progression).totalXP)<Robots.R1.MinLevel then return nil,"LevelRequired" end
  if record.Coins<Robots.R1.Price then return nil,"InsufficientCoins" end
  record.Coins-=Robots.R1.Price
  state.owned.R1={level=1,collected=0,delivered=0}
 end
 record.robots=state
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end
function Ledger.robotDelivery(value,session,total,now)
 local record=read(value)
 if record.sessionId~=session then return nil,"SessionLost" end
 local state=RobotState.read(record.robots)
 local robot=state.owned.R1
 assert(robot and integer(total) and total<=robot.collected,"Unbacked robot delivery")
 if total>robot.delivered then
  local quantity=total-robot.delivered
  assert(quantity<=Robots.R1.Capacity and record.Coins<=Config.MaxCoins-quantity,"Robot delivery overflow")
  record.Coins+=quantity
  robot.delivered=total
 end -- An absolute delivered counter is the permanent idempotency key.
 record.robots=state
 record.leaseUntil=now+Config.LeaseSeconds
 return record
end

function Ledger.progressionProgress(value,session,snapshot)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.progression=Levels.merge(record.progression,snapshot)
	return record
end

function Ledger.missionProgress(value,session,snapshot)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.missions=MissionState.merge(record.missions,snapshot)
	return record
end

function Ledger.missionAction(value,session,action,id,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local item=Missions.ById[id]
	if not item then return nil,"UnknownMission" end
	local state=MissionState.read(record.missions)
	if action=="Claim" and state.claimed[id] then return record end -- Durable retry key.
	local nextMission=MissionState.next(state)
	if not nextMission or nextMission.Id~=id then return nil,"Locked" end
	if action=="Accept" then
		if not state.active and Levels.level(Levels.read(record.progression).totalXP)<item.MinLevel then return nil,"LevelRequired" end
		if state.active and state.active~=id then return nil,"Busy" end
		state.active=id
	elseif action=="Claim" then
		if state.active~=id or state.progress<item.Required then return nil,"Incomplete" end
		assert(record.Coins<=Config.MaxCoins-item.Reward,"Coins overflow")
		record.Coins+=item.Reward
		record.progression=Levels.reward(record.progression,item.XPReward)
		state.claimed[id],state.active,state.progress=true,nil,0
	else return nil,"InvalidAction" end
	record.missions=state
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.build(value,session,owner,definition,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local base=Ledger.base(record,owner)
	-- Purchase flag is the idempotency key, so unknown-outcome retries never charge twice.
	if base.purchased[definition.SaveKey]~=true then
		if Levels.level(Levels.read(record.progression).totalXP)<(definition.MinLevel or 1) then return nil,"LevelRequired" end
		for _,key in definition.Prerequisites do if base.purchased[key]~=true then return nil,"Prerequisite" end end
		assert(integer(definition.Price),"Invalid server building price")
		if record.Coins<definition.Price then return nil,"InsufficientCoins" end
		record.Coins-=definition.Price
		base.purchased[definition.SaveKey]=true
		base.levels[definition.Id]=1
	end
	record.base=base
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.renew(value,session,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.sell(value,session,sequence,dust,now,missionId)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	assert(integer(sequence) and sequence>0 and integer(dust) and dust>0,"Invalid server sale")
	if sequence==record.saleSequence then
		assert(record.saleAmount==dust,"Sale retry amount changed")
	elseif sequence==record.saleSequence+1 then
		local inventory=Ledger.inventory(record)
   assert(inventory.collected-inventory.sold==dust,"Sale inventory mismatch")
   inventory.sold+=dust
   record.inventory=inventory
  local amount=dust*Config.DUST_TO_COIN_RATE
		assert(record.Coins<=Config.MaxCoins-amount,"Coins overflow")
		record.Coins+=amount
		record.saleSequence,record.saleAmount=sequence,dust
		record.tutorial=Ledger.tutorialEvent(record.tutorial,"Sell",0,false)
		local contract=processingState(record.processing)
		if contract.active and not contract.claimed then
			local definition
			for _,candidate in BaseConfig.ProcessingContracts do if candidate.Id==contract.active then definition=candidate;break end end
			if definition then contract.progress=math.min(definition.Required,contract.progress+dust);record.processing=contract end
		end
		if missionId~=nil then
			local state=MissionState.read(record.missions)
			if state.active==missionId then record.missions=MissionState.advance(state,"Sell",dust,missionId) end
		end
	else return nil,"SequenceMismatch" end
	-- UpdateAsync rechecks ownership atomically, including after an expired lease.
	-- If a new server claimed first, the callback above rejects the old owner.
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.release(value,session)
	if value==nil then return nil end
	local record=read(value)
	if record.sessionId==nil and record.lastReleasedSession==session then return record end
	if record.sessionId~=session then return nil,"SessionLost" end
	record.lastReleasedSession=session
	record.sessionId,record.leaseUntil=nil,nil
	return record
end

function Ledger.receipt(value,session,purchaseId,productId,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local product=Monetization.product(productId)
	if not product then return nil,"UnknownProduct" end
	assert(type(purchaseId)=="string" and #purchaseId>0 and #purchaseId<=256,"Invalid receipt identifier")
	assert(integer(product.Coins) and product.Coins>0,"Invalid configured Coin grant")
	assert(record.receipts==nil or type(record.receipts)=="table","Invalid receipt history")
	local receipts=table.clone(record.receipts or {})
	local previous=receipts[purchaseId]
	if previous then
		assert(type(previous)=="table" and previous.productId==productId and integer(previous.coins),"Receipt history mismatch")
	else
		assert(record.Coins<=Config.MaxCoins-product.Coins,"Coins overflow")
		record.Coins+=product.Coins
		receipts[purchaseId]={productId=productId,coins=product.Coins}
	end
	-- Currency and its idempotency key commit in ONE UpdateAsync record.
	-- Do not prune acknowledged IDs: Roblox can redeliver old receipts.
	record.receipts=receipts
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

return Ledger
