local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Height = require(Shared.PlanetHeight)
local Gravity = require(script.Parent.PlanetGravityController)
local Spawn = require(script.Parent.PlanetSpawnService)
local Controller = {}
local states = {}

function Controller.attach(player, character)
	local humanoid = character:WaitForChild("Humanoid",10)
	local root = character:WaitForChild("HumanoidRootPart",10)
	if not humanoid or not root or player.Character ~= character then return end
	Controller.remove(player)
	root.Anchored = true
	humanoid.EvaluateStateMachine,humanoid.AutoRotate = false,false
	local function configurePart(part)
		if part:IsA("BasePart") then
			part.CanCollide = part == root
			if part == root then part.CustomPhysicalProperties = PhysicalProperties.new(1,0,0,0,0) end
		end
	end
	for _, part in character:GetDescendants() do configurePart(part) end
	local collisionConnection = character.DescendantAdded:Connect(configurePart)
	local manager = Instance.new("ControllerManager")
	manager.Name,manager.RootPart = "PlanetLocomotion",root
	manager.BaseMoveSpeed,manager.BaseTurnSpeed = Config.Movement.WalkSpeed,10
	manager.Parent = character
	local sensor = Instance.new("ControllerPartSensor")
	sensor.Name = "PlanetGroundSensor"
	sensor.UpdateType = Enum.SensorUpdateType.Manual
	sensor.Parent = root
	manager.GroundSensor = sensor
	local ground = Instance.new("GroundController")
	ground.Name = "PlanetGround"
	ground.GroundOffset = Surface.characterOffset(character,root,humanoid)
	ground.AccelerationTime,ground.DecelerationTime = 0.12,0.10
	ground.Friction,ground.FrictionWeight = 4,100
	ground.BalanceMaxTorque,ground.BalanceSpeed = 1e7,18
	ground.Parent = manager
	local air = Instance.new("AirController")
	air.Name = "PlanetAir"
	air.MaintainLinearMomentum,air.MaintainAngularMomentum = true,false
	air.BalanceMaxTorque,air.BalanceSpeed = 1e7,14
	air.TurnMaxTorque = 1e7
	air.Parent = manager
	local force = Gravity.attach(root)
	local up = Spawn.place(character,ground.GroundOffset)
	manager.UpDirection = up
	manager.FacingDirection = Surface.forward(root.CFrame.LookVector,up)
	manager.ActiveController = air
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.RespectCanCollide = true
	ray.FilterDescendantsInstances = {workspace.Terrain}
	states[player] = {root=root,humanoid=humanoid,character=character,manager=manager,sensor=sensor,
		ground=ground,air=air,force=force,ray=ray,move=Vector3.zero,inputTime=0,lastInput=0,
		lastJump=-math.huge,jumpUntil=0,ignoreGround=0,grounded=false,recoveries=0,collisionConnection=collisionConnection}
	root.Anchored = false
	root:SetNetworkOwner(nil)
	Gravity.step(root,force)
	root:SetAttribute("PlanetControllerReady",true)
	return humanoid
end

local function finite(vector)
	return typeof(vector)=="Vector3" and vector.X==vector.X and vector.Y==vector.Y
		and vector.Z==vector.Z and vector.Magnitude < 10
end

function Controller.input(player,action,value)
	local state = states[player]
	if not state or state.humanoid.Health <= 0 then return end
	local now = os.clock()
	if action == "Move" then
		if now-state.lastInput < 1/35 or not finite(value) then return end
		state.lastInput,state.inputTime = now,now
		state.move = value/math.max(1,value.Magnitude)
	elseif action == "Jump" then
		if now-state.lastJump < Config.Movement.JumpCooldown then return end
		-- Buffer a press briefly, but never turn a held key into repeated jumps.
		state.jumpUntil = now+0.12
	end
end

function Controller.checkpoint(player,direction)
	local state = states[player]
	if not state then return end
	local up = Spawn.place(state.character,state.ground.GroundOffset,direction)
	state.manager.UpDirection = up
	state.manager.FacingDirection = Surface.forward(state.root.CFrame.LookVector,up)
	state.ignoreGround,state.jumpUntil,state.move = os.clock()+0.15,0,Vector3.zero
	state.manager.ActiveController = state.air
	state.sensor.SensedPart = nil
end

function Controller.remove(player)
	local state = states[player]
	if state then
		state.collisionConnection:Disconnect()
		state.root:SetAttribute("PlanetControllerReady",false)
		state.root:SetAttribute("Grounded",false)
		local attachment=state.force.Attachment0
		state.manager:Destroy()
		state.sensor:Destroy()
		state.force:Destroy()
		if attachment then attachment:Destroy() end
	end
	states[player] = nil
end

function Controller.step(dt)
	local now = os.clock()
	for player, state in states do
		local root = state.root
		if not root.Parent or state.humanoid.Health <= 0 then continue end
		local up = Gravity.step(root,state.force)
		local radius = (root.Position-Config.Center).Magnitude
		if radius > Config.Radius+Config.Movement.RecoveryHeight
			or radius < Height.sample(up)-16 then
			state.recoveries += 1
			root:SetAttribute("RecoveryCount",state.recoveries)
			warn("Dustfall: surface recovery for "..player.Name.."; inspect collision if repeated")
			Controller.checkpoint(player,Config.SpawnDirection)
			continue
		end
		local smoothUp = Surface.unit(state.manager.UpDirection:Lerp(up,1-math.exp(-dt*18)),up)
		state.manager.UpDirection = smoothUp
		state.ground.GroundOffset=Surface.characterOffset(state.character,root,state.humanoid)
		local floors={workspace.Terrain}
		local bases=workspace:FindFirstChild("DustfallBases")
		if bases then table.insert(floors,bases) end
		state.ray.FilterDescendantsInstances=floors
		local hit = workspace:Raycast(root.Position,-up*(state.ground.GroundOffset+Config.Movement.GroundMargin),state.ray)
		local floorOK = hit and hit.Normal:Dot(up) >= math.cos(math.rad(Config.Movement.MaxSlopeDegrees))
		state.grounded = floorOK and now >= state.ignoreGround and root.AssemblyLinearVelocity:Dot(hit.Normal) <= 3 or false
		if state.grounded then
			state.sensor.SensedPart = hit.Instance
			state.sensor.HitNormal = hit.Normal
			state.sensor.SensedMaterial = hit.Material
			state.sensor.HitFrame = Surface.frame(hit.Position,hit.Normal)
			state.manager.ActiveController = state.ground
		else
			state.sensor.SensedPart = nil
			state.manager.ActiveController = state.air
		end
		if state.grounded and now < state.jumpUntil then
			local normal = hit.Normal
			local speed = root.AssemblyLinearVelocity:Dot(normal)
			state.manager.ActiveController = state.air
			state.sensor.SensedPart = nil
			root:ApplyImpulse(normal*(Config.Movement.JumpVelocity-speed)*root.AssemblyMass)
			state.lastJump,state.ignoreGround,state.jumpUntil = now,now+0.2,0
			state.grounded = false
		end
		local move = if now-state.inputTime < Config.Movement.InputTimeout then state.move else Vector3.zero
		-- Ground projection follows actual crater slopes; gravity remains radial.
		local movementUp = if state.grounded then hit.Normal else up
		local tangent = Surface.tangent(move,movementUp)
		state.manager.MovingDirection = if tangent.Magnitude>0.001 then tangent.Unit*math.min(1,move.Magnitude) else Vector3.zero
		if tangent.Magnitude > 0.05 then
			state.manager.FacingDirection = Surface.forward(tangent,smoothUp)
		else
			state.manager.FacingDirection = Surface.forward(state.manager.FacingDirection,smoothUp)
		end
		state.air.MoveMaxForce = root.AssemblyMass*12
		root:SetAttribute("Grounded",state.grounded)
		root:SetAttribute("Altitude",radius-Height.sample(up))
	end
end

return Controller
