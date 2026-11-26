local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Config=require(Shared.VacuumConfig)
local Visuals=require(script.Parent.VacuumVisuals)
local player=Players.LocalPlayer
local intent=Shared:WaitForChild("VacuumIntent")
local models={}
local generations={}
local retryAt={}
local held=false
local boundTool
local inputConnections={}

local function stopEffects(model)
	model.spin=0
	if model.emitter then model.emitter.Enabled=false end
	if model.sound then model.sound:Stop() end
end
local function dispose(tool)
	local record=models[tool]
	if not record then return end
	stopEffects(record.model)
	Visuals.destroy(record.model)
	if record.model.emitter then record.model.emitter:Destroy() end
	if record.model.sound then record.model.sound:Destroy() end
	models[tool]=nil
end

local function equipped(owner,tool)
	local character=owner.Character
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	return character and humanoid and humanoid.Health>0 and tool.Parent==character and tool:FindFirstChild("Handle")
end

local function stop()
	held=false
	local record=boundTool and models[boundTool]
	if record then stopEffects(record.model) end
	intent:FireServer(false)
end
local function bind(tool)
	if boundTool==tool then return end
	stop()
	for _,connection in inputConnections do connection:Disconnect() end
	inputConnections={}
	boundTool=tool
	if not tool then return end
	table.insert(inputConnections,tool.Activated:Connect(function()
		if Input:GetFocusedTextBox() then return end
		held=true
		intent:FireServer(true)
	end))
	table.insert(inputConnections,tool.Deactivated:Connect(stop))
	table.insert(inputConnections,tool.Unequipped:Connect(stop))
	table.insert(inputConnections,tool.Destroying:Connect(stop))
end

Input.WindowFocusReleased:Connect(stop)
local characterConnections={}
local function watchCharacter(character)
	bind(nil)
	for _,connection in characterConnections do connection:Disconnect() end
	characterConnections={
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and child:GetAttribute("DustfallVacuumMK1") then bind(child) end
		end),
		character.ChildRemoved:Connect(function(child) if child==boundTool then bind(nil) end end),
	}
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then watchCharacter(player.Character) end

local function effects(tool)
	local nozzle=tool.Handle:FindFirstChild("VacuumNozzle")
	if not nozzle then return end
	local emitter=Instance.new("ParticleEmitter")
	emitter.Name="MK1Suction"
	emitter.Texture="rbxasset://textures/particles/smoke_main.dds"
	emitter.Color=ColorSequence.new(Color3.fromRGB(93,212,208))
	emitter.Transparency=NumberSequence.new(.7)
	emitter.Size=NumberSequence.new(.08)
	emitter.Speed=NumberRange.new(.3,.7)
	emitter.Lifetime=NumberRange.new(.1,.2)
	emitter.Rate=12
	emitter.Enabled=false
	emitter.Parent=nozzle
	local sound
	if Config.SuctionSoundId~="" then
		sound=Instance.new("Sound")
		sound.SoundId,sound.Looped,sound.Volume=Config.SuctionSoundId,true,.12
		sound.RollOffMaxDistance=30
		sound.Parent=nozzle
	end
	return emitter,sound
end

local elapsed=0
RunService.Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.2 then return end
	elapsed=0
	local mine=player.Character and player.Character:FindFirstChildOfClass("Tool")
	if mine and not mine:GetAttribute("DustfallVacuumMK1") then mine=nil end
	bind(mine)
	if held and mine then intent:FireServer(true) end
	local seen={}
	for _,owner in Players:GetPlayers() do
		local character=owner.Character
		local tool=character and character:FindFirstChildOfClass("Tool")
		if not tool or not tool:GetAttribute("DustfallVacuumMK1") or not equipped(owner,tool) then continue end
		seen[tool]=true
		if not models[tool] and not generations[tool] and os.clock()>=(retryAt[tool] or 0) then
			local token={}
			generations[tool]=token
			if not tool:GetAttribute("ImportedVacuumVisual") then models[tool]={model=Visuals.loading(tool),owner=owner} end
			task.spawn(function()
				local ok,model=pcall(Visuals.create,tool)
				if not ok then
					if generations[tool]==token then
						warn("MK1 visual initialization failed: "..tostring(model))
						generations[tool]=nil
						dispose(tool)
						retryAt[tool]=os.clock()+1
					end
					return
				end
				if generations[tool]~=token or not equipped(owner,tool) then Visuals.destroy(model); return end
				local previous=models[tool]
				if previous then Visuals.destroy(previous.model) end
				models[tool]={model=model,owner=owner}
				model.emitter,model.sound=effects(tool)
				generations[tool]=nil
			end)
		end
	end
	for tool in generations do if not seen[tool] then generations[tool]=nil end end
	for tool in retryAt do if not seen[tool] then retryAt[tool]=nil end end
	for tool in models do if not seen[tool] then dispose(tool) end end
end)

RunService.PreSimulation:Connect(function(dt)
	for tool,record in models do
		if not equipped(record.owner,tool) then dispose(tool); continue end
		local capacity=record.owner:GetAttribute("DustCapacity") or Config.Capacity
		local ratio=(record.owner:GetAttribute("Dust") or 0)/math.max(1,capacity)
		local active=tool:GetAttribute("SuctionActive")==true
		if record.owner==player then active=active and held and ratio<1 and not player:GetAttribute("SellingDust") end
		Visuals.update(record.model,dt,ratio,active)
		if record.model.emitter then record.model.emitter.Enabled=active end
		local sound=record.model.sound
		if sound then if active and not sound.IsPlaying then sound:Play() elseif not active then sound:Stop() end end
	end
end)
