local Shared = game:GetService("ReplicatedStorage").Dustfall
local Config = require(Shared.Config)
local Inventory = require(script.Parent.InventoryService)
local Sell = {}

function Sell.start(moon)
	local center = moon.Surface.Position
	local up = Vector3.new(13,Config.Radius,0).Unit
	local terminal = Instance.new("Part")
	terminal.Name = "TestDustDepot"
	terminal.Size = Vector3.new(3,4,2)
	local position = center+up*(Config.Radius+2)
	terminal.CFrame = CFrame.lookAt(position,position+Vector3.zAxis,up)
	terminal.Color = Color3.fromRGB(93,212,208)
	terminal.Material = Enum.Material.Neon
	terminal.Anchored = true
	terminal.CanCollide, terminal.CanTouch, terminal.CanQuery = false,false,false
	terminal.Parent = moon
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Sell dust • 2 Credits each"
	prompt.ObjectText = "Test Dust Depot"
	prompt.MaxActivationDistance = 9
	prompt.HoldDuration = 0.25
	prompt.RequiresLineOfSight = false
	prompt.Parent = terminal
	local lastSale = {}
	game:GetService("Players").PlayerRemoving:Connect(function(player) lastSale[player] = nil end)
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local owner = moon:GetAttribute("OwnerUserId")
		if owner ~= nil and owner ~= player.UserId then return end
		if not root or not humanoid or humanoid.Health <= 0 then return end
		if (root.Position-terminal.Position).Magnitude > 9 then return end
		local now = os.clock()
		if now-(lastSale[player] or 0) < 0.4 then return end
		lastSale[player] = now
		-- Only the interacting player's server inventory is exchanged.
		Inventory.sell(player)
	end)
end
return Sell
