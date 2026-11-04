local Config = require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetLightingConfig)
local Lighting = game:GetService("Lighting")
local Module = {}

function Module.apply()
	Lighting.Brightness = Config.Brightness
	Lighting.Ambient,Lighting.OutdoorAmbient = Config.Ambient,Config.OutdoorAmbient
	Lighting.ExposureCompensation = Config.ExposureCompensation
	Lighting.ClockTime = 0.15 -- Keep the existing stars visible; no day cycle.
	Lighting.GlobalShadows,Lighting.ShadowSoftness = true,Config.ShadowSoftness
	Lighting.EnvironmentDiffuseScale,Lighting.EnvironmentSpecularScale = 0.7,0.35
	Lighting.ColorShift_Top,Lighting.ColorShift_Bottom = Color3.new(),Color3.new()
	-- LightingStyle writes vary by Studio engine version/capability. The rest
	-- of the lighting remains valid if this authoring property is restricted.
	local ok = pcall(function() Lighting.LightingStyle = Config.LightingStyle end)
	if not ok then warn("Dustfall: set LightingStyle=Soft in Studio Properties") end
	-- Preserve the user's existing sky and all six skybox textures verbatim.
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "DustfallSpaceSky"
		sky.CelestialBodiesShown,sky.StarCount = true,5000
		sky.SunAngularSize,sky.MoonAngularSize = 0,0
		sky.Parent = Lighting
	end
	local atmosphere = Lighting:FindFirstChild("DustfallSpaceAtmosphere") or Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Name,atmosphere.Parent = "DustfallSpaceAtmosphere",Lighting
	end
	if atmosphere and atmosphere:IsA("Atmosphere") then
		atmosphere.Density,atmosphere.Haze,atmosphere.Glare = Config.AtmosphereDensity,0.1,0
	end
	local grade = Lighting:FindFirstChild("DustfallNightGrade")
	if grade and grade:IsA("ColorCorrectionEffect") then
		grade.Brightness,grade.Contrast,grade.Saturation = 0,0.04,-0.02
		grade.TintColor = Color3.fromRGB(245,248,255)
	end
end

return Module
