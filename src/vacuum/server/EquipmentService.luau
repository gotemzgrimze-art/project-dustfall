local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Definitions=require(Shared.EquipmentDefinitions)
local Economy=require(script.Parent.EconomyService)
local Inventory=require(script.Parent.VacuumInventory)
local Entitlements=require(script.Parent.PassEntitlementService)
local BaseConfig=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local Service={}
local selected,jobs,lastRequest,shops={},{},{},{}
local result,apply
local function effectiveCapacity(player,baseCapacity)
	local base=Economy.base(player)
	return BaseConfig.handheldCapacity(baseCapacity,base and base.purchased.DustSiloBuilt)
end
function Service.refreshCapacity(player)
	local definition=Service.selected(player)
	if not definition then return false end
	return Inventory.increaseCapacity(player,effectiveCapacity(player,definition.Capacity))
end

function Service.selected(player) return Definitions.ById[selected[player] or Definitions.Starter] end
function Service.registerShop(player,anchor) shops[player]=anchor end
function Service.openShop(player,anchor)
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if shops[player]~=anchor or not anchor.Parent or not root or not humanoid or humanoid.Health<=0 then return end
	if (root.Position-anchor.Position).Magnitude>Definitions.InteractionRange then return end
	result:FireClient(player,"Open")
end

function Service.restore(player)
	local saved=Economy.equipment(player)
	if not saved or player.Parent~=Players then return end
	local definition=Definitions.ById[saved.equipped]
 local preferred=Definitions.ById[saved.preferred]
 if preferred and preferred.Premium and Entitlements.check(player) then definition=preferred end
 if player.Parent~=Players or not Economy.ready(player) then return end
 local latest=Economy.equipment(player)
 -- A newer equip may have committed while the saved Pass preference was checked.
 if not latest or latest.equipped~=saved.equipped or latest.preferred~=saved.preferred then return end
 -- A revoked/expired premium preference may leave saved dust over capacity.
 -- Preserve it in the single inventory and block collection until sold.
 if not Inventory.revokeCapacity(player,effectiveCapacity(player,definition.Capacity)) then return end
 selected[player]=definition.Id
	player:SetAttribute("EquippedVacuumId",definition.Id)
	apply(player,definition,false,true)
end

local function ownsJob(player,job)
	return jobs[player]==job and player.Parent==Players
end

local function clearJob(player,job)
	if jobs[player]~=job then return end
	if job.swap and Inventory.isChanging(player) then Inventory.cancelEquipment(player) end
	jobs[player]=nil
	player:SetAttribute("EquipmentBusy",false)
end

local function beginJob(player,definition,swap)
	if swap then
		local ok,reason=Inventory.beginEquipment(player,effectiveCapacity(player,definition.Capacity))
		if not ok then return nil,reason end
	end
	local job={swap=swap}
	jobs[player]=job
	player:SetAttribute("EquipmentBusy",true)
	return job
end

local equipmentRejections={InsufficientCoins=true,NotOwned=true,UnknownEquipment=true,LevelRequired=true,PassRequired=true}

local function runJob(player,job,definition,onUncertain)
	local id=definition.Id
	if not ownsJob(player,job) then return nil,"Closed" end
	if definition.Premium then
		local active=Entitlements.check(player)
		if not ownsJob(player,job) then return nil,"Closed" end
		if not active then
			clearJob(player,job)
			return nil,if Economy.sessionLost(player) then "SessionLost" else "PassRequired"
		end
	end
	while ownsJob(player,job) do
		local changed,reason,uncertain
		if Economy.sessionLost(player) then reason="SessionLost"
		elseif definition.Premium then changed,reason,uncertain=Economy.rememberPremium(player,id)
		else changed,reason,uncertain=Economy.changeEquipment(player,id,not job.swap) end
		if not ownsJob(player,job) then return nil,"Closed" end
		if changed then
			if definition.Premium and not Entitlements.allowed(player) then
				local active=Entitlements.check(player)
				if not ownsJob(player,job) then return nil,"Closed" end
				if not active or Economy.sessionLost(player) then
					clearJob(player,job)
					return nil,if Economy.sessionLost(player) then "SessionLost" else "PassRequired"
				end
			end
			if job.swap then
				selected[player]=id
				Inventory.finishEquipment(player,effectiveCapacity(player,definition.Capacity))
				player:SetAttribute("EquippedVacuumId",id)
				local ok,message=pcall(apply,player,definition,true)
				if not ok then warn("Dustfall could not apply saved equipment: "..tostring(message)) end
				if not ownsJob(player,job) then return nil,"Closed" end
			end
			clearJob(player,job)
			if Economy.sessionLost(player) then return nil,"SessionLost" end
			return true
		end
		if reason=="SessionLost" or Economy.sessionLost(player) or reason=="Closed" then
			clearJob(player,job)
			return nil,"SessionLost"
		end
		if equipmentRejections[reason] then
			clearJob(player,job)
			return nil,reason
		end
		if uncertain and onUncertain then
			onUncertain()
			onUncertain=nil
		end
		-- A failed response can hide a committed write. Keep the same job, ID and
		-- swap lock until the durable ownership/preference update is reconciled.
		task.wait(5)
	end
	return nil,"Closed"
end

function Service.request(player,action,id)
	if (action~="Buy" and action~="Equip") or typeof(id)~="string" or not Definitions.ById[id] then return end
	if jobs[player] then return end
	local now=os.clock()
	if now-(lastRequest[player] or -math.huge)<Definitions.RequestCooldown then return end
	lastRequest[player]=now
	local function reject(reason) result:FireClient(player,reason,id) end
	if not Economy.ready(player) then
		reject(if Economy.sessionLost(player) then "SessionLost" else "Unavailable")
		return
	end
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health<=0 then reject("Unavailable"); return end
	local buying=action=="Buy"
	local definition=Definitions.ById[id]
	if definition.Premium then
		if buying then reject("PassRequired");return end
		if selected[player]==id and Entitlements.allowed(player) then reject("Equipped");return end
	else
		if buying then
			local anchor=shops[player]
			if not anchor or not anchor.Parent or (root.Position-anchor.Position).Magnitude>Definitions.InteractionRange then reject("VisitShop"); return end
		end
		local saved=Economy.equipment(player)
		if buying and saved.owned[id] then reject("Owned"); return end
		if buying and Economy.progression(player).level<definition.MinLevel then reject("LevelRequired");return end
		if not buying and not saved.owned[id] then reject("NotOwned"); return end
	end
	local job,reason=beginJob(player,definition,not buying)
	if not job then reject(reason);return end
	result:FireClient(player,"Pending",id)
	task.spawn(function()
		local ok,reason=runJob(player,job,definition,function() result:FireClient(player,"Reconciling",id) end)
		if player.Parent~=Players or reason=="Closed" then return end
		result:FireClient(player,if ok then (if buying then "Purchased" else "Equipped") else reason,id)
	end)
end

function Service.adminEquip(player,id)
	local definition=Definitions.ById[id]
	if not definition or definition.Premium then return nil,"InvalidEquipment" end
	if Economy.sessionLost(player) then return nil,"SessionLost" end
	if jobs[player] or not Economy.ready(player) then return nil,"Busy" end
	local saved=Economy.equipment(player)
	if not saved or not saved.owned[id] then return nil,"NotOwned" end
	local job,reason=beginJob(player,definition,true)
	if not job then return nil,reason end
	local changed,changeReason=runJob(player,job,definition)
	if not changed then return nil,changeReason end
	return {Equipped=id}
end

function Service.remove(player)
	local job=jobs[player]
	if job then clearJob(player,job) end
	selected[player],lastRequest[player],shops[player]=nil,nil,nil
end
function Service.start(callback)
	apply=callback
	local request=Instance.new("RemoteEvent")
	request.Name,request.Parent="EquipmentRequest",Shared
	result=Instance.new("RemoteEvent")
	result.Name,result.Parent="EquipmentResult",Shared
	request.OnServerEvent:Connect(function(player,...)
		if select("#",...)~=2 then return end
		Service.request(player,...)
	end)
	local elapsed=0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		elapsed+=dt
		if elapsed<.25 then return end
		elapsed=0
		for player,id in selected do
			if not Definitions.ById[id].Premium then continue end
			Entitlements.refreshIfDue(player)
			if not Entitlements.revoked(player) or jobs[player] or not Economy.ready(player) then continue end
			local saved=Economy.equipment(player)
			local fallback=Definitions.ById[saved.equipped] or Definitions.ById.MK1
			if not Inventory.revokeCapacity(player,effectiveCapacity(player,fallback.Capacity)) then continue end
			selected[player]=fallback.Id
			player:SetAttribute("EquippedVacuumId",fallback.Id)
			apply(player,fallback,true)
			result:FireClient(player,"AccessEnded",fallback.Id)
		end
	end)
end
return Service
