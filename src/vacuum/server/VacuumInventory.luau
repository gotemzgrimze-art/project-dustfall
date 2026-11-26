local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.VacuumConfig)
local Inventory={}
local records={}
local locked={}

local function sync(player)
	player:SetAttribute("Dust",records[player])
	player:SetAttribute("DustCapacity",Config.Capacity)
end
function Inventory.add(player)
	if records[player]==nil then records[player]=0 end
	sync(player)
end
function Inventory.room(player)
	return if locked[player] then 0 else Config.Capacity-(records[player] or Config.Capacity)
end
function Inventory.collect(player,units)
	assert(units>=0 and units%1==0 and units<=Inventory.room(player),"Invalid server dust transaction")
	records[player]+=units
	sync(player)
end
function Inventory.beginSale(player)
	if locked[player] or not records[player] or records[player]<=0 then return nil end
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
function Inventory.remove(player) records[player]=nil; locked[player]=nil end
return Inventory
