-- Import assets/robots/Dustfall_RobotModules_GameReady.glb first; select its root.
-- Keep original node coordinates and scale (garage floor 22 x 18 studs).
assert(not game:GetService("RunService"):IsRunning(),"Stop Play first")
local selected=game:GetService("Selection"):Get()[1]
assert(selected and selected:IsA("Model"),"Select the imported robot MODULES root Model")
local recipes=require(game:GetService("ReplicatedStorage").DustfallBase.RobotRecipes)
local groups={}
for _,part in selected:GetDescendants() do
	if part:IsA("BasePart") then
		local name=part.Name:match("^([%w]+)__")
		assert(name and recipes.components[name],"Unexpected imported mesh name: "..part.Name)
		groups[name]=groups[name] or {}
		table.insert(groups[name],part)
	end
end
for name in recipes.components do assert(groups[name],"Missing imported component: "..name) end
local storage=game:GetService("ServerStorage")
local assets=storage:FindFirstChild("DustfallBaseAssets")
if assets then for name in groups do assert(not assets:FindFirstChild(name),"Rename an old template before replacing: "..name) end end
-- Validation above finishes before creating or changing any templates.
if not assets then assets=Instance.new("Folder");assets.Name="DustfallBaseAssets";assets.Parent=storage end
for name,parts in groups do
	local model=Instance.new("Model")
	model.Name=name
	for _,source in parts do
		local part=source:Clone()
		part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false
		if part.Name:find("Glass") then part.Transparency=.55 end
		part.Parent=model
	end
	model.WorldPivot=CFrame.identity
	model.Parent=assets
end
print("Robot and garage templates prepared. Keep this ServerStorage folder when syncing Rojo; restart Play to use them.")
