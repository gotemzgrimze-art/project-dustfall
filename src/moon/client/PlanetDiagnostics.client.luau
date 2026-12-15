local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config=require(Shared:WaitForChild("PlanetConfig"))
local Surface=require(Shared:WaitForChild("PlanetSurfaceUtilities"))
local player=Players.LocalPlayer
local mode=0
local trial={}
-- Observe the local replica, never issue input or write to the assembly.
-- Accumulate actual path length and require sustained rest to reject a lone
-- frame with no replicated movement. Discard trials interrupted by a jump.
local function sample(root,dt)
	local up=Surface.up(root.Position)
	local held=root:GetAttribute("StudioMoveHeld")==true
	local speed=Surface.tangent(root.AssemblyLinearVelocity,up).Magnitude
	local grounded=root:GetAttribute("Grounded")==true
	local camera=workspace.CurrentCamera
	local pos=camera and camera.CFrame.Position
	if trial.root~=root or dt<=0 or dt>.25 or (trial.position-root.Position).Magnitude>8 then
		trial={root=root,position=root.Position,held=held,camera=pos,elapsed=0,total=0,count=0}
		return
	end
	local step=Surface.tangent(root.Position-trial.position,up).Magnitude
	if pos and trial.camera then
		local velocity=(pos-trial.camera)/dt
		if trial.velocity then
			local change=(velocity-trial.velocity).Magnitude
			trial.total+=change*change
			trial.count+=1
		end
		trial.velocity=velocity
	end
	trial.position,trial.camera=root.Position,pos
	if not grounded then
		trial.phase=nil
	elseif held~=trial.held then
		trial.elapsed,trial.distance,trial.quiet=0,0,0
		if held then
			trial.phase=if speed<.5 then "start" else nil
			trial.startMs,trial.stopMs,trial.studs=nil,nil,nil
		else
			trial.phase=if speed>=.5 then "stop" else nil
		end
	elseif trial.phase then
		trial.elapsed+=dt
		trial.distance+=step
		if trial.phase=="start" and trial.distance>=.02 then
			trial.startMs=trial.elapsed*1000
			trial.phase=nil
		elseif trial.phase=="stop" then
			trial.quiet=if speed<.5 and step/dt<.5 then trial.quiet+dt else 0
			if trial.quiet>=.1 then
				trial.stopMs=(trial.elapsed-trial.quiet)*1000
				trial.studs=trial.distance
				trial.phase=nil
				print(string.format("[Dustfall walk] g=%.1f onset=%s ms stop=%.0f ms path=%.3f studs contacts=%d",
					Config.Movement.Gravity,trial.startMs and string.format("%.0f",trial.startMs) or "n/a",
					trial.stopMs,trial.studs,root:GetAttribute("StudioContactChanges") or 0))
			end
		end
	end
	trial.held=held
end
local function number(value)
	return if value then string.format("%.2f",value) else "—"
end

local gui=Instance.new("ScreenGui")
gui.Name="DustfallStudioDiagnostics"
gui.ResetOnSpawn=false
gui.DisplayOrder=55
gui.Enabled=false
gui.Parent=player:WaitForChild("PlayerGui")
local label=Instance.new("TextLabel")
label.Size=UDim2.new(1,-24,0,215)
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
size.MaxSize=Vector2.new(550,215)
size.Parent=label

local key=Input.InputBegan:Connect(function(input,processed)
	if processed or input.KeyCode~=Enum.KeyCode.F7 then return end
	mode=(mode+1)%3
	trial={}
	gui.Enabled=mode~=0
	player:SetAttribute("StudioDustDiagnostics",mode==2)
end)
local elapsed,frames=0,0
local update=Run.Heartbeat:Connect(function(dt)
	if mode==0 then elapsed,frames=0,0;return end
	if mode==1 then
		local avatar=player.Character
		local body=avatar and avatar:FindFirstChild("HumanoidRootPart")
		if body and body:GetAttribute("PlanetControllerReady") then sample(body,dt) else trial={} end
	end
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
		local errorHeight=distance and distance>=0 and distance-Surface.characterOffset(character,root,humanoid)
		local jitter=trial.count and trial.count>0 and math.sqrt(trial.total/trial.count)
		trial.count,trial.total=0,0
		label.Text=string.format(" MOVEMENT  /  F7 to switch or close\n Humanoid %s · radial motion %s\n Tangent speed %.2f · input %s\n Grounded %s · ground distance %s\n Gravity %.0f studs/s² inward · animation %s\n Physics owner %s · recoveries %d · client step %.1f ms",
			humanoid:GetState().Name,root:GetAttribute("PlanetMotion") or "—",
			Surface.tangent(root.AssemblyLinearVelocity,up).Magnitude,if move then tostring(move) else "—",
			tostring(root:GetAttribute("Grounded")),if distance and distance>=0 then string.format("%.2f",distance) else "—",
			Config.Movement.Gravity,root:GetAttribute("PlanetAnimation") or "—",
			root:GetAttribute("PlanetPhysicsOwner") or "—",root:GetAttribute("RecoveryCount") or 0,frameMs)
		label.Text..=string.format("\n Radial %.2f · height error %s · contact changes %d\n Onset %s ms · stop %s ms / %s studs\n Camera Δv RMS %s studs/s",
			root.AssemblyLinearVelocity:Dot(up),number(errorHeight),root:GetAttribute("StudioContactChanges") or 0,
			number(trial.startMs),number(trial.stopMs),number(trial.studs),number(jitter))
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
