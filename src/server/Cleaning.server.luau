local Players = game:GetService("Players")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Dustfall")
local Inventory = require(script.Parent.InventoryService)

Players.PlayerAdded:Connect(Inventory.addPlayer)
Players.PlayerRemoving:Connect(Inventory.removePlayer)
for _, player in Players:GetPlayers() do Inventory.addPlayer(player) end

local intent = Instance.new("RemoteEvent")
intent.Name = "VacuumIntent"
intent.Parent = shared
local effects = Instance.new("RemoteEvent")
effects.Name = "DustCollected"
effects.Parent = shared

-- Wait for the existing Phase 1 world builder; do not regenerate the world.
local moon = workspace:WaitForChild("DustfallPrototype"):WaitForChild("Moon")
moon:WaitForChild("Surface")
require(script.Parent.DustService).start(moon,effects)
require(script.Parent.SellService).start(moon)
require(script.Parent.VacuumService).start(intent)
