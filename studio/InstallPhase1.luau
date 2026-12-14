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
-- Remove only the two stock template objects, after the code is installed.
for _, name in {"Baseplate", "SpawnLocation"} do
 local object = workspace:FindFirstChild(name); if object then object:Destroy() end
end
print("Dustfall Phase 1 installed. Press Play; planets generate at runtime.")
