-- Retro Lunar Workshop. Keep the module path stable for existing controller lookups.
local GuiService=game:GetService("GuiService")
local Input=game:GetService("UserInputService")
local rgb=Color3.fromRGB
local Theme={
	Colors={
		Cream=rgb(241,226,198), Ink=rgb(41,60,73), Paper=rgb(255,249,233),
		Teal=rgb(56,159,168), Amber=rgb(231,171,70), Rust=rgb(200,103,80), Leaf=rgb(132,185,139),
		Biscuit=rgb(224,196,156), Rim=rgb(160,122,85), Well=rgb(235,215,180),
		White=rgb(255,255,255), Secondary=rgb(67,79,81),
		Link=rgb(17,92,98), Ochre=rgb(124,69,12), Warning=rgb(146,53,40),
		Action=rgb(24,103,107), Success=rgb(46,99,69), Close=rgb(154,60,44),
		Hover=rgb(53,85,99), Inactive=rgb(86,99,104), Track=rgb(80,69,55),
		-- Map and world effect callers use these paint colors.
		Deep=rgb(41,60,73), Cyan=rgb(56,159,168), Coins=rgb(231,171,70),
	},
	Radius=23,ButtonRadius=21,Border=2,
	Animation={Hover=.12,Value=.22,Menu=.16},
	Overrides={Opaque=false,ReducedMotion=false,SimpleEffects=false,EffectsQuality="Auto"},
}
function Theme.font(display)
	return if display then Enum.Font.FredokaOne else Enum.Font.BuilderSansMedium
end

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
