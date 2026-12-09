local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.VacuumConfig)
local Inventory={}
local records={}
local locked={}
local capacities={}
local changing={}
local totals={}
local revision={}
local function changed(player) revision[player]=(revision[player] or 0)+1 end
function Inventory.snapshot(player)
 local state=totals[player]
 return state and table.clone(state),revision[player] or 0
end
function Inventory.restore(player,source)
 if records[player]==nil then return end
 assert(type(source)=="table" and source.version==1 and source.collected>=source.sold,"Invalid saved inventory")
 totals[player]=table.clone(source)
 records[player]=source.collected-source.sold
 revision[player]=0
 player:SetAttribute("Dust",records[player])
end

local function sync(player)
	player:SetAttribute("Dust",records[player])
	player:SetAttribute("DustCapacity",capacities[player] or Config.Capacity)
end
function Inventory.add(player)
	if records[player]==nil then records[player]=0;totals[player]={version=1,collected=0,sold=0};revision[player]=0 end
	sync(player)
end
function Inventory.room(player)
	local capacity=capacities[player] or Config.Capacity
	return if locked[player] or changing[player] then 0 else math.max(0,capacity-(records[player] or capacity))
end
function Inventory.isFull(player)
	local current=records[player]
	return current~=nil and current>=(capacities[player] or Config.Capacity)
end
function Inventory.collect(player,units)
	assert(units>=0 and units%1==0 and units<=Inventory.room(player),"Invalid server dust transaction")
	records[player]+=units
	totals[player].collected+=units;changed(player)
	sync(player)
end
-- Administrative storage adjustments are inventory accounting only. They do
-- not invoke dust removal, XP, Clean Score, missions, or event objectives.
function Inventory.adminSet(player,amount)
 if locked[player] or changing[player] or records[player]==nil then return false,"Busy" end
 local capacity=capacities[player] or Config.Capacity
 if type(amount)~="number" or amount%1~=0 or amount<0 or amount>capacity then return false,"InvalidAmount" end
 local delta=amount-records[player]
 if delta>0 then totals[player].collected+=delta
 elseif delta<0 then totals[player].sold-=delta end -- Discarded, never rewarded.
 records[player]=amount;changed(player);sync(player)
 return true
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
	totals[player].sold+=quantity;changed(player)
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
function Inventory.increaseCapacity(player,capacity)
	if records[player]==nil then return false end
	capacities[player]=math.max(capacities[player] or Config.Capacity,capacity)
	-- Expansion changes neither the locked amount nor the transaction state.
	player:SetAttribute("DustCapacity",capacities[player])
	return true
end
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
function Inventory.remove(player) records[player]=nil; locked[player]=nil; capacities[player]=nil; changing[player]=nil;totals[player]=nil;revision[player]=nil end
return Inventory
