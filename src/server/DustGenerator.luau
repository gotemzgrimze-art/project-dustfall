local Shared = game:GetService("ReplicatedStorage").Dustfall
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
