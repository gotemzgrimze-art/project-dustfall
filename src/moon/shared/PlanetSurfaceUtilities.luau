local Config = require(script.Parent.PlanetConfig)
local Surface = {}

function Surface.characterOffset(character,root,humanoid)
	local leg=character:FindFirstChild("Left Leg")
	return root.Size.Y/2+humanoid.HipHeight+(if leg then leg.Size.Y else 0)
end

function Surface.unit(vector, fallback)
	return if vector.Magnitude > 1e-6 then vector.Unit else fallback
end

function Surface.up(position)
	return Surface.unit(position-Config.Center,Config.SpawnDirection.Unit)
end

function Surface.tangent(vector, up)
	return vector-up*vector:Dot(up)
end

function Surface.forward(vector, up)
	local direction = Surface.tangent(vector,up)
	if direction.Magnitude < 1e-4 then
		direction = up:Cross(if math.abs(up.X) < 0.8 then Vector3.xAxis else Vector3.zAxis)
	end
	return direction.Unit
end

function Surface.frame(position, up, forward)
	return CFrame.lookAt(position,position+Surface.forward(forward or -Vector3.zAxis,up),up)
end

function Surface.smooth(a, b, value)
	local t = math.clamp((value-a)/(b-a),0,1)
	return t*t*(3-2*t)
end

-- Smooth deterministic multi-frequency directional noise, identical on server,
-- clients and the standalone verification harness; no external noise library.
function Surface.noise(v, frequency, phase)
	local x,y,z = v.X*frequency,v.Y*frequency,v.Z*frequency
	return (math.sin(x+phase)*math.cos(y*1.13-phase)*math.sin(z*0.91+1.7)
		+0.5*math.cos(x*1.87-y*0.77+phase)*math.sin(z*1.71+y*0.61))/1.5
end

local terrainRay,rayTerrain
function Surface.raycast(direction)
	local terrain=workspace.Terrain
	if not terrainRay then
		terrainRay=RaycastParams.new()
		terrainRay.FilterType=Enum.RaycastFilterType.Include
	end
	if rayTerrain~=terrain then
		rayTerrain=terrain
		terrainRay.FilterDescendantsInstances={terrain}
	end
	local outer=Config.Radius*(1+Config.Terrain.HeightLimitFraction)+24
	local offset=direction.Unit*outer
	return workspace:Raycast(Config.Center+offset,-offset,terrainRay)
end

return Surface
