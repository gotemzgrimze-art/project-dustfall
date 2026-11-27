local Model={}

local function number(value)
	return typeof(value)=="number" and value==value and math.abs(value)<math.huge
end

function Model.values(attributes,toolName,moonProgress,coinRate)
	local coins=attributes.Coins
	local dust,capacity=attributes.Dust,attributes.DustCapacity
	local storage=number(dust) and number(capacity) and capacity>0 and dust>=0
	local zone=attributes.ZoneCleaningPercent
	local zoneAvailable=number(zone)
	local progress=if zoneAvailable then math.clamp(zone/100,0,1) elseif number(moonProgress) then math.clamp(moonProgress,0,1) else nil
	return {
		coins=if number(coins) then string.format("%s",math.floor(coins)) else "—",
		canSell=storage and dust>0 and attributes.CoinsReady==true and attributes.SellingDust~=true and attributes.EquipmentChanging~=true,
		earnings=if storage then math.floor(dust*(coinRate or 1)) else 0,
		selling=attributes.SellingDust==true,
		storage=if storage then string.format("%d / %d",math.floor(dust),math.floor(capacity)) else "— / —",
		storageRatio=if storage then math.clamp(dust/capacity,0,1) else nil,
		full=storage and dust>=capacity,
		tool=toolName or "No vacuum equipped",
		progress=progress,
		progressTitle=if zoneAvailable then "ZONE CLEANING" elseif number(moonProgress) then "MOON CLEANING" else "ZONE CLEANING",
		progressText=if number(progress) then string.format("%.1f%%",progress*100) else "—",
	}
end

return Model
