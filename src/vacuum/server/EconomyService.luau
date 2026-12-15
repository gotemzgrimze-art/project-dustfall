local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local HttpService=game:GetService("HttpService")
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.EconomyConfig)
local Ledger=require(script.Parent.CoinLedger)
local Inventory=require(script.Parent.VacuumInventory)
local BaseConfig=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local Equipment=require(game:GetService("ReplicatedStorage").DustfallVacuum.EquipmentDefinitions)
local Missions=require(game:GetService("ReplicatedStorage").DustfallVacuum.MissionDefinitions)
local MissionState=require(game:GetService("ReplicatedStorage").DustfallVacuum.MissionState)
local Levels=require(game:GetService("ReplicatedStorage").DustfallVacuum.LevelConfig)
local RobotState=require(game:GetService("ReplicatedStorage").DustfallBase.RobotState)
local Cleaning=require(game:GetService("ReplicatedStorage").DustfallDust.CleaningState)
local SurfaceIndex=require(game:GetService("ReplicatedStorage").DustfallDust.CleaningSurfaceIndex)
local name=Config.StoreName..(if RunService:IsStudio() then Config.StudioSuffix else "")
local DataStores=game:GetService("DataStoreService")
local store
local Economy={}
type Account={session:string,ready:boolean,busy:boolean,expires:number,status:string,
 closing:boolean?,closeOperation:any,nextCloseRetry:number?,closeDeadline:number?,finalInventory:any,inventoryReady:boolean?,savedInventoryRevision:number?,nextSave:number?,nextRefresh:number?,lastBytes:number?,coins:number?,sequence:number?,missionDirty:boolean?,xpDirty:boolean?,
 settings:any,settingsDirty:boolean?,settingsRequest:number?,
 progression:{version:number,totalXP:number,collectionXP:number}?,
 missions:{version:number,active:string?,progress:number,claimed:{[string]:boolean}}?,
 robots:any,robotDirty:boolean?,cleaning:any,cleaningDirty:boolean?,tutorial:any,tutorialDirty:boolean?,
 equipment:{version:number,equipped:string,owned:{[string]:boolean}}?,base:any,
	events:any,processing:any,cosmetics:any,pendingEventRewards:{[string]:{instanceId:string,eventId:string,tier:string,coins:number,xp:number}}?}
local accounts: {[any]: Account} = {}
-- Player objects distinguish sessions; weak keys avoid retaining departed players
-- once callers and the engine no longer reference them.
local closeResults=setmetatable({},{__mode="k"})
local shuttingDown=false
local admittedUserId

local function missionAttributes(player,account)
	if not account.missions or not player.Parent then return end
	local state=account.missions
	local current=MissionState.next(state)
	player:SetAttribute("MissionActive",state.active)
	player:SetAttribute("MissionCurrent",current and current.Id)
	player:SetAttribute("MissionProgress",state.progress)
	for _,item in Missions.Ordered do player:SetAttribute("MissionClaimed_"..item.Id,state.claimed[item.Id]==true) end
	player:SetAttribute("MissionDataReady",true)
end

local function publish(player,account)
	if accounts[player]~=account or not player.Parent then return end
	player:SetAttribute("CoinsReady",account.ready and account.expires>os.time() and not account.closing)
	player:SetAttribute("EconomyStatus",account.status)
	player:SetAttribute("ProfileSessionLost",account.sessionLost==true)
 if account.tutorial then
  player:SetAttribute("TutorialStep",account.tutorial.step)
  player:SetAttribute("TutorialCollected",account.tutorial.collected)
  player:SetAttribute("TutorialSkipped",account.tutorial.skipped)
 end
	if account.coins~=nil then player:SetAttribute("Coins",account.coins) end
	if account.events then
		for discovery,owned in account.events.discoveries do
			if owned then player:SetAttribute("EventDiscovery_"..discovery,true) end
		end
		for unlock,owned in account.events.unlocks do
			if owned then player:SetAttribute("EventUnlock_"..unlock,true) end
		end
	end
	if account.processing then
		player:SetAttribute("ProcessingContractId",account.processing.active)
		player:SetAttribute("ProcessingContractProgress",account.processing.progress)
		player:SetAttribute("ProcessingContractReady",account.processing.active~=nil)
	end
	if account.cosmetics then
		for _,group in require(game:GetService("ReplicatedStorage").DustfallVacuum.CosmeticDefinitions).Groups do
			player:SetAttribute("Cosmetic"..group,account.cosmetics.equipped[group])
		end
	end
	if account.equipment then
		for id,item in Equipment.ById do if not item.Premium then player:SetAttribute("VacuumOwned_"..id,account.equipment.owned[id]==true) end end
	end
	if account.robots then
		local robot=account.robots.owned.R1
		player:SetAttribute("RobotOwned_R1",robot~=nil)
		player:SetAttribute("RobotCargo",if robot then robot.collected-robot.delivered else 0)
		player:SetAttribute("RobotLifetime",if robot then robot.collected else 0)
		player:SetAttribute("RobotDelivered",if robot then robot.delivered else 0)
	end
	if account.cleaning then
		player:SetAttribute("CleanScore",account.cleaning.manual+account.cleaning.automated)
		player:SetAttribute("ManualCleanScore",account.cleaning.manual)
		player:SetAttribute("RobotCleanScore",account.cleaning.automated)
	end
	missionAttributes(player,account)
	if account.progression then
		local view=Levels.view(account.progression.totalXP)
		player:SetAttribute("PlayerLevel",view.level)
		player:SetAttribute("StrengthMultiplier",view.strength)
		player:SetAttribute("TotalXP",account.progression.totalXP)
	end
	player:SetAttribute("ProgressionReady",account.ready and account.expires>os.time() and not account.closing)
end

local function budgetAvailable()
 -- UpdateAsync consumes BOTH standard read and write budgets.
 return DataStores:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead)>=1
  and DataStores:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)>=1
end
local function update(player,account,transform)
	if account.sessionLost then return nil,"SessionLost" end
	if account.busy then return nil,"Busy" end
	account.busy=true
 local settingsSnapshot=if account.settingsDirty then account.settings else nil
 local wroteSettings=false
 if account.ready and player.Parent then player:SetAttribute("SaveStatus","Saving") end
 local deadline=math.min(os.clock()+Config.OperationTimeout,account.closeDeadline or math.huge)
 local inventorySnapshot,inventoryRevision
 if account.inventoryReady then
  inventorySnapshot,inventoryRevision=Inventory.snapshot(player)
  inventorySnapshot=inventorySnapshot or account.finalInventory
 end
 local snapshot=if account.missions then MissionState.read(account.missions) else nil
 local tutorialSnapshot=account.tutorial and Ledger.tutorial(account.tutorial)
	local xpSnapshot=if account.progression then Levels.read(account.progression) else nil
	local robotSnapshot=if account.robots then RobotState.read(account.robots) else nil
	local cleanSnapshot=if account.cleaning then Cleaning.read(account.cleaning,nil,nil,true) else nil
	-- UpdateAsync returns an extensible versioned profile; Ledger validates it.
	local outcome: any = nil
	local reason: string? = nil
	local writeUncertain = false
	for attempt=1,Config.MaxSaveAttempts do
  if os.clock()>=deadline then reason="Timeout";break end
		local proposedWrite = false
		local ok,result=pcall(function()
			-- An unpublished Studio place can reject GetDataStore itself. Keep
			-- that failure inside the retry boundary so the vacuum still loads.
			while not budgetAvailable() do
    if os.clock()>=deadline then error("DataStore budget wait timed out") end
    task.wait(.25)
   end
   store=store or DataStores:GetDataStore(name)
			return store:UpdateAsync("player_"..player.UserId,function(old)
    -- A release may have committed even when its response was lost. Do not
    -- merge snapshots back into an already released profile.
    if account.closing and old and old.sessionId==nil and old.lastReleasedSession==account.session then
     proposedWrite=true
     return old
    end
    if inventorySnapshot then
     local merged,message=Ledger.inventoryProgress(old,account.session,inventorySnapshot)
     if not merged then reason=message;return nil end
     old=merged
    end
    if tutorialSnapshot then
     local merged,message=Ledger.tutorialProgress(old,account.session,tutorialSnapshot)
     if not merged then reason=message;return nil end
     old=merged
    end
    if snapshot then
					local merged,message=Ledger.missionProgress(old,account.session,snapshot)
					if not merged then reason=message;return nil end
					old=merged
				end
				if xpSnapshot then
					local merged,message=Ledger.progressionProgress(old,account.session,xpSnapshot)
					if not merged then reason=message;return nil end
					old=merged
				end
				if robotSnapshot then
					local merged,message=Ledger.robotProgress(old,account.session,robotSnapshot)
					if not merged then reason=message;return nil end
					old=merged
				end
				if cleanSnapshot then
					local merged,message=Ledger.cleaningProgress(old,account.session,cleanSnapshot)
					if not merged then reason=message;return nil end
					old=merged
				end
				local value,message=transform(old)
				reason=message
    if value then
     local priorSettings=value.settings
     wroteSettings=settingsSnapshot~=nil
     if settingsSnapshot then value.settings=settingsSnapshot end
     local bytes=#HttpService:JSONEncode(value)
     -- Never let an optional preference change crowd out progress on a
     -- nearly full profile. Keep the last durable choices and retry later.
     if settingsSnapshot and bytes>Config.MaxProfileBytes then
      value.settings=priorSettings
      wroteSettings=false
      bytes=#HttpService:JSONEncode(value)
     end
     assert(bytes<=Config.MaxProfileBytes,"Profile exceeds safe byte limit; refusing truncated save")
     account.lastBytes=bytes
     proposedWrite=true
    end
    return value
			end)
		end)
		if ok then outcome=result; if not outcome then reason=reason or "Unavailable" end; break end
		writeUncertain = writeUncertain or proposedWrite
		reason="Unavailable"
		warn("Dustfall Coins request failed for "..player.UserId..": "..tostring(result))
		if attempt<Config.MaxSaveAttempts then
   local delay=math.min(Config.RetryMaxSeconds,Config.RetryBaseSeconds*2^(attempt-1))
   if os.clock()+delay>=deadline then break end
   task.wait(delay)
  end
	end
	account.busy=false
	if accounts[player]~=account then return nil,"Closed" end
	if outcome then
  local savedTutorial=Ledger.tutorial(outcome.tutorial)
  local latest=account.tutorial
  account.tutorial=Ledger.tutorial(savedTutorial)
  if latest then
   account.tutorial.step=math.max(savedTutorial.step,latest.step)
   account.tutorial.collected=math.max(savedTutorial.collected,latest.collected)
   account.tutorial.skipped=savedTutorial.skipped or latest.skipped
  end
  account.tutorialDirty=account.tutorial.step~=savedTutorial.step or account.tutorial.collected~=savedTutorial.collected
  if inventorySnapshot then account.savedInventoryRevision=inventoryRevision end
  if wroteSettings and account.settings==settingsSnapshot then
   account.settingsDirty=false
   if player.Parent then player:SetAttribute("SettingsPending",false) end
  end
  account.nextSave=os.clock()+Config.AutosaveSeconds
  account.nextRefresh=os.clock()+Config.RefreshSeconds
  if player.Parent then
   player:SetAttribute("LastSavedAt",os.time())
   player:SetAttribute("ProfileBytes",account.lastBytes)
   player:SetAttribute("SaveStatus","Saved")
  end
  local saved=MissionState.read(outcome.missions)
		account.missions=MissionState.merge(saved,account.missions)
		account.missionDirty=account.missions.progress>saved.progress
		local savedXP=Levels.read(outcome.progression)
		account.progression=Levels.merge(savedXP,account.progression)
		account.xpDirty=account.progression.collectionXP>savedXP.collectionXP
		local savedRobots=RobotState.read(outcome.robots)
		account.robots=RobotState.merge(savedRobots,account.robots)
		local robot,savedRobot=account.robots.owned.R1,savedRobots.owned.R1
		account.robotDirty=robot~=nil and savedRobot~=nil and robot.collected>savedRobot.collected
		local savedClean=Cleaning.read(outcome.cleaning)
		account.cleaning=Cleaning.merge(savedClean,account.cleaning)
		account.cleaningDirty=account.cleaning.manual>savedClean.manual or account.cleaning.automated>savedClean.automated
			or Cleaning.surface(account.cleaning).units>Cleaning.surface(savedClean).units
	end
 if not outcome and reason=="SessionLost" then
  account.sessionLost,account.ready,account.status=true,false,"Profile session lost; rejoin"
  publish(player,account)
 end
 if not outcome and player.Parent then player:SetAttribute("SaveStatus",reason or "Failed") end
 return outcome,reason,not outcome and reason~="SessionLost" and writeUncertain
end

function Economy.sessionLost(player)
	local account=accounts[player]
	return account~=nil and account.sessionLost==true
end

function Economy.ready(player)
	local account=accounts[player]
	return account~=nil and account.ready and not account.closing and not shuttingDown and account.expires>os.time()
end

function Economy.open(player)
	if accounts[player] or shuttingDown then return end
 if Config.SoloRelease and not (RunService:IsStudio() and Config.AllowStudioMultiplayer) then
  if admittedUserId and admittedUserId~=player.UserId then
   player:Kick("Project Dustfall is currently solo. Please join a fresh server.")
   return
  end
  admittedUserId=player.UserId -- Never reassign a used shared surface to another owner.
 end
	local account={session=HttpService:GenerateGUID(false),ready=false,busy=false,expires=0,status="Loading Coins"}
	accounts[player]=account
	player:SetAttribute("Coins",nil)
	publish(player,account)
	while accounts[player]==account and player.Parent==Players and not account.closing do
		local result,reason=update(player,account,function(old) return Ledger.claim(old,account.session,os.time(),player.UserId) end)
		if result then
			account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
			account.base=Ledger.base(result,player.UserId)
			account.equipment=Ledger.equipment(result)
			account.events=Ledger.events(result.events)
			account.processing=Ledger.processingState(result.processing)
			account.cosmetics=Ledger.cosmetics(result)
			account.settings=result.settings
			Inventory.restore(player,Ledger.inventory(result))
   account.inventoryReady=true
   account.savedInventoryRevision=select(2,Inventory.snapshot(player))
   local stagger=(player.UserId%997)/997*Config.StaggerSeconds
   account.nextSave=os.clock()+Config.AutosaveSeconds+stagger
   account.nextRefresh=os.clock()+Config.RefreshSeconds+stagger
   account.ready,account.status=true,"Ready"
   publish(player,account)
			return
		end
		account.status=if reason=="SessionBusy" then "Waiting for previous session" else "Coins unavailable; retrying"
		publish(player,account)
		task.wait(Config.RetrySeconds)
	end
end

-- Only the caller's leased profile can be read or updated. Settings edits
-- replace a small immutable snapshot and ride the existing dirty-save timer.
function Economy.preferences(player,patch)
	if not Economy.ready(player) then return nil end
	local account=accounts[player]
	local now=os.clock()
	if now<(account.settingsRequest or 0) then return nil end
	account.settingsRequest=now+.2
	local Model=require(game:GetService("ReplicatedStorage").DustfallMoon.SettingsModel)
	if accounts[player]~=account or not Economy.ready(player) then return nil end
	local current=Model.read(account.settings)
	if patch==nil then return current end
	local nextValues=Model.patch(current,patch)
	if not nextValues then return nil end
	if nextValues~=current then
		account.settings=nextValues
		account.settingsDirty=true
		player:SetAttribute("SettingsPending",true)
	end
	return table.clone(nextValues)
end

function Economy.base(player)
	local account=accounts[player]
	return if Economy.ready(player) then Ledger.base({base=account.base},player.UserId) else nil
end

function Economy.equipment(player)
	local account=accounts[player]
	return if Economy.ready(player) then Ledger.equipment({equipment=account.equipment}) else nil
end

function Economy.events(player)
 local account=accounts[player]
 return if Economy.ready(player) then Ledger.events(account.events) else nil
end
function Economy.processing(player)
	local account=accounts[player]
	return if Economy.ready(player) then Ledger.processingState(account.processing) else nil
end
function Economy.cosmetics(player)
	local account=accounts[player]
	return if Economy.ready(player) then Ledger.cosmetics({cosmetics=account.cosmetics}) else nil
end
function Economy.cosmeticEquip(player,group,id)
	if not Economy.ready(player) then return nil,"Unavailable" end
	local account=accounts[player]
	local result,reason=update(player,account,function(old)
		return Ledger.cosmeticEquip(old,account.session,group,id,os.time())
	end)
	if not result then return nil,reason end
	account.cosmetics=Ledger.cosmetics(result);account.expires=result.leaseUntil
	publish(player,account)
	return Economy.cosmetics(player)
end
function Economy.processingAction(player,action,contractId,operationId)
	if not Economy.ready(player) then return nil,"Unavailable" end
	local account=accounts[player]
	local result,reason=update(player,account,function(old)
		return Ledger.processingAction(old,account.session,player.UserId,action,contractId,operationId,os.time())
	end)
	if not result then
		if reason=="SessionLost" then account.ready=false;publish(player,account) end
		return nil,reason
	end
	account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
	account.processing=Ledger.processingState(result.processing)
	publish(player,account)
	return Economy.processing(player)
end
-- Non-yielding handoff from a server-confirmed event objective. A normal
-- PlayerRemoving/BindToClose save includes queued grants even when the reward
-- worker has not reached UpdateAsync yet.
function Economy.queueEventReward(player,instanceId,eventId,tier,coins,xp)
 if not Economy.ready(player) then return false end
 local account=accounts[player]
 account.pendingEventRewards=account.pendingEventRewards or {}
 local key=instanceId..":"..tier
 local previous=account.pendingEventRewards[key]
 if previous then
  assert(previous.eventId==eventId and previous.coins==coins and previous.xp==xp,"Event reward retry changed")
 else
  account.pendingEventRewards[key]={instanceId=instanceId,eventId=eventId,tier=tier,coins=coins,xp=xp}
 end
 return true
end
function Economy.eventReward(player,instanceId,eventId,tier,coins,xp)
 if not Economy.ready(player) then return nil,"Unavailable" end
 local account=accounts[player]
 local result,reason=update(player,account,function(old)
  return Ledger.eventReward(old,account.session,instanceId,eventId,tier,coins,xp,os.time())
 end)
 if not result then
  if reason=="SessionLost" then account.ready=false;publish(player,account) end
  return nil,reason
 end
 account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
 account.events=Ledger.events(result.events)
 if account.pendingEventRewards then account.pendingEventRewards[instanceId..":"..tier]=nil end
 publish(player,account)
 return true
end
function Economy.adminAction(player,opId,kind,amount)
 if not Economy.ready(player) then return nil,"Unavailable" end
 local account=accounts[player]
 local result,reason=update(player,account,function(old)
  return Ledger.adminAction(old,account.session,player.UserId,opId,kind,amount,os.time())
 end)
 if not result then
  if reason=="SessionLost" then account.ready=false;publish(player,account) end
  return nil,reason
 end
 account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
 account.equipment=Ledger.equipment(result)
 account.base=Ledger.base(result,player.UserId)
 -- update() already reconciled concurrent collection XP and robot cargo.
 -- Replacing either snapshot here would discard gameplay arriving mid-save.
 publish(player,account)
 return {Coins=account.coins,TotalXP=account.progression.totalXP,Level=Levels.level(account.progression.totalXP)}
end
function Economy.adminDust(player,amount)
 if not Economy.ready(player) then return nil,"Unavailable" end
 local ok,reason=Inventory.adminSet(player,amount)
 if not ok then return nil,reason end
 local saved,saveReason=Economy.save(player)
 if not saved then return nil,"ChangedButSavePending:"..tostring(saveReason) end
 return {Dust=player:GetAttribute("Dust"),Capacity=player:GetAttribute("DustCapacity")}
end

function Economy.cleaning(player)
 local account=accounts[player]
 return account and account.cleaning -- Server read-only; immutable snapshots are replaced, never mutated.
end
function Economy.confirmCleaning(player,cells,kind)
 if not Economy.ready(player) then return 0 end
 local account=accounts[player]
 local state,added=Cleaning.mark(account.cleaning,cells,kind)
 if added>0 then
  account.cleaning=state;account.cleaningDirty=true
  if kind=="Manual" then Economy.tutorialEvent(player,"Collect",added) end
  publish(player,account)
 end
 return added
end

function Economy.tutorialEvent(player,event,units)
 if not Economy.ready(player) then return end
 local account=accounts[player]
 local before=account.tutorial
 if before.step==6 or event=="Equip" and before.step~=1 and before.step~=4
  or event=="Collect" and before.step~=2 or event=="Floor" and before.step~=4 then return end
 local state=Ledger.tutorialEvent(before,event,units or 0,player:GetAttribute("FloorBuilt")==true)
 if state.step~=before.step or state.collected~=before.collected then
  account.tutorial=state;account.tutorialDirty=true;publish(player,account)
 end
end
function Economy.tutorialAction(player,action)
 if not Economy.ready(player) then return false end
 local account=accounts[player]
 if action~="Skip" and action~="Complete" then return false end
 if account.tutorial.step==6 then return true end
 if action=="Complete" and account.tutorial.step~=5 then return false end
 local result=update(player,account,function(old) return Ledger.tutorialAction(old,account.session,action,os.time()) end)
 if result then account.expires=result.leaseUntil;publish(player,account) end
 return result~=nil
end
function Economy.cleaningMilestones(player)
 if not Economy.ready(player) then return nil,"Unavailable" end
 local account=accounts[player]
 local result,reason=update(player,account,function(old) return Ledger.cleaningMilestones(old,account.session,os.time()) end)
 if not result then
  if reason=="SessionLost" then account.ready=false;publish(player,account) end
  return nil,reason
 end
 account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
 publish(player,account)
 return account.cleaning.surfaces[SurfaceIndex.Key].paid
end

function Economy.robots(player)
 local account=accounts[player]
 -- Read-only cargo remains visible while a saved-profile connection is paused.
 return if account and account.robots then RobotState.read(account.robots) else nil
end
function Economy.collectRobot(player,units)
 assert(Economy.ready(player),"Robot collection requires a ready session")
 local account=accounts[player]
 account.robots=RobotState.collect(account.robots,units)
 account.robotDirty=true
 publish(player,account)
end
function Economy.robotAction(player,action,total)
 if not Economy.ready(player) then return nil,"Unavailable" end
 local account=accounts[player]
 local result,reason=update(player,account,function(old)
  if action=="Buy" then return Ledger.robotBuy(old,account.session,player.UserId,os.time()) end
  if action=="Deliver" then return Ledger.robotDelivery(old,account.session,total,os.time()) end
  return nil,"InvalidAction"
 end)
 if not result then
  if reason=="SessionLost" then account.ready=false;publish(player,account) end
  return nil,reason
 end
 account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
 publish(player,account)
 return RobotState.read(account.robots)
end

function Economy.progression(player)
	local account=accounts[player]
	return Levels.view(if account and account.progression then account.progression.totalXP else 0)
end
function Economy.collectXP(player,units)
	if not Economy.ready(player) then return end
	local account=accounts[player]
	account.progression=Levels.collect(account.progression,units)
	account.xpDirty=true
	publish(player,account)
end

function Economy.missions(player)
	local account=accounts[player]
	return if Economy.ready(player) then MissionState.read(account.missions) else nil
end
function Economy.collectMission(player,units)
	if not Economy.ready(player) then return end
	local account=accounts[player]
	local state=MissionState.advance(account.missions,"Collect",units)
	if state.progress==account.missions.progress then return end
	account.missions,account.missionDirty=state,true
	missionAttributes(player,account)
end
function Economy.missionAction(player,action,id)
	if not Economy.ready(player) then return nil,"Unavailable" end
	local account=accounts[player]
	local result,reason=update(player,account,function(old)
		return Ledger.missionAction(old,account.session,action,id,os.time())
	end)
	if not result then
		if reason=="SessionLost" then account.ready=false;publish(player,account) end
		return nil,reason
	end
	account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
	publish(player,account)
	return MissionState.read(account.missions)
end

function Economy.changeEquipment(player,id,buy)
 if Economy.sessionLost(player) then return nil,"SessionLost" end
	if not Economy.ready(player) then return nil,"Unavailable" end
	local account=accounts[player]
	local result,reason,uncertain=update(player,account,function(old)
		return Ledger.equip(old,account.session,id,buy,os.time())
	end)
	if not result then
		if reason=="SessionLost" then account.ready=false; publish(player,account) end
		return nil,reason,uncertain
	end
	account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
	account.equipment=Ledger.equipment(result)
	publish(player,account)
	return Ledger.equipment(result)
end

function Economy.rememberPremium(player,id)
 if Economy.sessionLost(player) then return nil,"SessionLost" end
 if not Economy.ready(player) then return nil,"Unavailable" end
 local account=accounts[player]
 local result,reason,uncertain=update(player,account,function(old) return Ledger.preferPremium(old,account.session,id,os.time()) end)
 if not result then return nil,reason,uncertain end
 account.equipment=Ledger.equipment(result)
 account.expires=result.leaseUntil
 publish(player,account)
 return true
end

function Economy.build(player,id)
	local account=accounts[player]
	if not account or account.closing then return nil,"Closed" end
	local definition
	for _,item in BaseConfig.Buildings do if item.Id==id then definition=item; break end end
	if not definition then return nil,"UnknownBuilding" end
	local result,reason=update(player,account,function(old)
		return Ledger.build(old,account.session,player.UserId,definition,os.time())
	end)
	if not result then
		if reason=="SessionLost" then account.ready=false; publish(player,account) end
		return nil,reason
	end
	account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
	account.base=Ledger.base(result,player.UserId)
	account.ready,account.status=true,"Ready"
	publish(player,account)
	return Ledger.base(result,player.UserId)
end

function Economy.receipt(player,purchaseId,productId)
	if not Economy.ready(player) then return nil,"Unavailable" end
	local account=accounts[player]
	local result,reason=update(player,account,function(old)
		return Ledger.receipt(old,account.session,purchaseId,productId,os.time())
	end)
	if not result then
		if reason=="SessionLost" then account.ready=false; publish(player,account) end
		return nil,reason
	end
	local grant=result.receipts[purchaseId]
	account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
	publish(player,account)
	return grant.coins
end

function Economy.transaction(player,dust)
	if not Economy.ready(player) then return nil end
	local account=accounts[player]
	return {session=account.session,sequence=account.sequence+1,dust=dust,missionId=account.missions.active}
end

function Economy.commit(player,transaction)
	local account=accounts[player]
	if not account or account.closing or account.session~=transaction.session then return nil,"Closed" end
	local result,reason=update(player,account,function(old)
		return Ledger.sell(old,transaction.session,transaction.sequence,transaction.dust,os.time(),transaction.missionId)
	end)
	if result then
		account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
		account.processing=Ledger.processingState(result.processing)
		account.ready,account.status=true,"Ready"
		publish(player,account)
		return result.Coins
	end
	if reason=="SessionLost" then return nil,reason end
	if reason=="SequenceMismatch" then account.ready=false end
	account.status="Sale pending; retrying save"
	publish(player,account)
	return nil,reason
end

-- Called synchronously before Inventory.remove, so a scheduled close cannot
-- race teardown. Gameplay is gated immediately; in-flight transactions reconcile
-- their absolute counters in the final atomic profile update.
function Economy.freeze(player)
 local account=accounts[player]
 if not account or account.closing then return end
 account.finalInventory=Inventory.snapshot(player)
 account.closing,account.ready=true,false
 account.closeDeadline=os.clock()+Config.CloseTimeout
 publish(player,account)
end
function Economy.close(player)
 local account=accounts[player]
 if not account then
  local previous=closeResults[player]
  if previous then return previous.success,previous.reason end
  return false,"NotLoaded"
 end
 Economy.freeze(player)
 local operation=account.closeOperation
 if operation then
  -- Every waiter observes THIS attempt's result, even if a later retry starts.
  while not operation.done do task.wait(.1) end
  return operation.success,operation.reason
 end
 operation={done=false,success=false}
 account.closeOperation=operation
 while account.busy and os.clock()<account.closeDeadline do task.wait(.1) end
 local result,reason
 if not account.busy and os.clock()<account.closeDeadline then
  local queued=table.clone(account.pendingEventRewards or {})
  result,reason=update(player,account,function(old)
   for _,grant in queued do
    local merged,message=Ledger.eventReward(old,account.session,grant.instanceId,grant.eventId,grant.tier,grant.coins,grant.xp,os.time())
    if not merged then return nil,message end
    old=merged
   end
   return Ledger.release(old,account.session)
  end)
 end
 if not result then
  warn("Dustfall final save NOT confirmed for "..player.UserId..": "..tostring(reason or "Deadline"))
 end
 operation.success,operation.reason=result~=nil,if result then nil else reason or "Deadline"
 operation.done=true
 closeResults[player]=operation
 -- A different durable lease makes this snapshot permanently unwritable.
 if result or reason=="SessionLost" then
  if accounts[player]==account then accounts[player]=nil end
 else
  -- Keep frozen inventory/masks/cargo until a confirmed retry. Never release
  -- ownership locally merely because the bounded request batch failed.
  account.nextCloseRetry=os.clock()+Config.SaveRetrySeconds
 end
 return operation.success,operation.reason
end

local function dirty(player,account)
 local _,revision=Inventory.snapshot(player)
 return account.settingsDirty or account.tutorialDirty or account.missionDirty or account.xpDirty or account.robotDirty or account.cleaningDirty
  or (account.inventoryReady and revision~=account.savedInventoryRevision)
end
function Economy.save(player)
 local account=accounts[player]
 if not account or not account.ready or account.closing then return false,"Unavailable" end
 if account.busy then return false,"Busy" end
 local result,reason=update(player,account,function(old) return Ledger.renew(old,account.session,os.time()) end)
 if result then
  account.expires=result.leaseUntil;account.status="Ready"
 elseif reason~="SessionLost" then account.status="Save unavailable; retrying" end
 publish(player,account)
 return result~=nil,reason
end

-- One scheduler, deterministic per-player staggering, one request in flight.
-- Clean profiles need only a lease heartbeat; it is not a gameplay autosave.
task.spawn(function()
 while not shuttingDown do
  task.wait(1)
  for player,account in accounts do
   if account.closing then
    local operation=account.closeOperation
    if operation and operation.done and not operation.success and operation.reason~="SessionLost"
     and not account.busy and os.clock()>=(account.nextCloseRetry or math.huge) then
     account.closeOperation=nil
     account.closeDeadline=os.clock()+Config.CloseTimeout
     task.spawn(Economy.close,player)
    end
    continue
   end
   if not account.ready or account.busy then continue end
   local due=if dirty(player,account) then account.nextSave else account.nextRefresh
   if os.clock()<(due or math.huge) then continue end
   account.nextSave=os.clock()+Config.SaveRetrySeconds
   account.nextRefresh=account.nextSave
   task.spawn(Economy.save,player)
  end
 end
end)

Players.PlayerRemoving:Connect(function(player)
 Economy.freeze(player)
 task.spawn(Economy.close,player)
end)

game:BindToClose(function()
	shuttingDown=true
	for player,account in accounts do
  local operation=account.closeOperation
  if operation and operation.done and not operation.success and not account.busy then
   account.closeOperation=nil
   account.closeDeadline=os.clock()+Config.CloseTimeout
  end
  task.spawn(Economy.close,player)
 end
	local deadline=os.clock()+Config.CloseTimeout+1
	while next(accounts) and os.clock()<deadline do task.wait(0.1) end
end)

return Economy
