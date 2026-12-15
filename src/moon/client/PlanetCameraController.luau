local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Input = game:GetService("UserInputService")
local Preferences=require(script.Parent.ClientPreferences)
local Camera = {}
local lastRoot,focus,distance,rayCharacter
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
		touchLook=nil
		yaw=0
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
	local targetFocus = root.Position+targetUp*1.4
	if lastRoot~=root or (targetFocus-focus).Magnitude>100 then
		lastRoot,up,focus,distance = root,targetUp,targetFocus,zoom
		forward = Surface.forward(root.CFrame.LookVector,up)
	else
		-- Small per-frame arcs can round the dot product to one. The cross
		-- magnitude keeps the actual turn even on high refresh displays.
		local axis = up:Cross(targetUp)
		if axis.Magnitude>1e-7 then
			local angle = math.atan2(axis.Magnitude,up:Dot(targetUp))
			forward = CFrame.fromAxisAngle(axis.Unit,angle):VectorToWorldSpace(forward)
		end
		up = targetUp
		forward = Surface.forward(forward,up)
		-- Filter the pivot, never the aim. Limit radial lag on jumps and
		-- tangent lag during sharp corrections so the rig stays centered.
		local errorVector = focus-targetFocus
		local tangent = Surface.tangent(errorVector,up)
		local radial = errorVector:Dot(up)*math.exp(-dt*Config.Camera.Response)
		local lag = tangent*math.exp(-dt*Config.Camera.Response*2)
		if lag.Magnitude>0.65 then lag=lag.Unit*0.65 end
		focus = targetFocus+lag+up*math.clamp(radial,-0.55,0.55)
	end
	if Input.GamepadEnabled then
		for _, input in Input:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode==Enum.KeyCode.Thumbstick2 and input.Position.Magnitude>0.15 then
				local sensitivity=Preferences.get("CameraSensitivity")
				-- Remap the live stick range so a small aim correction starts
				-- at zero velocity instead of jumping to 15% turn speed.
				local magnitude=input.Position.Magnitude
				local rate=math.clamp((magnitude-.15)/.85,0,1)/magnitude*math.min(dt,.1)*2*sensitivity
				yaw -= input.Position.X*rate
				pitch = math.clamp(pitch-input.Position.Y*rate,-1.15,1.15)
			end
		end
	end
	forward = CFrame.fromAxisAngle(up,yaw):VectorToWorldSpace(forward)
	yaw = 0
	local look = forward*math.cos(pitch)-up*math.sin(pitch)
	if rayCharacter~=root.Parent then
		rayCharacter=root.Parent
		ray.FilterDescendantsInstances={rayCharacter}
	end
	-- Keep the boom on the requested axis even beside slanted walls.
	-- Collapse immediately for obstruction, ease back out as it clears.
	distance += (zoom-distance)*(1-math.exp(-dt*Config.Camera.Response))
	local hit = workspace:Raycast(focus,-look*math.max(distance,zoom),ray)
	if hit then distance=math.min(distance,math.max(0.05,(hit.Position-focus).Magnitude-0.6)) end
	local position = focus-look*distance
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position,focus,up)
	camera.Focus = CFrame.new(focus)
end

return Camera
