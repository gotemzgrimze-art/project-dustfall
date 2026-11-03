local Players = game:GetService("Players")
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
