local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Spawn = {}

function Spawn.place(character, offset, direction)
	local starter = direction == nil
	direction = (direction or Config.SpawnDirection).Unit
	local hit = Surface.raycast(direction)
	assert(hit,"Moon surface raycast failed; terrain is not ready")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	-- On the level starter cap, leave a positive gap inside the first ground
	-- ray's reach. Explicit checkpoints and uneven hits keep extra clearance.
	local supported = starter and hit.Normal:Dot(direction) >= 0.99
	local clearance = if supported then Config.Movement.GroundMargin*0.5 else 2
	local position = hit.Position+direction*(offset+clearance)
	-- Move the model using the root frame, independent of model pivot offsets.
	local target = Surface.frame(position,direction)
	character:PivotTo(target*root.CFrame:Inverse()*character:GetPivot())
	root.AssemblyLinearVelocity,root.AssemblyAngularVelocity = Vector3.zero,Vector3.zero
	return direction, if supported then hit else nil
end

function Spawn.createReference(world)
	local hit = Surface.raycast(Config.SpawnDirection)
	assert(hit,"Starter surface missing after generation")
	local location = Instance.new("SpawnLocation")
	location.Name = "MoonSpawnReference"
	location.Size = Vector3.new(4,0.2,4)
	location.CFrame = Surface.frame(hit.Position+Config.SpawnDirection.Unit*6,Config.SpawnDirection.Unit)
	location.Transparency = 1
	location.Anchored = true
	location.CanCollide,location.CanTouch,location.CanQuery = false,false,false
	location.Neutral,location.Duration = true,0
	location.Parent = world
	return location
end

return Spawn
