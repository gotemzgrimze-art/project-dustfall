local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.VacuumConfig)
local Inventory={}
local records={}

local function sync(player)
	player:SetAttribute("Dust",records[player])
	player:SetAttribute("DustCapacity",Config.Capacity)
end
function Inventory.add(player)
	if records[player]==nil then records[player]=0 end
	sync(player)
end
function Inventory.room(player) return Config.Capacity-(records[player] or Config.Capacity) end
function Inventory.collect(player,units)
	assert(units>=0 and units%1==0 and units<=Inventory.room(player),"Invalid server dust transaction")
	records[player]+=units
	sync(player)
end
function Inventory.discard(player)
	if records[player]==nil then return end
	records[player]=0
	sync(player)
end
function Inventory.remove(player) records[player]=nil end
return Inventory
