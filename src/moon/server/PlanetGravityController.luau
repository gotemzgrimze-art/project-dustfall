local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Gravity = {}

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
	-- Constant inward acceleration remains active in every locomotion state.
	force.Force = -up*Config.Movement.Gravity*root.AssemblyMass
	local velocity = root.AssemblyLinearVelocity
	local inwardSpeed = velocity:Dot(up)
	if inwardSpeed < -Config.Movement.MaxFallSpeed then
		root.AssemblyLinearVelocity = velocity-up*(inwardSpeed+Config.Movement.MaxFallSpeed)
	end
	return up
end

return Gravity
