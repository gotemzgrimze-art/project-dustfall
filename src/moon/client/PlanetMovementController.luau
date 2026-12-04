local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Actions = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Surface = require(Shared.PlanetSurfaceUtilities)
local Config = require(Shared.PlanetConfig)
local Movement = {}

function Movement.start(cameraController,remote)
	local player = Players.LocalPlayer
	local controls = require(player.PlayerScripts:WaitForChild("PlayerModule")):GetControls()
	local jumpHeld,focused = false,true
	local elapsed,lastMovement = 0,Vector3.zero
	Actions:BindActionAtPriority("DustfallNormalJump",function(_,state)
		if state==Enum.UserInputState.Begin and not jumpHeld and not Input:GetFocusedTextBox() and focused then
			jumpHeld=true
			remote:FireServer("Jump")
		elseif state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then jumpHeld=false end
		return Enum.ContextActionResult.Sink
	end,true,3000,Enum.KeyCode.Space,Enum.KeyCode.ButtonA)
	Actions:SetTitle("DustfallNormalJump","Jump")
	Actions:SetPosition("DustfallNormalJump",UDim2.new(1,-150,1,-160))
	if Input.TouchEnabled then
		task.spawn(function()
			local button=Actions:GetButton("DustfallNormalJump")
			if button then require(script.Parent.GlassComponents).touchButton(button) end
		end)
	end
	Input.WindowFocusReleased:Connect(function()
		focused,jumpHeld=false,false
		if lastMovement.Magnitude>0 then remote:FireServer("Move",Vector3.zero) end
		elapsed,lastMovement=0,Vector3.zero
	end)
	Input.WindowFocused:Connect(function() focused=true end)
	RunService:BindToRenderStep("DustfallMoonCameraAndInput",Enum.RenderPriority.Camera.Value+1,function(dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:GetAttribute("PlanetControllerReady") or not humanoid or humanoid.Health<=0 then
			elapsed,lastMovement,jumpHeld=0,Vector3.zero,false
			return
		end
		local camera=workspace.CurrentCamera
		if not camera then
			if lastMovement.Magnitude>0 then remote:FireServer("Move",Vector3.zero) end
			elapsed,lastMovement=0,Vector3.zero
			return
		end
		cameraController.step(root,dt)
		local up = Surface.up(root.Position)
		local forward = Surface.forward(camera.CFrame.LookVector,up)
		local right = forward:Cross(up).Unit
		local input = controls:GetMoveVector()
		local movement = right*input.X-forward*input.Z
		if Input:GetFocusedTextBox() or not focused or movement.Magnitude<0.035 then movement=Vector3.zero end
		elapsed += dt
		local released=movement.Magnitude==0 and lastMovement.Magnitude>0
		if not released and (elapsed<1/Config.Movement.InputHz or movement.Magnitude==0) then return end
		elapsed,lastMovement=0,movement
		remote:FireServer("Move",movement)
	end)
end

return Movement
