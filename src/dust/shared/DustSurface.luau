local Moon = game:GetService("ReplicatedStorage").DustfallMoon
local Planet = require(Moon.PlanetConfig)
local Height = require(Moon.PlanetHeight)
local Utilities = require(Moon.PlanetSurfaceUtilities)
local Config = require(script.Parent.DustConfig)
local Surface = {}

function Surface.depth(direction)
	return math.clamp(Config.MeanDepth+Utilities.noise(direction,47,3.4)*0.30,Config.MinDepth,Config.MaxDepth)
end

function Surface.analytic(direction)
	return Planet.Center+direction*Height.sample(direction)
end

function Surface.ground(direction)
	local hit=Utilities.raycast(direction)
	if hit then return hit.Position,hit.Normal,true end
	-- Distant streaming gaps may not yet have native terrain available. Near
	-- geometry is refreshed as the player approaches; never modify the terrain.
	return Surface.analytic(direction),direction,false
end

function Surface.sample(direction)
	local ground,normal,native=Surface.ground(direction)
	return ground+normal*Surface.depth(direction),ground,normal,native
end

return Surface
