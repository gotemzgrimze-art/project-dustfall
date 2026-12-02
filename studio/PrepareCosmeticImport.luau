-- Run in Studio Command Bar, Edit mode, with one imported GameReady GLB root selected.
-- Change this ID to match the file being imported. Never enter a made-up MeshId.
local COSMETIC_ID="PrismaticCyclone"
assert(not game:GetService("RunService"):IsRunning(),"Stop Play before preparing cosmetic imports")
local Catalog=require(game.ReplicatedStorage.DustfallVacuum.CosmeticDefinitions)
local item=Catalog.ById[COSMETIC_ID]
assert(item,"Unknown cosmetic ID")
local selection=game:GetService("Selection"):Get()
assert(#selection==1 and selection[1]:IsA("Model"),"Select exactly one imported GLB Model")
local imported=selection[1]
local meshes={}
for _,part in imported:GetDescendants() do if part:IsA("MeshPart") then meshes[part.Name]=part end end
assert(next(meshes)~=nil,"Imported model has no MeshParts")
if item.Group=="VacuumSkin" then
	assert(meshes.ChamberGlass and meshes.Turbine and meshes.DustFill,"Vacuum skin needs separated chamber, turbine and fill")
elseif item.Group=="RobotSkin" then
	local wheel=false
	for name in meshes do if name:find("R1Wheel") then wheel=true;break end end
	assert(wheel,"Robot skin needs separate wheel components")
elseif item.Group=="Astronaut" then
	assert(meshes.HelmetShell and meshes.HelmetVisor and meshes.LifeSupportPack,"Suit needs helmet, visor and pack")
end
local storage=game:GetService("ServerStorage")
local assets=storage:FindFirstChild("DustfallCosmeticAssets")
if not assets then assets=Instance.new("Folder");assets.Name="DustfallCosmeticAssets";assets.Parent=storage end
assert(not assets:FindFirstChild(item.Id),"A template with this ID exists; inspect it before replacing")
local template=imported:Clone()
template.Name=item.Id
for _,part in template:GetDescendants() do
	if part:IsA("BasePart") then
		part.Anchored=true
		part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	end
end
template.Parent=assets
print("Prepared cosmetic preview: ServerStorage/DustfallCosmeticAssets/"..item.Id..". Save the place and test the Shop preview.")
