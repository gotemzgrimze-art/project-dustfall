-- Shared preference schema. Unknown or invalid fields never enter a profile patch.
local Model={}
local quality={Auto=true,Low=true,Medium=true,High=true}
Model.Definitions={
	Opaque={Default=false,Format="boolean"},
	SimpleEffects={Default=false,Format="boolean"},
	EffectsQuality={Default="Auto",Format="quality"},
	MusicVolume={Default=.8,Min=0,Max=1,Step=.1,Format="percent"},
	EffectsVolume={Default=1,Min=0,Max=1,Step=.1,Format="percent"},
	UIScale={Default=1,Min=.8,Max=1.2,Step=.05,Format="scale"},
	CameraSensitivity={Default=1,Min=.5,Max=1.5,Step=.1,Format="scale"},
	ReducedMotion={Default=false,Format="boolean"},
	NextUnlockVisible={Default=true,Format="boolean"},
}

function Model.normalize(key,value)
	local definition=Model.Definitions[key]
	if not definition then return nil end
	if definition.Format=="quality" then return if quality[value] then value else definition.Default end
	if definition.Format=="boolean" then return value==true end
	if type(value)~="number" or value~=value or math.abs(value)==math.huge then return definition.Default end
	local bounded=math.clamp(value,definition.Min,definition.Max)
	local steps=math.floor((bounded-definition.Min)/definition.Step+.5)
	return math.clamp(definition.Min+steps*definition.Step,definition.Min,definition.Max)
end

local function valid(definition,value)
	if definition.Format=="quality" then return quality[value]==true end
	if definition.Format=="boolean" then return type(value)=="boolean" end
	return type(value)=="number" and value>=definition.Min and value<=definition.Max
end

function Model.read(saved)
	local values={}
	for key,definition in Model.Definitions do
		local v=if type(saved)=="table" then saved[key] else nil
		values[key]=if valid(definition,v) then Model.normalize(key,v) else definition.Default
	end
	return values
end

function Model.patch(values,changes)
	if type(changes)~="table" or not next(changes) then return nil end
	local result=values
	for key,value in changes do
		local definition=Model.Definitions[key]
		if not definition or not valid(definition,value) then return nil end
		local normalized=Model.normalize(key,value)
		if values[key]~=normalized then
			if result==values then result=table.clone(values) end
			result[key]=normalized
		end
	end
	return result
end

function Model.adjust(key,value,direction)
	local definition=Model.Definitions[key]
	if not definition or not definition.Step then return nil end
	if direction~=1 and direction~=-1 then return nil end
	return Model.normalize(key,Model.normalize(key,value)+definition.Step*direction)
end

function Model.format(key,value)
	local definition=Model.Definitions[key]
	if not definition then return "—" end
	value=Model.normalize(key,value)
	if definition.Format=="boolean" then return if value then "ON" else "OFF" end
	if definition.Format=="quality" then return value end
	if definition.Format=="percent" then return string.format("%d%%",math.floor(value*100+.5)) end
	return string.format("%.2fx",value)
end

return Model
