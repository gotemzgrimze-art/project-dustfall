local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Dustfall
local Config = require(Shared.CleaningConfig)
local Dust = require(script.Parent.DustService)
local Vacuum = {}
local states = {}

local function part(tool, handle, name, size, offset, color)
	local object = Instance.new("Part")
	object.Name, object.Size, object.Color = name,size,color
	object.CanCollide, object.CanTouch, object.CanQuery = false,false,false
	object.Massless = true
	object.CFrame = handle.CFrame * offset
	object.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = handle,object,object
	return object
end

local function give(player, character)
	local backpack = player:WaitForChild("Backpack")
	if player.Character ~= character then return end
	local state = states[player]
	if not state then return end
	if state.tool then state.tool:Destroy() end
	state.active, state.tokens = false,0
	local tool = Instance.new("Tool")
	tool.Name = Config.ToolName
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(0,-0.3,0)
	tool:SetAttribute("DustfallVacuum",true)
	local handle = Instance.new("Part")
	handle.Name, handle.Size = "Handle",Vector3.new(0.35,0.8,0.45)
	handle.Color = Color3.fromRGB(50,60,70)
	handle.Massless = true
	handle.CanCollide, handle.CanTouch, handle.CanQuery = false,false,false
	handle.Parent = tool
	part(tool,handle,"Housing",Vector3.new(0.85,0.65,1.2),CFrame.new(0,0.25,-0.35),Color3.fromRGB(232,237,240))
	local chamber = part(tool,handle,"DustChamber",Vector3.new(0.6,0.45,0.6),CFrame.new(0,0.2,-0.7),Color3.fromRGB(93,212,208))
	chamber.Transparency = 0.35
	part(tool,handle,"SafetyStripe",Vector3.new(0.9,0.15,0.25),CFrame.new(0,0.3,-0.85),Color3.fromRGB(246,184,93))
	local tip = part(tool,handle,"Nozzle",Vector3.new(0.75,0.22,0.9),CFrame.new(0,-0.8,-1.2),Color3.fromRGB(50,78,100))
	local nozzle = Instance.new("Attachment")
	nozzle.Name = "SuctionPoint"
	nozzle.Position = Vector3.new(0,0,-0.45)
	nozzle.Parent = tip
	local particles = Instance.new("ParticleEmitter")
	particles.Name = "SuctionGlow"
	particles.Color = ColorSequence.new(Color3.fromRGB(93,212,208))
	particles.Size = NumberSequence.new(0.08)
	particles.Lifetime = NumberRange.new(0.12,0.22)
	particles.Speed = NumberRange.new(0.3,0.8)
	particles.Rate = 8
	particles.Enabled = false
	particles.Parent = nozzle
	if Config.SuctionSoundId ~= "" then
		local sound = Instance.new("Sound")
		sound.Name, sound.SoundId = "SuctionSound",Config.SuctionSoundId
		sound.Looped, sound.Volume = true,0.12
		sound.RollOffMaxDistance = 30
		sound.Parent = tip
	end
	state.tool, state.nozzle = tool,nozzle
	tool.Parent = backpack
end

local function equipped(player,state)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character and humanoid and humanoid.Health > 0 and root and state.tool
		and state.tool.Parent == character and state.nozzle and state.nozzle.Parent
		and (state.nozzle.WorldPosition-root.Position).Magnitude <= 7
end

function Vacuum.start(remote)
	local function added(player)
		if states[player] then return end
		states[player] = {active=false,tokens=0,lastMessage=0,lastIntent=0}
		player.CharacterAdded:Connect(function(character) give(player,character) end)
		if player.Character then task.spawn(give,player,player.Character) end
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(function(player) states[player] = nil end)
	for _, player in Players:GetPlayers() do added(player) end
	remote.OnServerEvent:Connect(function(player, active)
		local state = states[player]
		local now = os.clock()
		if not state or typeof(active) ~= "boolean" then return end
		if not active then state.active=false; return end
		if now-state.lastMessage < 0.08 then return end
		state.lastMessage = now
		if not equipped(player,state) then return end
		state.active, state.lastIntent = true,now
	end)
	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated += dt
		if accumulated < Config.Tick then return end
		local elapsed = accumulated
		accumulated = 0
		for player, state in states do
			if not state.active or os.clock()-state.lastIntent > Config.IntentTimeout or not equipped(player,state) then
				state.active, state.tokens = false,0
				continue
			end
			-- Maximum one patch of accrued credit, even after stalls or remote spam.
			state.tokens = math.min(Config.PatchValue,state.tokens+elapsed*Config.Rate)
			if state.tokens >= Config.PatchValue and Dust.collectNearest(player,state.nozzle) then
				state.tokens -= Config.PatchValue
			end
		end
	end)
end
return Vacuum
