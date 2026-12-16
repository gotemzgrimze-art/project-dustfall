-- Required only by the Edit helper and Studio inspection. No live game initialization.
local rs=game:GetService("ReplicatedStorage")
local base,vac=rs.DustfallBase,rs.DustfallVacuum
local files={}
local function register(key,folder,kind,bounds,recipe,id)
	local stem=if key=="Prismatic_Cyclone_X" then key else "Dustfall_"..key
	local file=stem.."_GameReady"
	local entry={file=file,folder=folder,kind=kind,bounds=bounds,recipe=recipe,models={},id=id}
	assert(not files[file],file)
	files[file]=entry
	return entry
end

for key,recipe in {
	Base_Modules=require(base.BaseRecipes), RobotModules=require(base.RobotRecipes),
	MissionTerminal=require(vac.MissionTerminalRecipe), VacuumShop=require(vac.VacuumShopRecipe),
} do
	local entry=register(key,"DustfallBaseAssets","component",recipe.bounds,recipe)
	for name in recipe.components do entry.models[name]={} end
	for name,bounds in recipe.bounds do
		entry.models[name:match("^(.-)__")][name]=bounds
	end
end
for key,recipe in require(base.BaseExpansionImportManifest) do
	register(key,"DustfallBaseAssets","expansion",recipe.Bounds,recipe).models[key]=recipe.Bounds
end
for id,item in require(vac.EquipmentDefinitions).ById do
	local key=if id=="PRISMATIC" then "Prismatic_Cyclone_X" else id
	local bounds={}
	for _,record in require(vac[item.Geometry]).parts do bounds[record.name]={center=record.center,size=record.size} end
	register(key,"DustfallAssets","vacuum",bounds,nil,id).models[item.Model]=bounds
end
for key,entry in require(script.Parent.StudioExtraBounds) do
	local folder=if entry.kind=="events" then "DustfallEventAssets" else "DustfallCosmeticAssets"
	register(key,folder,entry.kind,entry.bounds).models[key]=entry.bounds
end
return files
