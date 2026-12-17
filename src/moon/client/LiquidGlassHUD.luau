local Icons=require(script.Parent.HUDIcons)
local Players=game:GetService("Players")
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local Layout=require(script.Parent.HUDLayout)
local Model=require(script.Parent.HUDModel)
local EconomyConfig=require(game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum").EconomyConfig)
local SellButton=require(script.Parent.SellButtonController)
local StorageFeedback=require(script.Parent.StorageFeedback)
local EquipmentShop=require(script.Parent.EquipmentShop)
local MonetizationShop=require(script.Parent.MonetizationShop)
local MissionUI=require(script.Parent.MissionUIController)
local RobotUI=require(script.Parent.RobotUIController)
local ProgressionUI=require(script.Parent.ProgressionUIController)
local MoonMap=require(script.Parent.MoonMapController)
local Preferences=require(script.Parent.ClientPreferences)
local SettingsModel=require(game:GetService("ReplicatedStorage").DustfallMoon.SettingsModel)
local AudioSettings=require(script.Parent.AudioSettingsController)
local Input=game:GetService("UserInputService")
local Gui=game:GetService("GuiService")
local HUD={}
HUD.__index=HUD
local singleton

local function rectangle(object,rect)
	object.Position=UDim2.fromOffset(rect[1],rect[2])
	object.Size=UDim2.fromOffset(rect[3],rect[4])
end

function HUD:refresh()
	local player=Players.LocalPlayer
	local character=player.Character
	local tool=character and character:FindFirstChildOfClass("Tool")
	if self.clean then
		local vacuum=tool and (tool:GetAttribute("DustfallVacuum") or tool:GetAttribute("DustfallVacuumMK1"))
		self.clean.Visible=vacuum==true
		if self.cleanTool and self.cleanTool~=tool then self:releaseClean() end
	end
	local values=Model.values({Coins=player:GetAttribute("Coins"),Dust=player:GetAttribute("Dust"),
		CoinsReady=player:GetAttribute("CoinsReady"),SellingDust=player:GetAttribute("SellingDust"),EquipmentChanging=player:GetAttribute("EquipmentChanging"),
		DustCapacity=player:GetAttribute("DustCapacity"),ZoneCleaningPercent=player:GetAttribute("ZoneCleaningPercent")},tool and tool.Name,self.moonProgress,EconomyConfig.DUST_TO_COIN_RATE)
	self.values=values
	self.coinValue.Text=values.coins
	self.toolValue.Text=values.tool:gsub("Dustfall Handheld Lunar Vacuum","Lunar Vacuum")
	self.storageValue.Text=(if values.full then "STORAGE FULL   " else "DUST STORAGE   ")..values.storage
	self.storageValue.TextColor3=if values.full then Theme.Colors.Warning else Theme.Colors.Secondary
	local pending=values.selling or self.sellPending
	self.sellEnabled=values.canSell and self.sellConnected and not pending
	self.sell.Text=if player:GetAttribute("EquipmentChanging") then "SWITCHING VACUUM…" elseif pending then "SAVING SALE…" elseif player:GetAttribute("CoinsReady")~=true then "COINS CONNECTING…" else string.format("SELL DUST — +%d COINS",values.earnings)
	self.sell.Active=self.sellEnabled==true
	self.sell.Selectable=self.sellEnabled==true
	self.sellSelect(values.full or self.sellEnabled==true)
	self.storageBar(values.storageRatio,values.full)
	self.storageFeedback:update(player:GetAttribute("Dust"),values.full,pending)
	self.progressTitle.Text=if self.loading~=nil then "PREPARING MOON" else values.progressTitle
	self.progressValue.Text=if self.loading~=nil then string.format("%d%%",self.loading) else values.progressText
	self.zoneBar(if self.loading~=nil then self.loading/100 else values.progress,false)
	local cleaningHint=tool and not values.full and tool:GetAttribute("SuctionActive")==true
		and tool:GetAttribute("BrushBudgetLimited")==true and "Slow down for a wider clean"
	self.status.Text=if player:GetAttribute("AvatarStartupStatus")=="Failed" then "Avatar setup failed. Rejoin to try again."
		elseif self.baseNotice and os.clock()<self.baseNotice.untilTime then self.baseNotice.text
		else (self.map and self.map:guidance()) or cleaningHint or self.worldStatus or "WASD · Space to jump · Right-drag to look"
	if self.selected=="Base" and self.baseText then
		local config=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
		self.baseText.Text=config.overview(player)
	end
end

function HUD:notifyBase(text,priority)
	priority=if typeof(priority)=="number" then math.clamp(priority,0,10) else 2
	if self.baseNotice and os.clock()<self.baseNotice.untilTime and (self.baseNotice.priority or 2)>priority then return end
	self.noticeVersion=(self.noticeVersion or 0)+1
	local version=self.noticeVersion
	self.baseNotice={text=text,untilTime=os.clock()+4,priority=priority}
	self:refresh()
	task.delay(4.05,function()
		if self.gui.Parent and self.noticeVersion==version then self.baseNotice=nil;self:refresh() end
	end)
end

function HUD:notifySale(text,earned,playedCue)
	self.noticeToken=(self.noticeToken or 0)+1
	local token=self.noticeToken
	self.saleNotice.Text=text
	self.saleNotice.TextColor3=if earned then Theme.Colors.Ochre else Theme.Colors.Secondary
	self.saleNotice.TextTransparency=0
	if earned and self.audio and not playedCue then self.audio.play("Coin_Reward") end
	task.delay(4,function()
		if self.gui.Parent and self.noticeToken==token then Glass.animate(self.saleNotice,{TextTransparency=1},.3) end
	end)
end

function HUD:SetLoading(percent)
	self.loading=percent
	self.zoneName.Text="Preparing lunar surface…"
	self.worldStatus="Generating terrain • please wait"
	self:refresh()
end

function HUD:SetLocation(region,grounded)
	self.loading=nil
	self.locationTitle.Text="MOON   ·   ZONE "..tostring(region.Level)
	self.zoneName.Text=region.Name
	self.worldStatus=if grounded then (if Input.TouchEnabled then "Grounded · Use Jump" elseif Input.GamepadEnabled then "Grounded · A / Cross to jump" else "Grounded · Space to jump") else "In the air"
	self:refresh()
end

function HUD:SetDustDiagnostics(faces,mesh,collected,progress)
	self.diagnostic=string.format("Dust %d/6 · %s · Debug cleaned %d",faces,if mesh then "Mesh" else "Fallback",collected)
	self.moonProgress=progress
	self:refresh()
end

function HUD:close()
	local current=Gui.SelectedObject
	local focusWasInMenu=current and current:IsDescendantOf(self.menu)
	if self.audio then self.audio.play("UI_Close") end
	self.shop:clear()
	self.monetization:clear()
	self.missions:clear()
	self.progression:clear()
	self.robots:clear()
	self.map:clear()
	self.transition+=1
	local token=self.transition
	self.selected=nil
	if focusWasInMenu then
		local previous=self.focusBeforeMenu
		if previous and previous.Parent and (not previous:IsDescendantOf(self.nav) or self.nav.Visible) then
			Gui.SelectedObject=previous
		else
			Gui.SelectedObject=if self.navToggle.Visible then self.navToggle else self.shopIcon
		end
	end
	self.focusBeforeMenu=nil
	for _,select in self.selectors do select(false) end
	self.shopSelect(false)
	Glass.animate(self.menuScale,{Scale=0.985},Theme.Animation.Menu)
	task.delay(Theme.duration(Theme.Animation.Menu),function()
		if self.transition~=token or not self.gui.Parent then return end
		self.menu.Visible=false
		local snapshot=self.body:FindFirstChild("WorkshopPlot")
		if snapshot then snapshot:Destroy() end
	end)
end

function HUD:releaseClean()
	local tool=self.cleanTool
	if not tool then return end
	self.cleanTool=nil
	self.touchState:Disconnect()
	if tool.Parent then tool:Deactivate() end
end

function HUD:open(name)
	self:releaseClean()
	if self.selected==name and self.menu.Visible then self:close(); return end
	self.transition+=1
	self.shop:clear()
	self.monetization:clear()
	self.missions:clear()
	self.progression:clear()
	self.robots:clear()
	self.map:clear()
	self.menu.Visible=true
	if Input:GetLastInputType()==Enum.UserInputType.Gamepad1 then
		if not self.selected then self.focusBeforeMenu=Gui.SelectedObject end
		Gui.SelectedObject=self.closeButton
	end
	self.selected=name
	self.settingRefreshers={}
	if self.audio then self.audio.play("UI_Open") end
	for key,select in self.selectors do select(key==name) end
	self.shopSelect(name=="Shop")
	self.menuScale.Scale=if Theme.duration(Theme.Animation.Menu)==0 then 1 else 0.985
	Glass.animate(self.menuScale,{Scale=1},Theme.Animation.Menu)
	local icon=({Tools="Vacuum",Base="Base",Map="Map",Robots="Robots",Progression="Upgrades",Missions="Missions",Settings="Settings",Shop="Shop",Planets="Planets"})[name]
	if self.titleIcon then self.titleIcon:Destroy() end
	self.titleIcon=Icons.draw(self.titleBand,icon,30,UDim2.fromOffset(12,7))
	self.menuTitle.Text=({Map="Moon map",Progression="Progress",Missions="Missions",Shop="Moon shop",Tools="Vacuum bench",Base="Your base",Robots="Robots",Planets="Planets",Settings="Settings"})[name]
	for _,child in self.body:GetChildren() do child:Destroy() end
	self.body.AutomaticCanvasSize=Enum.AutomaticSize.Y
	self.body.CanvasPosition=Vector2.zero
	local list=Instance.new("UIListLayout")
	list.Padding=UDim.new(0,10)
	list.SortOrder=Enum.SortOrder.LayoutOrder
	list.Parent=self.body
	local function paragraph(text)
		local label=Glass.text(self.body,"Description",text,UDim2.new(1,-10,0,0),UDim2.new(),15,Theme.Colors.Secondary)
		label.TextWrapped=true
		label.TextTruncate=Enum.TextTruncate.None
		label.AutomaticSize=Enum.AutomaticSize.Y
		label.LayoutOrder=#self.body:GetChildren()
		return label
	end
	if name=="Map" then
		self.map:render(self.body)
	elseif name=="Progression" then
		self.progression:render(self.body)
	elseif name=="Missions" then
		self.missions:render(self.body)
	elseif name=="Shop" then
		self.monetization:render(self.body)
	elseif name=="Tools" then
		self.shop:render(self.body)
	elseif name=="Base" then
		local config=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
		require(script.Parent.WorkshopBasePreview).show(self.body,self.shop,Players.LocalPlayer,config)
		paragraph("Step onto a green pad to build. The first four stages are free. The garage and solar station have separate pads.")
		self.baseText=paragraph(config.overview(Players.LocalPlayer))
	elseif name=="Robots" then self.robots:render(self.body)
	elseif name=="Planets" then
		local config=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetConfig)
		paragraph(string.format("Current world: Moon\nRadius: %g studs\n\nAdditional planetary operations are not available in this build.",config.Radius))
	else
		local player=Players.LocalPlayer
		local status=paragraph("")
		local function updateStatus()
			local state=player:GetAttribute("SaveStatus")
			local stamp=player:GetAttribute("LastSavedAt")
			local text
			if player:GetAttribute("ProfileSessionLost") then text="Session lost · rejoin to save"
			elseif not player:GetAttribute("CoinsReady") then text="Waiting for profile"
			elseif state=="Saving" then text="Saving…"
			elseif state=="Unavailable" or state=="Timeout" or state=="Failed" then text="Save unconfirmed"
			elseif stamp then text="Last save · "..os.date("!%H:%M:%S",stamp).." UTC"
			else text="Waiting for first save" end
			if Preferences.pending() or player:GetAttribute("SettingsPending") then text..=" · Settings pending" end
			status.Text=text
		end
		updateStatus()
		table.insert(self.settingRefreshers,updateStatus)
		paragraph("Changes apply immediately and autosave with your profile. Use − / + to adjust a value.")
		local function settingRow(title,key)
			local row=Glass.panel(self.body,"Setting_"..key,UDim2.new(1,-12,0,52),UDim2.new())
			row.LayoutOrder=#self.body:GetChildren()
			local label=Glass.text(row,"Label",title,UDim2.new(1,-154,1,0),UDim2.fromOffset(10,0),15,Theme.Colors.Ink)
			label.TextWrapped=true
			label.TextTruncate=Enum.TextTruncate.None
			local value=Glass.text(row,"Value","",UDim2.fromOffset(44,44),UDim2.new(1,-142,0,4),12,Theme.Colors.Link)
			value.TextXAlignment=Enum.TextXAlignment.Center
			local minus=Glass.button(row,"Decrease","−",UDim2.fromOffset(44,44),UDim2.new(1,-96,0,4))
			local plus=Glass.button(row,"Increase","+",UDim2.fromOffset(44,44),UDim2.new(1,-48,0,4))
			minus.TextSize,plus.TextSize=18,18
			local function update() value.Text=SettingsModel.format(key,Preferences.get(key)) end
			minus.Activated:Connect(function() Preferences.adjust(key,-1) end)
			plus.Activated:Connect(function() Preferences.adjust(key,1) end)
			update()
			return update
		end
		for _,item in {{"Music volume","MusicVolume"},{"Sound effects","EffectsVolume"},{"Interface scale","UIScale"},{"Camera sensitivity","CameraSensitivity"}} do
			table.insert(self.settingRefreshers,settingRow(item[1],item[2]))
		end
		local function toggleRow(title,key)
			local button=Glass.button(self.body,"Setting_"..key,"",UDim2.new(1,-12,0,44),UDim2.new())
			button.LayoutOrder=#self.body:GetChildren()
			local function update() button.Text=title..": "..SettingsModel.format(key,Preferences.get(key)) end
			button.Activated:Connect(function() Preferences.set(key,not Preferences.get(key));update() end)
			update()
			table.insert(self.settingRefreshers,update)
		end
		toggleRow("Reduced motion","ReducedMotion")
		toggleRow("Next unlock indicator","NextUnlockVisible")
		for _,item in {{"Stronger outlines","Opaque"},{"Simplify effects","SimpleEffects"}} do
			local button=Glass.button(self.body,"Setting_"..item[2],"",UDim2.new(1,-12,0,44),UDim2.new())
			button.LayoutOrder=#self.body:GetChildren()
			local function update() button.Text=item[1]..": "..(if Theme.Overrides[item[2]] then "On" else "Auto") end
			button.Activated:Connect(function() Preferences.set(item[2],not Preferences.get(item[2])) end)
			update()
			table.insert(self.settingRefreshers,update)
		end
		local quality=Glass.button(self.body,"EffectsQuality","",UDim2.new(1,-12,0,48),UDim2.new())
		quality.LayoutOrder=#self.body:GetChildren()
		local options={"Auto","Low","Medium","High"}
		local function qualityText() quality.Text="Effects quality: "..Theme.Overrides.EffectsQuality end
		qualityText()
		quality.Activated:Connect(function()
			local index=table.find(options,Theme.Overrides.EffectsQuality) or 1
			Preferences.set("EffectsQuality",options[index%#options+1])
		end)
		table.insert(self.settingRefreshers,qualityText)
		local debug=require(game:GetService("ReplicatedStorage").DustfallDust.DustConfig).DebugEnabled
		paragraph((self.diagnostic or "Dust renderer initializing").."\n"..(self.worldStatus or "Preparing Moon")..(if debug and game:GetService("RunService"):IsStudio() then "\nHold F in Studio to debug-clean dust (no inventory)." else ""))
		if self.checkpointRemote then
			paragraph("Studio surface checkpoints")
			local row=Instance.new("Frame")
			row.Size=UDim2.new(1,-12,0,110)
			row.BackgroundTransparency=1
			row.LayoutOrder=#self.body:GetChildren()
			row.Parent=self.body
			for index,title in {"Start","+X","−X","+Z","−Z","Bottom"} do
				local button=Glass.button(row,"Checkpoint"..index,title,UDim2.new(1/3,-8,0,48),UDim2.new((index-1)%3/3,0,0,math.floor((index-1)/3)*58))
				button.Activated:Connect(function() self.checkpointRemote:FireServer("Checkpoint",index) end)
			end
		end
	end
	self.body.CanvasPosition=Vector2.zero
end

function HUD:checkpoints(remote) self.checkpointRemote=remote end

function HUD:resize()
	local viewport=self.safeArea.AbsoluteSize
	if viewport.X<280 or viewport.Y<240 then return end
	local scale=Layout.fitScale(viewport.X,viewport.Y,Preferences.get("UIScale"))
	-- Keep the outer frame at the actual safe-area size. Scale a logical
	-- canvas inside it so right/bottom anchored controls stay on screen.
	self.root.Size=UDim2.fromScale(1/scale,1/scale)
	self.interfaceScale.Scale=scale
	local layout=Layout.calculate(viewport.X,viewport.Y,Input.TouchEnabled,scale)
	self.layout=layout
	rectangle(self.location,layout.location)
	rectangle(self.coins,layout.coins)
	rectangle(self.progress,layout.progress)
	rectangle(self.storage,layout.storage)
	rectangle(self.sell,layout.sell)
	if self.clean and layout.clean then rectangle(self.clean,layout.clean) end
	rectangle(self.navToggle,layout.nav)
	rectangle(self.shopIcon,layout.shop)
	rectangle(self.mapIcon,layout.map)
	rectangle(self.cleanScore,layout.score)
	if self.map then self.map.radar:resize() end
	self.navToggle.Visible=layout.collapsed
	rectangle(self.nav,if layout.collapsed then layout.navPopup else layout.nav)
	self.nav.Visible=not layout.collapsed or self.navExpanded
	rectangle(self.menu,layout.menu)
	if self.shop and self.shop.layout then self.shop.layout() end
end

function HUD.get()
	if singleton and singleton.gui.Parent then return singleton end
	local player=Players.LocalPlayer
	local playerGui=player:WaitForChild("PlayerGui")
	for _,name in {"MoonExplorationHUD","DustDebugHUD","DustfallMovementHUD","DustfallCleaningHUD"} do
		local old=playerGui:FindFirstChild(name)
		if old then old:Destroy() end
	end
	local self=setmetatable({selectors={},connections={},transition=0,navExpanded=false,settingRefreshers={}},HUD)
	local found,audioModule=pcall(function() return script.Parent:FindFirstChild("AudioFeedback") end)
	if found and audioModule then local ok,audio=pcall(require,audioModule);if ok and type(audio)=="table" then self.audio=audio end end
	singleton=self
	local gui=Instance.new("ScreenGui")
	gui.Name,gui.ResetOnSpawn="MoonExplorationHUD",false
	gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
	gui.Parent=playerGui
	self.gui=gui
	local safeArea=Instance.new("Frame")
	safeArea.Name="SafeArea"
	safeArea.BackgroundTransparency=1
	safeArea.Size=UDim2.fromScale(1,1)
	safeArea.Parent=gui
	self.safeArea=safeArea
	local root=Instance.new("Frame")
	root.Name="Interface"
	root.BackgroundTransparency=1
	root.Size=UDim2.fromScale(1,1)
	root.Parent=safeArea
	self.root=root
	self.interfaceScale=Instance.new("UIScale")
	self.interfaceScale.Scale=Preferences.get("UIScale")
	self.interfaceScale.Parent=root
	local size,position=UDim2.fromOffset(240,74),UDim2.fromOffset(20,20)
	self.location=Glass.panel(root,"Location",size,position)
	self.locationTitle=Glass.text(self.location,"PlanetLevel","MOON   ·   LEVEL —",UDim2.new(1,-32,0,20),UDim2.fromOffset(16,10),12,Theme.Colors.Secondary)
	self.zoneName=Glass.text(self.location,"Zone","Preparing Moon…",UDim2.new(1,-24,0,24),UDim2.fromOffset(12,28),18)
	self.coins=Glass.panel(root,"Coins",size,position)
	Glass.text(self.coins,"Title","COINS",UDim2.new(1,-42,0,18),UDim2.fromOffset(40,7),13,Theme.Colors.Secondary)
	Icons.draw(self.coins,"Coins",24,UDim2.fromOffset(11,5),Theme.Colors.Coins)
	self.coinValue=Glass.text(self.coins,"Balance","—",UDim2.new(1,-32,0,26),UDim2.fromOffset(15,27),24,Theme.Colors.Ochre)
	self.cleanScore=Glass.panel(root,"CleanScore",UDim2.fromOffset(160,34),position)
	local scoreTitle=Glass.text(self.cleanScore,"Title","CLEAN SCORE",UDim2.new(1,-16,0,12),UDim2.fromOffset(8,2),11,Theme.Colors.Secondary)
	scoreTitle.TextXAlignment=Enum.TextXAlignment.Center
	self.cleanScoreValue=Glass.text(self.cleanScore,"CleanScoreValue","—",UDim2.new(1,-16,0,17),UDim2.fromOffset(8,14),12,Theme.Colors.Link)
	self.cleanScoreValue.TextXAlignment=Enum.TextXAlignment.Center
	self.saleNotice=Glass.text(self.coins,"SaleNotice","",UDim2.new(1,-24,0,16),UDim2.fromOffset(12,54),11,Theme.Colors.Ochre)
	self.progress=Glass.panel(root,"ZoneProgress",size,position)
	self.progressTitle=Glass.text(self.progress,"Title","ZONE CLEANING",UDim2.new(0.7,-16,0,18),UDim2.fromOffset(14,10),11,Theme.Colors.Secondary)
	self.progressValue=Glass.text(self.progress,"Percent","—",UDim2.new(0.3,-14,0,18),UDim2.new(0.7,0,0,10),12)
	self.progressValue.TextXAlignment=Enum.TextXAlignment.Right
	self.zoneBar=Glass.progress(self.progress,"ProgressBar",UDim2.fromOffset(14,34),UDim2.new(1,-28,0,7))
	self.status=Glass.text(self.progress,"Status","Preparing Moon",UDim2.new(1,-20,0,28),UDim2.fromOffset(10,43),13,Theme.Colors.Secondary)
	self.status.TextWrapped=true
	self.storage=Glass.panel(root,"VacuumStorage",size,position)
	self.toolValue=Glass.text(self.storage,"EquippedVacuum","No vacuum equipped",UDim2.new(1,-32,0,22),UDim2.fromOffset(16,10),16)
	self.storageValue=Glass.text(self.storage,"Storage","DUST STORAGE   — / —",UDim2.new(1,-42,0,18),UDim2.fromOffset(32,36),13,Theme.Colors.Secondary)
	Icons.draw(self.storage,"Dust",17,UDim2.fromOffset(11,35),Theme.Colors.Secondary)
	self.storageBar=Glass.progress(self.storage,"StorageBar",UDim2.fromOffset(16,64),UDim2.new(1,-32,0,7))
	self.sell,self.sellSelect=Glass.button(root,"SellDust","COINS CONNECTING…",UDim2.fromOffset(244,48),position,Theme.Colors.Coins)
	self.sell.TextSize=if Input.TouchEnabled then 12 else 14
	self.sell.TextWrapped=true
	if Input.TouchEnabled then
		-- Use the same Tool activation path as desktop and track the initiating
		-- finger through drag-out, release or cancellation.
		self.clean=Glass.button(root,"HoldToClean","Clean",UDim2.fromOffset(64,48),position)
		self.clean.Selectable=false
		self.clean.InputBegan:Connect(function(input)
			if input.UserInputType~=Enum.UserInputType.Touch or self.cleanTool or self.selected or Input:GetFocusedTextBox() then return end
			local tool=player.Character and player.Character:FindFirstChildOfClass("Tool")
			if not tool or not (tool:GetAttribute("DustfallVacuum") or tool:GetAttribute("DustfallVacuumMK1")) then return end
			self.cleanTool=tool
			self.touchState=input:GetPropertyChangedSignal("UserInputState"):Connect(function()
				if input.UserInputState==Enum.UserInputState.End or input.UserInputState==Enum.UserInputState.Cancel then self:releaseClean() end
			end)
			tool:Activate()
		end)
		table.insert(self.connections,Input.WindowFocusReleased:Connect(function() self:releaseClean() end))
		gui.Destroying:Once(function() self:releaseClean() end)
	end
	self.nav=Glass.panel(root,"Navigation",UDim2.fromOffset(124,282),position)
	local scroll=Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency=1
	scroll.Size=UDim2.new(1,-12,1,-12)
	scroll.Position=UDim2.fromOffset(6,6)
	scroll.CanvasSize=UDim2.fromOffset(0,270)
	scroll.ScrollBarThickness=2
	scroll.BorderSizePixel=0
	scroll.Parent=self.nav
	for index,name in {"Tools","Base","Robots","Planets","Settings"} do
		local button,select=Glass.button(scroll,name,name,UDim2.new(1,-4,0,46),UDim2.fromOffset(0,(index-1)*54))
		button.Text=""
		Icons.draw(button,if name=="Tools" then "Vacuum" else name,25,UDim2.new(0,6,.5,-13))
		Glass.text(button,"Label",if name=="Tools" then "Vacuums" else name,UDim2.new(1,-36,1,0),UDim2.fromOffset(34,0),15)
		self.selectors[name]=select
		button.Activated:Connect(function() self:open(name); self.navExpanded=false; self:resize() end)
	end
	self.navToggle=Glass.button(root,"OpenNavigation","Menu",UDim2.fromOffset(124,46),position)
	self.navToggle.Activated:Connect(function() self.navExpanded=not self.navExpanded; self:resize() end)
	self.shopIcon,self.shopSelect=Glass.button(root,"Shop","",UDim2.fromOffset(48,48),position)
	self.shopIcon.Activated:Connect(function() self:open("Shop");self.navExpanded=false;self:resize() end)
	self.mapIcon=Glass.button(root,"MoonMap","",UDim2.fromOffset(48,48),position)
	self.mapIcon.TextSize=24
	self.mapIcon.Activated:Connect(function() self:open("Map");self.navExpanded=false;self:resize() end)
	Icons.draw(self.shopIcon,"Shop",32,UDim2.fromOffset(8,8))
	Icons.draw(self.mapIcon,"Map",32,UDim2.fromOffset(8,8))
	self.menu=Glass.panel(root,"Menu",UDim2.fromOffset(540,430),position)
	self.menu.ZIndex=20
	self.menu.Visible=false
	self.menuScale=Instance.new("UIScale")
	self.menuScale.Parent=self.menu
	self.titleBand=Instance.new("Frame")
	self.titleBand.Name,self.titleBand.BackgroundColor3="Nameplate",Theme.Colors.Link
	self.titleBand.Position,self.titleBand.Size=UDim2.fromOffset(16,14),UDim2.new(1,-86,0,44)
	self.titleBand.BorderSizePixel,self.titleBand.ZIndex,self.titleBand.Parent=0,3,self.menu
	Instance.new("UICorner",self.titleBand).CornerRadius=UDim.new(1,0)
	self.menuTitle=Glass.text(self.titleBand,"Title","Equipment",UDim2.new(1,-60,1,0),UDim2.fromOffset(49,0),22,Theme.Colors.Paper)
	local close=Glass.button(self.menu,"Close","×",UDim2.fromOffset(44,44),UDim2.new(1,-58,0,14))
	self.closeButton=close
	close.Activated:Connect(function() self:close() end)
	table.insert(self.connections,Input.InputBegan:Connect(function(input)
		-- The other panels already bind their own back actions.
		if not Input:GetFocusedTextBox() and (self.selected=="Settings" or self.selected=="Base" or self.selected=="Planets")
			and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then self:close() end
	end))
	self.body=Instance.new("ScrollingFrame")
	self.body.Name="MenuBody"
	self.body.Size,self.body.Position=UDim2.new(1,-40,1,-86),UDim2.fromOffset(20,72)
	self.body.BackgroundTransparency=1
	self.body.BorderSizePixel=0
	self.body.ScrollBarThickness=6
	self.body.ScrollBarImageColor3=Theme.Colors.Link
	self.body.ScrollingDirection=Enum.ScrollingDirection.Y
	self.body.CanvasSize=UDim2.new()
	self.body.AutomaticCanvasSize=Enum.AutomaticSize.Y
	self.body.Parent=self.menu
	self.storageFeedback=StorageFeedback.new(self)
	require(script.Parent.WorkshopPrompts).start(gui)
	AudioSettings.start()
	self.shop=EquipmentShop.new(self)
	self.monetization=MonetizationShop.new(self)
	self.missions=MissionUI.new(self)
	self.progression=ProgressionUI.new(self)
	self.robots=RobotUI.new(self)
	self.map=MoonMap.new(self)
	self.map:refresh()
	for _,name in {"Coins","CoinsReady","SellingDust","EquipmentChanging","Dust","DustCapacity","ZoneCleaningPercent","AvatarStartupStatus","PlayerLevel"} do
		table.insert(self.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	table.insert(self.connections,Preferences.Changed:Connect(function(key,value)
		if key=="UIScale" then self:resize() end
		if key=="EffectsQuality" then Theme.setEffectsQuality(value)
		elseif key=="ReducedMotion" or key=="Opaque" or key=="SimpleEffects" then Theme.setOverride(key,value) end
		for _,refresh in self.settingRefreshers or {} do refresh() end
		if self.progression then self.progression:refresh() end
	end))
	for _,definition in require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig).Buildings do
		table.insert(self.connections,player:GetAttributeChangedSignal(definition.SaveKey):Connect(function() self:refresh() end))
	end
	local function refreshSettings()
		if self.selected=="Settings" then
			for _,refresh in self.settingRefreshers do refresh() end
		end
	end
	for _,attribute in {"SaveStatus","LastSavedAt","CoinsReady","ProfileSessionLost","SettingsPending"} do
		table.insert(self.connections,player:GetAttributeChangedSignal(attribute):Connect(refreshSettings))
	end
	table.insert(self.connections,Preferences.Synced:Connect(refreshSettings))
	Preferences.start()
	local characterConnections={}
	local function characterAdded(character)
		for _,connection in characterConnections do connection:Disconnect() end
		characterConnections={character.ChildAdded:Connect(function() self:refresh() end),character.ChildRemoved:Connect(function() self:refresh() end)}
		self:refresh()
	end
	table.insert(self.connections,player.CharacterAdded:Connect(characterAdded))
	if player.Character then characterAdded(player.Character) end
	table.insert(self.connections,safeArea:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() self:resize() end))
	gui.Destroying:Once(function()
		for _,connection in self.connections do connection:Disconnect() end
		for _,connection in characterConnections do connection:Disconnect() end
	end)
	self:resize()
	self:refresh()
	SellButton.start(self)
	return self
end

return HUD
