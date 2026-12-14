local Input = game:GetService("UserInputService")
local StarterPlayer = game:GetService("StarterPlayer")
local MoveInput = {}

local function findAction(owner)
	local contexts = owner and owner:FindFirstChild("InputContexts")
	local character = contexts and contexts:FindFirstChild("CharacterContext")
	local action = character and character:FindFirstChild("MoveAction")
	if action and action:IsA("InputAction") and action.Type == Enum.InputActionType.Direction2D and character.Enabled and action.Enabled then
		return action
	end
end

-- The recovery stick occupies the left side. The camera already owns right-side drags.
local function touchStick()
	local touch, origin
	local value = Vector3.zero
	local function reset()
		touch, origin, value = nil, nil, Vector3.zero
	end
	Input.TouchStarted:Connect(function(input, processed)
		local camera = workspace.CurrentCamera
		if not processed and not touch and camera and input.Position.X < camera.ViewportSize.X * 0.45 then
			touch, origin = input, input.Position
		end
	end)
	Input.TouchMoved:Connect(function(input)
		if input == touch then
			local offset = (input.Position - origin) / 60
			value = Vector3.new(offset.X, 0, offset.Y)
			if value.Magnitude > 1 then value = value.Unit end
		end
	end)
	Input.TouchEnded:Connect(function(input)
		if input == touch then reset() end
	end)
	Input.WindowFocusReleased:Connect(reset)
	return function() return value end
end

local function down(first, second)
	return if Input:IsKeyDown(first) or Input:IsKeyDown(second) then 1 else 0
end

function MoveInput.start(player)
	local readTouch = touchStick()
	local action, legacyModule, controls
	local nextCheck = 0
	local function discover()
		local scripts = player:FindFirstChild("PlayerScripts")
		local candidate = scripts and scripts:FindFirstChild("PlayerModule")
		action = findAction(player) or findAction(candidate) or findAction(StarterPlayer:FindFirstChild("PlayerModule"))
		if candidate == legacyModule then return end
		legacyModule, controls = candidate, nil
		if candidate and candidate:IsA("ModuleScript") then
			-- A custom module can yield inside require or GetControls. Keep both off the startup path.
			task.spawn(function()
				local ok, result = pcall(function()
					local api = require(candidate)
					if type(api) == "table" and type(api.GetControls) == "function" then
						return api:GetControls()
					end
				end)
				if ok and legacyModule == candidate and type(result) == "table" and type(result.GetMoveVector) == "function" then
					controls = result
				end
			end)
		end
	end

	return function()
		if os.clock() >= nextCheck then
			nextCheck = os.clock() + 0.5
			discover()
		end
		if action and action.Parent and action.Enabled and action.Parent.Enabled then
			local state = action:GetState()
			return Vector3.new(state.X, 0, -state.Y)
		end
		if controls then
			local ok, value = pcall(controls.GetMoveVector, controls)
			if ok and typeof(value) == "Vector3" then return value end
			controls = nil
		end
		local x = down(Enum.KeyCode.D, Enum.KeyCode.Right) - down(Enum.KeyCode.A, Enum.KeyCode.Left)
		local z = down(Enum.KeyCode.S, Enum.KeyCode.Down) - down(Enum.KeyCode.W, Enum.KeyCode.Up)
		local keys = Vector3.new(x, 0, z)
		if keys.Magnitude > 0 then return keys.Unit end
		if Input.GamepadEnabled then
			for _, stick in Input:GetGamepadState(Enum.UserInputType.Gamepad1) do
				if stick.KeyCode == Enum.KeyCode.Thumbstick1 and stick.Position.Magnitude > 0.12 then
					return Vector3.new(stick.Position.X, 0, -stick.Position.Y)
				end
			end
		end
		return readTouch()
	end
end

return MoveInput
