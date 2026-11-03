local Config = require(game:GetService("ReplicatedStorage").Dustfall.CleaningConfig)
local Inventory = {}
local records = {}

local function replicate(player, record)
	player:SetAttribute("Dust", record.dust)
	player:SetAttribute("DustCapacity", Config.Capacity)
	player:SetAttribute("Credits", record.credits)
end

function Inventory.addPlayer(player)
	if records[player] then return end
	records[player] = {dust = 0, credits = 0}
	replicate(player, records[player])
end

function Inventory.hasRoom(player, amount)
	local record = records[player]
	return record ~= nil and record.dust + amount <= Config.Capacity
end

-- Called only by server code, without yielding during resource transactions.
function Inventory.collect(player, amount)
	if not Inventory.hasRoom(player, amount) then return false end
	local record = records[player]
	record.dust += amount
	replicate(player, record)
	return true
end

function Inventory.sell(player)
	local record = records[player]
	if not record or record.dust == 0 then return end
	record.credits += record.dust * Config.CreditsPerDust
	record.dust = 0
	replicate(player, record)
end

function Inventory.removePlayer(player) records[player] = nil end
return Inventory
