local GuiService=game:GetService("GuiService")
local Input=game:GetService("UserInputService")
local Theme={
	Colors={
		Tint=Color3.fromRGB(169,197,209),Deep=Color3.fromRGB(29,44,61),
		White=Color3.fromRGB(243,250,255),Cyan=Color3.fromRGB(149,224,192),
		Secondary=Color3.fromRGB(207,220,229),Coins=Color3.fromRGB(255,213,138),
		Warning=Color3.fromRGB(246,184,93),
	},
	Transparency=0.10,Radius=16,ButtonRadius=12,Border=1,
	Animation={Hover=0.12,Value=0.24,Menu=0.15},
	Overrides={Opaque=false,ReducedMotion=false,SimpleEffects=false,EffectsQuality="Auto"},
}
local changed=Instance.new("BindableEvent")
Theme.Changed=changed.Event
local function read(object,key,fallback)
	local ok,value=pcall(function() return object[key] end)
	return if ok then value else fallback
end

function Theme.preferences()
	local preferred=read(GuiService,"PreferredTransparency",1)
	local reduced=read(GuiService,"ReducedMotionEnabled",false)
	local low=Input.TouchEnabled and not Input.KeyboardEnabled
	local ok,quality=pcall(function() return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value end)
	if ok and quality>0 then low=quality<=3 end
	local qualityName=Theme.Overrides.EffectsQuality
	if qualityName=="Auto" then qualityName=if low then "Low" elseif ok and quality>=7 then "High" else "Medium" end
	return {
		transparency=if Theme.Overrides.Opaque then 0 else math.clamp(preferred,0,1),
		reducedMotion=reduced or Theme.Overrides.ReducedMotion,
		simple=qualityName=="Low" or Theme.Overrides.SimpleEffects,
		quality=qualityName,
	}
end

function Theme.setOverride(name,value)
	assert(Theme.Overrides[name]~=nil and name~="EffectsQuality","Unknown UI preference")
	Theme.Overrides[name]=value==true
	changed:Fire()
end

function Theme.setEffectsQuality(value)
	assert(value=="Auto" or value=="Low" or value=="Medium" or value=="High","Unknown effects quality")
	Theme.Overrides.EffectsQuality=value
	changed:Fire()
end

function Theme.duration(value)
	local policy=Theme.preferences()
	return if policy.reducedMotion or policy.simple then 0 else value
end

for _,name in {"PreferredTransparency","ReducedMotionEnabled"} do
	pcall(function() GuiService:GetPropertyChangedSignal(name):Connect(function() changed:Fire() end) end)
end
pcall(function()
	UserSettings():GetService("UserGameSettings"):GetPropertyChangedSignal("SavedQualityLevel"):Connect(function() changed:Fire() end)
end)

return Theme
