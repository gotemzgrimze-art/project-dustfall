local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local welcome=require(script.Parent.ReleaseUI).loading()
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
local hud=require(script.Parent.LiquidGlassHUD).get()
welcome:attach(hud)
task.spawn(function()
	while hud.gui.Parent do
		local world = workspace:FindFirstChild("DustfallMoonWorld")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not world or not world:GetAttribute("Ready") then
			hud:SetLoading(if world then world:GetAttribute("Progress") or 0 else 0)
		elseif root then
			local region = Regions.Definitions[Regions.sample(Surface.up(root.Position))]
			hud:SetLocation(region,root:GetAttribute("Grounded"))
		end
		task.wait(0.15)
	end
end)

local remote = Shared:WaitForChild("PlanetInput")
local Camera = require(script.Parent.PlanetCameraController)
Camera.start()
require(script.Parent.PlanetMovementController).start(Camera,remote)
welcome.controllersReady=true

if RunService:IsStudio() and Config.StudioDiagnostics then
	hud:checkpoints(remote)
end
