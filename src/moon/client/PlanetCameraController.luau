local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Input = game:GetService("UserInputService")
local Preferences=require(script.Parent.ClientPreferences)
local Camera = {}
local lastRoot,position,rayCharacter
local up,forward = Vector3.yAxis,-Vector3.zAxis
local yaw,pitch,zoom = 0,0.28,Config.Camera.Distance
local dragging = false
local touchLook
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude

function Camera.start()
	Input.InputBegan:Connect(function(input,processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton2 then
			dragging = true
			Input.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		end
	end)
	Input.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			dragging = false
			Input.MouseBehavior = Enum.MouseBehavior.Default
		end
	end)
	Input.WindowFocusReleased:Connect(function()
		dragging=false
		Input.MouseBehavior=Enum.MouseBehavior.Default
	end)
	Input.InputChanged:Connect(function(input,processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement and dragging then
			local sensitivity=Preferences.get("CameraSensitivity")
			yaw -= input.Delta.X*0.0045*sensitivity
			pitch = math.clamp(pitch+input.Delta.Y*0.0045*sensitivity,-1.15,1.15)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			zoom = math.clamp(zoom-input.Position.Z*2,Config.Camera.MinDistance,Config.Camera.MaxDistance)
		end
	end)
	Input.TouchStarted:Connect(function(touch,processed)
		local camera = workspace.CurrentCamera
		if camera and not processed and not touchLook and touch.Position.X>camera.ViewportSize.X*0.45 then touchLook=touch end
	end)
	Input.TouchMoved:Connect(function(touch)
		if touch~=touchLook then return end
		local sensitivity=Preferences.get("CameraSensitivity")
		yaw -= touch.Delta.X*0.0045*sensitivity
		pitch = math.clamp(pitch+touch.Delta.Y*0.0045*sensitivity,-1.15,1.15)
	end)
	Input.TouchEnded:Connect(function(touch) if touch==touchLook then touchLook=nil end end)
end

function Camera.step(root,dt)
	local camera = workspace.CurrentCamera
	if not camera then return end
	local targetUp = Surface.up(root.Position)
	if lastRoot~=root or (position and (position-root.Position).Magnitude>100) then
		lastRoot,up,position = root,targetUp,nil
		forward = Surface.forward(root.CFrame.LookVector,up)
	end
	local axis = up:Cross(targetUp)
	local rotation = CFrame.identity
	if axis.Magnitude>1e-5 then
		rotation = CFrame.fromAxisAngle(axis.Unit,math.acos(math.clamp(up:Dot(targetUp),-1,1))*(1-math.exp(-dt*12)))
	elseif up:Dot(targetUp)<0 then
		rotation = CFrame.fromAxisAngle(forward,math.min(math.pi,dt*12))
	end
	up = rotation:VectorToWorldSpace(up).Unit
	forward = Surface.forward(rotation:VectorToWorldSpace(forward),up)
	if Input.GamepadEnabled then
		for _, input in Input:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode==Enum.KeyCode.Thumbstick2 and input.Position.Magnitude>0.15 then
				local sensitivity=Preferences.get("CameraSensitivity")
				yaw -= input.Position.X*dt*2*sensitivity
				pitch = math.clamp(pitch-input.Position.Y*dt*2*sensitivity,-1.15,1.15)
			end
		end
	end
	forward = CFrame.fromAxisAngle(up,yaw):VectorToWorldSpace(forward)
	yaw = 0
	local focus = root.Position+up*1.4
	local look = forward*math.cos(pitch)-up*math.sin(pitch)
	local desired = focus-look*zoom
	if rayCharacter~=root.Parent then
		rayCharacter=root.Parent
		ray.FilterDescendantsInstances={rayCharacter}
	end
	local hit = workspace:Raycast(focus,desired-focus,ray)
	if hit then desired=hit.Position+hit.Normal*0.6 end
	position = if position then position:Lerp(desired,1-math.exp(-dt*Config.Camera.Response)) else desired
	local obstruction = workspace:Raycast(focus,position-focus,ray)
	if obstruction then position=obstruction.Position+obstruction.Normal*0.6 end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position,focus,up)
	camera.Focus = CFrame.new(focus)
end

return Camera
