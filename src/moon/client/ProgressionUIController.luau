local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Levels=require(Shared.LevelConfig)
local Unlocks=require(Shared.ProgressionUnlocks)
local Preferences=require(script.Parent.ClientPreferences)
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local Controller={}
Controller.__index=Controller

function Controller.new(hud)
	local self=setmetatable({hud=hud,queue={},noticeVersion=0},Controller)
	local player=Players.LocalPlayer
	self.button=Glass.button(hud.location,"LevelDetails","LEVEL —",UDim2.new(1,-24,0,23),UDim2.fromOffset(12,64),Theme.Colors.Cyan)
	self.button.TextSize=11
	self.button.TextScaled=true
	local limits=Instance.new("UITextSizeConstraint")
	limits.MinTextSize,limits.MaxTextSize,limits.Parent=9,11,self.button
	self.button.Activated:Connect(function() hud:open("Progression") end)
	self.bar=Glass.progress(hud.location,"XPBar",UDim2.fromOffset(16,94),UDim2.new(1,-32,0,5))
	self.nextLabel=Glass.text(hud.location,"NextUnlock","",UDim2.new(1,-24,0,13),UDim2.fromOffset(12,102),9,Theme.Colors.White)
	self.nextLabel.TextTruncate=Enum.TextTruncate.AtEnd
	for _,name in {"TotalXP","ProgressionReady","PlayerLevel"} do
		table.insert(hud.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	for _,item in require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig).Buildings do
		table.insert(hud.connections,player:GetAttributeChangedSignal(item.SaveKey):Connect(function() self:refresh() end))
	end
	for _,item in require(Shared.EquipmentDefinitions).Ordered do
		table.insert(hud.connections,player:GetAttributeChangedSignal("VacuumOwned_"..item.Id):Connect(function() self:refresh() end))
	end
	table.insert(hud.connections,game:GetService("UserInputService").InputBegan:Connect(function(input)
		if hud.selected=="Progression" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then hud:close() end
	end))
	hud.gui.Destroying:Once(function() self.destroyed=true;self.noticeVersion+=1 end)
	task.spawn(function()
		local remote=Shared:WaitForChild("ProgressionNotice")
		if not hud.gui.Parent then return end
		table.insert(hud.connections,remote.OnClientEvent:Connect(function(message,priority) hud:notifyBase(message,priority) end))
	end)
	self:refresh()
	return self
end
function Controller:showNext()
	if self.showing or self.destroyed or #self.queue==0 then return end
	self.showing=true
	local message=table.remove(self.queue,1)
	self.hud:notifyBase(message)
	task.delay(4,function() self.showing=false;self:showNext() end)
end
function Controller:refresh()
	local player=Players.LocalPlayer
	local total=player:GetAttribute("TotalXP")
	local ready=player:GetAttribute("ProgressionReady")==true and Levels.valid(total)
	if not ready then
		self.button.Text="LEVEL · CONNECTING…"
		self.bar(nil,false)
		self.nextLabel.Visible=Preferences.get("NextUnlockVisible")==true
		self.nextLabel.Text="NEXT UNLOCK · PROFILE CONNECTING…"
		self.lastLevel=nil
		return
	end
	local view=Levels.view(total)
	self.button.Text=if view.maximum then "LEVEL "..view.level.." · MAX LEVEL" else string.format("LEVEL %d · %d / %d XP",view.level,view.current,view.required)
	self.bar(if view.maximum then 1 else view.current/view.required,false)
	self:refreshNext(total,view.level)
	if self.lastLevel and view.level>self.lastLevel then
		if self.hud.audio then self.hud.audio.play("Level_Up") end
		table.insert(self.queue,"LEVEL UP · LEVEL "..view.level)
		for level=self.lastLevel+1,view.level do
			for _,message in Unlocks.milestones(level) do table.insert(self.queue,message) end
		end
		local border=self.button.ReflectiveBorder
		border.Color=Theme.Colors.Cyan
		Glass.animate(border,{Color=Theme.Colors.White},.7)
		self:showNext()
	end
	self.lastLevel=view.level
	if self.detail then self.detail.Text=self:details(total) end
end
function Controller:refreshNext(total,level)
	if not self.nextLabel then return end
	self.nextLabel.Visible=Preferences.get("NextUnlockVisible")==true
	if not self.nextLabel.Visible then return end
	local candidates={}
	local function add(required,title)
		if required>level then table.insert(candidates,{level=required,title=title}) end
	end
	for index,required in Unlocks.Regions do if required>level then add(required,Unlocks.RegionNames[index]) end end
	for _,item in require(Shared.EquipmentDefinitions).Ordered do
		if item.Id~="MK1" and Players.LocalPlayer:GetAttribute("VacuumOwned_"..item.Id)~=true then add(item.MinLevel,item.Name) end
	end
	local base=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
	for _,item in base.Buildings do
		local prerequisitesMet=true
		for _,key in item.Prerequisites do if Players.LocalPlayer:GetAttribute(key)~=true then prerequisitesMet=false;break end end
		if prerequisitesMet and Players.LocalPlayer:GetAttribute(item.SaveKey)~=true then add(item.MinLevel,item.Name) end
	end
	table.sort(candidates,function(a,b) if a.level==b.level then return a.title<b.title end return a.level<b.level end)
	local nextItem=candidates[1]
	if not nextItem then self.nextLabel.Text=if level>=Levels.MaxLevel then "ALL LEVEL UNLOCKS REACHED" else "NO UPCOMING UNLOCK";return end
	local remaining=math.max(0,Levels.threshold(nextItem.level)-total)
	self.nextLabel.Text=string.format("LV %d · %s · %d XP TO GO",nextItem.level,nextItem.title,remaining)
end
function Controller:details(total)
	local view=Levels.view(total)
	local lines={string.format("LEVEL %d%s",view.level,if view.maximum then " · MAX LEVEL" else ""),
		string.format("%d TOTAL XP",total),
		if view.maximum then "MAX LEVEL" else string.format("%d / %d XP · NEXT LEVEL",view.current,view.required),
		string.format("CLEANING STRENGTH · +%d%%",math.floor((view.strength-1)*100+.5)),""}
	local function upcoming(title,rows)
		for _,row in rows do if row[1]>view.level then table.insert(lines,title.." · "..row[2].." · LEVEL "..row[1]);return end end
		table.insert(lines,title.." · ALL LEVEL REQUIREMENTS MET")
	end
	local regions={}
	for index,level in Unlocks.Regions do table.insert(regions,{level,Unlocks.RegionNames[index]}) end
	upcoming("NEXT REGION",regions)
	local vacuums={}
	for _,item in require(Shared.EquipmentDefinitions).Ordered do table.insert(vacuums,{item.MinLevel,item.Name}) end
	upcoming("NEXT VACUUM PURCHASE",vacuums)
	local tiers={}
	for _,tier in Unlocks.MissionTiers do table.insert(tiers,{tier[1],tier[2]..(if tier[1]>5 then " (FUTURE CONTENT)" else "")}) end
	upcoming("NEXT MISSION TIER",tiers)
	local buildings={}
	for _,item in require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig).Buildings do
		table.insert(buildings,{item.MinLevel,item.Name})
	end
	table.sort(buildings,function(a,b) return a[1]<b[1] end)
	upcoming("NEXT BASE ELIGIBILITY",buildings)
	table.insert(lines,"\n1 COLLECTED DUST = 1 XP. Selling and Robux purchases grant no XP. Level eligibility does not grant free equipment.")
	return table.concat(lines,"\n\n")
end
function Controller:clear() self.detail=nil end
function Controller:render(parent)
	self.detail=Glass.text(parent,"ProgressionDetails","PROFILE CONNECTING…",UDim2.new(1,-12,0,0),UDim2.new(),13,Theme.Colors.Secondary)
	self.detail.TextWrapped=true
	self.detail.TextTruncate=Enum.TextTruncate.None
	self.detail.AutomaticSize=Enum.AutomaticSize.Y
	self:refresh()
end
return Controller
