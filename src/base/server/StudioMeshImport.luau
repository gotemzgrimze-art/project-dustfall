-- Called by the edit-mode Command Bar helpers. No runtime entry point.
local Import = {}

function Import.selection(expected, source)
	assert(not game:GetService("RunService"):IsRunning(), "Stop Play before preparing assets")
	local selected = source and {source} or game:GetService("Selection"):Get()
	assert(#selected == 1 and selected[1]:IsA("Model"), "Select one complete imported Model")
	local root = selected[1]
	local found = {}
	for _, mesh in root:GetDescendants() do
		assert(not mesh:IsA("LuaSourceContainer"), "Unexpected script in import")
		if mesh:IsA("MeshPart") then
			assert(mesh.Archivable ~= false and mesh.MeshId ~= "", "Missing mesh content for "..mesh.Name)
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

local function prepared(mesh,name,bounds)
	local part=mesh:Clone()
	for _,child in part:GetChildren() do
		if not child:IsA("SurfaceAppearance") then child:Destroy() end
	end
	part.Name=name
	part.Size=Vector3.new(table.unpack(bounds.size))
	part.CFrame=CFrame.new(table.unpack(bounds.center))
	part.Transparency=bounds.alpha or 0
	part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false
	return part
end

function Import.components(recipe, source)
	local meshes = Import.selection(recipe.bounds, source)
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
		local part = prepared(mesh,name,bounds)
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

function Import.expansion(modelName,recipe,source)
	assert(type(modelName)=="string" and type(recipe)=="table" and recipe.Model==modelName,"Invalid expansion import manifest")
	local meshes=Import.selection(recipe.Components,source)
	local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallBaseAssets") or Instance.new("Folder")
	assets.Name="DustfallBaseAssets"
	assert(not assets:FindFirstChild(modelName),"Back up or remove the existing expansion template first: "..modelName)
	local model=Instance.new("Model");model.Name=modelName
	local pivotMesh=meshes.__ImportPivot
	assert(pivotMesh,"Imported GLB is missing its origin pivot marker")
	local pivotFrame=CFrame.new(table.unpack(recipe.Bounds.__ImportPivot.center))
	for component,mesh in meshes do
		if component=="__ImportPivot" then continue end
		local bounds=recipe.Bounds[component]
		assert(bounds,"No manifest bounds for "..component)
		local part=prepared(mesh,component,bounds)
		if component:find("Cyan") or component:find("SignGlow") then part.Material=Enum.Material.Neon end
		part.Parent=model
	end
	local pivot=Instance.new("Part");pivot.Name="ImportPivot";pivot.Size=Vector3.new(.1,.1,.1);pivot.Transparency=1
	pivot.Anchored=true;pivot.CanCollide=false;pivot.CanTouch=false;pivot.CanQuery=false;pivot.CFrame=pivotFrame;pivot.Parent=model
	model.PrimaryPart=pivot
	model:SetAttribute("ImportedGameReady",true);model:SetAttribute("VisualRevision",recipe.VisualRevision or 1);model:SetAttribute("AssetSource",recipe.File or "assets/base_expansion")
	model.Parent=assets
	assets.Parent=game:GetService("ServerStorage")
	print("Prepared "..modelName.." under ServerStorage/DustfallBaseAssets; fallback stays active until this template exists.")
end

function Import.one(file,source)
	local catalog=require(script.Parent.StudioAssetCatalog)
	local entry=assert(catalog[file],"Unknown GameReady export "..file)
	local name=next(entry.models)
	if entry.kind=="component" then return Import.components(entry.recipe,source) end
	if entry.kind=="expansion" then return Import.expansion(name,entry.recipe,source) end
	local meshes=Import.selection(entry.bounds,source)
	local storage=game:GetService("ServerStorage")
	local assets=storage:FindFirstChild(entry.folder) or Instance.new("Folder")
	assert(not assets:FindFirstChild(name),"Existing template left untouched: "..name)
	local model=Instance.new("Model")
	model.Name=name
	for key,mesh in meshes do
		local part=prepared(mesh,key,entry.bounds[key])
		if entry.kind=="vacuum" then
			if key=="ChamberGlass" then part.Transparency=.65 end
			if key=="DustFill" then part.Transparency=1 end
		end
		part.Parent=model
	end
	model.WorldPivot=CFrame.identity
	if entry.kind=="events" or name=="SupporterFlag" then
		local center,size=model:GetBoundingBox()
		model.WorldPivot=CFrame.new(center.Position-Vector3.new(0,if entry.kind=="events" then size.Y/2 else 0,0))
	end
	model.Parent=assets
	assets.Name,assets.Parent=entry.folder,storage
	print("Prepared "..entry.folder.."/"..name)
end

function Import.prepare()
	assert(not game:GetService("RunService"):IsRunning(),"Stop Play before preparing assets")
	local selection=game:GetService("Selection"):Get()
	assert(#selection>0,"Select imported GameReady models")
	local count=0
	for _,source in selection do
		local file=source.Name:gsub("%.glb$","")
		local ok,message=pcall(Import.one,file,source)
		if ok then count+=1 else warn(source.Name.." left unchanged: "..tostring(message)) end
	end
	print(string.format("Prepared %d of %d imports. Check Output before moving the original imports out of Workspace.",count,#selection))
	return count
end
return Import
