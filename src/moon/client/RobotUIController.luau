local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallBase")
local Definitions=require(Shared.RobotDefinitions)
local Config=Definitions.R1
local Visuals=require(Shared.RobotVisualFactory)
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local Controller={}
Controller.__index=Controller
function Controller.new(hud)
	local self=setmetatable({hud=hud},Controller)
	local player=Players.LocalPlayer
	for _,name in {"Coins","CoinsReady","PlayerLevel","GarageBuilt","RobotOwned_R1","RobotCargo","RobotLifetime","RobotDelivered","RobotActivity","RobotBattery","RobotDeployed","RobotBusy"} do
		table.insert(hud.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	table.insert(hud.connections,game:GetService("UserInputService").InputBegan:Connect(function(input)
		if hud.selected=="Robots" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then hud:close() end
	end))
	hud.gui.Destroying:Once(function() self:clear() end)
	task.spawn(function()
		self.request=Shared:WaitForChild("RobotRequest")
		local result=Shared:WaitForChild("RobotResult")
		if not hud.gui.Parent then return end
		table.insert(hud.connections,result.OnClientEvent:Connect(function(status,amount)
			if status=="Open" then
				if hud.selected~="Robots" or not hud.menu.Visible then hud:open("Robots") end
			elseif status=="Delivered" then hud:notifySale(string.format("+%d COINS · ROBOT DELIVERY",amount),true)
			else
				self.message=({Purchased="LUNAR SWEEPER R1 PURCHASED",GarageRequired="BUILD YOUR ROBOT GARAGE FIRST",VisitGarage="VISIT THE TERMINAL INSIDE YOUR GARAGE TO BUY",
					InsufficientCoins="NOT ENOUGH COINS",LevelRequired="REQUIRES LEVEL "..Config.MinLevel,SessionLost="SESSION UNAVAILABLE · PLEASE REJOIN"})[status] or status
			end
			self:refresh()
		end))
		self:refresh()
	end)
	return self
end
function Controller:clear()
	if self.preview then self.preview.model:Destroy();self.preview=nil end
	self.stats,self.status,self.button,self.tank,self.battery=nil,nil,nil,nil,nil
end
function Controller:render(parent)
	local card=Glass.panel(parent,"LunarSweeperR1",UDim2.new(1,-12,0,560),UDim2.new())
	Glass.text(card,"RobotName",Config.Name,UDim2.new(1,-28,0,28),UDim2.fromOffset(14,12),19)
	local viewport=Instance.new("ViewportFrame")
	viewport.Name,viewport.Size,viewport.Position="RobotPreview",UDim2.new(1,-28,0,160),UDim2.fromOffset(14,45)
	viewport.BackgroundTransparency=0
	viewport.BackgroundColor3=Theme.Colors.Well
	Instance.new("UICorner",viewport).CornerRadius=UDim.new(0,22)
	viewport.Ambient,viewport.LightColor=Color3.fromRGB(170,185,205),Color3.fromRGB(255,247,233)
	viewport.LightDirection=Vector3.new(-1,-1,-1)
	viewport.Parent=card
	local world=Instance.new("WorldModel");world.Parent=viewport
	local camera=Instance.new("Camera")
	camera.FieldOfView,camera.CFrame=36,CFrame.lookAt(Vector3.new(7,5,-8),Vector3.new(0,1.3,0),Vector3.yAxis)
	camera.Parent,viewport.CurrentCamera=viewport,camera
	self.preview=Visuals.create(world)
	self.status=Glass.text(card,"RobotStatus","",UDim2.new(1,-28,0,52),UDim2.fromOffset(14,212),13,Theme.Colors.Link)
	self.status.TextWrapped=true
	self.stats=Glass.text(card,"RobotStatistics","",UDim2.new(1,-28,0,95),UDim2.fromOffset(14,270),12,Theme.Colors.Secondary)
	self.stats.TextWrapped=true
	self.tank=Glass.progress(card,"RobotTankBar",UDim2.fromOffset(14,371),UDim2.new(1,-28,0,7))
	self.battery=Glass.progress(card,"RobotBatteryBar",UDim2.fromOffset(14,388),UDim2.new(1,-28,0,7))
	self.button=Glass.button(card,"RobotAction","",UDim2.new(1,-28,0,46),UDim2.fromOffset(14,412),Theme.Colors.Warning)
	self.button.TextSize=14
	self.button.Activated:Connect(function() if self.action and self.button.Active and self.request then self.request:FireServer(self.action) end end)
	local note=Glass.text(card,"RobotRules","Works near its garage. Returns to unload and recharge. Robot dust grants no player XP or manual contract progress.",UDim2.new(1,-28,0,76),UDim2.fromOffset(14,474),12,Theme.Colors.Secondary)
	note.TextWrapped=true
	self:refresh()
end
function Controller:refresh()
	if not self.button then return end
	local player=Players.LocalPlayer
	local owned=player:GetAttribute("RobotOwned_R1")==true
	local deployed=player:GetAttribute("RobotDeployed")==true
	local cargo=player:GetAttribute("RobotCargo") or 0
	local battery=player:GetAttribute("RobotBattery") or Config.Battery
	local state=player:GetAttribute("RobotActivity") or "IDLE"
	self.status.Text=(if owned then "OWNED · "..(if deployed then "DEPLOYED" else "RECALLED / DOCKED").." · "..state else "NOT OWNED · "..Config.Price.." COINS")..(if self.message then "\n"..self.message else "")
	self.stats.Text=string.format("%g DUST / SECOND · %g STUD RADIUS · %g STUDS / SECOND\nTANK %d / %d%s · BATTERY %.0f%%\nLIFETIME CLEANED %d · COINS DELIVERED %d",Config.Rate,Config.Radius,Config.Speed,cargo,Config.Capacity,if cargo>=Config.Capacity then " FULL" else "",battery/Config.Battery*100,player:GetAttribute("RobotLifetime") or 0,player:GetAttribute("RobotDelivered") or 0)
	self.tank(cargo/Config.Capacity,cargo>=Config.Capacity)
	self.battery(battery/Config.Battery,battery<=Config.ReturnReserve)
	Visuals.update(self.preview,CFrame.identity,0,0,cargo/Config.Capacity,state)
	local label,action
	if player:GetAttribute("CoinsReady")~=true then label="PROFILE CONNECTING…"
	elseif player:GetAttribute("RobotBusy") then label="SAVING ROBOT PURCHASE…"
	elseif not player:GetAttribute("GarageBuilt") then label="BUILD ROBOT GARAGE · LEVEL "..Config.MinLevel
	elseif owned then label,action=if deployed then "RECALL" else "DEPLOY",if deployed then "Recall" else "Deploy"
	elseif (player:GetAttribute("PlayerLevel") or 1)<Config.MinLevel then label="REQUIRES LEVEL "..Config.MinLevel
	elseif (player:GetAttribute("Coins") or 0)<Config.Price then label="NOT ENOUGH COINS"
	else label,action="BUY ROBOT — "..Config.Price.." COINS","Buy" end
	self.action=action
	self.button.Text=label
	self.button.Active,self.button.Selectable=action~=nil and self.request~=nil,action~=nil and self.request~=nil
end
return Controller
