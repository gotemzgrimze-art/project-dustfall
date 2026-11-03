local player = game:GetService("Players").LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "DustfallCleaningHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.Name = "StorageAndCredits"
label.AnchorPoint = Vector2.new(0,1)
label.Position = UDim2.new(0,16,1,-100)
label.Size = UDim2.fromOffset(285,74)
label.BackgroundColor3 = Color3.fromRGB(11,16,32)
label.BackgroundTransparency = 0.15
label.TextColor3 = Color3.fromRGB(93,212,208)
label.TextSize = 16
label.Font = Enum.Font.GothamMedium
label.TextWrapped = true
label.Parent = gui
Instance.new("UICorner",label).CornerRadius = UDim.new(0,10)

local function update()
	local dust = player:GetAttribute("Dust") or 0
	local capacity = player:GetAttribute("DustCapacity") or 30
	label.Text = string.format("DUST: %d / %d   •   CREDITS: %d\n%s",dust,capacity,player:GetAttribute("Credits") or 0,
		if dust >= capacity then "FULL • Sell at the cyan terminal" else "Equip vacuum • Hold to clean")
end
for _, name in {"Dust","DustCapacity","Credits"} do player:GetAttributeChangedSignal(name):Connect(update) end
update()
