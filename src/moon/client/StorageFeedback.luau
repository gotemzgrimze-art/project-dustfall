-- Cosmetic feedback only. Dust comes from inventory attributes; sale rewards
-- continue to come from SaleResult. No balances or gameplay requests live here.
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local Feedback={}
Feedback.__index=Feedback

function Feedback.new(hud)
	local self=setmetatable({hud=hud,pending=0,flushToken=0,noticeToken=0,pulseToken=0},Feedback)
	self.notice=Glass.panel(hud.storage,"CollectionNotice",UDim2.new(1,-24,0,28),UDim2.fromOffset(12,8))
	self.notice.ZIndex=5
	self.notice.Visible=false
	self.label=Glass.text(self.notice,"Amount","",UDim2.fromScale(1,1),UDim2.new(),14,Theme.Colors.Link)
	self.label.TextXAlignment=Enum.TextXAlignment.Center
	self.barScale=Instance.new("UIScale")
	self.barScale.Scale=1
	self.barScale.Parent=hud.storage.StorageBar
	self.attention=Instance.new("Frame")
	self.attention.Name="FullStorageAttention"
	self.attention.Size=UDim2.fromScale(1,1)
	self.attention.BackgroundTransparency=1
	self.attention.ZIndex=hud.sell.ZIndex+1
	self.attention.Visible=false
	self.attention.Parent=hud.sell
	local corner=Instance.new("UICorner")
	corner.CornerRadius=UDim.new(0,Theme.ButtonRadius)
	corner.Parent=self.attention
	self.stroke=Instance.new("UIStroke")
	self.stroke.Color,self.stroke.Thickness,self.stroke.Transparency=Theme.Colors.Coins,1,1
	self.stroke.Parent=self.attention
	table.insert(hud.connections,Theme.Changed:Connect(function() self:updateAttention() end))
	hud.gui.Destroying:Once(function()
		self.destroyed=true
		self:setPulse(false)
	end)
	return self
end

function Feedback:setPulse(enabled)
	if self.pulsing==enabled then return end
	self.pulsing=enabled
	self.pulseToken+=1
	local token=self.pulseToken
	self.attention.Visible=enabled
	Glass.animate(self.stroke,{Transparency=1},0) -- Cancel an in-flight pulse immediately.
	if not enabled then return end
	local function pulse(bright)
		if self.destroyed or not self.hud.gui.Parent or token~=self.pulseToken then return end
		Glass.animate(self.stroke,{Transparency=if bright then .48 else .88},.8)
		task.delay(.85,function() pulse(not bright) end)
	end
	pulse(true)
end

function Feedback:updateAttention()
	local policy=Theme.preferences()
	self:setPulse(self.full==true and not self.suppressed and not self.selling
		and self.hud.sellEnabled==true and not policy.reducedMotion and not policy.simple and not self.destroyed)
end

function Feedback:showDust(amount)
	self.noticeToken+=1
	local token=self.noticeToken
	self.label.Text=string.format("+%d DUST",amount)
	self.label.TextTransparency=0
	self.hud.toolValue.Visible=false
	self.notice.Visible=true
	self.notice.Position=UDim2.fromOffset(12,8)
	Glass.animate(self.notice,{Position=UDim2.fromOffset(12,2)},.35)
	task.delay(.65,function()
		if self.destroyed or token~=self.noticeToken then return end
		Glass.animate(self.label,{TextTransparency=1},.2)
		task.delay(.22,function()
			if self.destroyed or token~=self.noticeToken then return end
			self.notice.Visible=false
			self.hud.toolValue.Visible=true
		end)
	end)
end

function Feedback:update(dust,full,selling)
	local previous=self.lastDust
	if typeof(dust)=="number" and dust==dust and dust>=0 and dust<math.huge and dust%1==0 then
		if self.lastDust~=nil and dust>self.lastDust then
			self.pending+=dust-self.lastDust
			if not self.flushScheduled then
				self.flushScheduled=true
				local token=self.flushToken
				task.delay(.5,function()
					if self.destroyed or token~=self.flushToken then return end
					self.flushScheduled=false
					local amount=self.pending
					self.pending=0
					if amount>0 then self:showDust(amount) end
				end)
			end
		end
		self.lastDust=dust
	else self.lastDust=nil end
	if not full then self.suppressed=false end
	if full and not self.full and previous and dust and dust>previous and self.hud.audio then self.hud.audio.play("Storage_Full") end
	if full and not self.full and Theme.duration(.12)>0 then
		Glass.animate(self.barScale,{Scale=1.035},.12)
		task.delay(.13,function()
			if not self.destroyed then Glass.animate(self.barScale,{Scale=1},.16) end
		end)
	elseif not full then Glass.animate(self.barScale,{Scale=1},0) end
	self.full,self.selling=full==true,selling==true
	self:updateAttention()
end

function Feedback:sold()
	-- SaleResult may arrive before the replicated zero-Dust attribute.
	self.suppressed=true
	self:setPulse(false)
	Glass.animate(self.barScale,{Scale=1},0)
	self.pending,self.flushScheduled=0,false
	self.flushToken+=1
	self.noticeToken+=1
	self.notice.Visible=false
	self.hud.toolValue.Visible=true
end

return Feedback
