local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local player = Players.LocalPlayer
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Dustfall")
local intent = shared:WaitForChild("VacuumIntent")
local effects = shared:WaitForChild("DustCollected")
local active, current = false,nil
local connections = {}
local characterConnection

local function visual(enabled)
	if not current then return end
	local emitter = current:FindFirstChild("SuctionGlow",true)
	if emitter then emitter.Enabled = enabled end
	local sound = current:FindFirstChild("SuctionSound",true)
	if sound then
		if enabled and not sound.IsPlaying then sound:Play()
		elseif not enabled then sound:Stop() end
	end
end

local function stop()
	active = false
	visual(false)
	intent:FireServer(false)
end

local function bind(tool)
	if not tool:IsA("Tool") or not tool:GetAttribute("DustfallVacuum") then return end
	if current == tool then return end
	stop()
	for _, connection in connections do connection:Disconnect() end
	connections = {}
	current = tool
	table.insert(connections,tool.Activated:Connect(function()
		if tool.Parent ~= player.Character then return end
		active = true
		intent:FireServer(true)
	end))
	table.insert(connections,tool.Deactivated:Connect(stop))
	table.insert(connections,tool.Unequipped:Connect(stop))
	table.insert(connections,tool.Destroying:Connect(stop))
end

local function characterAdded(character)
	stop()
	current = nil
	for _, connection in connections do connection:Disconnect() end
	connections = {}
	if characterConnection then characterConnection:Disconnect() end
	characterConnection = character.ChildAdded:Connect(bind)
	for _, child in character:GetChildren() do bind(child) end
end
player.CharacterAdded:Connect(characterAdded)
if player.Character then characterAdded(player.Character) end
game:GetService("UserInputService").WindowFocusReleased:Connect(stop)

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	local full = (player:GetAttribute("Dust") or 0) >= (player:GetAttribute("DustCapacity") or 30)
	visual(active and not full)
	if elapsed >= 0.25 then
		elapsed = 0
		if active and current and current.Parent == player.Character then intent:FireServer(true) end
	end
end)

effects.OnClientEvent:Connect(function(position,collectorId)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position-position).Magnitude > 90 then return end
	local puff = Instance.new("Part")
	puff.Name = "DustCollectionFX"
	puff.Size = Vector3.one*0.18
	puff.Shape = Enum.PartType.Ball
	puff.Color = Color3.fromRGB(141,129,121)
	puff.Anchored = true
	puff.CanCollide, puff.CanTouch, puff.CanQuery = false,false,false
	puff.Position = position
	puff.Parent = workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(puff.Color)
	emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0,0.35),NumberSequenceKeypoint.new(1,0)})
	emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,0.3),NumberSequenceKeypoint.new(1,1)})
	emitter.Lifetime = NumberRange.new(0.15,0.3)
	emitter.Speed = NumberRange.new(0.5,1.5)
	emitter.Rate = 0
	emitter.Parent = puff
	emitter:Emit(5)
	local collector = Players:GetPlayerByUserId(collectorId)
	local tool = collector and collector.Character and collector.Character:FindFirstChildOfClass("Tool")
	local nozzle = tool and tool:FindFirstChild("SuctionPoint",true)
	local target = if nozzle then nozzle.WorldPosition else position+Vector3.yAxis
	TweenService:Create(puff,TweenInfo.new(0.22),{Position=target,Transparency=1}):Play()
	Debris:AddItem(puff,0.5)
end)
