local Players=game:GetService("Players")
local Market=game:GetService("MarketplaceService")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Catalog=require(Shared.CosmeticDefinitions)
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local CosmeticShop={}
CosmeticShop.__index=CosmeticShop
local groups={
	["FEATURED"]=true,["VACUUM SKINS"]="VacuumSkin",["VACUUM EFFECTS"]="VacuumEffect",
	["ROBOT SKINS"]="RobotSkin",["BASE THEMES"]="BaseTheme",["ASTRONAUT"]="Astronaut",["SUPPORTER"]="Supporter",
}
function CosmeticShop.new(shop) return setmetatable({shop=shop,generation=0,prices={},state=nil},CosmeticShop) end
function CosmeticShop:clear()
	self.generation+=1
	if self.robotPreview then self.robotPreview.model:Destroy();self.robotPreview=nil end
	if self.importPreview then self.importPreview:Destroy();self.importPreview=nil end
end
function CosmeticShop:imported(item,world)
	local generation=self.generation
	if not self.state or not self.state.Imported or not self.state.Imported[item.Id] or not self.remote then return false end
	local ok,available=pcall(function() return self.remote:InvokeServer("Preview",item.Group,item.Id) end)
	if not ok or not available then
		task.wait(.35)
		ok,available=pcall(function() return self.remote:InvokeServer("Preview",item.Group,item.Id) end)
	end
	if not ok or not available then return false end
	local assets=game:GetService("ReplicatedStorage"):WaitForChild("DustfallCosmeticPreview",4)
	local template=assets and assets:WaitForChild(item.Id,4)
	if generation~=self.generation or not world:IsDescendantOf(game) then return true end
	if not template or not template:IsA("Model") then return false end
	local model=template:Clone()
	model:PivotTo(CFrame.identity)
	model.Parent=world
	local center,size=model:GetBoundingBox()
	local viewport=world.Parent
	local camera=viewport.CurrentCamera
	if camera then
		local pixels=viewport.AbsoluteSize
		local aspect=if pixels.Y>0 then math.clamp(pixels.X/pixels.Y,.1,1) else 1
		local halfAngle=math.atan(math.tan(math.rad(camera.FieldOfView/2))*aspect)
		local distance=math.max(4,.53*size.Magnitude/math.sin(halfAngle))
		camera.CFrame=CFrame.lookAt(center.Position+Vector3.new(1,.7,-1.3).Unit*distance,center.Position)
	end
	self.importPreview=model
	return true
end
local function requirements(item)
	return ({Clean1000="CLEAN 1,000 PERMANENT DUST",Level20="REACH LEVEL 20",GoldenImpact="DISCOVER GOLDEN IMPACT",LegendaryEvent="COMPLETE A LEGENDARY EVENT"})[item.Unlock]
end
function CosmeticShop:render(category)
	self:clear();local generation=self.generation;local shop=self.shop
	local content=shop.content
	local loading=Glass.text(content,"CosmeticLoading","Checking saved cosmetics and current Pass access…",UDim2.new(1,-12,0,44),UDim2.new(),13,Theme.Colors.Secondary)
	loading.LayoutOrder=1
	task.spawn(function()
		local remote=Shared:WaitForChild("CosmeticRequest",8)
		if not remote or generation~=self.generation then return end
		local action=if self.forceRefresh then "Refresh" else "Get"
		self.forceRefresh=false
		local ok,state=pcall(function() return remote:InvokeServer(action) end)
		if not ok or not state then task.wait(.4);ok,state=pcall(function() return remote:InvokeServer(action) end) end
		if generation~=self.generation then return end
		if not ok or not state then loading.Text="Cosmetics unavailable while your profile loads. Reopen the Shop to retry.";return end
		self.state=state;loading:Destroy()
		self.remote=remote
		local owned={}
		for _,entry in state.Items do owned[entry.Id]=entry.Owned end
		local count=0
		for _,item in Catalog.Items do
			local show=if category=="FEATURED" then item.Id=="StarterMoon" or item.Id=="PrismaticCyclone" or item.Id=="SilverCleaner" or item.Id=="LuxuryObservatory" or item.Id=="LegendaryExplorer"
				elseif category=="SUPPORTER" then item.Bundle=="Supporter" else item.Group==groups[category]
			if not show then continue end
			count+=1
			local panel=Glass.panel(content,item.Id,UDim2.new(1,-8,0,184),UDim2.new());panel.LayoutOrder=count
			local title=Glass.text(panel,"Title",item.Name,UDim2.new(1,-24,0,27),UDim2.fromOffset(12,6),17,Theme.Colors.Ink)
			local description=Glass.text(panel,"Description",item.Description,UDim2.new(1,-24,0,58),UDim2.fromOffset(12,33),14,Theme.Colors.Secondary);description.TextWrapped=true
			local equipped=state.Equipped[item.Group]==item.Id
			local status=Glass.text(panel,"Ownership",if owned[item.Id] then "OWNED" elseif item.Bundle then "PASS BUNDLE" else requirements(item) or "LOCKED",UDim2.new(1,-24,0,34),UDim2.fromOffset(12,92),13,if owned[item.Id] then Theme.Colors.Link else Theme.Colors.Warning)
			status.TextWrapped=true
			local hasPreview=item.Group~="VacuumEffect"
			local button=Glass.button(panel,"Action",if equipped then "UNEQUIP" elseif owned[item.Id] then "EQUIP" else "UNAVAILABLE",UDim2.new(1,if hasPreview then -118 else -20,0,44),UDim2.fromOffset(10,130),Theme.Colors.Cyan)
			button.TextSize,button.TextWrapped=13,true
			local bundle=state.Bundles[item.Bundle or ""]
			if item.Bundle and not owned[item.Id] then
				if bundle and type(bundle.PassId)=="number" and bundle.PassId>0 then
					button.Text="CHECKING PRICE…";button.Active=false
					task.spawn(function()
						local price=shop.catalog:query(bundle.PassId,Enum.InfoType.GamePass,false)
						if generation~=self.generation or not button.Parent then return end
						bundle.PriceInfo=price
						button.Text=if price.status=="Ready" then "BUY BUNDLE · "..price.price.." ROBUX" else "UNAVAILABLE"
						button.Active=price.status=="Ready"
					end)
				else button.Text="Off sale";button.Active=false end
			elseif not owned[item.Id] then button.Text="EARN IN GAME";button.Active=false end
			button.Activated:Connect(function()
				if generation~=self.generation or not button.Active then return end
				if owned[item.Id] then
					button.Text="SAVING…";button.Active=false
					local success,response=pcall(function() return remote:InvokeServer(if equipped then "Reset" else "Equip",item.Group,if equipped then nil else item.Id) end)
					if success and response then state.Equipped=response.Equipped;equipped=not equipped;button.Text=if equipped then "UNEQUIP" else "EQUIP";status.Text="OWNED";shop.message=if equipped then "Cosmetic equipped and saved." else "Cosmetic removed."
					else button.Text="RETRY EQUIP";shop.message="Cosmetic equip was not confirmed." end
					button.Active=true;shop:refresh()
				elseif bundle and bundle.PriceInfo and bundle.PriceInfo.status=="Ready" then
					local fresh=shop.catalog:query(bundle.PassId,Enum.InfoType.GamePass,true)
					if fresh.status~="Ready" then button.Text="UNAVAILABLE";button.Active=false;return end
					pcall(function() Market:PromptGamePassPurchase(Players.LocalPlayer,bundle.PassId) end)
				end
			end)
			if item.Group=="VacuumSkin" then
				local preview=Glass.button(panel,"Preview","Preview",UDim2.fromOffset(90,44),UDim2.new(1,-100,0,130));preview.TextSize,preview.TextWrapped=13,true
				preview.Activated:Connect(function()
					if shop.preview then shop.visuals.destroy(shop.preview);shop.preview=nil end
					if self.robotPreview then self.robotPreview.model:Destroy();self.robotPreview=nil end
					if self.importPreview then self.importPreview:Destroy();self.importPreview=nil end
					local previous=panel:FindFirstChild("CosmeticPreview");if previous then previous:Destroy() end
					panel.Size=UDim2.new(1,-8,0,322)
					local world=shop.hud.shop:viewport(panel,"CosmeticPreview",UDim2.new(1,-20,0,128),UDim2.fromOffset(10,184))
					if self:imported(item,world) or not world.Parent or generation~=self.generation then return end
					local visuals=require(Players.LocalPlayer.PlayerScripts:WaitForChild("VacuumRuntime"):WaitForChild("VacuumVisuals"));shop.visuals=visuals
					local equipment=Players.LocalPlayer:GetAttribute("EquippedVacuumId") or "MK1"
					local created,model=pcall(visuals.preview,equipment,world)
					if created then model.tool:SetAttribute("CosmeticSkinId",item.Id);visuals.update(model,.1,0,false);shop.preview=model end
				end)
			elseif item.Group=="RobotSkin" then
				local preview=Glass.button(panel,"Preview","Preview",UDim2.fromOffset(90,44),UDim2.new(1,-100,0,130));preview.TextSize,preview.TextWrapped=13,true
				preview.Activated:Connect(function()
					if self.robotPreview then self.robotPreview.model:Destroy();self.robotPreview=nil end
					if shop.preview then shop.visuals.destroy(shop.preview);shop.preview=nil end
					if self.importPreview then self.importPreview:Destroy();self.importPreview=nil end
					local previous=panel:FindFirstChild("CosmeticPreview");if previous then previous:Destroy() end
					panel.Size=UDim2.new(1,-8,0,322)
					local world=shop.hud.shop:viewport(panel,"CosmeticPreview",UDim2.new(1,-20,0,128),UDim2.fromOffset(10,184))
					if self:imported(item,world) or not world.Parent or generation~=self.generation then return end
					local visuals=require(game:GetService("ReplicatedStorage").DustfallBase.RobotVisualFactory)
					local ok,model=pcall(visuals.create,world)
					if ok then visuals.applySkin(model,item.Id);self.robotPreview=model end
				end)
			elseif item.Group=="BaseTheme" or item.Group=="BaseDecor" or item.Group=="Astronaut" then
				local ready=state.Imported and state.Imported[item.Id]
				local preview=Glass.button(panel,"Preview",if ready then "Preview" else "Needs import",UDim2.fromOffset(90,44),UDim2.new(1,-100,0,130))
				preview.TextSize,preview.TextWrapped=13,true;preview.Active=ready==true
				preview.Activated:Connect(function()
					if not ready then return end
					if shop.preview then shop.visuals.destroy(shop.preview);shop.preview=nil end
					if self.robotPreview then self.robotPreview.model:Destroy();self.robotPreview=nil end
					if self.importPreview then self.importPreview:Destroy();self.importPreview=nil end
					local previous=panel:FindFirstChild("CosmeticPreview");if previous then previous:Destroy() end
					panel.Size=UDim2.new(1,-8,0,322)
					local world=shop.hud.shop:viewport(panel,"CosmeticPreview",UDim2.new(1,-20,0,128),UDim2.fromOffset(10,184))
					self:imported(item,world)
				end)
			end
		end
		shop.message="Cosmetic passes grant appearance only. Prices are queried from Roblox.";shop:refresh()
	end)
end
return CosmeticShop
