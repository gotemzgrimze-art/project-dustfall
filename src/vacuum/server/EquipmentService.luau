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
 -- A revoked/expired premium preference may leave saved dust over capacity.
 -- Preserve it in the single inventory and block collection until sold.
 if not Inventory.revokeCapacity(player,effectiveCapacity(player,definition.Capacity)) then return end
 selected[player]=definition.Id
	player:SetAttribute("EquippedVacuumId",definition.Id)
	apply(player,definition,false,true)
end

function Service.request(player,action,id)
	if (action~="Buy" and action~="Equip") or typeof(id)~="string" or not Definitions.ById[id] then return end
	if jobs[player] then return end
	local now=os.clock()
	if now-(lastRequest[player] or -math.huge)<Definitions.RequestCooldown then return end
	lastRequest[player]=now
	local function reject(reason) result:FireClient(player,reason,id) end
	if not Economy.ready(player) then reject("Unavailable"); return end
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health<=0 then reject("Unavailable"); return end
	local buying=action=="Buy"
	local definition=Definitions.ById[id]
	if definition.Premium then
		if buying then reject("PassRequired");return end
		if selected[player]==id and Entitlements.allowed(player) then reject("Equipped");return end
		local ok,reason=Inventory.beginEquipment(player,effectiveCapacity(player,definition.Capacity))
		if not ok then reject(reason);return end
		local job={}
		jobs[player]=job
		player:SetAttribute("EquipmentBusy",true)
		task.spawn(function()
			local active=Entitlements.check(player) -- Fresh check; no client or saved unlock.
   if active then
    local remembered=Economy.rememberPremium(player,id)
    if not remembered then
     if jobs[player]==job then jobs[player]=nil;player:SetAttribute("EquipmentBusy",false);Inventory.cancelEquipment(player);reject("Unavailable") end
     return
    end
   end
			if jobs[player]~=job or player.Parent~=Players then return end
			jobs[player]=nil
			player:SetAttribute("EquipmentBusy",false)
			if not active then Inventory.cancelEquipment(player);reject("PassRequired");return end
			selected[player]=id
			Inventory.finishEquipment(player,effectiveCapacity(player,definition.Capacity))
			player:SetAttribute("EquippedVacuumId",id)
			apply(player,definition,true)
			result:FireClient(player,"Equipped",id)
		end)
		return -- Pass/trial benefits never become saved equipment ownership.
	end
	if buying then
		local anchor=shops[player]
		if not anchor or not anchor.Parent or (root.Position-anchor.Position).Magnitude>Definitions.InteractionRange then reject("VisitShop"); return end
	end
	local saved=Economy.equipment(player)
	if buying and saved.owned[id] then reject("Owned"); return end
	if buying and Economy.progression(player).level<definition.MinLevel then reject("LevelRequired");return end
	if not buying and not saved.owned[id] then reject("NotOwned"); return end
	if not buying then
		local ok,reason=Inventory.beginEquipment(player,effectiveCapacity(player,definition.Capacity))
		if not ok then reject(reason); return end
	end
	local job={}
	jobs[player]=job
	player:SetAttribute("EquipmentBusy",true)
	result:FireClient(player,"Pending",id)
	task.spawn(function()
		while jobs[player]==job and player.Parent==Players do
			local equipment,reason=Economy.changeEquipment(player,id,buying)
			if equipment then
				if jobs[player]~=job or player.Parent~=Players then return end
				if not buying then
					selected[player]=id
					Inventory.finishEquipment(player,effectiveCapacity(player,definition.Capacity))
					player:SetAttribute("EquippedVacuumId",id)
					apply(player,definition,true)
				end
				jobs[player]=nil
				player:SetAttribute("EquipmentBusy",false)
				result:FireClient(player,if buying then "Purchased" else "Equipped",id)
				return
			end
			if reason=="InsufficientCoins" or reason=="NotOwned" or reason=="UnknownEquipment" or reason=="LevelRequired" then
				if not buying then Inventory.cancelEquipment(player) end
				jobs[player]=nil
				player:SetAttribute("EquipmentBusy",false)
				reject(reason)
				return
			end
			if reason=="SessionLost" or reason=="Closed" then
				if jobs[player]~=job or player.Parent~=Players then return end
				if not buying then Inventory.cancelEquipment(player) end
				jobs[player]=nil
				player:SetAttribute("EquipmentBusy",false)
				reject("SessionLost")
				return
			end
			-- Keep the same equipment ID and inventory lock after an uncertain write.
			-- Purchases use durable ownership; no new transaction can overtake this job.
			result:FireClient(player,"Pending",id)
			task.wait(5)
		end
	end)
end

function Service.adminEquip(player,id)
 local definition=Definitions.ById[id]
 if not definition or definition.Premium then return nil,"InvalidEquipment" end
 if jobs[player] or not Economy.ready(player) then return nil,"Busy" end
 local saved=Economy.equipment(player)
 if not saved or not saved.owned[id] then return nil,"NotOwned" end
 local ok,reason=Inventory.beginEquipment(player,effectiveCapacity(player,definition.Capacity))
 if not ok then return nil,reason end
 local job={};jobs[player]=job
 local changed,changeReason=Economy.changeEquipment(player,id,false)
 jobs[player]=nil
 if not changed then Inventory.cancelEquipment(player);return nil,changeReason end
 selected[player]=id
 Inventory.finishEquipment(player,effectiveCapacity(player,definition.Capacity))
 player:SetAttribute("EquippedVacuumId",id)
 apply(player,definition,true)
 return {Equipped=id}
end

function Service.remove(player)
	selected[player],jobs[player],lastRequest[player],shops[player]=nil,nil,nil,nil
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
