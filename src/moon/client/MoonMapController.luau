local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated:WaitForChild("DustfallDust")
local Config=require(Shared.MapConfig)
local Coordinates=require(Shared.SurfaceCoordinates)
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Craters=require(Replicated.DustfallMoon.CraterGenerator)
local Unlocks=require(Replicated.DustfallVacuum.ProgressionUnlocks)
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local Globe=require(script.Parent.GlobeViewController)
local Radar=require(script.Parent.RadarController)
local Waypoint=require(script.Parent.WaypointController)
local Landmarks=require(Shared.MapLandmarks)
local Controller={}
Controller.__index=Controller
local function number(value)
	if typeof(value)~="number" then return "—" end
	return (string.format("%.0f",value):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
function Controller.new(hud)
	local self=setmetatable({hud=hud,waypoint=Waypoint.new(),selected=1,tab="GLOBE",queue={},markers={}},Controller)
	self.radar=Radar.new(hud,self.waypoint)
	local player=Players.LocalPlayer
	for _,name in {"CleanScore","PlayerLevel","CleaningReady"} do
		table.insert(hud.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	table.insert(hud.connections,Input.InputBegan:Connect(function(input,processed)
		if Input:GetFocusedTextBox() then return end
		if hud.selected=="Map" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then hud:close()
		elseif not processed and input.KeyCode==Enum.KeyCode.M then hud:open("Map")
		elseif not processed and input.KeyCode==Enum.KeyCode.H then self:markHome() end
	end))
	hud.gui.Destroying:Once(function() self.dead=true;self:clear();self.radar.panel:Destroy() end)
	task.spawn(function()
		self.remote=Shared:WaitForChild("MapSnapshot")
		local milestone=Shared:WaitForChild("CleaningMilestone")
		if not hud.gui.Parent then return end
		table.insert(hud.connections,milestone.OnClientEvent:Connect(function(region,percent,coins)
			table.insert(self.queue,{region,percent,coins});self:notify()
		end))
		while hud.gui.Parent and not self.dead do
			if player:GetAttribute("CleaningReady") and (hud.selected=="Map" or self.radar.panel.Visible) then
				local ok,summary=pcall(function() return self.remote:InvokeServer(if hud.selected=="Map" then "Map" else "Radar") end)
				if ok and summary then self.snapshot=summary;self:refresh() end
			end
			task.wait(Config.SummaryInterval+.15)
		end
	end)
	local elapsed=0
	table.insert(hud.connections,game:GetService("RunService").Heartbeat:Connect(function(dt)
		elapsed+=dt
		if elapsed<.25 then return end
		elapsed=0;self:tick()
	end))
	return self
end
function Controller:notify()
	if self.showing or self.dead or #self.queue==0 then return end
	self.showing=true
	local award=table.remove(self.queue,1)
	self.hud:notifyBase(string.upper(Regions.Definitions[award[1]].Name).." — "..award[2].."% RESTORED")
	self.hud:notifySale("+"..award[3].." COINS · RESTORATION",true)
	task.delay(4,function() self.showing=false;self:notify() end)
end
function Controller:clear()
	self.radar:unmount()
	if self.globe then self.globe:destroy();self.globe=nil end
	self.body,self.details,self.stats,self.chips,self.regionButtons,self.footer,self.content,self.destinationHost,self.destinationSignature=nil,nil,nil,nil,nil,nil,nil,nil,nil
end
function Controller:guidance()
	local player=Players.LocalPlayer
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local camera=workspace.CurrentCamera
	return if root and camera then self.waypoint:guidance(root.Position,camera.CFrame.LookVector) else nil
end
function Controller:tick()
	self.markers=if self.snapshot then self.snapshot.Landmarks else Landmarks.list(Players.LocalPlayer)
	self:destinationList()
	self.radar:resize()
	self.radar:update(self.markers,self.snapshot and self.snapshot.Hotspots)
	if self.globe then
		local markers={}
		for index,marker in self.markers do
			if index>Config.MarkerLimit-2 then break end
			table.insert(markers,{Id=marker.Id,Name=marker.Name,Position=marker.Position,Rarity=marker.Rarity,Symbol=({Base="B",Site="B",Shop="V",Collector="C",Garage="R",Missions="M",Event="✦"})[marker.Kind]})
		end
		local root=Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		if root then table.insert(markers,{Id="Player",Name="Player",Position=root.Position,Symbol="P"}) end
		if self.waypoint.active then table.insert(markers,{Id="Waypoint",Name=self.waypoint.active.Name,Position=self.waypoint.active.Position,Symbol="◆"}) end
		self.globe:setMarkers(markers)
	end
end
function Controller:destination(marker)
	if marker.Id=="Player" then return end
	if marker.Id~="Waypoint" then
		local found
		for _,current in self.markers do if current.Id==marker.Id then found=current;break end end
		if not found then self.message="Destination no longer available";return end
		marker=found
	end
	self.waypoint:set(marker.Name,marker.Position)
	self.message="WAYPOINT SET · "..marker.Name
	self:refresh();self:tick();self.hud:refresh()
end
function Controller:markHome()
	if #self.markers==0 then self.markers=Landmarks.list(Players.LocalPlayer) end
	for _,marker in self.markers do
		if marker.Mine and (marker.Kind=="Base" or marker.Kind=="Site") then
			self:destination(marker)
			self.message="HOME WAYPOINT SET · WALK TO THE BASE"
			self.hud:notifyBase("HOME WAYPOINT SET · WALK TO THE BASE")
			self:refresh()
			return true
		end
	end
	self.message="HOME WAYPOINT UNAVAILABLE · BASE SITE NOT READY"
	self.hud:notifyBase(self.message)
	self:refresh()
	return false
end
function Controller:destinationList()
 if not self.destinationHost then return end
 local names={}
 for _,marker in self.markers do table.insert(names,marker.Id) end
 local signature=table.concat(names,"|")
 if signature==self.destinationSignature then return end
 self.destinationSignature=signature
 for _,child in self.destinationHost:GetChildren() do child:Destroy() end
 local layout=Instance.new("UIListLayout");layout.Padding=UDim.new(0,8);layout.SortOrder=Enum.SortOrder.LayoutOrder;layout.Parent=self.destinationHost
 for index,marker in self.markers do
  local button=Glass.button(self.destinationHost,"Destination"..marker.Id,"GO TO · "..marker.Name,UDim2.new(1,0,0,44),UDim2.new())
  button.TextSize,button.TextWrapped,button.LayoutOrder=12,true,index
  button.Activated:Connect(function() self:destination(marker) end)
 end
end
function Controller:render(parent)
	self.body=parent
	local tabs=Instance.new("Frame");tabs.BackgroundTransparency,tabs.Size=1,UDim2.new(1,-12,0,44);tabs.Parent=parent
	for index,name in {"GLOBE","STATISTICS","RADAR"} do
		local button=Glass.button(tabs,name,name,UDim2.new(1/3,-5,0,40),UDim2.new((index-1)/3,0,0,0))
		button.TextSize=11
		button.Activated:Connect(function() self.tab=name;self:contents() end)
	end
	self.content=Instance.new("Frame")
	self.content.BackgroundTransparency,self.content.Size,self.content.AutomaticSize=1,UDim2.new(1,-12,0,0),Enum.AutomaticSize.Y
	self.content.LayoutOrder,self.content.Parent=1,parent
	self:contents()
end
function Controller:row(height)
	local frame=Instance.new("Frame")
	frame.BackgroundTransparency,frame.Size=1,UDim2.new(1,0,0,height)
	frame.LayoutOrder=#self.content:GetChildren()
	frame.Parent=self.content
	return frame
end
function Controller:contents()
	if self.globe then self.globe:destroy();self.globe=nil end
	self.radar:unmount()
	for _,child in self.content:GetChildren() do child:Destroy() end
	self.details,self.stats,self.chips,self.regionButtons,self.destinationHost,self.destinationSignature=nil,nil,nil,nil,nil,nil
	local layout=Instance.new("UIListLayout");layout.Padding=UDim.new(0,8);layout.SortOrder=Enum.SortOrder.LayoutOrder;layout.Parent=self.content
	if self.tab=="GLOBE" then
		local frame=self:row(246)
		self.globe=Globe.new(frame,function(region,direction)
			self.selected,self.picked=region,direction;self:refresh()
		end,function(marker) self:destination(marker) end)
		for index,item in {{"−",3},{"+",-3}} do
			local button=Glass.button(frame,"Zoom"..index,item[1],UDim2.fromOffset(40,40),UDim2.new(1,-48,0,(index-1)*46+8))
			button.ZIndex=6
			button.Activated:Connect(function() if self.globe then self.globe:zoom(item[2]) end end)
		end
		Glass.text(self:row(30),"MapHelp","DRAG TO ROTATE · WHEEL / ± TO ZOOM",UDim2.new(1,0,1,0),UDim2.new(),10,Theme.Colors.Secondary)
		self.regionButtons={}
		for region,item in Regions.Definitions do
			local button=Glass.button(self:row(46),"SelectRegion"..region,item.Name,UDim2.fromScale(1,1),UDim2.new())
			button.TextSize,button.TextWrapped=12,true
			button.Activated:Connect(function() self.selected,self.picked=region,nil;self:refresh() end)
			self.regionButtons[region]=button
		end
		self.details=Glass.text(self:row(170),"RegionInformation","",UDim2.fromScale(1,1),UDim2.new(),12,Theme.Colors.Secondary)
		self.details.TextWrapped=true
		self.details.TextTruncate=Enum.TextTruncate.None
		local chips=self:row(48);self.chips={}
		for index,milestone in Config.Milestones do
			local chip,select=Glass.button(chips,"Milestone"..index,"",UDim2.new(.25,-4,1,0),UDim2.new((index-1)*.25,0,0,0))
			chip.TextSize,chip.TextWrapped,chip.Active=9,true,false
			self.chips[index]={button=chip,select=select}
		end
		local select=Glass.button(self:row(44),"SetWaypoint","SET WAYPOINT TO SELECTION",UDim2.fromScale(1,1),UDim2.new(),Theme.Colors.Cyan)
		select.TextSize=12
		select.Activated:Connect(function()
			local direction=self.picked or Regions.Definitions[self.selected].Direction
			self.waypoint:direction(if self.picked then "Custom map location" else Regions.Definitions[self.selected].Name,direction)
			self.message="WAYPOINT SET";self:refresh();self:tick();self.hud:refresh()
		end)
		local home=Glass.button(self:row(42),"MarkHome","⌂  MARK BASE AS WAYPOINT  ·  H",UDim2.fromScale(1,1),UDim2.new())
		home.TextSize=12
		home.Activated:Connect(function() self:markHome() end)
		self.destinationHost=self:row(0)
		self.destinationHost.AutomaticSize=Enum.AutomaticSize.Y
		self.destinationSignature=nil
		self:destinationList()
	elseif self.tab=="RADAR" then
		self.radar:inline(self:row(170))
		Glass.text(self:row(90),"RadarLegend","CAMERA-RELATIVE · 180 STUD RANGE\nCYAN: STATIONS · GREY: DUST SECTORS\nGOLD: WAYPOINT (EDGE FOR DISTANT TARGETS)",UDim2.fromScale(1,1),UDim2.new(),11,Theme.Colors.Secondary)
		local toggle=Glass.button(self:row(44),"ToggleRadar","TOGGLE DESKTOP RADAR",UDim2.fromScale(1,1),UDim2.new())
		toggle.TextSize=12
		toggle.Activated:Connect(function() self.radar.expanded=not self.radar.expanded;self.message="Radar preference updated";self:refresh() end)
	else
		self.stats=Glass.text(self:row(620),"RestorationStatistics","",UDim2.fromScale(1,1),UDim2.new(),12,Theme.Colors.Secondary)
		self.stats.TextWrapped=true
		self.stats.TextTruncate=Enum.TextTruncate.None
	end
	local clear=Glass.button(self:row(44),"ClearWaypoint","CLEAR WAYPOINT",UDim2.fromScale(1,1),UDim2.new())
	clear.TextSize=12
	clear.Activated:Connect(function() self.waypoint:clear();self.message="WAYPOINT CLEARED";self:refresh();self:tick();self.hud:refresh() end)
	self.footer=Glass.text(self:row(58),"MapStatus","",UDim2.fromScale(1,1),UDim2.new(),11,Theme.Colors.Secondary)
	self.footer.TextWrapped=true
	self:refresh();self:tick()
end
function Controller:refresh()
	local player=Players.LocalPlayer
	if self.hud.cleanScoreValue then self.hud.cleanScoreValue.Text=number(player:GetAttribute("CleanScore")) end
	local snapshot=self.snapshot
	if self.footer then self.footer.Text=self:guidance() or self.message or "Shared surface percentages · personal restoration milestones" end
	if self.globe then self.globe:colors(snapshot,player:GetAttribute("PlayerLevel") or 1) end
	if self.regionButtons then for region,button in self.regionButtons do
		local percentage=if snapshot then string.format("%.1f%%",snapshot.Regions[region]/snapshot.Totals[region]*100) else "—"
		button.Text=Regions.Definitions[region].Name.." · "..percentage.." · LEVEL "..Unlocks.Regions[region]..(if (player:GetAttribute("PlayerLevel") or 1)<Unlocks.Regions[region] then " LOCKED" else " UNLOCKED")
	end end
	if not snapshot then
		if self.details then self.details.Text="Awaiting authoritative restoration data…" end
		if self.stats then self.stats.Text="Restoration data is loading. Saved progress will not be replaced with zero." end
		return
	end
	local region=self.selected
	if self.details then
		local nearby={}
		for _,marker in self.markers do if Regions.sample(Coordinates.direction(marker.Position))==region then table.insert(nearby,marker.Name) end end
		local major=0
		for _,crater in Craters.List do if crater.Angle>=.085 and Regions.sample(crater.Direction)==region then major+=1 end end
		if major>0 then table.insert(nearby,major.." major impact craters") end
		self.details.Text=string.format("%s · LEVEL %d · %s\nSHARED SURFACE %.2f%%\nYOUR RESTORATION %.2f%%\n%s\nLANDMARKS: %s",Regions.Definitions[region].Name,Unlocks.Regions[region],if (player:GetAttribute("PlayerLevel") or 1)>=Unlocks.Regions[region] then "UNLOCKED" else "CLEANING LOCKED",snapshot.Regions[region]/snapshot.Totals[region]*100,snapshot.Personal[region]/snapshot.Totals[region]*100,Config.Descriptions[region],if #nearby>0 then table.concat(nearby,", ") else "No built stations in this region")
		for index,milestone in Config.Milestones do
			local paid=snapshot.Paid[region.."_"..milestone.Percent]
			local status=if paid then "COMPLETE" elseif index==1 or snapshot.Paid[region.."_"..Config.Milestones[index-1].Percent] then "IN PROGRESS" else "LOCKED"
			local chip=self.chips[index]
			chip.button.Text=milestone.Percent.."%\n"..status
			chip.select(paid==true)
		end
	end
	if self.stats then
		local rows={"LEVEL "..tostring(player:GetAttribute("PlayerLevel") or "—"),"CLEAN SCORE · "..number(snapshot.Manual+snapshot.Automated),"MANUAL · "..number(snapshot.Manual),"AUTOMATED · "..number(snapshot.Automated),string.format("SHARED MOON CLEANLINESS · %.3f%%",snapshot.World/snapshot.Original*100),""}
		local restored,achievements=0,0
		for index,item in Regions.Definitions do
			if snapshot.Personal[index]>=snapshot.Totals[index] then restored+=1 end
			table.insert(rows,string.format("%s\nSurface %.2f%% · Yours %.2f%%",item.Name,snapshot.Regions[index]/snapshot.Totals[index]*100,snapshot.Personal[index]/snapshot.Totals[index]*100))
		end
		for _ in snapshot.Paid do achievements+=1 end
		table.insert(rows,"REGIONS PERSONALLY RESTORED · "..restored.." / 5")
		table.insert(rows,"MILESTONES COMPLETE · "..achievements.." / 20")
		table.insert(rows,"WAYPOINT · "..(self.waypoint.active and self.waypoint.active.Name or "None"))
		if snapshot.Historical>0 then table.insert(rows,"HISTORICAL SCORE · "..number(snapshot.Historical).." (old cell locations unavailable)") end
		table.insert(rows,"Surface includes shared cleaning. Your restoration includes owned construction clearances (no Clean Score), so protected floors cannot block 100% completion. Community imports grant no free rewards.")
		self.stats.Text=table.concat(rows,"\n\n")
	end
end
return Controller
