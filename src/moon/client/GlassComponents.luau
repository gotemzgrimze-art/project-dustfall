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
	frame.BackgroundColor3=if button then buttonFill else Theme.Colors.Deep
	frame.Parent=parent
	corner(frame,if button then Theme.ButtonRadius else Theme.Radius)
	local stroke=Instance.new("UIStroke")
	stroke.Name="ReflectiveBorder"
	stroke.Color=Theme.Colors.White
	stroke.Thickness=Theme.Border
	stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
	stroke.Parent=frame
	Glass.bind(frame,function()
		local policy=Theme.preferences()
		frame.BackgroundTransparency=(if button then buttonTransparency else Theme.Transparency)*policy.transparency
		stroke.Transparency=if button then .68 else .84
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
	if text=="×" or text=="BACK" then
		local icons=require(script.Parent.HUDIcons)
		local close=text=="×"
		if close then button.Text="" end
		icons.draw(button,if close then "Close" else "Back",18,if close then UDim2.new(.5,-9,.5,-9) else UDim2.new(0,10,.5,-9))
	end
	button.Font=Enum.Font.GothamMedium
	button.TextSize=15
	button.TextColor3=buttonWhite
	button.TextTransparency=0
	local scale=Instance.new("UIScale")
	scale.Parent=button
	local selected,hovered=false,false
	accent=accent or Theme.Colors.Cyan
	local stroke=button.ReflectiveBorder
	local function update()
		local policy=Theme.preferences()
		button.BackgroundColor3=if selected then Theme.Colors.Deep:Lerp(accent,0.24) else buttonFill
		Glass.animate(button,{BackgroundTransparency=(buttonTransparency-(if hovered then 0.06 else 0))*policy.transparency},Theme.Animation.Hover)
		Glass.animate(stroke,{Color=if selected then accent else Theme.Colors.White,Transparency=if selected or hovered then 0.28 else 0.68},Theme.Animation.Hover)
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
