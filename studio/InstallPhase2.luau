-- GENERATED: run in Studio Command Bar in EDIT mode, in a fresh Baseplate.
assert(not game:GetService("RunService"):IsRunning(), "Stop play mode before installing")
local function folder(parent, name)
 local object = parent:FindFirstChild(name)
 if not object then object = Instance.new("Folder"); object.Name = name; object.Parent = parent end
 return object
end
local shared = folder(game:GetService("ReplicatedStorage"), "Dustfall")
local server = folder(game:GetService("ServerScriptService"), "DustfallPrototypeScripts")
local client = folder(game:GetService("StarterPlayer").StarterPlayerScripts, "DustfallPrototypeScripts")
local function install(parent, class, name, source)
 local old = parent:FindFirstChild(name); if old then old:Destroy() end
 local object = Instance.new(class); object.Name = name; object.Source = source; object.Parent = parent
end
install(shared, "ModuleScript", "CleaningConfig", [=[return {
	ToolName = "Handheld Lunar Vacuum MK1",
	Radius = 2.5,
	Rate = 5,
	Capacity = 30,
	PatchValue = 1,
	PatchCount = 540,
	PatchWidth = 2.65,
	Thickness = 0.22,
	StarterAngle = 0.30,
	CreditsPerDust = 2,
	Tick = 0.1,
	IntentTimeout = 0.8,
	-- Supply an audio asset your experience has permission to use, if desired.
	SuctionSoundId = "",
}
]=])
install(shared, "ModuleScript", "Config", [=[return {
	Radius = 110,
	Centers = { Vector3.new(0, 0, 0), Vector3.new(290, 0, 0) },
	Gravity = 35,
	WalkSpeed = 22,
	JumpSpeed = 24,
	ChargeTime = 1.4,
	ChargeThreshold = 0.3,
	LaunchSpeed = 95,
	RecoveryDistance = 650,
	RecoverySeconds = 22,
	InputTimeout = 0.4,
}
]=])
install(shared, "ModuleScript", "PlanetMath", [=[local Math = {}

function Math.unit(v: Vector3, fallback: Vector3): Vector3
	return if v.Magnitude > 0.001 then v.Unit else fallback
end

function Math.tangent(v: Vector3, up: Vector3): Vector3
	return v - up * v:Dot(up)
end

function Math.forward(v: Vector3, up: Vector3): Vector3
	local projected = Math.tangent(v, up)
	if projected.Magnitude < 0.01 then
		projected = up:Cross(if math.abs(up.X) < 0.8 then Vector3.xAxis else Vector3.zAxis)
	end
	return projected.Unit
end

-- Keep the current source until another is substantially closer. This dead
-- band avoids source oscillation at the midpoint between planets.
function Math.source(position: Vector3, centers, current: number): number
	local best = current
	local distance = (position - centers[current]).Magnitude
	for i, center in centers do
		local candidate = (position - center).Magnitude
		if candidate < distance * 0.82 then
			best, distance = i, candidate
		end
	end
	return best
end

return Math
]=])
install(server, "Script", "Cleaning", [=[local Players = game:GetService("Players")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Dustfall")
local Inventory = require(script.Parent.InventoryService)

Players.PlayerAdded:Connect(Inventory.addPlayer)
Players.PlayerRemoving:Connect(Inventory.removePlayer)
for _, player in Players:GetPlayers() do Inventory.addPlayer(player) end

local intent = Instance.new("RemoteEvent")
intent.Name = "VacuumIntent"
intent.Parent = shared
local effects = Instance.new("RemoteEvent")
effects.Name = "DustCollected"
effects.Parent = shared

-- Wait for the existing Phase 1 world builder; do not regenerate the world.
local moon = workspace:WaitForChild("DustfallPrototype"):WaitForChild("Moon")
moon:WaitForChild("Surface")
require(script.Parent.DustService).start(moon,effects)
require(script.Parent.SellService).start(moon)
require(script.Parent.VacuumService).start(intent)
]=])
install(server, "ModuleScript", "DustGenerator", [=[local Shared = game:GetService("ReplicatedStorage").Dustfall
local Config = require(Shared.CleaningConfig)
local Planet = require(Shared.Config)
local Generator = {}

function Generator.generate(moon)
	local folder = Instance.new("Folder")
	folder.Name = "DustPatches"
	folder.Parent = moon
	local surface = moon:WaitForChild("Surface")
	local center = surface.Position
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = {surface}
	local patches = {}
	-- Equal-area Fibonacci samples on a spherical cap; no flat X/Z grid.
	for i = 1, Config.PatchCount do
		local y = 1 - (i-0.5)/Config.PatchCount * (1-math.cos(Config.StarterAngle))
		local phi = i * math.pi * (3-math.sqrt(5))
		local direction = Vector3.new(math.sqrt(1-y*y)*math.cos(phi),y,math.sqrt(1-y*y)*math.sin(phi))
		local origin = center + direction * (Planet.Radius+25)
		local hit = workspace:Raycast(origin,-direction*50,ray)
		if not hit then continue end
		local offset = hit.Position-center
		-- Keep the landing pad and test terminal approach clear.
		if Vector2.new(offset.X,offset.Z).Magnitude < 9 then continue end
		if Vector2.new(offset.X-13,offset.Z).Magnitude < 4 then continue end
		local patch = Instance.new("Part")
		patch.Name = "LunarDust"
		patch.Size = Vector3.new(Config.PatchWidth,Config.Thickness,Config.PatchWidth)
		local up = hit.Normal
		local tangent = up:Cross(Vector3.xAxis).Unit
		local position = hit.Position+up*(Config.Thickness/2+0.025)
		patch.CFrame = CFrame.lookAt(position,position+tangent,up)
		patch.Color = Color3.fromRGB(141,129,121)
		patch.Material = Enum.Material.Sand
		patch.Anchored = true
		patch.CanCollide, patch.CanTouch, patch.CanQuery = false,false,false
		patch.CastShadow = false
		patch:SetAttribute("DustValue",Config.PatchValue)
		patch.Parent = folder
		patches[patch] = Config.PatchValue
	end
	return patches
end

return Generator
]=])
install(server, "ModuleScript", "DustService", [=[local Shared = game:GetService("ReplicatedStorage").Dustfall
local Config = require(Shared.CleaningConfig)
local Inventory = require(script.Parent.InventoryService)
local Dust = {}
local records = {}
local moon
local effects

function Dust.start(planet, effectRemote)
	moon, effects = planet, effectRemote
	records = require(script.Parent.DustGenerator).generate(planet)
end

function Dust.canClean(player)
	if not moon or not moon.Parent then return false end
	local owner = moon:GetAttribute("OwnerUserId")
	-- The Phase 1 test planet is shared. Owned planets default to private.
	return owner == nil or owner == player.UserId or moon:GetAttribute("AllowVisitorCleaning") == true
end

function Dust.collectNearest(player, nozzle)
	if not Dust.canClean(player) or not Inventory.hasRoom(player,Config.PatchValue) then return false end
	local nearest, best = nil, Config.Radius
	local position = nozzle.WorldPosition
	local forward = nozzle.WorldCFrame.LookVector
	for patch in records do
		if not patch.Parent then records[patch] = nil; continue end
		local offset = patch.Position-position
		local distance = offset.Magnitude
		if distance <= best and offset:Dot(forward) >= -0.4 then nearest, best = patch,distance end
	end
	if not nearest then return false end
	local value = records[nearest]
	-- No yields between availability, inventory credit, and deletion. Another
	-- player can never collect the same authoritative record twice.
	if not value or not Inventory.collect(player,value) then return false end
	local position = nearest.Position
	records[nearest] = nil
	nearest:Destroy()
	effects:FireAllClients(position,player.UserId)
	return true
end

return Dust
]=])
install(server, "ModuleScript", "InventoryService", [=[local Config = require(game:GetService("ReplicatedStorage").Dustfall.CleaningConfig)
local Inventory = {}
local records = {}

local function replicate(player, record)
	player:SetAttribute("Dust", record.dust)
	player:SetAttribute("DustCapacity", Config.Capacity)
	player:SetAttribute("Credits", record.credits)
end

function Inventory.addPlayer(player)
	if records[player] then return end
	records[player] = {dust = 0, credits = 0}
	replicate(player, records[player])
end

function Inventory.hasRoom(player, amount)
	local record = records[player]
	return record ~= nil and record.dust + amount <= Config.Capacity
end

-- Called only by server code, without yielding during resource transactions.
function Inventory.collect(player, amount)
	if not Inventory.hasRoom(player, amount) then return false end
	local record = records[player]
	record.dust += amount
	replicate(player, record)
	return true
end

function Inventory.sell(player)
	local record = records[player]
	if not record or record.dust == 0 then return end
	record.credits += record.dust * Config.CreditsPerDust
	record.dust = 0
	replicate(player, record)
end

function Inventory.removePlayer(player) records[player] = nil end
return Inventory
]=])
install(server, "Script", "Movement", [=[local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Dustfall")
local Config = require(Shared.Config)
local Math = require(Shared.PlanetMath)
local world = require(script.Parent.PlanetWorld).build(Config)

workspace.Gravity = 0
workspace.FallenPartsDestroyHeight = -2000
local remote = Instance.new("RemoteEvent")
remote.Name = "MovementInput"
remote.Parent = Shared
local states = {}

local function recover(state)
	state.source = 1
	state.root.CFrame = CFrame.new(Config.Centers[1] + Vector3.yAxis * (Config.Radius + 5))
	state.root.AssemblyLinearVelocity = Vector3.zero
	state.root.AssemblyAngularVelocity = Vector3.zero
	state.airTime, state.ignoreGround = 0, 0
	state.charge = nil
end

local function characterAdded(player, character)
	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")
	if player.Character ~= character or not character.Parent then return end
	humanoid.AutoRotate = false
	humanoid.EvaluateStateMachine = false
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then part.CanCollide = false end
	end
	local collider = Instance.new("Part")
	collider.Name = "PlanetCollider"
	collider.Shape = Enum.PartType.Ball
	collider.Size = Vector3.one * 4
	collider.Transparency = 1
	collider.CFrame = root.CFrame * CFrame.new(0,-1,0)
	collider.CustomPhysicalProperties = PhysicalProperties.new(1,0,0,0,0)
	collider.Parent = character
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = root, collider, collider
	root:SetNetworkOwner(nil)
	local attachment = Instance.new("Attachment", root)
	local force = Instance.new("VectorForce")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = 1e8
	align.Responsiveness = 25
	align.MaxAngularVelocity = 12
	align.Parent = root
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = {world}
	local state = { root = root, humanoid = humanoid, force = force, align = align,
		source = 1, move = Vector3.zero, aim = -Vector3.zAxis, inputTime = 0,
		airTime = 0, ignoreGround = 0, lastPacket = 0, grounded = false, ray = ray }
	states[player] = state
	recover(state)
end

local function finiteVector(value)
	return typeof(value) == "Vector3" and value.X == value.X and value.Y == value.Y
		and value.Z == value.Z and value.Magnitude < 10000
end

remote.OnServerEvent:Connect(function(player, action, movement, aim)
	local state = states[player]
	if not state or state.humanoid.Health <= 0 then return end
	local now = os.clock()
	if action == "Input" then
		if now - state.lastPacket < 1/35 then return end
		state.lastPacket = now
		if not finiteVector(movement) or not finiteVector(aim) then return end
		state.move = movement / math.max(1, movement.Magnitude)
		state.aim = Math.unit(aim, state.aim)
		state.inputTime = now
	elseif action == "Charge" then
		if state.grounded and not state.charge then state.charge = now end
	elseif action == "Release" then
		local start = state.charge
		state.charge = nil
		if not start or not state.grounded then return end
		local up = Math.unit(state.root.Position - Config.Centers[state.source], Vector3.yAxis)
		local duration = now - start
		local velocity = state.root.AssemblyLinearVelocity
		local tangent = Math.tangent(velocity, up)
		if duration < Config.ChargeThreshold then
			state.root.AssemblyLinearVelocity = tangent + up * Config.JumpSpeed
		else
			local power = math.clamp(duration / Config.ChargeTime,0,1)
			local direction = Math.unit(state.aim + up * 0.55, up)
			state.root.AssemblyLinearVelocity = direction * (65 + (Config.LaunchSpeed-65)*power)
		end
		state.ignoreGround = now + 0.25
		state.grounded = false
	end
end)

RunService.PreSimulation:Connect(function(dt)
	local now = os.clock()
	for player, state in states do
		local root = state.root
		if not root.Parent or state.humanoid.Health <= 0 then continue end
		state.source = Math.source(root.Position, Config.Centers, state.source)
		local delta = root.Position - Config.Centers[state.source]
		local up = Math.unit(delta, Vector3.yAxis)
		local distance = delta.Magnitude
		local hit = workspace:Raycast(root.Position, -up * 4.2, state.ray)
		local velocity = root.AssemblyLinearVelocity
		state.grounded = hit ~= nil and now > state.ignoreGround and velocity:Dot(up) < 8
		state.airTime = if state.grounded then 0 else state.airTime + dt
		if distance > Config.RecoveryDistance or state.airTime > Config.RecoverySeconds then
			recover(state)
			continue
		end
		if now - state.inputTime > Config.InputTimeout then state.move = Vector3.zero; state.charge = nil end
		local input = Math.tangent(state.move, up)
		local acceleration = -up * Config.Gravity * math.clamp((Config.Radius/distance)^2, 0.15, 1)
		local tangentVelocity = Math.tangent(velocity, up)
		if state.grounded then
			local target = input * Config.WalkSpeed
			acceleration += (target - tangentVelocity) * 12
			-- A damped support spring holds the collider slightly clear of the
			-- surface. Ray distance follows the actual collision surface.
			acceleration += up * math.clamp((3.15-hit.Distance)*140 - velocity:Dot(up)*20, -50, 180)
		else
			acceleration += input * 10
		end
		state.force.Force = acceleration * root.AssemblyMass
		local facing = Math.forward(if input.Magnitude > 0.05 then input else root.CFrame.LookVector, up)
		state.align.CFrame = CFrame.lookAt(Vector3.zero, facing, up)
		root:SetAttribute("PlanetIndex", state.source)
		root:SetAttribute("Grounded", state.grounded)
	end
end)

local function added(player)
	player.CharacterAdded:Connect(function(character) characterAdded(player, character) end)
	if player.Character then task.spawn(characterAdded, player, player.Character) end
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player) states[player] = nil end)
for _, player in Players:GetPlayers() do added(player) end
]=])
install(server, "ModuleScript", "PlanetWorld", [=[local World = {}

function World.build(config)
	-- Generated objects are isolated so reruns do not duplicate the prototype.
	local old = workspace:FindFirstChild("DustfallPrototype")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "DustfallPrototype"
	folder.Parent = workspace
	for index, center in config.Centers do
		local model = Instance.new("Model")
		model.Name = if index == 1 then "Moon" else "JumpTestMoon"
		model.Parent = folder
		local sphere = Instance.new("Part")
		sphere.Name = "Surface"
		sphere.Shape = Enum.PartType.Ball
		sphere.Size = Vector3.one * config.Radius * 2
		sphere.Position = center
		sphere.Color = if index == 1 then Color3.fromRGB(174,180,190) else Color3.fromRGB(114,133,153)
		sphere.Material = Enum.Material.Slate
		sphere.Anchored = true
		sphere.Parent = model
		local random = Random.new(420 + index)
		for n = 1, 38 do
			local y = random:NextNumber(-1, 1)
			local angle = random:NextNumber(0, math.pi * 2)
			local up = Vector3.new(math.sqrt(1-y*y)*math.cos(angle), y, math.sqrt(1-y*y)*math.sin(angle))
			if y > 0.93 then continue end
			local rock = Instance.new("Part")
			rock.Name = "CraterScenery"
			rock.Shape = Enum.PartType.Ball
			local size = random:NextNumber(3, 9)
			rock.Size = Vector3.new(size, 0.7, size)
			rock.CFrame = CFrame.lookAt(center + up * (config.Radius + 0.1), center + up * (config.Radius + 0.1) + up:Cross(Vector3.xAxis).Unit, up)
			rock.Color = Color3.fromRGB(101,106,118)
			rock.Material = Enum.Material.Slate
			rock.Anchored, rock.CanCollide, rock.CanQuery = true, false, false
			rock.Parent = model
		end
		local marker = Instance.new("Part")
		marker.Name = "LandingMarker"
		marker.Size = Vector3.new(12, 0.3, 12)
		marker.Position = center + Vector3.yAxis * (config.Radius + 0.1)
		marker.Color = Color3.fromRGB(93,212,208)
		marker.Anchored, marker.CanCollide = true, false
		marker.Parent = model
	end
	return folder
end

return World
]=])
install(server, "ModuleScript", "SellService", [=[local Shared = game:GetService("ReplicatedStorage").Dustfall
local Config = require(Shared.Config)
local Inventory = require(script.Parent.InventoryService)
local Sell = {}

function Sell.start(moon)
	local center = moon.Surface.Position
	local up = Vector3.new(13,Config.Radius,0).Unit
	local terminal = Instance.new("Part")
	terminal.Name = "TestDustDepot"
	terminal.Size = Vector3.new(3,4,2)
	local position = center+up*(Config.Radius+2)
	terminal.CFrame = CFrame.lookAt(position,position+Vector3.zAxis,up)
	terminal.Color = Color3.fromRGB(93,212,208)
	terminal.Material = Enum.Material.Neon
	terminal.Anchored = true
	terminal.CanCollide, terminal.CanTouch, terminal.CanQuery = false,false,false
	terminal.Parent = moon
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Sell dust • 2 Credits each"
	prompt.ObjectText = "Test Dust Depot"
	prompt.MaxActivationDistance = 9
	prompt.HoldDuration = 0.25
	prompt.RequiresLineOfSight = false
	prompt.Parent = terminal
	local lastSale = {}
	game:GetService("Players").PlayerRemoving:Connect(function(player) lastSale[player] = nil end)
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local owner = moon:GetAttribute("OwnerUserId")
		if owner ~= nil and owner ~= player.UserId then return end
		if not root or not humanoid or humanoid.Health <= 0 then return end
		if (root.Position-terminal.Position).Magnitude > 9 then return end
		local now = os.clock()
		if now-(lastSale[player] or 0) < 0.4 then return end
		lastSale[player] = now
		-- Only the interacting player's server inventory is exchanged.
		Inventory.sell(player)
	end)
end
return Sell
]=])
install(server, "Script", "SpaceEnvironment", [=[-- Project Dustfall: permanent night-space environment.
-- The physical Cartoon Moon is the playable world, so Roblox's decorative
-- sun and moon have zero angular size while the Sky still renders stars.

local Lighting = game:GetService("Lighting")

local function getOrCreate(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing then
		if existing.ClassName == className then
			return existing
		end
		existing:Destroy()
	end

	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

-- Crisp, readable night lighting. No day-cycle script is installed.
Lighting.ClockTime = 0.15
Lighting.Brightness = 1.35
Lighting.ExposureCompensation = -0.2
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.22
Lighting.Ambient = Color3.fromRGB(20, 24, 39)
Lighting.OutdoorAmbient = Color3.fromRGB(40, 48, 72)
Lighting.ColorShift_Top = Color3.fromRGB(5, 9, 20)
Lighting.ColorShift_Bottom = Color3.fromRGB(2, 4, 10)
Lighting.EnvironmentDiffuseScale = 0.32
Lighting.EnvironmentSpecularScale = 0.48

local sky = getOrCreate("Sky", "DustfallSpaceSky") :: Sky
sky.CelestialBodiesShown = true
sky.SunAngularSize = 0
sky.MoonAngularSize = 0
sky.StarCount = 5000

-- Very thin haze softens distant silhouettes without making space look foggy.
local atmosphere = getOrCreate("Atmosphere", "DustfallSpaceAtmosphere") :: Atmosphere
atmosphere.Density = 0.055
atmosphere.Offset = 0.18
atmosphere.Color = Color3.fromRGB(112, 128, 166)
atmosphere.Decay = Color3.fromRGB(10, 14, 28)
atmosphere.Glare = 0
atmosphere.Haze = 0.45

local color = getOrCreate("ColorCorrectionEffect", "DustfallNightGrade") :: ColorCorrectionEffect
color.Brightness = -0.025
color.Contrast = 0.12
color.Saturation = -0.08
color.TintColor = Color3.fromRGB(214, 224, 255)

local bloom = getOrCreate("BloomEffect", "DustfallStarBloom") :: BloomEffect
bloom.Intensity = 0.18
bloom.Size = 20
bloom.Threshold = 1.75
]=])
install(server, "ModuleScript", "VacuumService", [=[local Players = game:GetService("Players")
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
]=])
install(client, "LocalScript", "CleaningHUD", [=[local player = game:GetService("Players").LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "DustfallCleaningHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.Name = "StorageAndCredits"
label.AnchorPoint = Vector2.new(0,1)
label.Position = UDim2.new(0,16,1,-100)
label.Size = UDim2.fromOffset(285,74)
label.BackgroundColor3 = Color3.fromRGB(11,16,32)
label.BackgroundTransparency = 0.15
label.TextColor3 = Color3.fromRGB(93,212,208)
label.TextSize = 16
label.Font = Enum.Font.GothamMedium
label.TextWrapped = true
label.Parent = gui
Instance.new("UICorner",label).CornerRadius = UDim.new(0,10)

local function update()
	local dust = player:GetAttribute("Dust") or 0
	local capacity = player:GetAttribute("DustCapacity") or 30
	label.Text = string.format("DUST: %d / %d   •   CREDITS: %d\n%s",dust,capacity,player:GetAttribute("Credits") or 0,
		if dust >= capacity then "FULL • Sell at the cyan terminal" else "Equip vacuum • Hold to clean")
end
for _, name in {"Dust","DustCapacity","Credits"} do player:GetAttributeChangedSignal(name):Connect(update) end
update()
]=])
install(client, "ModuleScript", "PlanetMoveInput", [=[local Input = game:GetService("UserInputService")
local StarterPlayer = game:GetService("StarterPlayer")
local MoveInput = {}

local function findAction(owner)
	local contexts = owner and owner:FindFirstChild("InputContexts")
	local character = contexts and contexts:FindFirstChild("CharacterContext")
	local action = character and character:FindFirstChild("MoveAction")
	if action and action:IsA("InputAction") and action.Type == Enum.InputActionType.Direction2D and character.Enabled and action.Enabled then
		return action
	end
end

-- The recovery stick occupies the left side. The camera already owns right-side drags.
local function touchStick()
	local touch, origin
	local value = Vector3.zero
	local function reset()
		touch, origin, value = nil, nil, Vector3.zero
	end
	Input.TouchStarted:Connect(function(input, processed)
		local camera = workspace.CurrentCamera
		if not processed and not touch and camera and input.Position.X < camera.ViewportSize.X * 0.45 then
			touch, origin = input, input.Position
		end
	end)
	Input.TouchMoved:Connect(function(input)
		if input == touch then
			local offset = (input.Position - origin) / 60
			value = Vector3.new(offset.X, 0, offset.Y)
			if value.Magnitude > 1 then value = value.Unit end
		end
	end)
	Input.TouchEnded:Connect(function(input)
		if input == touch then reset() end
	end)
	Input.WindowFocusReleased:Connect(reset)
	return function() return value end
end

local function down(first, second)
	return if Input:IsKeyDown(first) or Input:IsKeyDown(second) then 1 else 0
end

function MoveInput.start(player)
	local readTouch = touchStick()
	local action, legacyModule, controls
	local nextCheck = 0
	local function discover()
		local scripts = player:FindFirstChild("PlayerScripts")
		local candidate = scripts and scripts:FindFirstChild("PlayerModule")
		action = findAction(player) or findAction(candidate) or findAction(StarterPlayer:FindFirstChild("PlayerModule"))
		if candidate == legacyModule then return end
		legacyModule, controls = candidate, nil
		if candidate and candidate:IsA("ModuleScript") then
			-- A custom module can yield inside require or GetControls. Keep both off the startup path.
			task.spawn(function()
				local ok, result = pcall(function()
					local api = require(candidate)
					if type(api) == "table" and type(api.GetControls) == "function" then
						return api:GetControls()
					end
				end)
				if ok and legacyModule == candidate and type(result) == "table" and type(result.GetMoveVector) == "function" then
					controls = result
				end
			end)
		end
	end

	return function()
		if os.clock() >= nextCheck then
			nextCheck = os.clock() + 0.5
			discover()
		end
		if action and action.Parent and action.Enabled and action.Parent.Enabled then
			local state = action:GetState()
			return Vector3.new(state.X, 0, -state.Y)
		end
		if controls then
			local ok, value = pcall(controls.GetMoveVector, controls)
			if ok and typeof(value) == "Vector3" then return value end
			controls = nil
		end
		local x = down(Enum.KeyCode.D, Enum.KeyCode.Right) - down(Enum.KeyCode.A, Enum.KeyCode.Left)
		local z = down(Enum.KeyCode.S, Enum.KeyCode.Down) - down(Enum.KeyCode.W, Enum.KeyCode.Up)
		local keys = Vector3.new(x, 0, z)
		if keys.Magnitude > 0 then return keys.Unit end
		if Input.GamepadEnabled then
			for _, stick in Input:GetGamepadState(Enum.UserInputType.Gamepad1) do
				if stick.KeyCode == Enum.KeyCode.Thumbstick1 and stick.Position.Magnitude > 0.12 then
					return Vector3.new(stick.Position.X, 0, -stick.Position.Y)
				end
			end
		end
		return readTouch()
	end
end

return MoveInput
]=])
install(client, "LocalScript", "Movement", [=[local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("Dustfall")
local Config = require(shared.Config)
local Math = require(shared.PlanetMath)
local remote = shared:WaitForChild("MovementInput")
local readMovement = require(script.Parent.PlanetMoveInput).start(player)

local gui = Instance.new("ScreenGui")
gui.Name = "DustfallMovementHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local status = Instance.new("TextLabel")
status.Size = UDim2.new(0.85,0,0,84)
status.Position = UDim2.new(0.075,0,0,12)
status.BackgroundColor3 = Color3.fromRGB(11,16,32)
status.BackgroundTransparency = 0.18
status.TextColor3 = Color3.fromRGB(232,237,240)
status.Font = Enum.Font.GothamMedium
status.TextSize = 16
status.TextWrapped = true
status.Parent = gui
Instance.new("UICorner", status).CornerRadius = UDim.new(0,12)
local chargeStart = nil
local yaw, pitch, zoom = 0, 0.28, 20
local viewUp, forward = Vector3.yAxis, -Vector3.zAxis
local lastRoot = nil
local cameraPosition = nil
local inputClock = 0

local function jump(_, state)
	if state == Enum.UserInputState.Begin then
		if not UserInputService:GetFocusedTextBox() then
			chargeStart = os.clock()
			remote:FireServer("Charge")
		end
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		chargeStart = nil
		remote:FireServer("Release")
	end
	return Enum.ContextActionResult.Sink
end
ContextActionService:BindActionAtPriority("DustfallJump", jump, true, 3000, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
ContextActionService:SetTitle("DustfallJump", "Hold Jump")
ContextActionService:SetPosition("DustfallJump", UDim2.new(1,-150,1,-160))

UserInputService.InputChanged:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			yaw -= input.Delta.X * 0.005
			pitch = math.clamp(pitch + input.Delta.Y * 0.005,-1.1,1.1)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		zoom = math.clamp(zoom - input.Position.Z*2,8,38)
	end
end)
UserInputService.TouchMoved:Connect(function(touch, processed)
	if not processed and touch.Position.X > workspace.CurrentCamera.ViewportSize.X*0.45 then
		yaw -= touch.Delta.X*0.005
		pitch = math.clamp(pitch + touch.Delta.Y*0.005,-1.1,1.1)
	end
end)

RunService:BindToRenderStep("DustfallMovement", Enum.RenderPriority.Camera.Value+1, function(dt)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		chargeStart = nil
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then return end
	if lastRoot ~= root then
		lastRoot = root
		viewUp, forward, cameraPosition = Vector3.yAxis, -Vector3.zAxis, nil
	end
	local source = root:GetAttribute("PlanetIndex") or 1
	local targetUp = Math.unit(root.Position-Config.Centers[source],viewUp)
	-- Avoid a zero vector when the old and new normals are nearly opposite.
	local rotation = CFrame.identity
	local axis = viewUp:Cross(targetUp)
	if axis.Magnitude > 0.0001 then
		rotation = CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(viewUp:Dot(targetUp),-1,1))*(1-math.exp(-dt*7)))
	elseif viewUp:Dot(targetUp) < 0 then
		rotation = CFrame.fromAxisAngle(forward, math.min(dt*7,math.pi))
	end
	viewUp = rotation:VectorToWorldSpace(viewUp).Unit
	forward = Math.forward(rotation:VectorToWorldSpace(forward), viewUp)
	if yaw ~= 0 then
		forward = CFrame.fromAxisAngle(viewUp,yaw):VectorToWorldSpace(forward)
		yaw = 0
	end
	local gamepad = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	for _, input in gamepad do
		if input.KeyCode == Enum.KeyCode.Thumbstick2 and input.Position.Magnitude > 0.15 then
			forward = CFrame.fromAxisAngle(viewUp,-input.Position.X*dt*2):VectorToWorldSpace(forward)
			pitch = math.clamp(pitch-input.Position.Y*dt*2,-1.1,1.1)
		end
	end
	local right = forward:Cross(viewUp).Unit
	local look = forward*math.cos(pitch)-viewUp*math.sin(pitch)
	local focus = root.Position+viewUp*1.5
	local desired = focus-look*zoom
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = {character}
	local hit = workspace:Raycast(focus,desired-focus,ray)
	if hit then desired = hit.Position+hit.Normal*0.7 end
	cameraPosition = if cameraPosition and (cameraPosition-desired).Magnitude < 60
		then cameraPosition:Lerp(desired,1-math.exp(-dt*18)) else desired
	-- Recheck after smoothing so the smoothing path cannot cut through a sphere.
	local obstruction = workspace:Raycast(focus,cameraPosition-focus,ray)
	if obstruction then cameraPosition = obstruction.Position+obstruction.Normal*0.7 end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(cameraPosition,focus,viewUp)
	camera.Focus = CFrame.new(focus)
	local move = readMovement()
	local worldMove = right*move.X-forward*move.Z
	if UserInputService:GetFocusedTextBox() then worldMove = Vector3.zero end
	inputClock += dt
	if inputClock >= 1/20 then
		inputClock = 0
		remote:FireServer("Input",worldMove,look)
	end
	local power = if chargeStart then math.clamp((os.clock()-chargeStart)/Config.ChargeTime,0,1) else 0
	status.Text = string.format("DUSTFALL • %s • %s\nWASD / stick: move • Right-drag / swipe: look • Tap Jump: hop • Hold/release: launch\nCharge: %d%% • Aim toward the other planet before launching", if source==1 then "Moon" else "Test Moon", if root:GetAttribute("Grounded") then "Grounded" else "In flight",math.floor(power*100))
end)
]=])
install(client, "LocalScript", "VacuumController", [=[local Players = game:GetService("Players")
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
]=])
-- Remove only the two stock template objects, after the code is installed.
for _, name in {"Baseplate", "SpawnLocation"} do
 local object = workspace:FindFirstChild(name); if object then object:Destroy() end
end
print("Dustfall Phase 2 installed. Press Play; planets generate at runtime.")
