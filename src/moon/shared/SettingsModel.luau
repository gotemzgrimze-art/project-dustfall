-- Small client preference model. Values are intentionally not profile data.
local Model={}
Model.Definitions={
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
	if definition.Format=="boolean" then return value==true end
	if type(value)~="number" or value~=value or math.abs(value)==math.huge then return definition.Default end
	local bounded=math.clamp(value,definition.Min,definition.Max)
	local steps=math.floor((bounded-definition.Min)/definition.Step+.5)
	return math.clamp(definition.Min+steps*definition.Step,definition.Min,definition.Max)
end

function Model.adjust(key,value,direction)
	local definition=Model.Definitions[key]
	if not definition or definition.Format=="boolean" then return nil end
	if direction~=1 and direction~=-1 then return nil end
	return Model.normalize(key,Model.normalize(key,value)+definition.Step*direction)
end

function Model.format(key,value)
	local definition=Model.Definitions[key]
	if not definition then return "—" end
	value=Model.normalize(key,value)
	if definition.Format=="boolean" then return if value then "ON" else "OFF" end
	if definition.Format=="percent" then return string.format("%d%%",math.floor(value*100+.5)) end
	return string.format("%.2fx",value)
end

return Model
