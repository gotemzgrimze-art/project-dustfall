-- Only zero-hold Dustfall prompts use this skin. The engine still owns key input,
-- visibility and activation range. Touch/click uses the original ProximityPrompt.
local Glass=require(script.Parent.GlassComponents)
local Icons=require(script.Parent.HUDIcons)
local Theme=require(script.Parent.LiquidGlassTheme)
local Prompts={}
local actions={
	SellDust={"Coins","Sell dust"},ViewMissions={"Missions","View missions"},
	VacuumShopPrompt={"Vacuum","Browse vacuums"},ManageRobots={"Robots","Manage robots"},
	OpenProcessing={"Upgrades","Dust contracts"},OpenResearch={"Inventory","Discovery archive"},
	EventInteraction={"Events"},
}
function Prompts.start(hud)
	local playerGui=hud.Parent
	local tracked={}
	local function attach(prompt)
		if prompt:IsA("TextLabel") and (prompt.Name=="PriceLabel" or prompt.Parent.Name=="EventLabel") then
			prompt.Font=Theme.font(true)
			prompt.TextColor3=Theme.Colors.White
			prompt.TextStrokeTransparency=1
			prompt.BackgroundColor3=Theme.Colors.Ink
			prompt.BackgroundTransparency,prompt.BorderSizePixel=0,0
			if not prompt:FindFirstChildOfClass("UICorner") then
				local corner=Instance.new("UICorner")
				corner.CornerRadius,corner.Parent=UDim.new(0,14),prompt
			end
			return
		end
		if not prompt:IsA("ProximityPrompt") or tracked[prompt] or prompt.HoldDuration~=0 then return end
		local action=actions[prompt.Name]
		if not action or prompt.Style~=Enum.ProximityPromptStyle.Default then return end
		local bubble
		local function hide()
			if bubble then bubble:Destroy();bubble=nil end
		end
		local function show(input)
			hide()
			local touch=input==Enum.ProximityPromptInputType.Touch
			local key=if touch then "Tap" elseif input==Enum.ProximityPromptInputType.Gamepad then prompt.GamepadKeyCode.Name:gsub("^Button","") else prompt.KeyboardKeyCode.Name
			local label=key.."   "..(action[2] or prompt.ActionText)
			bubble=Instance.new("BillboardGui")
			bubble.Name="WorkshopPrompt"
			bubble.Size=UDim2.fromOffset(224,62)
			bubble.AlwaysOnTop,bubble.Active,bubble.ResetOnSpawn=true,true,false
			bubble.Adornee=prompt.Parent
			local button=Glass.button(bubble,"Use",label,UDim2.fromOffset(214,52),UDim2.fromOffset(5,5))
			button.Selectable=false
			button.Text=""
			Icons.draw(button,action[1],30,UDim2.fromOffset(10,11))
			local title=Glass.text(button,"Label",label,UDim2.new(1,-54,1,-4),UDim2.fromOffset(46,2),15)
			title.TextWrapped=true
			button.Activated:Connect(function()
				if not (touch or prompt.ClickablePrompt) or not prompt.Parent or not prompt.Enabled then return end
				prompt:InputHoldBegin()
				prompt:InputHoldEnd()
			end)
			bubble.Parent=playerGui
		end
		local shown=prompt.PromptShown:Connect(show)
		local hidden=prompt.PromptHidden:Connect(hide)
		local removed
		local function release()
			shown:Disconnect()
			hidden:Disconnect()
			removed:Disconnect()
			hide()
			tracked[prompt]=nil
			if prompt.Parent then prompt.Style=Enum.ProximityPromptStyle.Default end
		end
		removed=prompt.AncestryChanged:Connect(function()
			if not prompt:IsDescendantOf(workspace) then release() end
		end)
		tracked[prompt]=release
		prompt.Style=Enum.ProximityPromptStyle.Custom
	end
	local function watch(folder)
		if folder.Name~="DustfallBases" and folder.Name~="DustfallEventWorld" then return end
		local added=folder.DescendantAdded:Connect(attach)
		for _,object in folder:GetDescendants() do attach(object) end
		hud.Destroying:Once(function() added:Disconnect() end)
	end
	local connection=workspace.ChildAdded:Connect(watch)
	for _,object in workspace:GetChildren() do watch(object) end
	hud.Destroying:Once(function()
		connection:Disconnect()
		for _,release in tracked do release() end
	end)
end
return Prompts
