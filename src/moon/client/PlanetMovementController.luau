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
		if studio and diagnosedRoot then diagnosedRoot:SetAttribute("StudioMoveHeld",false) end
		if lastMovement.Magnitude>0 then remote:FireServer("Move",Vector3.zero) end
		elapsed,lastMovement=0,Vector3.zero
	end)
	Input.WindowFocused:Connect(function() focused=true end)
	RunService:BindToRenderStep("DustfallMoonCameraAndInput",Enum.RenderPriority.Camera.Value+1,function(dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:GetAttribute("PlanetControllerReady") or not humanoid or humanoid.Health<=0 then
			if studio and diagnosedRoot then diagnosedRoot:SetAttribute("StudioMoveHeld",false);diagnosedRoot=nil end
			elapsed,lastMovement,jumpHeld=0,Vector3.zero,false
			return
		end
		local camera=workspace.CurrentCamera
		if not camera then
			if studio then root:SetAttribute("StudioMoveHeld",false) end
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
		-- Edges and sharp turns should never wait behind a steady movement
		-- refresh. Preserve fractional time so e.g. 144 Hz does not become
		-- 28.8 Hz, but never send a catch-up burst after a slow frame.
		local period=1/Config.Movement.InputHz
		if moving~=wasMoving then
			if studio then root:SetAttribute("StudioMoveHeld",moving) end
			elapsed=0
		elseif not moving then
			return
		elseif math.abs(math.min(1,movement.Magnitude)-math.min(1,lastMovement.Magnitude))>=.35
			or movement:Dot(lastMovement)<.71*movement.Magnitude*lastMovement.Magnitude then
			elapsed=0
		elseif elapsed>=period then
			elapsed%=period
		else
			return
		end
		lastMovement=movement
		remote:FireServer("Move",movement)
	end)
	return true
end

return Movement
