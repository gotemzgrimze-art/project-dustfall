local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Actions = game:GetService("ContextActionService")
local Gui = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Surface = require(Shared.PlanetSurfaceUtilities)
local Config = require(Shared.PlanetConfig)
local Movement = {}
local studio = RunService:IsStudio()

function Movement.start(cameraController,remote)
	local player = Players.LocalPlayer
	local readMovement = require(script.Parent.PlanetMoveInput).start(player)
	readMovement() -- Verify the input reader before publishing controller readiness.
	local jumpHeld,focused = false,true
	local elapsed,lastMovement = 0,Vector3.zero
	local diagnosedRoot
	Actions:BindActionAtPriority("DustfallNormalJump",function(_,state,input)
		if state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then jumpHeld=false end
		if not focused or Input:GetFocusedTextBox() or Gui.MenuIsOpen
			or (Gui.SelectedObject and input and input.KeyCode==Enum.KeyCode.ButtonA) then
			return Enum.ContextActionResult.Pass
		end
		if state==Enum.UserInputState.Begin and not jumpHeld then
			local character=player.Character
			local root=character and character:FindFirstChild("HumanoidRootPart")
			if root and root:GetAttribute("PlanetControllerReady") then
				jumpHeld=true
				remote:FireServer("Jump")
			end
		end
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
		local input = readMovement()
		if studio and diagnosedRoot~=root then
			diagnosedRoot=root
			character:SetAttribute("StudioAvatarControlsAt",workspace:GetServerTimeNow())
		end
		local movement = right*input.X-forward*input.Z
		if Input:GetFocusedTextBox() or Gui.MenuIsOpen or not focused or movement.Magnitude<0.035 then movement=Vector3.zero end
		elapsed += dt
		local moving=movement.Magnitude>0
		local wasMoving=lastMovement.Magnitude>0
		-- Start and stop on the first input frame. Only steady movement is sampled.
		if moving==wasMoving and (not moving or elapsed<1/Config.Movement.InputHz) then return end
		elapsed,lastMovement=0,movement
		remote:FireServer("Move",movement)
	end)
	return true
end

return Movement
