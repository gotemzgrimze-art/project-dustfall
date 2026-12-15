local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated:WaitForChild("DustfallVacuum")
local Config=require(Shared.VacuumConfig)
local Budget=require(Shared.CollectionBudget)
local Inventory=require(script.Parent.VacuumInventory)
local Economy=require(script.Parent.EconomyService)
local Sell=require(script.Parent.SellService)
local Model=require(script.Parent.VacuumModel)
local Equipment=require(script.Parent.EquipmentService)
local Entitlements=require(script.Parent.PassEntitlementService)
local Missions=require(script.Parent.MissionService)
local Progression=require(script.Parent.ProgressionService)
local Cosmetics=require(script.Parent.CosmeticService)
local eventRuntime=game:GetService("ServerScriptService").EventRuntime
local Events=if eventRuntime then require(eventRuntime.LunarEventService) else {start=function() end,collect=function() return 0,nil end}
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
-- The existing dust service remains the single authoritative resource ledger.
Replicated:WaitForChild("DustfallDust"):WaitForChild("DustChanges")
local Dust=require(game:GetService("ServerScriptService").DustRuntime.DustService)
local intent=Instance.new("RemoteEvent")
intent.Name,intent.Parent="VacuumIntent",Shared
local preferences=Instance.new("RemoteFunction")
preferences.Name="PlayerPreferences"
preferences.OnServerInvoke=function(player,...)
	if select("#",...)>1 then return nil end
	return Economy.preferences(player,...)
end
preferences.Parent=Shared
local states={}
local initialized={}
local spawnVersions={}
local studio=RunService:IsStudio()
local restoredProfiles={}
-- Share the installed visual templates once so ViewportFrames can display the
-- uploaded meshes on devices without runtime EditableMesh allocation.
local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallAssets")
if assets then
	local previews=Instance.new("Folder")
	previews.Name="ImportedPreviews"
	for _,definition in require(Shared.EquipmentDefinitions).ById do
		local template=assets:FindFirstChild(definition.Model)
		if template then template:Clone().Parent=previews end
	end
	previews.Parent=Shared
end
Sell.start()
Missions.start()
Progression.start()
Cosmetics.start()
Events.start()

local function clearBrushHint(state)
	state.brushHintUntil=nil
	if state.tool and state.tool:GetAttribute("BrushBudgetLimited")==true then
		state.tool:SetAttribute("BrushBudgetLimited",false)
	end
end

local function stop(state)
	clearBrushHint(state)
	state.active,state.tokens,state.brushTrace=false,0,nil
	state.rateSince=os.clock()
	if state.tool then state.tool:SetAttribute("SuctionActive",false) end
end

local function valid(player,state)
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	return character and root and humanoid and humanoid.Health>0 and state.tool and state.tool.Parent==character
		and state.tool:GetAttribute("EquipmentId")==state.definition.Id
		and state.nozzle and state.nozzle.Parent and (state.nozzle.WorldPosition-root.Position).Magnitude<=Config.MaxNozzleDistance
end

local aimRay=RaycastParams.new()
aimRay.FilterType=Enum.RaycastFilterType.Include
aimRay.FilterDescendantsInstances={workspace.Terrain}
aimRay.RespectCanCollide=true
local aimBases

local function markVacuumRestored(player,character,definition)
	if studio and restoredProfiles[player] and character:GetAttribute("StudioAvatarVacuumId")~=definition.Id then
		character:SetAttribute("StudioAvatarVacuumAt",workspace:GetServerTimeNow())
		character:SetAttribute("StudioAvatarVacuumId",definition.Id)
	end
end

local function spawn(player,character,autoEquip,reuse)
	spawnVersions[player]=(spawnVersions[player] or 0)+1
	local version=spawnVersions[player]
	local backpack=player:WaitForChild("Backpack",10)
	if not backpack or player.Parent~=Players or player.Character~=character or spawnVersions[player]~=version then return end
	local old=states[player]
	local definition=Equipment.selected(player)
	if reuse and old and old.definition.Id==definition.Id
		and (old.tool.Parent==character or old.tool.Parent==backpack) then
		markVacuumRestored(player,character,definition)
		return
	end
	local wasEquipped=reuse and old and old.tool.Parent==character
	if old then stop(old); Model.releasePose(old); if old.tool then old.tool:Destroy() end end
	local tool,nozzle=Model.create(definition)
	tool:SetAttribute("CosmeticSkinId",player:GetAttribute("CosmeticActiveVacuumSkin"))
	tool:SetAttribute("CosmeticEffectId",player:GetAttribute("CosmeticActiveVacuumEffect"))
	local state={tool=tool,nozzle=nozzle,definition=definition,active=false,tokens=0,lastIntent=0,lastPacket=-math.huge}
	states[player]=state
	tool.Unequipped:Connect(function() stop(state); Model.releasePose(state) end)
	tool.Parent=backpack
	if autoEquip or wasEquipped then
		local humanoid=character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health>0 then humanoid:EquipTool(tool) end
	end
	markVacuumRestored(player,character,definition)
end

Equipment.start(function(player,_definition,autoEquip,reuse)
	if studio and reuse then restoredProfiles[player]=true end
	if player.Character then spawn(player,player.Character,autoEquip,reuse) end
end)

local function added(player)
	if initialized[player] or player.Parent~=Players then return end
	initialized[player]=true
	player:GetAttributeChangedSignal("CosmeticActiveVacuumSkin"):Connect(function()
		local state=states[player];if state and state.tool then state.tool:SetAttribute("CosmeticSkinId",player:GetAttribute("CosmeticActiveVacuumSkin")) end
	end)
	player:GetAttributeChangedSignal("CosmeticActiveVacuumEffect"):Connect(function()
		local state=states[player];if state and state.tool then state.tool:SetAttribute("CosmeticEffectId",player:GetAttribute("CosmeticActiveVacuumEffect")) end
	end)
	Inventory.add(player)
	player:SetAttribute("EquippedVacuumId","MK1")
	player:SetAttribute("VacuumOwned_MK1",true)
	task.spawn(function()
		Economy.open(player)
		while player.Parent==Players and not Economy.ready(player) do task.wait(.25) end
		if player.Parent==Players then Equipment.restore(player) end
	end)
	player.CharacterAdded:Connect(function(character) task.spawn(spawn,player,character) end)
	if player.Character then task.spawn(spawn,player,player.Character) end
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player)
	local state=states[player]
	if state then Model.releasePose(state) end
	states[player]=nil
	initialized[player]=nil
	spawnVersions[player]=nil
	restoredProfiles[player]=nil
	Equipment.remove(player)
	Sell.remove(player)
	Inventory.remove(player)
end)
for _,player in Players:GetPlayers() do added(player) end

intent.OnServerEvent:Connect(function(player,...)
	if select("#",...)~=1 then return end
	local action=...
	if typeof(action)~="boolean" then return end
	local state=states[player]
	if not state then return end
	if not action then
		if state.active then stop(state) end
		return
	end
	local now=os.clock()
	if now-state.lastPacket<0.08 then return end
	state.lastPacket=now
	if not valid(player,state) then return end
	if not Economy.ready(player) or player:GetAttribute("CleaningReady")~=true then
		if player:GetAttribute("CleaningRestoreFailed")~=true then
		Progression.feedback(player,"ProfileLoading")
		end
		return
	end
	if Inventory.room(player)<=0 then
		if Inventory.isFull(player) then Progression.feedback(player,"StorageFull") end
		return
	end
	if not state.active or now-state.lastIntent>Config.HoldTimeout then state.rateSince=now end
	if not state.active and state.definition.Premium then Entitlements.refreshIfDue(player) end
	state.active,state.lastIntent=true,now
end)

local accumulated=0
RunService.PreSimulation:Connect(function(dt)
	accumulated+=dt
	local collect=accumulated>=Config.Tick
	local elapsed=accumulated
	if collect then accumulated=0 end
	for player,state in states do
		local definition=state.definition
		local character=player.Character
		local root=character and character:FindFirstChild("HumanoidRootPart")
		if not valid(player,state) then stop(state); Model.releasePose(state); continue end
		Economy.tutorialEvent(player,"Equip")
		Model.pose(character,state.tool,root,state)
		if state.active and Inventory.room(player)<=0 then
			if Inventory.isFull(player) then Progression.feedback(player,"StorageFull") end
			stop(state)
			continue
		end
		local active=Economy.ready(player) and player:GetAttribute("CleaningReady")==true and state.active and os.clock()-state.lastIntent<=Config.HoldTimeout and Inventory.room(player)>0
		if definition.Premium then
			Entitlements.refreshIfDue(player)
			active=active and Entitlements.allowed(player)
		end
		state.tool:SetAttribute("SuctionActive",active)
		local now=os.clock()
		if collect then
			local activeElapsed=math.min(elapsed,math.max(0,now-(state.rateSince or now)))
			state.rateSince=now
			state.tokens=Budget.advance(state.tokens,activeElapsed,Progression.rate(player,definition.Rate),active,.15)
		end
		if not active then state.brushTrace=nil;clearBrushHint(state);continue end
		if state.brushHintUntil and now>=state.brushHintUntil then clearBrushHint(state) end
		if not collect and now-(state.brushSampleAt or -math.huge)<1/30 then continue end
		state.brushSampleAt=now
		local up=(root.Position-Planet.Center).Unit
		local origin=state.nozzle.WorldPosition
		local forward=state.nozzle.WorldCFrame.LookVector
		local bases=workspace:FindFirstChild("DustfallBases")
		if bases~=aimBases then
			aimBases=bases
			aimRay.FilterDescendantsInstances=if bases then {workspace.Terrain,bases} else {workspace.Terrain}
		end
		-- Sample turns between credit ticks. A missed or obstructed probe
		-- splits the path even if no whole Dust unit was available that frame.
		local direction=forward*1.1-up*2
		local hit=workspace:Raycast(origin,direction.Unit*definition.Radius,aimRay)
		if not hit or hit.Instance~=workspace.Terrain or (hit.Position-origin).Magnitude>definition.Radius then
			state.brushTrace=nil
			Progression.feedback(player,"AimAtDust")
			continue
		end
		local trace=state.brushTrace or {}
		local previous=trace[#trace]
		local node={position=hit.Position,origin=origin,forward=forward}
		if previous and ((previous.position-hit.Position).Magnitude>math.min(8,definition.Radius*2)
			or (previous.origin-origin).Magnitude>8 or previous.forward:Dot(forward)<0.3) then
			trace={}
			previous=nil
		end
		if previous and (previous.position-hit.Position).Magnitude<0.12 and previous.forward:Dot(forward)>0.995 then
			trace[#trace]=node
		else
			table.insert(trace,node)
			if #trace>6 then table.remove(trace,1) end
		end
		local length=0
		for index=#trace,2,-1 do
			local step=(trace[index].position-trace[index-1].position).Magnitude
			if length+step>8 then
				trace=table.move(trace,index,#trace,1,{})
				break
			end
			length+=step
		end
		state.brushTrace=trace
		if not collect or state.tokens<1 then continue end
		-- Temporary EventDust has its own authoritative resource ledger. Only one
		-- layer can pay for a vacuum tick; permanent masks never see this result.
		local eventAmount,eventState=Events.collect(player,origin,hit.Position,definition.Radius,
			math.min(math.floor(state.tokens),Inventory.room(player)),state.nozzle.WorldCFrame.LookVector)
		if eventAmount>0 then
			state.brushTrace=nil
			clearBrushHint(state)
			state.tokens-=eventAmount
			Inventory.collect(player,eventAmount)
			state.tool:SetAttribute("CollectionPulse",(state.tool:GetAttribute("CollectionPulse") or 0)+1)
			Progression.collected(player,eventAmount)
			Events.confirmCollected(player,eventAmount,eventState)
			continue
		end
		state.brushTrace={node}
		local path={}
		for index,sample in trace do path[index]=sample.position end
		local budget=math.min(math.floor(state.tokens),Inventory.room(player))
		local removed,outcome=Dust.sweepPath(path,definition.Radius,budget,function(point,t,index)
			local start=trace[index]
			local finish=trace[index+1] or start
			local sampleOrigin=start.origin:Lerp(finish.origin,t)
			local sampleForward=start.forward:Lerp(finish.forward,t).Unit
			local delta=point-sampleOrigin
			if delta.Magnitude>definition.Radius or delta:Dot(sampleForward)<-0.25 then return false end
			local allowed,index,required=Progression.region(player,point)
			if not allowed then Progression.locked(player,index,required);return false end
			local obstruction=workspace:Raycast(sampleOrigin,delta,aimRay)
			return not obstruction or (obstruction.Position-point).Magnitude<0.5
		end,{player=player,kind="Manual"})
		if #removed>0 then
			if #removed==budget and length>=1.35 and Inventory.room(player)>#removed then
				state.brushHintUntil=now+0.35
				if state.tool:GetAttribute("BrushBudgetLimited")~=true then state.tool:SetAttribute("BrushBudgetLimited",true) end
			end
			state.tokens-=#removed
			Inventory.collect(player,#removed)
			state.tool:SetAttribute("CollectionPulse",(state.tool:GetAttribute("CollectionPulse") or 0)+1)
			Missions.collected(player,#removed)
			Progression.collected(player,#removed)
			Dust.confirm(player,removed,"Manual")
		elseif outcome=="AlreadyClean" then
			Progression.feedback(player,"AlreadyClean")
		end
	end
end)
