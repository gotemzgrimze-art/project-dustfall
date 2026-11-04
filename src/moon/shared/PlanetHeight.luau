local Config = require(script.Parent.PlanetConfig)
local Surface = require(script.Parent.PlanetSurfaceUtilities)
local Regions = require(script.Parent.PlanetRegionGenerator)
local Craters = require(script.Parent.CraterGenerator)
local Height = {}

function Height.sample(direction)
	local first,second,blend = Regions.sample(direction)
	local roughness = Regions.Definitions[first].Roughness*(1-blend)+Regions.Definitions[second].Roughness*blend
	local broad = Surface.noise(direction,5,0.7)*Config.Radius*0.018
	local hills = Surface.noise(direction,21,2.3)*Config.Radius*0.006*roughness
	local detail = Surface.noise(direction,65,4.9)*Config.Radius*0.0018
	local highland = math.max(0,direction:Dot(Regions.Definitions[4].Direction))^6*Config.Radius*0.016
	local angle = math.acos(math.clamp(direction:Dot(Config.SpawnDirection.Unit),-1,1))
	local blendCap = Surface.smooth(Config.SmoothCapAngle*0.65,Config.SmoothCapAngle,angle)
	local displacement = (broad+hills+detail+highland+Craters.displacement(direction))*blendCap
	local limit = Config.Radius*Config.Terrain.HeightLimitFraction
	return Config.Radius+math.clamp(displacement,-limit+8,limit-8)
end

return Height
