-- Import Dustfall_Base_Modules_GameReady.glb, select its Model, run in EDIT mode.
assert(not game:GetService("RunService"):IsRunning(),"Stop Play first")
local selected=game:GetService("Selection"):Get()
assert(#selected==1 and selected[1]:IsA("Model"),"Select the complete imported base modules Model")
local recipes=require(game:GetService("ReplicatedStorage").DustfallBase.BaseRecipes)
local root=Instance.new("Folder")
root.Name="DustfallBaseAssets"
assert(not game:GetService("ServerStorage"):FindFirstChild(root.Name),"Rename the existing base asset folder before replacing it")
local found={}
for _,part in selected[1]:GetDescendants() do
	if part:IsA("MeshPart") and recipes.bounds[part.Name] then
		assert(not found[part.Name],"Duplicate imported mesh: "..part.Name)
		found[part.Name]=part
	end
end
for name in recipes.bounds do assert(found[name],"Missing imported mesh: "..name.."; retain separate objects and names") end
for name,bounds in recipes.bounds do
	local component=name:match("^(.-)__")
	local model=root:FindFirstChild(component)
	if not model then model=Instance.new("Model"); model.Name=component; model.Parent=root end
	local part=found[name]:Clone()
	part.Size=Vector3.new(table.unpack(bounds.size))
	part.CFrame=CFrame.new(table.unpack(bounds.center))
	part.Transparency=bounds.alpha
	part.Color=Color3.fromRGB(table.unpack(recipes.colors[bounds.color]))
	part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false
	part.Material=if bounds.color=="Cyan" or bounds.color=="Green" then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Parent=model
end
for _,model in root:GetChildren() do model.WorldPivot=CFrame.identity end
root.Parent=game:GetService("ServerStorage")
print("Prepared "..#root:GetChildren().." modular base templates. Save the place; verify imported axes in Play.")
