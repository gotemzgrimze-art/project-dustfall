local Model={}

local function number(value)
	return typeof(value)=="number" and value==value and math.abs(value)<math.huge
end

function Model.values(attributes,toolName,moonProgress)
	local credits=attributes.Credits
	local dust,capacity=attributes.Dust,attributes.DustCapacity
	local storage=number(dust) and number(capacity) and capacity>0 and dust>=0
	local zone=attributes.ZoneCleaningPercent
	local zoneAvailable=number(zone)
	local progress=if zoneAvailable then math.clamp(zone/100,0,1) elseif number(moonProgress) then math.clamp(moonProgress,0,1) else nil
	return {
		credits=if number(credits) then string.format("%s",math.floor(credits)) else "—",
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
