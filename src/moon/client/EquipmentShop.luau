local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Definitions=require(Shared.EquipmentDefinitions)
local Model=require(Shared.EquipmentShopModel)
local BaseConfig=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local Shop={}
Shop.__index=Shop

function Shop.new(hud)
	local self=setmetatable({hud=hud,cards={},previews={},generation=0,selected="MK1",awaiting={},acknowledged={}},Shop)
	local player=Players.LocalPlayer
	for _,name in {"Coins","CoinsReady","ProfileSessionLost","Dust","EquippedVacuumId","EquipmentBusy","PlayerLevel","DustSiloBuilt","StrengthMultiplier"} do
		table.insert(hud.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	for id in Definitions.ById do
		table.insert(hud.connections,player:GetAttributeChangedSignal("VacuumOwned_"..id):Connect(function() self:refresh() end))
	end
	table.insert(hud.connections,game:GetService("UserInputService").InputBegan:Connect(function(input)
		if hud.selected=="Tools" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then hud:close() end
	end))
	hud.gui.Destroying:Once(function() self:clear() end)
	task.spawn(function()
		self.request=Shared:WaitForChild("EquipmentRequest")
		local result=Shared:WaitForChild("EquipmentResult")
		if not hud.gui.Parent then return end
		table.insert(hud.connections,result.OnClientEvent:Connect(function(status,id)
			if status=="Open" then
				if hud.selected~="Tools" or not hud.menu.Visible then hud:open("Tools") end
				return
			end
			if id then
				self.acknowledged[id]=true
				if status~="Pending" and status~="Reconciling" then self.awaiting[id]=nil;self.acknowledged[id]=nil end
			end
			local messages={LevelRequired="LEVEL REQUIREMENT NOT MET",Purchased="VACUUM PURCHASED · SELECT EQUIP TO USE IT",Equipped="VACUUM EQUIPPED",Owned="ALREADY OWNED",
				SellFirst="SELL DUST BEFORE EQUIPPING THIS VACUUM.",VisitShop="APPROACH YOUR VACUUM SHOP TO BUY EQUIPMENT.",
				InsufficientCoins="NOT ENOUGH COINS",NotOwned="PURCHASE THIS VACUUM FIRST",Busy="FINISH SELLING BEFORE SWITCHING",
				Pending="SAVING EQUIPMENT…",Reconciling="CONFIRMING EQUIPMENT SAVE…",Unavailable="COINS UNAVAILABLE · TRY AGAIN",SessionLost="SESSION UNAVAILABLE · PLEASE REJOIN"}
			self.message=messages[status] or status
			if hud.audio then
				if status=="Purchased" then hud.audio.play("Equipment_Purchase")
				elseif status=="Equipped" then hud.audio.play("UI_Confirm")
				elseif status=="LevelRequired" or status=="InsufficientCoins" or status=="NotOwned" then hud.audio.play("UI_Error") end
			end
			if (status=="Purchased" or status=="Equipped") and self.large and not Definitions.ById[id].Premium then self:select(id) end
			self:refresh()
		end))
		self:refresh()
	end)
	return self
end

function Shop:clear()
	self.generation+=1
	for _,entry in self.previews do self.visuals.destroy(entry) end
	self.previews={}
	if self.largeModel then self.visuals.destroy(self.largeModel); self.largeModel=nil end
	self.cards={}
	self.balance,self.status,self.large,self.comparison=nil,nil,nil,nil
end

function Shop:viewport(parent,name,size,position)
	local viewport=Instance.new("ViewportFrame")
	viewport.Name,viewport.Size,viewport.Position=name,size,position
	viewport.BackgroundTransparency=1
	viewport.Ambient,viewport.LightColor=Color3.fromRGB(170,185,205),Color3.fromRGB(255,247,233)
	viewport.LightDirection=Vector3.new(-1,-1,-1)
	viewport.Parent=parent
	local world=Instance.new("WorldModel")
	world.Parent=viewport
	local camera=Instance.new("Camera")
	camera.FieldOfView=36
	camera.CFrame=CFrame.lookAt(Vector3.new(4,2.6,-5),Vector3.new(0,.2,-.4),Vector3.yAxis)
	camera.Parent=viewport
	viewport.CurrentCamera=camera
	return world
end

function Shop:select(id)
	self.selected=id
	self:refresh()
	local generation=self.generation
	local world=self.large
	if not world then return end
	self.previewSelection=(self.previewSelection or 0)+1
	local selection=self.previewSelection
	if self.largeModel then self.visuals.destroy(self.largeModel); self.largeModel=nil end
	task.spawn(function()
		local ok,preview=pcall(self.visuals.preview,id,world)
		if not ok then return end
		if generation~=self.generation or selection~=self.previewSelection then self.visuals.destroy(preview); return end
		self.largeModel=preview
		if preview.fallback then self.message="PROVISIONAL PREVIEW · IMPORT GLB OR ENABLE MESH APIs"; self:refresh() end
	end)
end

function Shop:render(parent)
	self.visuals=require(Players.LocalPlayer.PlayerScripts:WaitForChild("VacuumRuntime"):WaitForChild("VacuumVisuals"))
	local function row(height)
		local frame=Instance.new("Frame")
		frame.Size,frame.BackgroundTransparency=UDim2.new(1,-12,0,height),1
		frame.LayoutOrder=#parent:GetChildren()
		frame.Parent=parent
		return frame
	end
	local header=row(72)
	self.balance=Glass.text(header,"RealCoins","",UDim2.new(1,0,0,24),UDim2.new(),16,Theme.Colors.Coins)
	self.status=Glass.text(header,"ShopStatus","",UDim2.new(1,0,0,42),UDim2.fromOffset(0,27),12,Theme.Colors.Secondary)
	self.status.TextWrapped=true
	self.status.TextTruncate=Enum.TextTruncate.None
	self.message="Buy at your outdoor base workstation. Equip owned vacuums anywhere."
	local feature=Glass.panel(parent,"SelectedEquipment",UDim2.new(1,-12,0,234),UDim2.new())
	feature.LayoutOrder=#parent:GetChildren()
	self.large=self:viewport(feature,"LargePreview",UDim2.new(1,0,1,-52),UDim2.new())
	self.comparison=Glass.text(feature,"EquipmentComparison","",UDim2.new(1,-16,0,48),UDim2.new(0,8,1,-48),10,Theme.Colors.White)
	self.comparison.TextWrapped=true
	self.comparison.TextTruncate=Enum.TextTruncate.None
	local generation=self.generation
	local small={}
	for _,item in Definitions.Ordered do
		local card=Glass.panel(parent,item.Id,UDim2.new(1,-12,0,230),UDim2.new())
		card.LayoutOrder=#parent:GetChildren()
		local world=self:viewport(card,"Preview",UDim2.fromOffset(106,112),UDim2.fromOffset(6,8))
		local title=Glass.button(card,"Select",item.Name,UDim2.new(1,-130,0,56),UDim2.fromOffset(118,10))
		title.TextSize,title.TextWrapped=12,true
		title.Activated:Connect(function() self:select(item.Id) end)
		local stats=Glass.text(card,"Statistics","",UDim2.new(1,-130,0,84),UDim2.fromOffset(118,66),11,Theme.Colors.Secondary)
		stats.TextWrapped=true
		stats.TextTruncate=Enum.TextTruncate.None
		local status=Glass.text(card,"Ownership","",UDim2.new(1,-24,0,20),UDim2.fromOffset(12,147),12,Theme.Colors.Cyan)
		local button=Glass.button(card,"PurchaseOrEquip","",UDim2.new(1,-24,0,42),UDim2.fromOffset(12,174),Theme.Colors.Warning)
		button.TextSize=12
		local record={item=item,status=status,button=button,stats=stats}
		self.cards[item.Id]=record
		button.Activated:Connect(function()
			if not record.state or not record.state.enabled or not self.request or self.awaiting[item.Id] then return end
			local action=record.state.action
			self.selected=item.Id
			self.awaiting[item.Id]=true
			self.acknowledged[item.Id]=false
			self:refresh()
			self.request:FireServer(action,item.Id)
			task.delay(5,function()
				if self.awaiting[item.Id] and self.acknowledged[item.Id]==false and self.hud.gui.Parent then
					self.awaiting[item.Id],self.acknowledged[item.Id]=nil,nil
					self.message="NO EQUIPMENT RESPONSE · TRY AGAIN"
					self:refresh()
				end
			end)
		end)
		table.insert(small,{id=item.Id,world=world})
	end
	local current=Players.LocalPlayer:GetAttribute("EquippedVacuumId")
	self:select(if Definitions.ById[current] and not Definitions.ById[current].Premium then current else "MK1")
	-- Allocate sequentially, release on close, and reuse the same sources as held tools.
	task.spawn(function()
		for _,entry in small do
			if generation~=self.generation then return end
			local ok,preview=pcall(self.visuals.preview,entry.id,entry.world)
			if ok then
				if generation~=self.generation then self.visuals.destroy(preview); return end
				table.insert(self.previews,preview)
			end
		end
	end)
	self:refresh()
end

function Shop:refresh()
	local player=Players.LocalPlayer
	if self.balance then self.balance.Text="VACUUM SHOP · "..tostring(player:GetAttribute("Coins") or "—").." COINS" end
	local sessionLost=player:GetAttribute("ProfileSessionLost")==true
	if self.status then self.status.Text=if sessionLost then "SESSION UNAVAILABLE · PLEASE REJOIN" else self.message or "" end
	local silo=player:GetAttribute("DustSiloBuilt")==true
	local strength=player:GetAttribute("StrengthMultiplier") or 1
	local equippedId=player:GetAttribute("EquippedVacuumId")
	local function effective(item)
		if not item then return nil end
		return Model.stats(item,BaseConfig.handheldCapacity(item.Capacity,silo),strength)
	end
	if self.comparison then
		self.comparison.Text=Model.compare(effective(Definitions.ById[self.selected]),effective(Definitions.ById[equippedId]))
	end
	for id,record in self.cards do
		local item=effective(record.item)
		record.stats.Text=string.format("CAPACITY · %d\nRATE · %g DUST / S\nRADIUS · %g STUDS\nPRICE · %d COINS\nLEVEL · %d",
			item.Capacity,item.Rate,item.Radius,item.Price,item.MinLevel)
		local state=Model.card(item,player:GetAttribute("VacuumOwned_"..id)==true,equippedId,
			player:GetAttribute("Coins") or 0,player:GetAttribute("CoinsReady")==true,player:GetAttribute("EquipmentBusy")==true or self.awaiting[id]~=nil,player:GetAttribute("Dust") or 0,player:GetAttribute("PlayerLevel") or 1)
		record.state=state
		record.status.Text=state.status..(if id==self.selected then "  ·  SELECTED" else "")
		record.button.Text=state.label
		record.button.Active,record.button.Selectable=state.enabled and self.request~=nil,state.enabled and self.request~=nil
		if not sessionLost and id==self.selected and state.label=="SELL DUST FIRST" and self.status then
			self.status.Text="SELL DUST BEFORE EQUIPPING THIS VACUUM."
		end
	end
end
return Shop
