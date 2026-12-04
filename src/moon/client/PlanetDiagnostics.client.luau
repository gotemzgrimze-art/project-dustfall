local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config=require(Shared:WaitForChild("PlanetConfig"))
local Surface=require(Shared:WaitForChild("PlanetSurfaceUtilities"))
local player=Players.LocalPlayer
local mode=0

local gui=Instance.new("ScreenGui")
gui.Name="DustfallStudioDiagnostics"
gui.ResetOnSpawn=false
gui.DisplayOrder=55
gui.Enabled=false
gui.Parent=player:WaitForChild("PlayerGui")
local label=Instance.new("TextLabel")
label.Size=UDim2.new(1,-24,0,180)
label.Position=UDim2.fromOffset(12,100)
label.BackgroundColor3=Color3.fromRGB(13,25,38)
label.BackgroundTransparency=.12
label.TextColor3=Color3.fromRGB(230,245,255)
label.TextSize=14
label.Font=Enum.Font.Code
label.TextXAlignment=Enum.TextXAlignment.Left
label.TextWrapped=true
label.Parent=gui
local size=Instance.new("UISizeConstraint")
size.MaxSize=Vector2.new(550,180)
size.Parent=label

local key=Input.InputBegan:Connect(function(input,processed)
	if processed or input.KeyCode~=Enum.KeyCode.F7 then return end
	mode=(mode+1)%3
	gui.Enabled=mode~=0
	player:SetAttribute("StudioDustDiagnostics",mode==2)
end)
local elapsed,frames=0,0
local update=Run.Heartbeat:Connect(function(dt)
	if mode==0 then elapsed,frames=0,0;return end
	elapsed+=dt
	frames+=1
	if elapsed<.2 then return end
	local frameMs=elapsed/frames*1000
	elapsed,frames=0,0
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	if mode==1 then
		if not root or not humanoid then label.Text="Movement diagnostics  /  waiting for avatar";return end
		local up=Surface.up(root.Position)
		local move=root:GetAttribute("PlanetMoveInput")
		local distance=root:GetAttribute("PlanetGroundDistance")
		label.Text=string.format(" MOVEMENT  /  F7 to switch or close\n Humanoid %s · radial motion %s\n Tangent speed %.2f · input %s\n Grounded %s · ground distance %s\n Gravity %.0f studs/s² inward · animation %s\n Physics owner %s · recoveries %d · client step %.1f ms",
			humanoid:GetState().Name,root:GetAttribute("PlanetMotion") or "—",
			Surface.tangent(root.AssemblyLinearVelocity,up).Magnitude,if move then tostring(move) else "—",
			tostring(root:GetAttribute("Grounded")),if distance and distance>=0 then string.format("%.2f",distance) else "—",
			Config.Movement.Gravity,root:GetAttribute("PlanetAnimation") or "—",
			root:GetAttribute("PlanetPhysicsOwner") or "—",root:GetAttribute("RecoveryCount") or 0,frameMs)
	else
		local bytes=player:GetAttribute("ProfileBytes")
		local save=player:GetAttribute("SaveStatus") or "Waiting for save"
		label.Text=" DUST  /  F7 to close\n "..(player:GetAttribute("StudioDustReadout") or "Waiting for dust renderer")
			..string.format("\n Profile: %s · %s · client step %.1f ms",save,if bytes then bytes.." bytes" else "size unknown",frameMs)
	end
end)
script.Destroying:Once(function()
	key:Disconnect()
	update:Disconnect()
	player:SetAttribute("StudioDustDiagnostics",nil)
	gui:Destroy()
end)
