-- Executed by check_release_config.py against the production config modules.
local policies=modules.EconomyConfig
local products=modules.MonetizationConfig
local admin=modules.AdminConfig
local function id(value)
	return type(value)=="number" and value>0 and value%1==0 and value<2^53
end
local function sound(value)
	if value=="" then return true end
	local digits=type(value)=="string" and value:match("^rbxassetid://([1-9]%d*)$")
	return digits and id(tonumber(digits))
end

local function check(economy,access,offers,passes,audio)
	local missing={}
	assert(economy.SoloRelease==true,"Solo release guard disabled")
	assert(type(economy.AllowStudioMultiplayer)=="boolean","Invalid Studio multiplayer switch")
	assert(type(economy.StoreName)=="string" and economy.StoreName:match("%S"),"Missing production store name")
	assert(type(economy.StudioSuffix)=="string" and economy.StudioSuffix:match("%S"),"Studio store is not isolated")
	assert(access.EnableStudioTestMode==false,"Disable Studio admin test mode")
	assert(type(access.Enabled)=="boolean" and type(access.AllowProductionCommands)=="boolean","Invalid admin flags")
	local owners=0
	for user,granted in access.OwnerUserIds do
		assert(id(user) and granted==true,"Expected numeric owner UserId keys with true values")
		owners+=1
	end
	assert(owners<=1,"Check unexpected additional owner grants")
	if access.Enabled and access.AllowProductionCommands and owners==0 then
		table.insert(missing,"OwnerUserIds empty (no admin access)")
	end
	local function unique(seen,key,value)
		if value==0 then table.insert(missing,key.." disabled");return end
		assert(id(value),"Invalid ID for "..key)
		assert(not seen[value],"Duplicate ID for "..key)
		seen[value]=true
	end
	local seen={}
	unique(seen,"Prismatic pass",offers.Prismatic.GamePassId)
	for key in modules.CosmeticDefinitions.Bundles do unique(seen,key.." pass",passes[key]) end
	for key in passes do assert(modules.CosmeticDefinitions.Bundles[key],"Unknown bundle "..key) end
	local packIds={}
	for _,pack in offers.CoinPacks do unique(packIds,pack.Key.." product",pack.ProductId) end
	local silent={}
	local known={}
	for _,name in cueNames do
		known[name]=true
		assert(sound(audio[name]),"Missing or malformed AudioConfig."..name)
		if audio[name]=="" then table.insert(silent,name) end
	end
	for key in audio do assert(known[key],"Missing audio manifest entry for "..key) end
	if #silent>0 then table.insert(missing,#silent.." silent AudioConfig entries • "..table.concat(silent,", ")) end
	return missing
end

local passes,audio=modules.CosmeticPassConfig,modules.AudioConfig
local missing=check(policies,admin,products,passes,audio)
for _,config in {modules.VacuumConfig,modules.MissionDefinitions,modules.BaseConfig,modules.RobotDefinitions.R1.Sound} do
	for key,value in config do
		if key:match("SoundId$") or config==modules.RobotDefinitions.R1.Sound then assert(sound(value),"Invalid sound override "..key) end
	end
end
for name,item in modules.EquipmentDefinitions.ById do
	for _,key in {"StartId","LoopId","StopId"} do assert(sound(item.Sound[key]),name.." invalid "..key) end
end
local function player(user)
	return {UserId=user,IsA=function(_,kind) return kind=="Player" end}
end
for user in admin.OwnerUserIds do
	assert(modules.AdminAuthorization.allowed(player(user),false)==(admin.Enabled and admin.AllowProductionCommands))
end
local stranger=1
while admin.OwnerUserIds[stranger] do stranger+=1 end
assert(not modules.AdminAuthorization.allowed(player(stranger),false),"Non-owner authorized")

-- Isolated negative fixtures exercise each rejection path without changing any production table.
local function with(t,k,v) local result=table.clone(t);result[k]=v;return result end
for _,bad in {with(policies,"SoloRelease",false),with(policies,"StudioSuffix","")} do
	assert(not pcall(check,bad,admin,products,passes,audio))
end
assert(not pcall(check,policies,with(admin,"OwnerUserIds",{username=true}),products,passes,audio))
assert(not pcall(check,policies,admin,products,with(passes,"Architecture",-1),audio))
assert(not pcall(check,policies,admin,products,with(with(passes,"Architecture",1),"Supporter",1),audio))
assert(not pcall(check,policies,admin,products,passes,with(audio,cueNames[1],"rbxassetid://0")))
local tracks={}
for _,uri in modules.AmbientMusic.Tracks do
	assert(uri~="" and sound(uri) and not tracks[uri],"Malformed or duplicate music URI")
	tracks[uri]=true
end
if not next(tracks) then table.insert(missing,"Ambient playlist empty") end
print("Solo guard on. Studio store "..policies.StoreName..policies.StudioSuffix.." • production "..policies.StoreName)
table.sort(missing)
for _,message in missing do print("SETUP: "..message) end
assert(not strict or #missing==0,"Incomplete release configuration")
