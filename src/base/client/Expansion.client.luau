local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local HttpService=game:GetService("HttpService")
local Shared=Replicated:WaitForChild("DustfallBase")
local notice=Shared:WaitForChild("ExpansionNotice")
local request=Shared:WaitForChild("ExpansionRequest")
local stateRemote=Shared:WaitForChild("ExpansionState")
local player=Players.LocalPlayer
local function play(name)
	local moon=player.PlayerScripts:FindFirstChild("MoonRuntime")
	local module=moon and moon:FindFirstChild("AudioFeedback")
	if module then local ok,audio=pcall(require,module);if ok and audio then audio.play(name) end end
end
local gui=Instance.new("ScreenGui");gui.Name="DustfallExpansionTerminal";gui.ResetOnSpawn=false;gui.IgnoreGuiInset=false;gui.Enabled=false;gui.Parent=player:WaitForChild("PlayerGui")
local moon=player:WaitForChild("PlayerScripts"):WaitForChild("MoonRuntime")
local Glass=require(moon:WaitForChild("GlassComponents"))
local Theme=require(moon:WaitForChild("LiquidGlassTheme"))
local colors=Theme.Colors
gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
local panel=Glass.panel(gui,"WorkshopTerminal",UDim2.fromOffset(520,390),UDim2.fromScale(.5,.5))
panel.AnchorPoint=Vector2.new(.5,.5)
local header
local function fit()
	local size=gui.AbsoluteSize
	if size.X>0 and size.Y>0 then
		panel.Size=UDim2.fromOffset(math.min(520,size.X-16),math.min(390,size.Y-16))
		header.TextSize=if size.X<365 then 16 else 21
	end
end
local function label(parent,name,text,pos,size,textSize,color)
	local l=Glass.text(parent,name,text,size,pos,textSize,color)
	l.TextWrapped=true
	l.TextTruncate=Enum.TextTruncate.None
	return l
end
header=label(panel,"Header","Workshop",UDim2.fromOffset(22,12),UDim2.new(1,-92,0,30),22,colors.Ink)
fit()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
local subtitle=label(panel,"Subtitle","",UDim2.fromOffset(22,43),UDim2.new(1,-85,0,32),14,colors.Secondary)
local close=Glass.button(panel,"Close","×",UDim2.fromOffset(44,44),UDim2.new(1,-58,0,14))
local content=Instance.new("ScrollingFrame");content.Name="Content";content.Position=UDim2.fromOffset(22,78);content.Size=UDim2.new(1,-44,1,-135);content.CanvasSize=UDim2.new();content.AutomaticCanvasSize=Enum.AutomaticSize.Y;content.ScrollBarThickness=4;content.BackgroundTransparency=1;content.BorderSizePixel=0;content.Parent=panel
local layout=Instance.new("UIListLayout",content);layout.Padding=UDim.new(0,9);layout.SortOrder=Enum.SortOrder.LayoutOrder
local status=label(panel,"Status","",UDim2.new(0,22,1,-49),UDim2.new(1,-44,0,32),13,colors.Ochre)
local currentKind
local function button(parent,text,order,callback)
	local b=Glass.button(parent,"Action",text,UDim2.new(1,-8,0,46),UDim2.new())
	b.LayoutOrder=order
	b.TextWrapped=true
	b.Activated:Connect(callback);return b
end
local function clear() for _,child in content:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end end
local function row(text,order,color)
	local l=label(content,"Record",text,UDim2.new(),UDim2.new(1,-8,0,72),14,color);l.LayoutOrder=order;l.BackgroundColor3=colors.Paper;l.BackgroundTransparency=0
	local c=Instance.new("UICorner",l);c.CornerRadius=UDim.new(0,10)
	local p=Instance.new("UIPadding",l);p.PaddingLeft=UDim.new(0,12);p.PaddingRight=UDim.new(0,9);return l
end
local function showArchive()
	clear();subtitle.Text="Finds from your lunar expeditions"
	local ok,data,reason=pcall(function() return stateRemote:InvokeServer("Research") end)
	if not ok or not data then status.Text="Archive unavailable · "..tostring(reason or data);return end
	local found=0
	for i,item in data.records do
		if item.found then found+=1 end
		row((item.found and "● FOUND" or "○ NOT DISCOVERED").."   ·   "..string.upper(item.name).."\n"..item.region.."  /  "..string.upper(item.rarity),i,item.found and colors.Link or colors.Secondary)
	end
	row("RESEARCH DATA UNLOCKS\n"..(next(data.unlocks) and table.concat((function() local a={} for id,yes in data.unlocks do if yes then table.insert(a,id) end end table.sort(a);return a end)(),"  ·  ") or "None recorded yet"),#data.records+1,colors.Ochre)
	status.Text=string.format("%d discoveries recorded",found)
end
local function showContracts()
	clear();subtitle.Text="Sell dust to earn a bonus."
	local ok,data,reason=pcall(function() return stateRemote:InvokeServer("Processing") end)
	if not ok or not data or not data.contract then status.Text="Contracts unavailable · "..tostring(reason or "No contract");return end
	local c=data.contract
	row(c.Name.."\nSELL "..c.Required.." DUST  ·  BONUS "..c.Reward.." COINS",1,colors.Link)
	local pct=math.clamp(data.progress/c.Required,0,1)
	row((data.active and "ACTIVE CONTRACT" or "NEXT CONTRACT").."\n"..data.progress.." / "..c.Required.." DUST  ·  "..math.floor(pct*100).."%",2,colors.Secondary)
	if data.readyToClaim then button(content,"CLAIM "..c.Reward.." COINS",3,function()
		local result,why=request:InvokeServer("Processing","Claim",c.Id,HttpService:GenerateGUID(false))
		status.Text=if result then "Contract reward committed" else "Claim failed · "..tostring(why);showContracts()
	end)
	elseif not data.active then
		local b=button(content,if data.cooldownSeconds>0 then "AVAILABLE IN "..data.cooldownSeconds.." SEC" else "ACCEPT CONTRACT",3,function()
			if data.cooldownSeconds>0 then status.Text="Contract rotation cooldown active";return end
			local result,why=request:InvokeServer("Processing","Accept",c.Id,HttpService:GenerateGUID(false))
			status.Text=if result then "Contract accepted · new sales will count" else "Accept failed · "..tostring(why);showContracts()
		end)
		b.Active=data.cooldownSeconds<=0;b.Selectable=b.Active
	else row("Keep selling at the Dust Collector. Only confirmed sales after acceptance count.",3,colors.Ochre) end
	status.Text=(data.completed or 0).." contracts completed"
end
local function open(kind)
	currentKind=kind;gui.Enabled=true;clear();status.Text=""
	header.Text=if kind=="Research" then "Discovery archive" else "Processing contracts"
	if kind=="Research" then showArchive() else showContracts() end
end
close.Activated:Connect(function() gui.Enabled=false;currentKind=nil end)
notice.OnClientEvent:Connect(function(action,kind)
	if action=="Open" and (kind=="Research" or kind=="Processing") then
		play(if kind=="Research" then "Research_Terminal" else "UI_Open")
		open(kind)
	end
end)
game:GetService("UserInputService").InputBegan:Connect(function(input,processed)
	if not processed and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) and gui.Enabled then gui.Enabled=false;currentKind=nil end
end)
local lastProcessing=player:GetAttribute("ProcessingContractProgress")
player:GetAttributeChangedSignal("ProcessingContractProgress"):Connect(function()
	local progress=player:GetAttribute("ProcessingContractProgress") or 0
	if lastProcessing~=nil and progress>lastProcessing then play("Processing_Machinery") end
	lastProcessing=progress
	if gui.Enabled and currentKind=="Processing" then showContracts() end
end)
