local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Definitions=require(Shared.MissionDefinitions)
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local Controller={}
Controller.__index=Controller

function Controller.new(hud)
	local self=setmetatable({hud=hud,cards={},noticeToken=0,celebrated={}},Controller)
	local player=Players.LocalPlayer
	local function changed() self:progressFeedback();self:refresh() end
	for _,name in {"MissionDataReady","MissionCurrent","MissionActive","MissionProgress","MissionBusy","CoinsReady","PlayerLevel"} do
		table.insert(hud.connections,player:GetAttributeChangedSignal(name):Connect(changed))
	end
	for _,item in Definitions.Ordered do
		table.insert(hud.connections,player:GetAttributeChangedSignal("MissionClaimed_"..item.Id):Connect(function() self:refresh() end))
	end
	table.insert(hud.connections,game:GetService("UserInputService").InputBegan:Connect(function(input)
		if hud.selected=="Missions" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB) then hud:close() end
	end))
	hud.gui.Destroying:Once(function() self.destroyed=true;self.noticeToken+=1;self:clear() end)
	task.spawn(function()
		self.request=Shared:WaitForChild("MissionRequest")
		local result=Shared:WaitForChild("MissionResult")
		if not hud.gui.Parent then return end
		table.insert(hud.connections,result.OnClientEvent:Connect(function(status,id,reward)
			if status=="Open" then
				if hud.selected~="Missions" or not hud.menu.Visible then hud:open("Missions") end
				return
			end
			local messages={Accepted="CONTRACT ACCEPTED",Claimed="REWARD CLAIMED",VisitTerminal="RETURN TO YOUR LUNAR CONTRACTS TERMINAL",
				Unavailable="PROFILE UNAVAILABLE · TRY AGAIN",SessionLost="SESSION UNAVAILABLE · PLEASE REJOIN",Pending="SAVING CONTRACT…",
				LevelRequired="LEVEL REQUIREMENT NOT MET",Locked="CLAIM THE PREVIOUS CONTRACT FIRST",Incomplete="OBJECTIVE NOT COMPLETE",AlreadyClaimed="REWARD ALREADY CLAIMED",AlreadyActive="CONTRACT ALREADY ACTIVE"}
			self.message=messages[status] or status
			if status=="Claimed" then hud:notifySale(string.format("+%d COINS · CONTRACT",reward),true) end
			self:refresh()
		end))
		self:progressFeedback()
		self:refresh()
	end)
	return self
end
function Controller:clear() self.cards={};self.status=nil end
function Controller:celebrate(id)
	local card=self.cards[id]
	if card then
		local stroke=Instance.new("UIStroke")
		stroke.Color,stroke.Thickness,stroke.Transparency=Theme.Colors.Cyan,1,.15
		stroke.Parent=card.panel
		Glass.animate(stroke,{Transparency=1},.65)
		task.delay(.7,function() stroke:Destroy() end)
	end
	if Definitions.CompletionSoundId~="" then
		local sound=Instance.new("Sound")
		sound.SoundId,sound.Volume=Definitions.CompletionSoundId,.15
		sound.Parent=game:GetService("SoundService")
		sound:Play()
		game:GetService("Debris"):AddItem(sound,5)
	end
end
function Controller:progressFeedback()
	local player=Players.LocalPlayer
	local id=player:GetAttribute("MissionActive")
	local progress=player:GetAttribute("MissionProgress")
	if not player:GetAttribute("MissionDataReady") or not id or typeof(progress)~="number" then
		self.lastId,self.lastProgress=nil,nil
		self.noticeToken+=1
		self.scheduled=false
		return
	end
	local item=Definitions.ById[id]
	if not item then return end
	if self.lastId==id and self.lastProgress and progress>self.lastProgress then
		if progress>=item.Required and not self.celebrated[id] then
			self.celebrated[id]=true
			self.noticeToken+=1;self.scheduled=false
			self.hud:notifyBase(item.Title.." · OBJECTIVE COMPLETE")
			self:celebrate(id)
		elseif not self.scheduled and progress<item.Required then
			self.scheduled=true
			local token=self.noticeToken
			task.delay(1,function()
				if self.destroyed or token~=self.noticeToken then return end
				self.scheduled=false
				if player:GetAttribute("MissionActive")==id then
					self.hud:notifyBase(string.format("%s · %d / %d DUST",item.Title,player:GetAttribute("MissionProgress") or 0,item.Required))
				end
			end)
		end
	end
	self.lastId,self.lastProgress=id,progress
end
function Controller:render(parent)
	self.status=Glass.text(parent,"ContractStatus",self.message or "Accept a contract before working. Claim rewards here to unlock the next job.",UDim2.new(1,-12,0,50),UDim2.new(),12,Theme.Colors.Secondary)
	self.status.TextWrapped=true
	self.status.LayoutOrder=0
	for _,item in Definitions.Ordered do
		local panel=Glass.panel(parent,item.Id,UDim2.new(1,-12,0,258),UDim2.new())
		panel.LayoutOrder=item.Index
		Glass.text(panel,"Title",item.Title,UDim2.new(1,-28,0,24),UDim2.fromOffset(14,10),18)
		local description=Glass.text(panel,"Description",item.Description,UDim2.new(1,-28,0,48),UDim2.fromOffset(14,38),12,Theme.Colors.Secondary)
		description.TextWrapped=true
		description.TextTruncate=Enum.TextTruncate.None
		Glass.text(panel,"Objective",string.format("%s %d DUST",string.upper(item.Kind),item.Required),UDim2.new(1,-28,0,20),UDim2.fromOffset(14,88),13,Theme.Colors.Cyan)
		local progress=Glass.text(panel,"Progress","",UDim2.new(1,-28,0,20),UDim2.fromOffset(14,115),12,Theme.Colors.Secondary)
		local bar=Glass.progress(panel,"MissionProgressBar",UDim2.fromOffset(14,142),UDim2.new(1,-28,0,7))
		Glass.text(panel,"Reward",string.format("REWARD · %d COINS + %d XP",item.Reward,item.XPReward),UDim2.new(1,-28,0,20),UDim2.fromOffset(14,161),13,Theme.Colors.Coins)
		local button=Glass.button(panel,"ContractAction","",UDim2.new(1,-28,0,44),UDim2.fromOffset(14,200),Theme.Colors.Cyan)
		button.TextSize=12
		local record={panel=panel,button=button,progress=progress,bar=bar,item=item}
		self.cards[item.Id]=record
		button.Activated:Connect(function()
			if record.action and button.Active and self.request then self.request:FireServer(record.action,item.Id) end
		end)
	end
	self:refresh()
end
function Controller:refresh()
	local player=Players.LocalPlayer
	if self.status then self.status.Text=self.message or "Accept a contract before working. Rewards unlock the next job." end
	for id,record in self.cards do
		local claimed=player:GetAttribute("MissionClaimed_"..id)==true
		local current=player:GetAttribute("MissionCurrent")==id
		local active=player:GetAttribute("MissionActive")==id
		local ready=player:GetAttribute("MissionDataReady")==true and player:GetAttribute("CoinsReady")==true
		local busy=player:GetAttribute("MissionBusy")==true
		local progress=if claimed then record.item.Required elseif active then math.clamp(player:GetAttribute("MissionProgress") or 0,0,record.item.Required) else 0
		local levelLocked=not active and (player:GetAttribute("PlayerLevel") or 1)<record.item.MinLevel
		local complete=active and progress>=record.item.Required
		record.progress.Text=string.format("%d / %d DUST",progress,record.item.Required)
		record.bar(progress/record.item.Required,false)
		record.action=if ready and not busy and not claimed and current and not levelLocked then (if not active then "Accept" elseif complete then "Claim" else nil) else nil
		record.button.Active,record.button.Selectable=record.action~=nil and self.request~=nil,record.action~=nil and self.request~=nil
		record.button.Text=if not ready then "LOADING PROFILE…" elseif claimed then "COMPLETED · REWARD CLAIMED" elseif busy then "SAVING CONTRACT…"
			elseif not current then "LOCKED" elseif levelLocked then "REQUIRES LEVEL "..record.item.MinLevel elseif not active then "ACCEPT CONTRACT" elseif complete then "CLAIM REWARD" else "CONTRACT ACTIVE"
		record.button.TextTransparency=if record.action then 0 else .4
	end
end
return Controller
