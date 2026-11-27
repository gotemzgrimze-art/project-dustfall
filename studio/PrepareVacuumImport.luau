-- Command Bar, EDIT mode: select the imported GameReady GLB Model, then run.
-- This uses only real MeshParts imported by Roblox, never invented asset IDs.
assert(not game:GetService("RunService"):IsRunning(),"Stop Play first")
local EQUIPMENT_ID="MK1" -- MK2, MK3, MK4, MK5, or PRISMATIC for the premium asset.
local shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local definition=require(shared.EquipmentDefinitions).ById[EQUIPMENT_ID]
assert(definition,"Unknown equipment ID")
local selected=game:GetService("Selection"):Get()[1]
assert(selected,"Select the imported Dustfall_"..EQUIPMENT_ID.."_GameReady model")
local geometry=require(shared[definition.Geometry])
local parts={}
for _,record in geometry.parts do
	local part=selected:FindFirstChild(record.name,true)
	assert(part and part:IsA("MeshPart"),"Missing imported MeshPart: "..record.name)
	table.insert(parts,{part=part,record=record})
end
local storage=game:GetService("ServerStorage")
local assets=storage:FindFirstChild("DustfallAssets")
if not assets then assets=Instance.new("Folder"); assets.Name="DustfallAssets"; assets.Parent=storage end
assert(not assets:FindFirstChild(definition.Model),definition.Model.." template already exists; rename the previous template before replacing it")
local template=Instance.new("Model")
template.Name=definition.Model
for _,item in parts do
	local part=item.part:Clone()
	local record=item.record
	for _,child in part:GetDescendants() do if child:IsA("JointInstance") or child:IsA("WeldConstraint") then child:Destroy() end end
	part.Name=record.name
	part.Anchored=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	local size=record.size
	part.Size=Vector3.new(math.max(.05,size[1]),math.max(.05,size[2]),math.max(.05,size[3]))
	part.CFrame=CFrame.new(record.center[1],record.center[2],record.center[3])
	part.Parent=template
end
template.Parent=assets
print("Imported "..EQUIPMENT_ID.." prepared in ServerStorage/DustfallAssets/"..definition.Model..". Save the place, then Play.")
