local Players=game:GetService("Players")
local Market=game:GetService("MarketplaceService")
local Storage=game:GetService("ServerStorage")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Catalog=require(Shared.CosmeticDefinitions)
local Passes=require(script.Parent.CosmeticPassConfig)
local Economy=require(script.Parent.EconomyService)
local Service={}
local recent={};local busy={};local remote;local previewModel

local function passOwned(player,bundle)
	local id=Passes[bundle]
	if type(id)~="number" or id<=0 or id%1~=0 then return false,"Unconfigured" end
	if Market.GetPassOwnershipAsync then
		local ok,details=pcall(function() return Market:GetPassOwnershipAsync(player,id) end)
		if not ok or type(details)~="table" then return false,"Unavailable" end
		return details.Owned==true,if details.Owned then "Owned" elseif details.Active then "Trial" else "Available"
	end
	local ok,owned=pcall(function() return Market:UserOwnsGamePassAsync(player.UserId,id) end)
	if not ok then return false,"Unavailable" end
	return owned==true,if owned then "Owned" else "Available"
end
local function owns(player,item,bundles)
	if item.Unlock=="Starter" then return true end
	if item.Unlock=="Clean1000" then
		local cleaning=Economy.cleaning(player)
		return cleaning~=nil and (cleaning.manual or 0)+(cleaning.automated or 0)>=1000
	end
	if item.Unlock=="Level20" then return Economy.progression(player).level>=20 end
	if item.Unlock=="GoldenImpact" then local events=Economy.events(player);return events and events.discoveries.GoldenImpact==true end
	if item.Unlock=="LegendaryEvent" then local events=Economy.events(player);return events and (events.discoveries.MeteorHunter==true or events.discoveries.EclipseDiscovery==true) end
	if item.Bundle=="VacuumStyle" and item.Id=="PrismaticCyclone" and player:GetAttribute("PrismaticActive")==true then return true end
	return item.Bundle~=nil and bundles[item.Bundle]==true
end
local function bundleStatus(player,_force)
	local owned,status={},{}
	for id in Catalog.Bundles do local has,reason=passOwned(player,id);owned[id]=has;status[id]=reason end
	return owned,status
end
function Service.refresh(player,force)
	if not Economy.ready(player) then return end
	local saved=Economy.cosmetics(player)
	if not saved then return end
	local bundles=bundleStatus(player,force)
	player:SetAttribute("CosmeticSupporterOwned",bundles.Supporter==true)
	for _,group in Catalog.Groups do
		local id=saved.equipped[group]
		player:SetAttribute("CosmeticActive"..group,if id and owns(player,Catalog.ById[id],bundles) then id else nil)
	end
end
local function state(player)
	local owned,status=bundleStatus(player)
	local selection=Economy.cosmetics(player)
	local items={}
	for _,item in Catalog.Items do
		table.insert(items,{Id=item.Id,Owned=owns(player,item,owned)==true})
	end
	local bundles={}
	for id,definition in Catalog.Bundles do bundles[id]={PassId=Passes[id],Status=status[id],SuggestedRobux=definition.SuggestedRobux} end
	local imported={}
	local assets=Storage:FindFirstChild("DustfallCosmeticAssets")
	if assets then for _,item in Catalog.Items do imported[item.Id]=assets:FindFirstChild(item.Id)~=nil end end
	return {Items=items,Bundles=bundles,Equipped=selection.equipped,Imported=imported}
end
function Service.snapshot(player)
	if not Economy.ready(player) then return nil,"Unavailable" end
	return state(player)
end
function Service.equipOwned(player,group,id)
	if not Economy.ready(player) then return nil,"Unavailable" end
	local valid=false;for _,candidate in Catalog.Groups do if candidate==group then valid=true;break end end
	if not valid then return nil,"InvalidGroup" end
	if id~=nil then
		local item=Catalog.ById[id]
		if not item or item.Group~=group then return nil,"InvalidCosmetic" end
		local bundles=bundleStatus(player)
		if not owns(player,item,bundles) then return nil,"NotOwned" end
	end
	local saved,reason=Economy.cosmeticEquip(player,group,id)
	if not saved then return nil,reason end
	Service.refresh(player)
	return state(player)
end
function Service.start()
	if remote then return end
	local suitAssets=Instance.new("Folder")
	suitAssets.Name="DustfallSuitAssets"
	suitAssets.Parent=game:GetService("ReplicatedStorage")
	local imported=Storage:FindFirstChild("DustfallCosmeticAssets")
	if imported then
		for _,item in Catalog.Items do
			if item.Group=="Astronaut" then
				local template=imported:FindFirstChild(item.Id)
				if template and template:IsA("Model") then template:Clone().Parent=suitAssets end
			end
		end
		local supporter=imported:FindFirstChild("SupporterFlag")
		if supporter and supporter:IsA("Model") then
			local shared=Instance.new("Folder")
			shared.Name="DustfallBaseCosmeticAssets"
			shared.Parent=game:GetService("ReplicatedStorage")
			supporter:Clone().Parent=shared
		end
	end
	remote=Instance.new("RemoteFunction");remote.Name="CosmeticRequest";remote.Parent=Shared
	remote.OnServerInvoke=function(player,action,group,id)
		if type(action)~="string" or #action>16 or not Economy.ready(player) then return nil,"Unavailable" end
		if busy[player] then return nil,"Busy" end
		if os.clock()-(recent[player] or -math.huge)<.3 then return nil,"RateLimited" end
		recent[player]=os.clock();busy[player]=true
		local ok,result,reason=pcall(function()
			if action=="Get" and group==nil and id==nil then return state(player) end
			if action=="Refresh" and group==nil and id==nil then Service.refresh(player,true);return state(player) end
			if action=="Preview" then
				if type(id)~="string" or #id>40 or type(group)~="string" then return nil,"InvalidCosmetic" end
				local item=Catalog.ById[id]
				if not item or item.Group~=group then return nil,"InvalidCosmetic" end
				local assets=Storage:FindFirstChild("DustfallCosmeticAssets")
				local template=assets and assets:FindFirstChild(id)
				if not template or not template:IsA("Model") then return nil,"ImportMissing" end
				local folder=game:GetService("ReplicatedStorage"):FindFirstChild("DustfallCosmeticPreview")
				if not folder then folder=Instance.new("Folder");folder.Name="DustfallCosmeticPreview";folder.Parent=game:GetService("ReplicatedStorage") end
				if previewModel then previewModel:Destroy();previewModel=nil end
				previewModel=template:Clone();previewModel.Parent=folder
				local shown=previewModel
				task.delay(20,function()
					if previewModel==shown then previewModel=nil;shown:Destroy() end
				end)
				return true
			end
			if action~="Equip" and action~="Reset" then return nil,"InvalidAction" end
			if type(group)~="string" or #group>24 then return nil,"InvalidGroup" end
			local valid=false;for _,candidate in Catalog.Groups do if candidate==group then valid=true;break end end
			if not valid then return nil,"InvalidGroup" end
			if action=="Reset" then
				if id~=nil then return nil,"InvalidRequest" end
				return Service.equipOwned(player,group,nil)
			end
			if type(id)~="string" or #id>40 then return nil,"InvalidCosmetic" end
			return Service.equipOwned(player,group,id)
		end)
		busy[player]=nil
		if not ok then warn("Dustfall cosmetic request: "..tostring(result));return nil,"Unavailable" end
		return result,reason
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(function()
			while player.Parent==Players and not Economy.ready(player) do task.wait(.25) end
			if player.Parent==Players then Service.refresh(player) end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player) recent[player]=nil;busy[player]=nil end)
	for _,player in Players:GetPlayers() do task.spawn(function()
		while player.Parent==Players and not Economy.ready(player) do task.wait(.25) end
		if player.Parent==Players then Service.refresh(player) end
	end) end
	Market.PromptGamePassPurchaseFinished:Connect(function(player,id,success)
		if not success then return end
		for _,configured in Passes do if configured==id and configured>0 then task.spawn(Service.refresh,player,true);return end end
	end)
	task.spawn(function()
		while remote do
			task.wait(60)
			for _,player in Players:GetPlayers() do
				if Economy.ready(player) then
					local ok,err=pcall(Service.refresh,player,true)
					if not ok then warn("Dustfall cosmetic access refresh: "..tostring(err)) end
				end
			end
		end
	end)
end
return Service
