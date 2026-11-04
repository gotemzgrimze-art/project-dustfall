local Moon = game:GetService("ReplicatedStorage").DustfallMoon
local Planet = require(Moon.PlanetConfig)
local Height = require(Moon.PlanetHeight)
local Utilities = require(Moon.PlanetSurfaceUtilities)
local Config = require(script.Parent.DustConfig)
local Surface = {}

function Surface.depth(direction)
	-- Zero-mean bounded variation: 0.4–0.9 around a 0.65 average.
	return math.clamp(Config.MeanDepth+Utilities.noise(direction,47,3.4)*0.25,Config.MinDepth,Config.MaxDepth)
end

function Surface.analytic(direction)
	return Planet.Center+direction*Height.sample(direction)
end

function Surface.sample(direction)
	local hit=Utilities.raycast(direction)
	if hit then return hit.Position+hit.Normal*Surface.depth(direction),hit.Position,hit.Normal,true end
	-- Distant streaming gaps may not yet have native terrain available. Near
	-- geometry is refreshed as the player approaches; never modify the terrain.
	local ground=Surface.analytic(direction)
	return ground+direction*Surface.depth(direction),ground,direction,false
end

return Surface
