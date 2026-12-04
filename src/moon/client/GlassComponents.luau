local TweenService=game:GetService("TweenService")
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass={}
local animations=setmetatable({},{__mode="k"})
local animationCleanup=setmetatable({},{__mode="k"})
local buttonWhite=Color3.fromRGB(255,255,255)
local buttonFill=Theme.Colors.Deep:Lerp(Theme.Colors.Tint,0.18)
local buttonTransparency=0.08

function Glass.animate(object,properties,duration)
	if not animationCleanup[object] then
		animationCleanup[object]=true
		object.Destroying:Once(function()
			if animations[object] then animations[object]:Cancel() end
			animations[object],animationCleanup[object]=nil,nil
		end)
	end
	local previous=animations[object]
	if previous then previous:Cancel() end
	local seconds=Theme.duration(duration)
	if seconds==0 then for key,value in properties do object[key]=value end; return end
	local tween=TweenService:Create(object,TweenInfo.new(seconds,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),properties)
	animations[object]=tween
	tween:Play()
	return tween
end

local function corner(parent,radius)
	local value=Instance.new("UICorner")
	value.CornerRadius=UDim.new(0,radius)
	value.Parent=parent
end

function Glass.bind(object,callback)
	local connection=Theme.Changed:Connect(callback)
	object.Destroying:Once(function() connection:Disconnect() end)
	callback()
end

function Glass.panel(parent,name,size,position,button)
	local frame=Instance.new(if button then "TextButton" else "Frame")
	frame.Name,frame.Size,frame.Position=name,size,position
	frame.BorderSizePixel=0
	frame.ZIndex=2
	frame.BackgroundColor3=if button then buttonFill else Color3.new(1,1,1)
	frame.Parent=parent
	corner(frame,if button then Theme.ButtonRadius else Theme.Radius)
	-- A gradient on a TextButton also shades the text. Buttons keep the
	-- gradient on the reflection and border layers below.
	if not button then
		local gradient=Instance.new("UIGradient")
		gradient.Rotation=105
		gradient.Color=ColorSequence.new({
			ColorSequenceKeypoint.new(0,Theme.Colors.Deep:Lerp(Theme.Colors.Tint,0.29)),
			ColorSequenceKeypoint.new(0.5,Theme.Colors.Deep:Lerp(Theme.Colors.Tint,0.08)),
			ColorSequenceKeypoint.new(1,Theme.Colors.Deep),
		})
		gradient.Parent=frame
	end
	local stroke=Instance.new("UIStroke")
	stroke.Name="ReflectiveBorder"
	stroke.Color=Theme.Colors.White
	stroke.Thickness=Theme.Border
	stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
	stroke.Parent=frame
	local borderGradient=Instance.new("UIGradient")
	borderGradient.Rotation=90
	borderGradient.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.05),NumberSequenceKeypoint.new(1,0.65)})
	borderGradient.Parent=stroke
	local reflection=Instance.new("Frame")
	reflection.Name="Reflection"
	reflection.Size=UDim2.fromScale(1,1)
	reflection.BorderSizePixel=0
	reflection.BackgroundColor3=Theme.Colors.White
	reflection.BackgroundTransparency=0.94
	reflection.Parent=frame
	corner(reflection,if button then Theme.ButtonRadius else Theme.Radius)
	local shine=Instance.new("UIGradient")
	shine.Rotation=100
	shine.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.45,0.85),NumberSequenceKeypoint.new(1,1)})
	shine.Parent=reflection
	-- A rounded offset layer simulates a shadow; no optional UIShadow or
	-- external image asset is required. It does not intercept input.
	local shadow=Instance.new("Frame")
	shadow.Name="SoftShadow"
	shadow.Size=UDim2.new(1,4,1,4)
	shadow.Position=UDim2.fromOffset(-2,5)
	shadow.ZIndex=1
	shadow.BackgroundColor3=Color3.fromRGB(5,12,22)
	shadow.BackgroundTransparency=0.88
	shadow.BorderSizePixel=0
	shadow.Parent=frame
	corner(shadow,if button then Theme.ButtonRadius else Theme.Radius)
	local function syncShadow()
		shadow.Size=UDim2.new(1,4,1,4)
		shadow.Position=UDim2.fromOffset(-2,5)
		shadow.AnchorPoint=Vector2.zero
		shadow.ZIndex=1
		shadow.Visible=frame.Visible and not Theme.preferences().simple
	end
	for _,property in {"Size","Position","AnchorPoint","Visible","ZIndex"} do frame:GetPropertyChangedSignal(property):Connect(syncShadow) end
	frame.Destroying:Once(function() shadow:Destroy() end)
	Glass.bind(frame,function()
		local policy=Theme.preferences()
		frame.BackgroundTransparency=(if button then buttonTransparency else Theme.Transparency)*policy.transparency
		stroke.Transparency=if policy.transparency==0 then 0.65 else 0.48
		reflection.Visible=not policy.simple and policy.transparency>0
		syncShadow()
	end)
	return frame
end

function Glass.text(parent,name,text,size,position,fontSize,color)
	local ancestor=parent
	while ancestor do
		if ancestor:IsA("GuiButton") then
			color=buttonWhite
			break
		end
		ancestor=ancestor.Parent
	end
	local label=Instance.new("TextLabel")
	label.Name,label.Text=name,text
	label.Size,label.Position=size,position
	label.BackgroundTransparency=1
	label.TextColor3=color or Theme.Colors.White
	label.TextTransparency=0
	label.Font=Enum.Font.GothamMedium
	label.TextSize=fontSize or 15
	label.TextXAlignment=Enum.TextXAlignment.Left
	label.TextTruncate=Enum.TextTruncate.AtEnd
	label.TextStrokeColor3=Theme.Colors.Deep
	label.TextStrokeTransparency=0.82
	label.ZIndex=3
	label.Parent=parent
	return label
end

function Glass.button(parent,name,text,size,position,accent)
	local button=Glass.panel(parent,name,size,position,true)
	button.AutoButtonColor=false
	button.Text=text
	button.Font=Enum.Font.GothamMedium
	button.TextSize=14
	button.TextColor3=buttonWhite
	button.TextTransparency=0
	local scale=Instance.new("UIScale")
	scale.Parent=button
	local selected,hovered=false,false
	accent=accent or Theme.Colors.Cyan
	local stroke=button.ReflectiveBorder
	local function update()
		local policy=Theme.preferences()
		button.BackgroundColor3=if selected then Theme.Colors.Deep:Lerp(accent,0.18) else buttonFill
		Glass.animate(button,{BackgroundTransparency=(buttonTransparency-(if hovered then 0.06 else 0))*policy.transparency},Theme.Animation.Hover)
		Glass.animate(stroke,{Color=if selected then accent else Theme.Colors.White,Transparency=if selected or hovered then 0.24 else 0.48},Theme.Animation.Hover)
	end
	button.MouseEnter:Connect(function() hovered=true; update() end)
	button.MouseLeave:Connect(function() hovered=false; Glass.animate(scale,{Scale=1},0.12); update() end)
	button.SelectionGained:Connect(function() hovered=true; update() end)
	button.SelectionLost:Connect(function() hovered=false; update() end)
	button.InputBegan:Connect(function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
			Glass.animate(scale,{Scale=if Theme.preferences().simple then 1 else 0.97},0.08)
		end
	end)
	button.InputEnded:Connect(function() Glass.animate(scale,{Scale=1},0.12) end)
	button.Activated:Connect(function() Glass.animate(scale,{Scale=1},0.12) end)
	Glass.bind(button,update)
	return button,function(value)
		if selected==value then return end
		selected=value
		update()
	end
end

function Glass.touchButton(button)
	if not button then return end
	button.ImageColor3=Color3.fromRGB(102,112,128)
	for _,label in button:GetDescendants() do
		if label:IsA("TextLabel") then
			label.TextColor3=buttonWhite
			label.TextTransparency=0
			label.TextStrokeColor3=Theme.Colors.Deep
			label.TextStrokeTransparency=0
		end
	end
end

function Glass.progress(parent,name,position,size)
	local track=Instance.new("Frame")
	track.Name,track.Position,track.Size=name,position,size
	track.BackgroundColor3=Theme.Colors.Deep
	track.BorderSizePixel=0
	track.ClipsDescendants=true
	track.Parent=parent
	corner(track,8)
	local fill=Instance.new("Frame")
	fill.Name="Fill"
	fill.Size=UDim2.fromScale(0,1)
	fill.BorderSizePixel=0
	fill.BackgroundColor3=Color3.new(1,1,1)
	fill.Parent=track
	corner(fill,8)
	local gradient=Instance.new("UIGradient")
	gradient.Parent=fill
	Glass.bind(track,function() track.BackgroundTransparency=0.28*Theme.preferences().transparency end)
	local previous
	return function(value,full)
		local target=if typeof(value)=="number" and value==value then math.clamp(value,0,1) else 0
		local color=if full then Theme.Colors.Warning else Theme.Colors.Cyan
		gradient.Color=ColorSequence.new(color:Lerp(Theme.Colors.Deep,0.2),color:Lerp(Theme.Colors.White,0.16))
		if target~=previous then Glass.animate(fill,{Size=UDim2.fromScale(target,1)},Theme.Animation.Value); previous=target end
	end
end

return Glass
