local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Actions=game:GetService("ContextActionService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Config=require(Shared.VacuumConfig)
local Definitions=require(Shared.EquipmentDefinitions)
local Visuals=require(script.Parent.VacuumVisuals)
local AudioConfig={}
do
	local ok,result=pcall(function() return require(game:GetService("ReplicatedStorage").DustfallMoon.AudioConfig) end)
	if ok and type(result)=="table" then AudioConfig=result end
end
local player=Players.LocalPlayer
local intent=Shared:WaitForChild("VacuumIntent")
local models={}
local generations={}
local retryAt={}
local held=false
local boundTool
local inputConnections={}
local function isVacuum(tool) return tool:GetAttribute("DustfallVacuum")==true or tool:GetAttribute("DustfallVacuumMK1")==true end

local function stopEffects(model,shutdown)
	if not shutdown then model.spin=0 end -- Release decelerates; disposal/death stops immediately.
	if model.emitter then model.emitter.Enabled=false end
	if model.nozzleLight then model.nozzleLight.Brightness=0;model.nozzleLight.Enabled=false end
	if model.sound then model.sound:Stop() end
	if model.startSound then model.startSound:Stop() end
	if model.stopSound then
		if shutdown and model.wasActive then model.stopSound:Play() else model.stopSound:Stop() end
	end
	model.wasActive=false
end
local function dispose(tool)
	local record=models[tool]
	if not record then return end
	stopEffects(record.model)
	Visuals.destroy(record.model)
	if record.model.emitter then record.model.emitter:Destroy() end
	if record.model.sound then record.model.sound:Destroy() end
	if record.model.startSound then record.model.startSound:Destroy() end
	if record.model.stopSound then record.model.stopSound:Destroy() end
	if record.model.particleAnchor then record.model.particleAnchor:Destroy() end
	if record.model.nozzleLight then record.model.nozzleLight:Destroy() end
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
	if record then stopEffects(record.model,true) end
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
Actions:BindAction("DustfallVacuumHold",function(_,state)
 if state==Enum.UserInputState.Begin then
  if boundTool and not Input:GetFocusedTextBox() then held=true;intent:FireServer(true) end
 elseif state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then stop() end
 return Enum.ContextActionResult.Sink
end,true,Enum.KeyCode.ButtonR2)
Actions:SetTitle("DustfallVacuumHold","Clean")
Actions:SetPosition("DustfallVacuumHold",UDim2.new(1,-76,1,-220))
local characterConnections={}
local function watchCharacter(character)
	bind(nil)
	for _,connection in characterConnections do connection:Disconnect() end
	characterConnections={
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and isVacuum(child) then bind(child) end
		end),
		character.ChildRemoved:Connect(function(child) if child==boundTool then bind(nil) end end),
	}
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then watchCharacter(player.Character) end

local function effects(tool)
	local item=Definitions.ById[tool:GetAttribute("EquipmentId")] or Definitions.ById.MK1
	local nozzle=tool.Handle:FindFirstChild("VacuumNozzle")
	if not nozzle then return end
	local inlet=Instance.new("Attachment")
	inlet.Name="SuctionParticleOrigin"
	inlet.CFrame=nozzle.CFrame*CFrame.new(0,0,-.55)
	inlet.Parent=tool.Handle
	local emitter=Instance.new("ParticleEmitter")
	emitter.Name=item.Id.."Suction"
	emitter.Texture="rbxasset://textures/particles/smoke_main.dds"
	emitter.Color=ColorSequence.new(Color3.fromRGB(153,152,154))
	emitter.Transparency=NumberSequence.new(.7)
	emitter.Size=NumberSequence.new(.08)
	emitter.EmissionDirection=Enum.NormalId.Back -- +Z carries dust back into the -Z-facing mouth.
	emitter.Speed=NumberRange.new(1.5,2)
	emitter.Lifetime=NumberRange.new(.25,.35)
	emitter.Rate=item.Effects.ParticleRate
	emitter.Enabled=false
	emitter.Parent=inlet
	local light=Instance.new("PointLight")
	light.Name="VacuumNozzleGlow"
	light.Color=if item.Id=="PRISMATIC" then Color3.fromRGB(164,174,255) else Color3.fromRGB(93,212,208)
	light.Range=if item.Tier>=4 then 5 else 3.5
	light.Brightness=0
	light.Enabled=false
	light.Parent=nozzle
	local function audio(id,looped)
		if id=="" then return nil end
		local sound=Instance.new("Sound")
		sound.SoundId,sound.Looped,sound.Volume=id,looped,item.Sound.Volume
		sound.PlaybackSpeed=item.Sound.Pitch
		sound.RollOffMaxDistance=30
		sound.Parent=nozzle
		return sound
	end
	local function configured(key,fallback)
		local id=AudioConfig[key]
		return if id and id~="" then id else fallback
	end
	local loopId=configured("Vacuum_"..item.Id.."_Motor_Loop",item.Sound.LoopId)
	if item.Id=="MK1" and loopId=="" then loopId=Config.SuctionSoundId end
	return emitter,audio(loopId,true),audio(configured("Vacuum_Suction_Start",item.Sound.StartId),false),audio(configured("Vacuum_Suction_Stop",item.Sound.StopId),false),inlet,light
end

local quality="Medium"
local lastCollectSound=-math.huge
local reducedMotion=false
local qualityChecked=-math.huge
local function effectQuality()
	if os.clock()-qualityChecked<.5 then return quality end
	qualityChecked=os.clock()
	local scripts=player:FindFirstChild("PlayerScripts")
	local moon=scripts and scripts:FindFirstChild("MoonRuntime")
	local theme=moon and moon:FindFirstChild("LiquidGlassTheme")
	if theme then
		local ok,value=pcall(function() local prefs=require(theme).preferences();reducedMotion=prefs.reducedMotion;return if prefs.reducedMotion then "Low" else prefs.quality end)
		if ok and value then quality=value end
	end
	return quality
end

local function applyCosmeticEffect(model,id,setting)
	local emitter=model.emitter
	local key=tostring(id)..":"..setting
	if not emitter or model.effectId==key then return end
	model.effectId=key
	local equipment=Definitions.ById[model.tool:GetAttribute("EquipmentId")] or Definitions.ById.MK1
	local rate=math.min(24,equipment.Effects.ParticleRate)
	rate=math.floor(rate*(if setting=="Low" then .35 elseif setting=="High" then 1 else .7)+.5)
	if id=="GoldenStardust" then
		emitter.Color=ColorSequence.new(Color3.fromRGB(246,184,93))
		emitter.Rate=math.min(rate,12)
	elseif id=="MeteorSparks" or id=="MeteorTrail" then
		emitter.Color=ColorSequence.new(Color3.fromRGB(244,137,71))
		emitter.Rate=math.min(rate,10)
	elseif id=="RainbowCyclone" then
		emitter.Color=ColorSequence.new({
			ColorSequenceKeypoint.new(0,Color3.fromRGB(255,105,145)),
			ColorSequenceKeypoint.new(.33,Color3.fromRGB(104,226,244)),
			ColorSequenceKeypoint.new(.66,Color3.fromRGB(181,129,255)),
			ColorSequenceKeypoint.new(1,Color3.fromRGB(255,184,93)),
		})
		emitter.Rate=rate
	else
		emitter.Color=ColorSequence.new(Color3.fromRGB(93,212,208))
		emitter.Rate=rate
	end
end

local elapsed=0
local styledTouchButton
RunService.Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.2 then return end
	elapsed=0
	local mine=player.Character and player.Character:FindFirstChildOfClass("Tool")
	if mine and not isVacuum(mine) then mine=nil end
	bind(mine)
	local touchButton=Actions:GetButton("DustfallVacuumHold")
	if touchButton then
		touchButton.Visible=mine~=nil
		if touchButton~=styledTouchButton then
			local scripts=player:FindFirstChild("PlayerScripts")
			local moon=scripts and scripts:FindFirstChild("MoonRuntime")
			local glass=moon and moon:FindFirstChild("GlassComponents")
			if glass then
				require(glass).touchButton(touchButton)
				styledTouchButton=touchButton
			end
		end
	end
	if held and mine then intent:FireServer(true) end
	local seen={}
	for _,owner in Players:GetPlayers() do
		local character=owner.Character
		local tool=character and character:FindFirstChildOfClass("Tool")
		if not tool or not isVacuum(tool) or not equipped(owner,tool) then continue end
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
				models[tool]={model=model,owner=owner,lastPulse=tool:GetAttribute("CollectionPulse")}
				model.emitter,model.sound,model.startSound,model.stopSound,model.particleAnchor,model.nozzleLight=effects(tool)
				model.wasActive=false
				generations[tool]=nil
			end)
		end
	end
	for tool in generations do if not seen[tool] then generations[tool]=nil end end
	for tool in retryAt do if not seen[tool] then retryAt[tool]=nil end end
	for tool in models do if not seen[tool] then dispose(tool) end end
end)

RunService.PreSimulation:Connect(function(dt)
	local setting=effectQuality()
	for tool,record in models do
		if not equipped(record.owner,tool) then dispose(tool); continue end
		local capacity=record.owner:GetAttribute("DustCapacity") or Config.Capacity
		local ratio=(record.owner:GetAttribute("Dust") or 0)/math.max(1,capacity)
		local active=tool:GetAttribute("SuctionActive")==true
		if record.owner==player then active=active and held and ratio<1 and not player:GetAttribute("SellingDust") end
		Visuals.update(record.model,dt,ratio,active,reducedMotion)
		applyCosmeticEffect(record.model,tool:GetAttribute("CosmeticEffectId"),setting)
		if record.model.emitter then
			local confirmed=tool:GetAttribute("CollectionPulse")
			if confirmed~=record.lastPulse then
				record.lastPulse=confirmed
				if active and confirmed then
					record.model.emitter:Emit(math.max(1,math.floor(record.model.emitter.Rate*.15)))
					if record.owner==player and AudioConfig.Dust_Collect and AudioConfig.Dust_Collect~="" and os.clock()-lastCollectSound>.65 then
						lastCollectSound=os.clock()
						local cue=Instance.new("Sound")
						cue.SoundId,cue.Volume,cue.Parent=AudioConfig.Dust_Collect,.10,record.model.particleAnchor
						cue:Play()
						game:GetService("Debris"):AddItem(cue,2)
					end
				end
			end
		end
		if record.model.nozzleLight then
			local glow=record.model.nozzleLight
			local target=if active and setting~="Low" then .26 else 0
			glow.Brightness+=(target-glow.Brightness)*(1-math.exp(-12*dt))
			glow.Enabled=glow.Brightness>.01
		end
		if active~=record.model.wasActive then
			local oneShot=if active then record.model.startSound else record.model.stopSound
			if oneShot then oneShot:Play() end
			record.model.wasActive=active
		end
		local sound=record.model.sound
		if sound then if active and not sound.IsPlaying then sound:Play() elseif not active then sound:Stop() end end
	end
end)
