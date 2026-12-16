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
local panel=Instance.new("Frame");panel.Name="GlassPanel";panel.AnchorPoint=Vector2.new(.5,.5);panel.Position=UDim2.fromScale(.5,.52);panel.Size=UDim2.fromOffset(520,390);panel.BackgroundColor3=Color3.fromRGB(24,38,53);panel.BackgroundTransparency=.08;panel.Parent=gui
Instance.new("UICorner",panel).CornerRadius=UDim.new(0,18)
local stroke=Instance.new("UIStroke",panel);stroke.Color=Color3.fromRGB(93,212,208);stroke.Transparency=.42;stroke.Thickness=1.4
local scale=Instance.new("UIScale",panel)
local function fit()
	local size=gui.AbsoluteSize
	if size.X>0 and size.Y>0 then
		scale.Scale=math.min(1,math.max(.78,size.X/1100),(size.X-16)/520,(size.Y*.96-16)/390)
	end
end
fit()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
local function label(parent,name,text,pos,size,textSize,color)
	local l=Instance.new("TextLabel");l.Name=name;l.Text=text;l.Position=pos;l.Size=size;l.BackgroundTransparency=1;l.TextColor3=color or Color3.fromRGB(239,245,248);l.TextSize=textSize;l.Font=Enum.Font.GothamMedium;l.TextXAlignment=Enum.TextXAlignment.Left;l.TextWrapped=true;l.Parent=parent;return l
end
local header=label(panel,"Header","DUSTFALL / EXPANSION",UDim2.fromOffset(22,12),UDim2.new(1,-80,0,30),18,Color3.fromRGB(93,212,208));header.Font=Enum.Font.GothamBold
local subtitle=label(panel,"Subtitle","",UDim2.fromOffset(22,43),UDim2.new(1,-42,0,25),13,Color3.fromRGB(179,199,210))
local buttonWhite=Color3.fromRGB(255,255,255)
local buttonFill=Color3.fromRGB(36,57,76)
local close=Instance.new("TextButton");close.Name="Close";close.Text="×";close.Font=Enum.Font.GothamBold;close.TextSize=24;close.TextColor3=buttonWhite;close.TextTransparency=0;close.BackgroundColor3=buttonFill;close.Position=UDim2.new(1,-52,0,14);close.Size=UDim2.fromOffset(34,34);close.Parent=panel;Instance.new("UICorner",close).CornerRadius=UDim.new(1,0)
local content=Instance.new("ScrollingFrame");content.Name="Content";content.Position=UDim2.fromOffset(22,78);content.Size=UDim2.new(1,-44,1,-135);content.CanvasSize=UDim2.new();content.AutomaticCanvasSize=Enum.AutomaticSize.Y;content.ScrollBarThickness=4;content.BackgroundTransparency=1;content.BorderSizePixel=0;content.Parent=panel
local layout=Instance.new("UIListLayout",content);layout.Padding=UDim.new(0,9);layout.SortOrder=Enum.SortOrder.LayoutOrder
local status=label(panel,"Status","",UDim2.new(0,22,1,-49),UDim2.new(1,-44,0,32),13,Color3.fromRGB(246,184,93))
local currentKind
local function button(parent,text,order,callback)
	local b=Instance.new("TextButton");b.LayoutOrder=order;b.Size=UDim2.new(1,-4,0,42);b.BackgroundColor3=buttonFill;b.BackgroundTransparency=.12;b.Text=text;b.TextColor3=buttonWhite;b.TextTransparency=0;b.TextSize=14;b.Font=Enum.Font.GothamSemibold;b.Parent=parent;Instance.new("UICorner",b).CornerRadius=UDim.new(0,10)
	local s=Instance.new("UIStroke",b);s.Color=Color3.fromRGB(93,212,208);s.Transparency=.72
	b.Activated:Connect(callback);return b
end
local function clear() for _,child in content:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end end
local function row(text,order,color)
	local l=label(content,"Record",text,UDim2.new(),UDim2.new(1,-8,0,54),14,color);l.LayoutOrder=order;l.BackgroundColor3=Color3.fromRGB(42,59,75);l.BackgroundTransparency=.25
	local c=Instance.new("UICorner",l);c.CornerRadius=UDim.new(0,10)
	local p=Instance.new("UIPadding",l);p.PaddingLeft=UDim.new(0,12);p.PaddingRight=UDim.new(0,9);return l
end
local function showArchive()
	clear();subtitle.Text="SAVED DISCOVERIES · VERIFIED EVENT RECORDS"
	local ok,data,reason=pcall(function() return stateRemote:InvokeServer("Research") end)
	if not ok or not data then status.Text="Archive unavailable · "..tostring(reason or data);return end
	local found=0
	for i,item in data.records do
		if item.found then found+=1 end
		row((item.found and "● FOUND" or "○ NOT DISCOVERED").."   ·   "..string.upper(item.name).."\n"..item.region.."  /  "..string.upper(item.rarity),i,item.found and Color3.fromRGB(93,212,208) or Color3.fromRGB(179,199,210))
	end
	row("RESEARCH DATA UNLOCKS\n"..(next(data.unlocks) and table.concat((function() local a={} for id,yes in data.unlocks do if yes then table.insert(a,id) end end table.sort(a);return a end)(),"  ·  ") or "None recorded yet"),#data.records+1,Color3.fromRGB(246,184,93))
	status.Text=string.format("%d genuine discoveries recorded",found)
end
local function showContracts()
	clear();subtitle.Text="BONUS PAYOUTS FOR COMMITTED DUST SALES"
	local ok,data,reason=pcall(function() return stateRemote:InvokeServer("Processing") end)
	if not ok or not data or not data.contract then status.Text="Contracts unavailable · "..tostring(reason or "No contract");return end
	local c=data.contract
	row(c.Name.."\nSELL "..c.Required.." DUST  ·  BONUS "..c.Reward.." COINS",1,Color3.fromRGB(93,212,208))
	local pct=math.clamp(data.progress/c.Required,0,1)
	row((data.active and "ACTIVE CONTRACT" or "NEXT CONTRACT").."\n"..data.progress.." / "..c.Required.." DUST  ·  "..math.floor(pct*100).."%",2,Color3.fromRGB(179,199,210))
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
		b.Active=data.cooldownSeconds<=0;b.AutoButtonColor=b.Active
	else row("Keep selling at the Dust Collector. Only confirmed sales after acceptance count.",3,Color3.fromRGB(246,184,93)) end
	status.Text=(data.completed or 0).." contracts completed"
end
local function open(kind)
	currentKind=kind;gui.Enabled=true;clear();status.Text=""
	header.Text=if kind=="Research" then "DUSTFALL / DISCOVERY ARCHIVE" else "DUSTFALL / PROCESSING CONTRACTS"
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
	if not processed and input.KeyCode==Enum.KeyCode.Escape and gui.Enabled then gui.Enabled=false;currentKind=nil end
end)
local lastProcessing=player:GetAttribute("ProcessingContractProgress")
player:GetAttributeChangedSignal("ProcessingContractProgress"):Connect(function()
	local progress=player:GetAttribute("ProcessingContractProgress") or 0
	if lastProcessing~=nil and progress>lastProcessing then play("Processing_Machinery") end
	lastProcessing=progress
	if gui.Enabled and currentKind=="Processing" then showContracts() end
end)
