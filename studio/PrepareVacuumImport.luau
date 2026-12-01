-- Command Bar, EDIT mode: select the imported GameReady GLB Model, then run.
-- This uses only real MeshParts imported by Roblox, never invented asset IDs.
assert(not game:GetService("RunService"):IsRunning(),"Stop Play first")
local EQUIPMENT_ID="MK1" -- MK2, MK3, MK4, MK5, or PRISMATIC for the premium asset.
local shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local definition=require(shared.EquipmentDefinitions).ById[EQUIPMENT_ID]
assert(definition,"Unknown equipment ID")
local geometry=require(shared[definition.Geometry])
local expected={}
for _,record in geometry.parts do expected[record.name]=record end
local meshes=require(game.ServerScriptService.BaseRuntime.StudioMeshImport).selection(expected)
local storage=game:GetService("ServerStorage")
local assets=storage:FindFirstChild("DustfallAssets")
if not assets then assets=Instance.new("Folder"); assets.Name="DustfallAssets"; assets.Parent=storage end
assert(not assets:FindFirstChild(definition.Model),definition.Model.." template already exists; rename the previous template before replacing it")
local template=Instance.new("Model")
template.Name=definition.Model
for name,record in expected do
	local part=meshes[name]:Clone()
	for _,child in part:GetDescendants() do if child:IsA("JointInstance") or child:IsA("WeldConstraint") then child:Destroy() end end
	part.Name=record.name
	part.Anchored=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	local size=record.size
	part.Size=Vector3.new(table.unpack(size))
	part.CFrame=CFrame.new(record.center[1],record.center[2],record.center[3])
	part.Parent=template
end
template.Parent=assets
print("Imported "..EQUIPMENT_ID.." prepared in ServerStorage/DustfallAssets/"..definition.Model..". Save the place, then Play.")
