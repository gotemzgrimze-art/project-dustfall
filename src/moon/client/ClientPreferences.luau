local Replicated=game:GetService("ReplicatedStorage")
local Model=require(Replicated.DustfallMoon.SettingsModel)
local Preferences={}
local values={}
local changed=Instance.new("BindableEvent")
Preferences.Changed=changed.Event
for key,definition in Model.Definitions do values[key]=definition.Default end

function Preferences.get(key) return values[key] end
function Preferences.set(key,value)
	local normalized=Model.normalize(key,value)
	if normalized==nil or values[key]==normalized then return false end
	values[key]=normalized
	changed:Fire(key,normalized)
	return true
end
function Preferences.adjust(key,direction)
	local value=Model.adjust(key,values[key],direction)
	return if value~=nil then Preferences.set(key,value) else false
end

return Preferences
