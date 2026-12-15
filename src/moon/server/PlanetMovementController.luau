local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Height = require(Shared.PlanetHeight)
local Gravity = require(script.Parent.PlanetGravityController)
local Spawn = require(script.Parent.PlanetSpawnService)
local studio=game:GetService("RunService"):IsStudio()
local Controller = {}
local states = {}
local slopeLimit=math.cos(math.rad(Config.Movement.MaxSlopeDegrees))

local function setContact(state,hit)
	local sensor = state.sensor
	local desired=if hit then state.ground else state.air
	if hit then
		sensor.SensedPart = hit.Instance
		local normal=state.supportNormal or hit.Normal
		sensor.HitNormal = normal
		sensor.SensedMaterial = hit.Material
		sensor.HitFrame = Surface.frame(hit.Position,normal)
	else
		sensor.SensedPart = nil
		sensor.SensedMaterial = Enum.Material.Air
		state.supportNormal = nil
	end
	if state.manager.ActiveController~=desired then state.manager.ActiveController=desired end
end

local function configure(state,originalCollisions)
	local character,humanoid,root = state.character,state.humanoid,state.root
	root.Anchored = true
	humanoid.EvaluateStateMachine,humanoid.AutoRotate = false,false
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent=humanoid
	end
	local function configurePart(part)
		if part:IsA("BasePart") then
			part.CanCollide = part == root
			if part == root then part.CustomPhysicalProperties = PhysicalProperties.new(1,0.3,0,1,1) end
		end
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then originalCollisions[part]=part.CanCollide end
		configurePart(part)
	end
	state.collisionConnection = character.DescendantAdded:Connect(configurePart)
	local manager = Instance.new("ControllerManager")
	state.manager = manager
	manager.Name,manager.RootPart = "PlanetLocomotion",root
	manager.BaseMoveSpeed,manager.BaseTurnSpeed = Config.Movement.WalkSpeed,Config.Movement.TurnSpeed
	manager.Parent = character
	local sensor = Instance.new("ControllerPartSensor")
	state.sensor = sensor
	sensor.Name = "PlanetGroundSensor"
	sensor.UpdateType = Enum.SensorUpdateType.Manual
	sensor.Parent = root
	manager.GroundSensor = sensor
	local ground = Instance.new("GroundController")
	ground.Name = "PlanetGround"
	ground.GroundOffset = Surface.characterOffset(character,root,humanoid)
	ground.AccelerationTime,ground.DecelerationTime = Config.Movement.GroundAccelerationTime,Config.Movement.GroundDecelerationTime
	ground.Friction,ground.FrictionWeight = Config.Movement.GroundFriction,10
	ground.BalanceMaxTorque,ground.BalanceSpeed = 1e7,18
	ground.Parent = manager
	local air = Instance.new("AirController")
	air.Name = "PlanetAir"
	air.MaintainLinearMomentum,air.MaintainAngularMomentum = true,false
	air.BalanceMaxTorque,air.BalanceSpeed = 1e7,14
	air.TurnMaxTorque = 1e7
	air.Parent = manager
	local force = Gravity.attach(root)
	state.force = force
	local up,contact = Spawn.place(character,ground.GroundOffset)
	manager.UpDirection = up
	manager.FacingDirection = Surface.forward(root.CFrame.LookVector,up)
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.RespectCanCollide = true
	ray.FilterDescendantsInstances = {workspace.Terrain}
	state.ground,state.air,state.ray = ground,air,ray
	state.grounded = contact ~= nil
	state.supportNormal = contact and contact.Normal
	setContact(state,contact)
	root.Anchored = false
	root:SetNetworkOwner(nil)
	Gravity.step(root,force)
	root:SetAttribute("Grounded",state.grounded)
	root:SetAttribute("PlanetMotion",if state.grounded then "Running" else "Freefall")
	root:SetAttribute("PlanetControllerReady",true)
end

function Controller.attach(player, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if player.Character ~= character or not humanoid or humanoid.Health <= 0
		or not root or not root:IsA("BasePart") then return end
	local previous = states[player]
	if previous and previous.character == character and previous.humanoid == humanoid and previous.root == root
		and root:GetAttribute("PlanetControllerReady") then return humanoid end
	Controller.remove(player)
	local state = {root=root,humanoid=humanoid,character=character,move=Vector3.zero,inputTime=-math.huge,
		inputTokens=4,lastInput=os.clock(),lastJump=-math.huge,jumpUntil=0,ignoreGround=0,grounded=false,ascendingJump=false,recoveries=0}
	local anchored,evaluate,autoRotate = root.Anchored,humanoid.EvaluateStateMachine,humanoid.AutoRotate
	local originalCollisions,properties = {},root.CustomPhysicalProperties
	states[player] = state
	local ok,message = pcall(configure,state,originalCollisions)
	if not ok then
		Controller.remove(player)
		for part,collidable in originalCollisions do part.CanCollide=collidable end
		root.CustomPhysicalProperties = properties
		root.Anchored = anchored
		humanoid.EvaluateStateMachine,humanoid.AutoRotate = evaluate,autoRotate
		warn("Dustfall movement controller setup failed: "..tostring(message))
		return
	end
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
		if not finite(value) then return end
		local magnitude=value.Magnitude
		if magnitude >= 0.01 then
			-- Reliable input can arrive in a single network frame. Preserve
			-- reversals and quick restarts in that burst while bounding the
			-- sustained acceptance rate. Stops always take effect.
			state.inputTokens=math.min(4,state.inputTokens+(now-state.lastInput)*(Config.Movement.InputHz+20))
			state.lastInput=now
			if state.inputTokens<1 then return end
			state.inputTokens-=1
		end
		state.inputTime = now
		state.move = if magnitude<0.01 then Vector3.zero else value/math.max(1,magnitude)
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
	state.ignoreGround,state.jumpUntil,state.move,state.grounded = os.clock()+0.15,0,Vector3.zero,false
	state.ascendingJump = false
	state.manager.MovingDirection=Vector3.zero
	state.root:SetAttribute("Grounded",false)
	setContact(state,nil)
end

function Controller.remove(player)
	local state = states[player]
	states[player] = nil
	if not state then return end
	state.root:SetAttribute("PlanetControllerReady",false)
	state.root:SetAttribute("Grounded",false)
	if state.collisionConnection then state.collisionConnection:Disconnect() end
	if state.manager then state.manager:Destroy() end
	if state.sensor then state.sensor:Destroy() end
	if state.force then
		local attachment = state.force.Attachment0
		state.force:Destroy()
		if attachment then attachment:Destroy() end
	end
end

function Controller.step(dt)
	local now = os.clock()
	for player, state in states do
		local root = state.root
		if not root.Parent or state.humanoid.Health <= 0 then continue end
		local up = Gravity.step(root,state.force)
		local radius = (root.Position-Config.Center).Magnitude
		local surfaceHeight=Height.sample(up)
		if radius > Config.Radius+Config.Movement.RecoveryHeight
			or radius < surfaceHeight-16 then
			state.recoveries += 1
			root:SetAttribute("RecoveryCount",state.recoveries)
			warn("Dustfall: surface recovery for "..player.Name.."; inspect collision if repeated")
			Controller.checkpoint(player,Config.SpawnDirection)
			continue
		end
		local smoothUp = Surface.unit(state.manager.UpDirection:Lerp(up,1-math.exp(-dt*Config.Movement.OrientationResponse)),up)
		state.manager.UpDirection = smoothUp
		local bases=workspace:FindFirstChild("DustfallBases")
		if bases~=state.rayBases then
			state.rayBases=bases
			state.ray.FilterDescendantsInstances=if bases then {workspace.Terrain,bases} else {workspace.Terrain}
		end
		local margin=if state.grounded then Config.Movement.GroundExitMargin else Config.Movement.GroundMargin
		local hit = Gravity.sample(root,up,state.ground.GroundOffset+margin,state.ray,state.grounded)
		local wasGrounded=state.grounded
		local floorOK=hit and hit.Normal:Dot(up)>=slopeLimit
		-- Use the previous support plane when already standing. A normal from
		-- the next voxel can otherwise classify uphill travel as a new jump.
		local separationNormal=if wasGrounded then state.supportNormal or up else hit and hit.Normal or up
		local away=root.AssemblyLinearVelocity:Dot(separationNormal)
		if wasGrounded and floorOK then
			-- On a ramp the solver may already have redirected the velocity
			-- while the filtered support still trails it. Detach only when
			-- separating from both planes. Jump impulses bypass this gate.
			away=math.min(away,root.AssemblyLinearVelocity:Dot(hit.Normal))
		end
		state.grounded=floorOK and now>=state.ignoreGround
			and away<=(if wasGrounded then Config.Movement.GroundReleaseSpeed else 3) or false
		local jumped=state.grounded and now<state.jumpUntil
		if state.grounded and not wasGrounded and not jumped then
			-- Cap only the normal impact on initial contact, preserving travel
			-- along the floor. GroundController supplies the actual support.
			local impact=-root.AssemblyLinearVelocity:Dot(hit.Normal)
			local limit=Config.Movement.MaxLandingSpeed
			if impact>limit then root:ApplyImpulse(hit.Normal*(impact-limit)*root.AssemblyMass) end
		end
		if state.grounded and not jumped then
			local blend=1-math.exp(-dt*Config.Movement.GroundNormalResponse)
			state.supportNormal=if wasGrounded and state.supportNormal
				then Surface.unit(state.supportNormal:Lerp(hit.Normal,blend),hit.Normal) else hit.Normal
			setContact(state,hit)
		else
			setContact(state,nil)
		end
		if jumped then
			local speed = root.AssemblyLinearVelocity:Dot(up)
			root:ApplyImpulse(up*(Config.Movement.JumpVelocity-speed)*root.AssemblyMass)
			state.lastJump,state.ignoreGround,state.jumpUntil = now,now+0.2,0
			state.grounded = false
		end
		local move = if now-state.inputTime < Config.Movement.InputTimeout then state.move else Vector3.zero
		-- Ground projection follows actual crater slopes; gravity remains radial.
		-- Lift the camera heading onto the support plane along radial up.
		-- Orthogonal projection onto a ramp shortens the uphill component
		-- twice, steering diagonal input toward the contour of the crater.
		local tangent = Surface.tangent(move,up)
		if state.grounded then
			local normal=state.supportNormal
			tangent-=up*(tangent:Dot(normal)/math.max(slopeLimit,up:Dot(normal)))
		end
		state.manager.MovingDirection = if tangent.Magnitude>0.001 then tangent.Unit*math.min(1,move.Magnitude) else Vector3.zero
		if tangent.Magnitude > 0.05 then
			state.manager.FacingDirection = Surface.forward(tangent,smoothUp)
		else
			state.manager.FacingDirection = Surface.forward(state.manager.FacingDirection,smoothUp)
		end
		state.air.MoveMaxForce = root.AssemblyMass*Config.Movement.AirAcceleration
		-- Only an accepted impulse starts a jump. Follow local ascent until the
		-- apex, even on the equator, and never restart it after a ledge or bounce.
		state.ascendingJump = jumped or (state.ascendingJump and not state.grounded and root.AssemblyLinearVelocity:Dot(up)>0)
		local animation=if state.grounded then "Running" elseif state.ascendingJump then "Jumping" else "Freefall"
		if state.animation~=animation then
			if state.humanoid.ChangeState then
				if animation=="Running" and state.animation=="Freefall" then state.humanoid:ChangeState(Enum.HumanoidStateType.Landed) end
				state.humanoid:ChangeState(Enum.HumanoidStateType[animation])
			end
			state.animation=animation
			root:SetAttribute("PlanetMotion",animation)
		end
		if studio and state.grounded~=wasGrounded then
			state.contactChanges=(state.contactChanges or 0)+1
			root:SetAttribute("StudioContactChanges",state.contactChanges)
		end
		if studio and now>=(state.diagnosticAt or 0) then
			state.diagnosticAt=now+.2
			root:SetAttribute("PlanetGroundDistance",hit and (hit.Position-root.Position).Magnitude or -1)
			root:SetAttribute("PlanetMoveInput",move)
			root:SetAttribute("Altitude",radius-surfaceHeight)
			local owner=root:GetNetworkOwner()
			root:SetAttribute("PlanetPhysicsOwner",if owner then owner.Name else "Server")
		end
		root:SetAttribute("Grounded",state.grounded)
	end
end

return Controller
