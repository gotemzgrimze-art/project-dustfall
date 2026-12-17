local TweenService=game:GetService("TweenService")
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass={}
local animations=setmetatable({},{__mode="k"})
local animationCleanup=setmetatable({},{__mode="k"})
local paint=Theme.Colors
local buttonWhite=paint.White
local commands={Guide=true,BuyProduct=true,BuyPass=true,PurchaseOrEquip=true,Action=true,HoldToClean=true,Accept=true,Claim=true,Equip=true}
local covers={Menu=true,Loading=true,Tutorial=true,OwnerConsole=true,WorkshopTerminal=true}
local cards={SelectedEquipment=true,LunarSweeperR1=true,CollectionNotice=true}
local function paper(parent,name)
	return cards[name] or parent:IsA("ScrollingFrame") or parent:IsA("Frame") and parent.Name=="MenuBody"
end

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
	local cover=covers[name]
	local inset=not cover and paper(parent,name)
	frame.BackgroundColor3=if button then paint.Ink elseif inset then paint.Paper else paint.Cream
	frame.BackgroundTransparency=0
	frame.Parent=parent
	corner(frame,if button then Theme.ButtonRadius elseif cover then 32 elseif inset then 19 else Theme.Radius)
	local stroke=Instance.new("UIStroke")
	stroke.Name="Binding"
	stroke.Color=if inset then paint.Biscuit else paint.Rim
	stroke.Thickness=if inset then 1.5 else Theme.Border
	stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
	stroke.Parent=frame
	if not button then
		Glass.bind(frame,function()
			stroke.Color=if Theme.Overrides.Opaque then paint.Ink elseif inset then paint.Biscuit else paint.Rim
		end)
	end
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
	label.TextColor3=color or paint.Ink
	label.TextTransparency=0
	label.Font=Theme.font((fontSize or 15)>=16 or name=="Title" or name=="Label" or name=="Reward")
	label.TextSize=fontSize or 15
	label.TextXAlignment=Enum.TextXAlignment.Left
	label.TextTruncate=Enum.TextTruncate.AtEnd
	label.TextStrokeTransparency=1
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
	button.Font=Theme.font(true)
	button.TextSize=15
	button.TextColor3=buttonWhite
	button.TextTransparency=0
	local scale=Instance.new("UIScale")
	scale.Parent=button
	local selected,hovered=false,false
	local stroke=button.Binding
	local resting=if name=="Close" then paint.Close elseif name=="SellDust" or name=="Claim" then paint.Success elseif commands[name] or name=="ContractAction" then paint.Action else paint.Ink
	local function update()
		local enabled=button.Active~=false
		local base=if selected then (if name=="SellDust" then paint.Success else paint.Action) else resting
		local fill=if not enabled then paint.Inactive elseif hovered then base:Lerp(paint.Hover,.65) else base
		local trim=if not enabled then fill elseif selected then paint.Amber elseif hovered then paint.Teal else fill
		Glass.animate(button,{BackgroundColor3=fill},Theme.Animation.Hover)
		Glass.animate(stroke,{Color=trim,Thickness=if selected then 3 else 1.5},Theme.Animation.Hover)
	end
	button:GetPropertyChangedSignal("Active"):Connect(update)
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
	button.ImageColor3=paint.Action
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
	track.BackgroundColor3=paint.Track
	track.BorderSizePixel=0
	track.ClipsDescendants=true
	track.Parent=parent
	corner(track,8)
	local fill=Instance.new("Frame")
	fill.Name="Fill"
	fill.Size=UDim2.fromScale(0,1)
	fill.BorderSizePixel=0
	fill.BackgroundColor3=paint.Teal
	fill.Parent=track
	corner(fill,8)
	local previous
	return function(value,full)
		local target=if typeof(value)=="number" and value==value then math.clamp(value,0,1) else 0
		fill.BackgroundColor3=if full then paint.Amber elseif name=="XPBar" then paint.Leaf else paint.Teal
		if target~=previous then Glass.animate(fill,{Size=UDim2.fromScale(target,1)},Theme.Animation.Value); previous=target end
	end
end

return Glass
