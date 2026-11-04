local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config = require(Shared.PlanetConfig)
local Regions = require(Shared.PlanetRegionGenerator)
local Surface = require(Shared.PlanetSurfaceUtilities)

-- Old manual installs may have unmanaged client controllers. Stop exact known
-- legacy entries before creating the single active camera/input controller.
for _, name in {"Movement","VacuumController","CleaningHUD","DustfallPrototypeScripts"} do
	local old = player.PlayerScripts:FindFirstChild(name)
	if old then
		if old:IsA("BaseScript") then old.Enabled=false end
		for _, child in old:GetDescendants() do if child:IsA("BaseScript") then child.Enabled=false end end
	end
end
RunService:UnbindFromRenderStep("DustfallMovement")
game:GetService("ContextActionService"):UnbindAction("DustfallJump")
for _, name in {"DustfallMovementHUD","DustfallCleaningHUD"} do
	local old = player:WaitForChild("PlayerGui"):FindFirstChild(name)
	if old then old:Destroy() end
end
local gui = Instance.new("ScreenGui")
gui.Name,gui.ResetOnSpawn = "MoonExplorationHUD",false
gui.Parent = player.PlayerGui
local label = Instance.new("TextLabel")
label.Size = UDim2.fromOffset(390,62)
label.Position = UDim2.fromOffset(16,16)
label.BackgroundColor3 = Color3.fromRGB(11,16,32)
label.BackgroundTransparency = 0.2
label.Font,label.TextSize = Enum.Font.GothamMedium,15
label.TextColor3 = Color3.fromRGB(232,237,240)
label.TextWrapped = true
label.Text = "Preparing the Moon…"
label.Parent = gui
Instance.new("UICorner",label).CornerRadius = UDim.new(0,10)
task.spawn(function()
	while gui.Parent do
		local world = workspace:FindFirstChild("DustfallMoonWorld")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not world or not world:GetAttribute("Ready") then
			label.Text = string.format("Generating full-size Moon: %d%%\nFirst generation can take several minutes. See Output.",if world then world:GetAttribute("Progress") or 0 else 0)
		elseif root then
			local region = Regions.Definitions[Regions.sample(Surface.up(root.Position))]
			label.Text = string.format("MOON • %s • %s\nWASD / stick: walk • Space: jump • Right-drag: look",region.Name,if root:GetAttribute("Grounded") then "Grounded" else "Airborne")
		end
		task.wait(0.15)
	end
end)

local remote = Shared:WaitForChild("PlanetInput")
local Camera = require(script.Parent.PlanetCameraController)
Camera.start()
require(script.Parent.PlanetMovementController).start(Camera,remote)

if RunService:IsStudio() and Config.StudioDiagnostics then
	local frame = Instance.new("Frame")
	frame.Size,frame.Position = UDim2.fromOffset(390,32),UDim2.fromOffset(16,84)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	for index, name in {"Start","+X","−X","+Z","−Z","Bottom"} do
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(60,30)
		button.Position = UDim2.fromOffset((index-1)*65,0)
		button.BackgroundColor3 = Color3.fromRGB(50,78,100)
		button.TextColor3 = Color3.fromRGB(232,237,240)
		button.Text = name
		button.Parent = frame
		button.Activated:Connect(function() remote:FireServer("Checkpoint",index) end)
	end
end
