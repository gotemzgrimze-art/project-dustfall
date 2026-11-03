local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("Dustfall")
local Config = require(shared.Config)
local Math = require(shared.PlanetMath)
local remote = shared:WaitForChild("MovementInput")
local controls = require(player.PlayerScripts:WaitForChild("PlayerModule")):GetControls()

local gui = Instance.new("ScreenGui")
gui.Name = "DustfallMovementHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local status = Instance.new("TextLabel")
status.Size = UDim2.new(0.85,0,0,84)
status.Position = UDim2.new(0.075,0,0,12)
status.BackgroundColor3 = Color3.fromRGB(11,16,32)
status.BackgroundTransparency = 0.18
status.TextColor3 = Color3.fromRGB(232,237,240)
status.Font = Enum.Font.GothamMedium
status.TextSize = 16
status.TextWrapped = true
status.Parent = gui
Instance.new("UICorner", status).CornerRadius = UDim.new(0,12)
local chargeStart = nil
local yaw, pitch, zoom = 0, 0.28, 20
local viewUp, forward = Vector3.yAxis, -Vector3.zAxis
local lastRoot = nil
local cameraPosition = nil
local inputClock = 0

local function jump(_, state)
	if state == Enum.UserInputState.Begin then
		if not UserInputService:GetFocusedTextBox() then
			chargeStart = os.clock()
			remote:FireServer("Charge")
		end
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		chargeStart = nil
		remote:FireServer("Release")
	end
	return Enum.ContextActionResult.Sink
end
ContextActionService:BindActionAtPriority("DustfallJump", jump, true, 3000, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
ContextActionService:SetTitle("DustfallJump", "Hold Jump")
ContextActionService:SetPosition("DustfallJump", UDim2.new(1,-150,1,-160))

UserInputService.InputChanged:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			yaw -= input.Delta.X * 0.005
			pitch = math.clamp(pitch + input.Delta.Y * 0.005,-1.1,1.1)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		zoom = math.clamp(zoom - input.Position.Z*2,8,38)
	end
end)
UserInputService.TouchMoved:Connect(function(touch, processed)
	if not processed and touch.Position.X > workspace.CurrentCamera.ViewportSize.X*0.45 then
		yaw -= touch.Delta.X*0.005
		pitch = math.clamp(pitch + touch.Delta.Y*0.005,-1.1,1.1)
	end
end)

RunService:BindToRenderStep("DustfallMovement", Enum.RenderPriority.Camera.Value+1, function(dt)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		chargeStart = nil
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then return end
	if lastRoot ~= root then
		lastRoot = root
		viewUp, forward, cameraPosition = Vector3.yAxis, -Vector3.zAxis, nil
	end
	local source = root:GetAttribute("PlanetIndex") or 1
	local targetUp = Math.unit(root.Position-Config.Centers[source],viewUp)
	-- Avoid a zero vector when the old and new normals are nearly opposite.
	local rotation = CFrame.identity
	local axis = viewUp:Cross(targetUp)
	if axis.Magnitude > 0.0001 then
		rotation = CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(viewUp:Dot(targetUp),-1,1))*(1-math.exp(-dt*7)))
	elseif viewUp:Dot(targetUp) < 0 then
		rotation = CFrame.fromAxisAngle(forward, math.min(dt*7,math.pi))
	end
	viewUp = rotation:VectorToWorldSpace(viewUp).Unit
	forward = Math.forward(rotation:VectorToWorldSpace(forward), viewUp)
	if yaw ~= 0 then
		forward = CFrame.fromAxisAngle(viewUp,yaw):VectorToWorldSpace(forward)
		yaw = 0
	end
	local gamepad = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	for _, input in gamepad do
		if input.KeyCode == Enum.KeyCode.Thumbstick2 and input.Position.Magnitude > 0.15 then
			forward = CFrame.fromAxisAngle(viewUp,-input.Position.X*dt*2):VectorToWorldSpace(forward)
			pitch = math.clamp(pitch-input.Position.Y*dt*2,-1.1,1.1)
		end
	end
	local right = forward:Cross(viewUp).Unit
	local look = forward*math.cos(pitch)-viewUp*math.sin(pitch)
	local focus = root.Position+viewUp*1.5
	local desired = focus-look*zoom
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = {character}
	local hit = workspace:Raycast(focus,desired-focus,ray)
	if hit then desired = hit.Position+hit.Normal*0.7 end
	cameraPosition = if cameraPosition and (cameraPosition-desired).Magnitude < 60
		then cameraPosition:Lerp(desired,1-math.exp(-dt*18)) else desired
	-- Recheck after smoothing so the smoothing path cannot cut through a sphere.
	local obstruction = workspace:Raycast(focus,cameraPosition-focus,ray)
	if obstruction then cameraPosition = obstruction.Position+obstruction.Normal*0.7 end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(cameraPosition,focus,viewUp)
	camera.Focus = CFrame.new(focus)
	local move = controls:GetMoveVector()
	local worldMove = right*move.X-forward*move.Z
	if UserInputService:GetFocusedTextBox() then worldMove = Vector3.zero end
	inputClock += dt
	if inputClock >= 1/20 then
		inputClock = 0
		remote:FireServer("Input",worldMove,look)
	end
	local power = if chargeStart then math.clamp((os.clock()-chargeStart)/Config.ChargeTime,0,1) else 0
	status.Text = string.format("DUSTFALL • %s • %s\nWASD / stick: move • Right-drag / swipe: look • Tap Jump: hop • Hold/release: launch\nCharge: %d%% • Aim toward the other planet before launching", if source==1 then "Moon" else "Test Moon", if root:GetAttribute("Grounded") then "Grounded" else "In flight",math.floor(power*100))
end)
