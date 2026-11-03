-- Project Dustfall: permanent night-space environment.
-- The physical Cartoon Moon is the playable world, so Roblox's decorative
-- sun and moon are deliberately hidden while the Sky still renders stars.

local Lighting = game:GetService("Lighting")

local function getOrCreate(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing then
		if existing.ClassName == className then
			return existing
		end
		existing:Destroy()
	end

	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

-- Crisp, readable night lighting. ClockTime is reapplied so the game cannot
-- drift into daytime if a place file previously had time progression enabled.
Lighting.ClockTime = 0.15
Lighting.Brightness = 1.35
Lighting.ExposureCompensation = -0.2
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.22
Lighting.Ambient = Color3.fromRGB(20, 24, 39)
Lighting.OutdoorAmbient = Color3.fromRGB(40, 48, 72)
Lighting.ColorShift_Top = Color3.fromRGB(5, 9, 20)
Lighting.ColorShift_Bottom = Color3.fromRGB(2, 4, 10)
Lighting.EnvironmentDiffuseScale = 0.32
Lighting.EnvironmentSpecularScale = 0.48

local sky = getOrCreate("Sky", "DustfallSpaceSky") :: Sky
sky.CelestialBodiesShown = false
sky.StarCount = 5000

-- Very thin haze softens distant silhouettes without making space look foggy.
local atmosphere = getOrCreate("Atmosphere", "DustfallSpaceAtmosphere") :: Atmosphere
atmosphere.Density = 0.055
atmosphere.Offset = 0.18
atmosphere.Color = Color3.fromRGB(112, 128, 166)
atmosphere.Decay = Color3.fromRGB(10, 14, 28)
atmosphere.Glare = 0
atmosphere.Haze = 0.45

local color = getOrCreate("ColorCorrectionEffect", "DustfallNightGrade") :: ColorCorrectionEffect
color.Brightness = -0.025
color.Contrast = 0.12
color.Saturation = -0.08
color.TintColor = Color3.fromRGB(214, 224, 255)

local bloom = getOrCreate("BloomEffect", "DustfallStarBloom") :: BloomEffect
bloom.Intensity = 0.18
bloom.Size = 20
bloom.Threshold = 1.75
