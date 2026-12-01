-- Called by the edit-mode Command Bar helpers. No runtime entry point.
local Import = {}

function Import.selection(expected)
	assert(not game:GetService("RunService"):IsRunning(), "Stop Play before preparing assets")
	local selected = game:GetService("Selection"):Get()
	assert(#selected == 1 and selected[1]:IsA("Model"), "Select one complete imported Model")
	local root = selected[1]
	local found = {}
	for _, mesh in root:GetDescendants() do
		if mesh:IsA("MeshPart") then
			-- glTF can put a single primitive inside a named node Model.
			local node = mesh
			local name
			while node ~= root do
				local candidate = node.Name:gsub("_Node$", "")
				if expected[candidate] then name = candidate; break end
				node = node.Parent
			end
			assert(name, "Unexpected mesh " .. mesh.Name)
			assert(not found[name], "Duplicate primitive for " .. name)
			found[name] = mesh
		end
	end
	for name in expected do assert(found[name], "Missing mesh " .. name) end
	return found
end

function Import.components(recipe)
	local meshes = Import.selection(recipe.bounds)
	local storage = game:GetService("ServerStorage")
	local assets = storage:FindFirstChild("DustfallBaseAssets") or Instance.new("Folder")
	local models = {}
	for component in recipe.components do
		assert(not assets:FindFirstChild(component), "Back up the existing template first: " .. component)
		local model = Instance.new("Model")
		model.Name = component
		models[component] = model
	end
	for name, mesh in meshes do
		local bounds = recipe.bounds[name]
		local part = mesh:Clone()
		part.Name = name
		part.Size = Vector3.new(table.unpack(bounds.size))
		part.CFrame = CFrame.new(table.unpack(bounds.center))
		part.Transparency = bounds.alpha
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
		if bounds.color == "Cyan" or bounds.color == "Green" then part.Material = Enum.Material.Neon end
		part.Parent = models[name:match("^(.-)__")]
	end
	for _, model in models do
		model.WorldPivot = CFrame.identity
		model.Parent = assets
	end
	assets.Name = "DustfallBaseAssets"
	assets.Parent = storage
	print("Prepared template meshes in ServerStorage/DustfallBaseAssets. Save this place.")
end

return Import
