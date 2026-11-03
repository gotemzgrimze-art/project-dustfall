local Shared = game:GetService("ReplicatedStorage").Dustfall
local Config = require(Shared.CleaningConfig)
local Inventory = require(script.Parent.InventoryService)
local Dust = {}
local records = {}
local moon
local effects

function Dust.start(planet, effectRemote)
	moon, effects = planet, effectRemote
	records = require(script.Parent.DustGenerator).generate(planet)
end

function Dust.canClean(player)
	if not moon or not moon.Parent then return false end
	local owner = moon:GetAttribute("OwnerUserId")
	-- The Phase 1 test planet is shared. Owned planets default to private.
	return owner == nil or owner == player.UserId or moon:GetAttribute("AllowVisitorCleaning") == true
end

function Dust.collectNearest(player, nozzle)
	if not Dust.canClean(player) or not Inventory.hasRoom(player,Config.PatchValue) then return false end
	local nearest, best = nil, Config.Radius
	local position = nozzle.WorldPosition
	local forward = nozzle.WorldCFrame.LookVector
	for patch in records do
		if not patch.Parent then records[patch] = nil; continue end
		local offset = patch.Position-position
		local distance = offset.Magnitude
		if distance <= best and offset:Dot(forward) >= -0.4 then nearest, best = patch,distance end
	end
	if not nearest then return false end
	local value = records[nearest]
	-- No yields between availability, inventory credit, and deletion. Another
	-- player can never collect the same authoritative record twice.
	if not value or not Inventory.collect(player,value) then return false end
	local position = nearest.Position
	records[nearest] = nil
	nearest:Destroy()
	effects:FireAllClients(position,player.UserId)
	return true
end

return Dust
