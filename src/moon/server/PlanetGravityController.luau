local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Gravity = {}

local movement = Config.Movement
local walkable = math.cos(math.rad(movement.MaxSlopeDegrees))

-- A center ray can lose a single voxel seam. Opposite points must agree on
-- a walkable plane under the root. One foot on a ledge is insufficient.
local function supportPair(origin, offset, down, up, ray, center)
	local a = workspace:Raycast(origin+offset,down,ray)
	if not a or a.Normal:Dot(up)<walkable then return nil end
	local b = workspace:Raycast(origin-offset,down,ray)
	if not b or b.Instance~=a.Instance or b.Normal:Dot(up)<walkable then return nil end
	local span = b.Position-a.Position
	if math.abs(span:Dot(a.Normal))>movement.GroundSeamTolerance
		or math.abs(span:Dot(b.Normal))>movement.GroundSeamTolerance then return nil end
	local position = (a.Position+b.Position)*0.5
	-- Never substitute a plane below a raised obstruction or another part.
	if center and (center.Instance~=a.Instance
		or math.abs((center.Position-position):Dot(up))>movement.GroundSeamTolerance) then return nil end
	return {Position=position, Normal=(a.Normal+b.Normal).Unit, Instance=a.Instance, Material=a.Material}
end

function Gravity.sample(root,up,range,ray,wasGrounded)
	local origin,down = root.Position,-up*range
	local center = workspace:Raycast(origin,down,ray)
	if not wasGrounded or (center and center.Normal:Dot(up)>=walkable) then return center end
	local forward = Surface.forward(root.CFrame.LookVector,up)
	local side = forward:Cross(up)
	local footprint = root.Size*movement.GroundProbeFraction
	return supportPair(origin,side*footprint.X,down,up,ray,center)
		or supportPair(origin,forward*footprint.Z,down,up,ray,center)
		or center
end

function Gravity.attach(root)
	local attachment = Instance.new("Attachment")
	attachment.Name,attachment.Parent = "RadialGravityAttachment",root
	local force = Instance.new("VectorForce")
	force.Name = "RadialGravity"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Parent = root
	return force
end

function Gravity.step(root,force)
	local up = Surface.up(root.Position)
	-- Cancel Roblox gravity if the place's setting changes at runtime.
	force.Force = (Vector3.yAxis*(workspace.Gravity or 0)-up*Config.Movement.Gravity)*root.AssemblyMass
	local velocity = root.AssemblyLinearVelocity
	local inwardSpeed = velocity:Dot(up)
	if inwardSpeed < -Config.Movement.MaxFallSpeed then
		root.AssemblyLinearVelocity = velocity-up*(inwardSpeed+Config.Movement.MaxFallSpeed)
	end
	return up
end

return Gravity
