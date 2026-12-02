local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Config=require(Shared.MapConfig)
local Coordinates=require(Shared.SurfaceCoordinates)
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local Radar={}
Radar.__index=Radar
function Radar.new(hud,waypoint)
	local self=setmetatable({hud=hud,waypoint=waypoint,dots={},expanded=not Input.TouchEnabled},Radar)
	self.panel=Glass.panel(hud.root,"LunarRadar",UDim2.fromOffset(150,150),UDim2.new())
	self.panel.Visible=false
	for _,child in self.panel:GetDescendants() do if child:IsA("UICorner") then child.CornerRadius=UDim.new(1,0) end end
	for _,size in {120,80,40} do
		local ring=Instance.new("Frame")
		ring.Size,ring.Position,ring.BackgroundTransparency=UDim2.fromOffset(size,size),UDim2.fromOffset(75-size/2,75-size/2),1
		ring.Parent=self.panel
		local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(1,0);corner.Parent=ring
		local stroke=Instance.new("UIStroke");stroke.Color,stroke.Transparency,stroke.Thickness,stroke.Parent=Theme.Colors.Cyan,.75,1,ring
	end
	local center=Glass.text(self.panel,"Player","▲",UDim2.fromOffset(18,18),UDim2.fromOffset(66,66),14,Theme.Colors.White)
	center.TextXAlignment=Enum.TextXAlignment.Center
	local title=Glass.text(self.panel,"RadarTitle","LUNAR RADAR",UDim2.fromOffset(112,15),UDim2.fromOffset(19,9),9,Theme.Colors.Secondary)
	title.TextXAlignment=Enum.TextXAlignment.Center
	self.distance=Glass.text(self.panel,"RadarDistance","180 STUD RANGE",UDim2.fromOffset(130,17),UDim2.fromOffset(10,126),9,Theme.Colors.Secondary)
	self.distance.TextXAlignment=Enum.TextXAlignment.Center
	local collapse=Glass.button(self.panel,"CollapseRadar","−",UDim2.fromOffset(26,26),UDim2.fromOffset(118,60))
	collapse.Activated:Connect(function() self.expanded=false;if self.inlineParent then self.panel.Visible=false else self:resize() end end)
	return self
end
function Radar:inline(parent)
	self.inlineParent=parent
	self.panel.Parent=parent
	self.panel.Position=UDim2.new(.5,-75,0,8)
	self.panel.Visible=true
end
function Radar:unmount()
	self.inlineParent=nil
	self.panel.Parent=self.hud.root
	self:resize()
end
function Radar:resize()
	if self.inlineParent then return end
	local rect=self.hud.layout and self.hud.layout.radar
	self.panel.Visible=self.expanded and rect~=nil and self.hud.selected~="Map"
	if rect then self.panel.Position=UDim2.fromOffset(rect[1],rect[2]) end
end
function Radar:update(markers,hotspots)
	local player=Players.LocalPlayer
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local camera=workspace.CurrentCamera
	if not root or not camera or not self.panel.Visible then return end
	local candidates={}
	for _,marker in markers do table.insert(candidates,marker) end
	for _,hotspot in hotspots or {} do table.insert(candidates,{Id="Dust"..hotspot.Id,Name="Dust sector",Kind="Dust",Position=hotspot.Position}) end
	if self.waypoint.active then table.insert(candidates,{Id="Waypoint",Name=self.waypoint.active.Name,Kind="Waypoint",Position=self.waypoint.active.Position}) end
	local shown={}
	for _,marker in candidates do
		local bearing=Coordinates.bearing(root.Position,marker.Position,camera.CFrame.LookVector)
		local waypoint=marker.Kind=="Waypoint"
		if bearing.distance<=Config.RadarRange or waypoint and not bearing.ambiguous then
			local dot=self.dots[marker.Id]
			if not dot then
				dot=Instance.new("TextLabel")
				dot.Name,dot.Size,dot.BackgroundTransparency=marker.Id,UDim2.fromOffset(12,12),1
				dot.TextSize,dot.ZIndex=12,4
				dot.Parent=self.panel
				self.dots[marker.Id]=dot
			end
			shown[marker.Id]=true
			local radius=math.min(1,bearing.distance/Config.RadarRange)*54
			dot.Position=UDim2.fromOffset(69+bearing.x*radius,69+bearing.y*radius)
				dot.Text=if waypoint then "◆" elseif marker.Kind=="Dust" then "·" elseif marker.Kind=="Event" then "✦" else "•"
				dot.TextColor3=if waypoint then Theme.Colors.Coins elseif marker.Kind=="Dust" then Theme.Colors.Secondary elseif marker.Kind=="Event" then ({Common=Color3.fromRGB(96,195,177),Uncommon=Color3.fromRGB(91,162,230),Rare=Color3.fromRGB(184,116,230),Legendary=Theme.Colors.Coins})[marker.Rarity] or Theme.Colors.Cyan else Theme.Colors.Cyan
		end
	end
	for id,dot in self.dots do if not shown[id] then dot:Destroy();self.dots[id]=nil end end
	if self.waypoint.active then
		local bearing=Coordinates.bearing(root.Position,self.waypoint.active.Position,camera.CFrame.LookVector)
		self.distance.Text=if bearing.ambiguous then "OPPOSITE HEMISPHERE" else string.format("WAYPOINT · %d STUDS",bearing.distance)
	else self.distance.Text="180 STUD RANGE" end
end
return Radar
