local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.VacuumConfig)
local Inventory={}
local records={}
local locked={}
local capacities={}
local changing={}

local function sync(player)
	player:SetAttribute("Dust",records[player])
	player:SetAttribute("DustCapacity",capacities[player] or Config.Capacity)
end
function Inventory.add(player)
	if records[player]==nil then records[player]=0 end
	sync(player)
end
function Inventory.room(player)
	local capacity=capacities[player] or Config.Capacity
	return if locked[player] or changing[player] then 0 else math.max(0,capacity-(records[player] or capacity))
end
function Inventory.collect(player,units)
	assert(units>=0 and units%1==0 and units<=Inventory.room(player),"Invalid server dust transaction")
	records[player]+=units
	sync(player)
end
function Inventory.beginSale(player)
	if locked[player] or changing[player] or not records[player] or records[player]<=0 then return nil end
	locked[player]=true
	player:SetAttribute("SellingDust",true)
	return records[player]
end
function Inventory.finishSale(player,quantity)
	if records[player]==nil then return false end
	assert(locked[player] and records[player]==quantity,"Inventory changed during a sale")
	records[player]=0
	locked[player]=nil
	player:SetAttribute("SellingDust",false)
	sync(player)
	return true
end
function Inventory.cancelSale(player)
	-- Only for preflight rejection before any persistent transaction is started.
	locked[player]=nil
	player:SetAttribute("SellingDust",false)
end
function Inventory.beginEquipment(player,capacity)
	if locked[player] or changing[player] or records[player]==nil then return false,"Busy" end
	if records[player]>capacity then return false,"SellFirst" end
	changing[player]=true
	player:SetAttribute("EquipmentChanging",true)
	return true
end
function Inventory.isChanging(player) return changing[player]==true end
function Inventory.revokeCapacity(player,capacity)
	if locked[player] or changing[player] or records[player]==nil then return false end
	-- Revocation alone may leave OVERFULL storage. It stays in this same inventory,
	-- cannot collect more, and can be sold normally. Earned dust is never deleted.
	capacities[player]=capacity
	sync(player)
	return true
end
function Inventory.finishEquipment(player,capacity)
	if records[player]==nil then return end
	assert(changing[player] and records[player]<=capacity,"Invalid equipment capacity transition")
	capacities[player]=capacity
	changing[player]=nil
	player:SetAttribute("EquipmentChanging",false)
	sync(player)
end
function Inventory.cancelEquipment(player)
	changing[player]=nil
	player:SetAttribute("EquipmentChanging",false)
end
function Inventory.remove(player) records[player]=nil; locked[player]=nil; capacities[player]=nil; changing[player]=nil end
return Inventory
