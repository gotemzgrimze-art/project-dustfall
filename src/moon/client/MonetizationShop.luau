local Players=game:GetService("Players")
local Market=game:GetService("MarketplaceService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Config=require(Shared.MonetizationConfig)
local Equipment=require(Shared.EquipmentDefinitions)
local Catalog=require(script.Parent.MarketplaceCatalog)
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local Shop={}
Shop.__index=Shop
local CosmeticShop=require(script.Parent.CosmeticShop)

function Shop.new(hud)
	local self=setmetatable({hud=hud,catalog=Catalog.new(Market),generation=0,cards={},selectors={},seen={}},Shop)
	self.cosmetics=CosmeticShop.new(self)
	local player=Players.LocalPlayer
	for _,name in {"PrismaticStatus","PrismaticActive","PrismaticOwned","EquippedVacuumId","EquipmentBusy","CoinsReady","Dust"} do
		table.insert(hud.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	table.insert(hud.connections,game:GetService("UserInputService").InputBegan:Connect(function(input)
		if hud.selected=="Shop" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then hud:close() end
	end))
	table.insert(hud.connections,Market.PromptProductPurchaseFinished:Connect(function(userId)
		if userId==player.UserId then self.promptBusy=false;self:refresh() end -- Never grants Coins.
	end))
	table.insert(hud.connections,Market.PromptGamePassPurchaseFinished:Connect(function(who,id)
		if who==player and hud.selected=="Shop" and id~=Config.Prismatic.GamePassId and self.content then
			self.cosmetics.forceRefresh=true
			task.delay(.6,function() if self.content then self:switch(self.category or "FEATURED") end end)
		end
		if who==player and id==Config.Prismatic.GamePassId then
			self.promptBusy=false
			if self.refreshAccess then self.refreshAccess:FireServer() end -- Server rechecks even if cancelled.
			self:refresh()
		end
	end))
	hud.gui.Destroying:Once(function() self:clear() end)
	table.insert(hud.connections,game:GetService("RunService").Heartbeat:Connect(function(dt)
		if self.preview then self.visuals.update(self.preview,if Theme.preferences().reducedMotion then 0 else dt,0,false) end
	end))
	task.spawn(function()
		local notice=Shared:WaitForChild("MonetizationNotice")
		self.refreshAccess=Shared:WaitForChild("RefreshPremiumAccess")
		self.equip=Shared:WaitForChild("EquipmentRequest")
		local result=Shared:WaitForChild("EquipmentResult")
		if not hud.gui.Parent then return end
		table.insert(hud.connections,notice.OnClientEvent:Connect(function(status,coins,receiptId)
			if status~="CoinsGranted" or self.seen[receiptId] then return end
			self.seen[receiptId]=true
			hud:notifySale(string.format("+%d COINS",coins),true)
		end))
		Shared:WaitForChild("MonetizationReady"):FireServer()
		table.insert(hud.connections,result.OnClientEvent:Connect(function(status,id)
			if id~=Config.Prismatic.EquipmentId and status~="AccessEnded" then return end
			local messages={PassRequired="ACTIVE PASS ACCESS REQUIRED",Busy="FINISH SELLING BEFORE SWITCHING",
				AccessEnded="PASS ACCESS ENDED · YOUR STORED DUST IS SAFE; SELL TO EMPTY",Equipped="PRISMATIC CYCLONE X EQUIPPED"}
			if messages[status] then
				self.message=messages[status]
				if status=="AccessEnded" then hud:notifyBase(messages[status]) end
			end
			self:refresh()
		end))
		self:refresh()
	end)
	return self
end

function Shop:clear()
	self.generation+=1
	self.cosmetics:clear()
	if self.preview then self.visuals.destroy(self.preview);self.preview=nil end
	if self.root then self.root:Destroy() end -- Also disconnects the pane's resize listener.
	self.cards,self.selectors={},{ }
	self.root,self.content,self.status=nil,nil,nil
end
function Shop:label(parent,name,text,height,color)
	local value=Glass.text(parent,name,text,UDim2.new(1,-20,0,height),UDim2.fromOffset(10,8),12,color)
	value.TextWrapped=true
	value.TextTruncate=Enum.TextTruncate.None
	return value
end
function Shop:fetch(record)
	local generation=self.generation
	if not record.pass and not Config.product(record.id) then record.info={status="Unconfigured"};self:refresh();return end
	record.info={status="Loading"}
	task.spawn(function()
		local info=self.catalog:query(record.id,record.infoType,false)
		if generation~=self.generation then return end
		record.info=info
		self:refresh()
	end)
end
function Shop:purchase(record)
	if self.promptBusy or not record.available then return end
	local generation=self.generation
	self.promptBusy=true
	self:refresh()
	task.spawn(function()
		-- Refresh this LOCAL player's actual offer at the moment they ask to buy.
		local info=self.catalog:query(record.id,record.infoType,true)
		if generation~=self.generation then self.promptBusy=false;self:refresh();return end
		record.info=info
		if info.status~="Ready" then self.promptBusy=false;self.message="ITEM UNAVAILABLE";self:refresh();return end
		local ok=pcall(function()
			if record.pass then Market:PromptGamePassPurchase(Players.LocalPlayer,record.id)
			else Market:PromptProductPurchase(Players.LocalPlayer,record.id) end
		end)
		if not ok then self.promptBusy=false;self.message="PURCHASE PROMPT UNAVAILABLE" end
		self:refresh()
	end)
end
function Shop:refresh()
	local player=Players.LocalPlayer
	if self.status then self.status.Text=self.message or "" end
	for _,record in self.cards do
		local info=record.info or {status="Loading"}
		local status=player:GetAttribute("PrismaticStatus")
		local owned=record.pass and player:GetAttribute("PrismaticOwned")==true
		local active=record.pass and player:GetAttribute("PrismaticActive")==true
		local canPrompt=info.status=="Ready" and not owned and not self.promptBusy
			and player:GetAttribute("CoinsReady")==true
		if record.pass and (status==nil or status=="Checking" or status=="Unavailable") then canPrompt=false end
		record.available=canPrompt
		record.button.Active,record.button.Selectable=canPrompt,canPrompt
		record.button.Text=if owned then "OWNED" elseif self.promptBusy then "PURCHASE PROMPT OPEN…"
			elseif info.status=="Unconfigured" then "NOT CONFIGURED"
			elseif info.status=="Loading" then "LOADING PRICE…" elseif info.status~="Ready" then "UNAVAILABLE"
			elseif record.pass and status=="Unavailable" then "ACCESS CHECK UNAVAILABLE"
			elseif player:GetAttribute("CoinsReady")~=true then "PROFILE LOADING…"
			elseif record.pass and not canPrompt then "VERIFYING ACCESS…" else string.format("BUY · %d ROBUX",info.price)
		if record.equip then
			local equipped=player:GetAttribute("EquippedVacuumId")==Config.Prismatic.EquipmentId
			local enabled=active and not equipped and self.equip~=nil and player:GetAttribute("CoinsReady")==true and not player:GetAttribute("EquipmentBusy")
			record.equip.Active,record.equip.Selectable=enabled,enabled
			record.equip.Text=if equipped and active then "EQUIPPED" elseif active then "EQUIP" else "PASS ACCESS REQUIRED"
			record.ownership.Text=if owned then "OWNED" elseif active then "TRIAL ACCESS · TEMPORARY" else "Roblox verifies current pass access."
		end
	end
end
function Shop:switch(category)
	self.category=category
	self.generation+=1
	self.cosmetics:clear()
	local generation=self.generation
	if self.preview then self.visuals.destroy(self.preview);self.preview=nil end
	self.cards={}
	for name,select in self.selectors do select(name==category) end
	for _,child in self.content:GetChildren() do child:Destroy() end
	local list=Instance.new("UIListLayout")
	list.Padding,list.SortOrder=UDim.new(0,10),Enum.SortOrder.LayoutOrder
	list.Parent=self.content
	self.content.CanvasPosition=Vector2.zero
	self.message="Prices come from Roblox. Purchases use the official prompt."
	local function card(name,height)
		local panel=Glass.panel(self.content,name,UDim2.new(1,-8,0,height),UDim2.new())
		panel.LayoutOrder=#self.content:GetChildren()
		return panel
	end
	if category=="COINS" then
		local configured=false
		for _,pack in Config.CoinPacks do
   if not Config.validId(pack.ProductId) then continue end
   configured=true
			local panel=card(pack.Key,150)
			self:label(panel,"ProductName",pack.Name,22,Theme.Colors.White)
			local amount=self:label(panel,"Coins",string.format("◉  %d COINS",pack.Coins),32,Theme.Colors.Coins)
			amount.Position,amount.TextSize=UDim2.fromOffset(10,40),20
			amount.TextWrapped,amount.TextScaled=false,true
			local textLimit=Instance.new("UITextSizeConstraint")
			textLimit.MinTextSize,textLimit.MaxTextSize,textLimit.Parent=14,20,amount
			local button=Glass.button(panel,"BuyProduct","LOADING PRICE…",UDim2.new(1,-20,0,44),UDim2.fromOffset(10,92),Theme.Colors.Coins)
			button.TextSize,button.TextWrapped=12,true
			local record={id=pack.ProductId,infoType=Enum.InfoType.Product,button=button}
			table.insert(self.cards,record)
			button.Activated:Connect(function() self:purchase(record) end)
			self:fetch(record)
		end
  if not configured then self:label(card("Unavailable",110),"Unavailable","Coin purchases are unavailable in this build. Earn Coins by cleaning and selling lunar dust.",90,Theme.Colors.Secondary) end
	elseif category=="PREMIUM VACUUMS" then
  if not Config.validId(Config.Prismatic.GamePassId) then
   self:label(card("Unavailable",110),"Unavailable","Premium equipment is unavailable in this build. Visit the equipment workstation for Coin upgrades.",90,Theme.Colors.Secondary)
   self.message="No paid offer is available.";self:refresh();return
  end
		if self.refreshAccess then self.refreshAccess:FireServer() end
		local item=Config.Prismatic
		local panel=card("Prismatic",456)
		local heading=self:label(panel,"Name",item.Name.."  ·  PASS",38,Theme.Colors.Coins)
		heading.TextSize=16
		local world=self.hud.shop:viewport(panel,"PrismaticPreview",UDim2.new(1,-12,0,140),UDim2.fromOffset(6,44))
		local premium,ordinary=Equipment.ById[item.EquipmentId],Equipment.ById.MK5
		local stats=self:label(panel,"Stats",string.format("%d DUST STORAGE\n%d DUST / SECOND\n%g STUD RADIUS\nMK5: %d · %d/s · %g\nUnlimited battery · 1:1 sale",premium.Capacity,premium.Rate,premium.Radius,ordinary.Capacity,ordinary.Rate,ordinary.Radius),108,Theme.Colors.Secondary)
		stats.TextSize=14
		stats.Position=UDim2.fromOffset(10,188)
		local ownership=self:label(panel,"Ownership","CHECKING ACCESS…",34,Theme.Colors.Cyan)
		ownership.Position=UDim2.fromOffset(10,300)
		local button=Glass.button(panel,"BuyPass","LOADING PRICE…",UDim2.new(1,-20,0,44),UDim2.fromOffset(10,344),Theme.Colors.Coins)
		button.TextSize,button.TextWrapped=12,true
		local equip=Glass.button(panel,"EquipPrismatic","PASS ACCESS REQUIRED",UDim2.new(1,-20,0,44),UDim2.fromOffset(10,398))
		equip.TextSize,equip.TextWrapped=12,true
		local record={id=item.GamePassId,pass=true,infoType=Enum.InfoType.GamePass,button=button,equip=equip,ownership=ownership}
		table.insert(self.cards,record)
		button.Activated:Connect(function() self:purchase(record) end)
		equip.Activated:Connect(function() if equip.Active and self.equip then self.equip:FireServer("Equip",item.EquipmentId) end end)
		self:fetch(record)
		self.visuals=require(Players.LocalPlayer.PlayerScripts:WaitForChild("VacuumRuntime"):WaitForChild("VacuumVisuals"))
		task.spawn(function()
			local ok,preview=pcall(self.visuals.preview,item.EquipmentId,world)
			if not ok then return end
			if generation~=self.generation then self.visuals.destroy(preview);return end
			self.preview=preview
		end)
	elseif CosmeticShop and ({["FEATURED"]=true,["VACUUM SKINS"]=true,["VACUUM EFFECTS"]=true,["ROBOT SKINS"]=true,["BASE THEMES"]=true,["ASTRONAUT"]=true,["SUPPORTER"]=true})[category] then
		self.cosmetics:render(category)
	else
		self:label(card("ComingSoon",116),"ComingSoon",category.."\nCOMING SOON\n"..(if category=="CODES" then "Code redemption is not enabled." else "Future items will appear here."),96,Theme.Colors.Secondary)
	end
	self:refresh()
end
function Shop:render(parent)
	parent.AutomaticCanvasSize=Enum.AutomaticSize.None
	parent.CanvasSize=UDim2.new()
	local root=Instance.new("Frame")
	root.Name,root.Size,root.BackgroundTransparency="MonetizationStore",UDim2.fromScale(1,1),1
	root.Parent=parent
	self.root=root
	local sidebar=Instance.new("ScrollingFrame")
	sidebar.Name,sidebar.BackgroundTransparency="Categories",1
	sidebar.BorderSizePixel,sidebar.ScrollBarThickness,sidebar.CanvasSize=0,1,UDim2.fromOffset(0,11*58)
	sidebar.Parent=root
	self.status=Glass.text(root,"ShopStatus","",UDim2.new(),UDim2.new(),11,Theme.Colors.Secondary)
	self.status.TextWrapped=true
	self.status.TextTruncate=Enum.TextTruncate.None
	local content=Instance.new("ScrollingFrame")
	content.Name,content.BackgroundTransparency,content.BorderSizePixel="Products",1,0
	content.ScrollBarThickness,content.CanvasSize,content.AutomaticCanvasSize=3,UDim2.new(),Enum.AutomaticSize.Y
	content.Parent=root
	self.content=content
	local tabs={}
	for index,name in {"FEATURED","VACUUM SKINS","VACUUM EFFECTS","ROBOT SKINS","BASE THEMES","ASTRONAUT","SUPPORTER","COINS","PREMIUM VACUUMS","CODES","MORE"} do
		local button,select=Glass.button(sidebar,name,name,UDim2.new(1,-4,0,48),UDim2.fromOffset(0,(index-1)*58))
		button.TextSize,button.TextWrapped=12,true
		tabs[index]=button
		self.selectors[name]=select
		button.Activated:Connect(function() self:switch(name) end)
	end
	local function resize()
		local narrow=parent.AbsoluteSize.X<410 and parent.AbsoluteSize.Y>=300
		for i,tab in tabs do
			tab.Size=if narrow then UDim2.fromOffset(114,46) else UDim2.new(1,-4,0,48)
			tab.Position=if narrow then UDim2.fromOffset((i-1)*120,0) else UDim2.fromOffset(0,(i-1)*58)
		end
		sidebar.CanvasSize=if narrow then UDim2.fromOffset(11*120,0) else UDim2.fromOffset(0,11*58)
		if narrow then
			sidebar.Size=UDim2.new(1,0,0,55)
			self.status.Position,self.status.Size=UDim2.fromOffset(0,55),UDim2.new(1,0,0,42)
			content.Position,content.Size=UDim2.fromOffset(0,100),UDim2.new(1,0,1,-100)
			return
		end
		local width=if parent.AbsoluteSize.X<400 then 84 else 116
		sidebar.Size=UDim2.new(0,width,1,0)
		self.status.Position,self.status.Size=UDim2.fromOffset(width+8,0),UDim2.new(1,-width-8,0,42)
		content.Position,content.Size=UDim2.fromOffset(width+8,46),UDim2.new(1,-width-8,1,-46)
	end
	local connection=parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	root.Destroying:Once(function() connection:Disconnect() end)
	resize()
	self:switch("FEATURED")
end
return Shop
