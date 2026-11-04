local Config = require(script.Parent.PlanetConfig)
local Surface = require(script.Parent.PlanetSurfaceUtilities)
local Regions = require(script.Parent.PlanetRegionGenerator)
local Craters = {List={}}
local buckets = {}
local grid = 12

local function key(x,y,z) return x+grid*(y+grid*z) end
local function cell(value) return math.clamp(math.floor((value+1)*0.5*grid),0,grid-1) end
-- A small deterministic PRNG keeps asset and regression tests reproducible.
local seed = Config.Seed % 2147483647
local function random()
	seed = seed*16807 % 2147483647
	return seed/2147483647
end

local function addGroup(count, minAngle, maxAngle, depthRatio)
	local accepted = 0
	for _ = 1,count*100 do
		if accepted == count then break end
		local y,az = 2*random()-1,random()*2*math.pi
		local direction = Vector3.new(math.sqrt(1-y*y)*math.cos(az),y,math.sqrt(1-y*y)*math.sin(az))
		local angle = minAngle+(maxAngle-minAngle)*random()
		if direction:Dot(Config.SpawnDirection.Unit) > math.cos(Config.SmoothCapAngle+angle*1.5) then continue end
		local region = Regions.Definitions[Regions.sample(direction)]
		if random() > region.CraterDensity/1.35 then continue end
		local overlaps = false
		for _, crater in Craters.List do
			if direction:Dot(crater.Direction) > math.cos((angle+crater.Angle)*1.4) then overlaps=true; break end
		end
		if overlaps then continue end
		local crater = {Direction=direction,Angle=angle,Depth=Config.Radius*angle*depthRatio,
			Rim=Config.Radius*angle*0.045,Phase=random()*6.28}
		table.insert(Craters.List,crater)
		-- Conservative unit-direction AABB includes the entire affected cap.
		local reach = 2*math.sin(angle*1.42/2)
		for x=cell(direction.X-reach),cell(direction.X+reach) do
			for yy=cell(direction.Y-reach),cell(direction.Y+reach) do
				for z=cell(direction.Z-reach),cell(direction.Z+reach) do
					local k = key(x,yy,z)
					buckets[k] = buckets[k] or {}
					table.insert(buckets[k],crater)
				end
			end
		end
		accepted += 1
	end
	assert(accepted == count,"Crater distribution exhausted; reduce crater density")
end

addGroup(Config.Terrain.MajorCraters,0.085,0.155,0.17)
addGroup(Config.Terrain.MediumCraters,0.032,0.075,0.16)
addGroup(Config.Terrain.SmallCraters,0.012,0.027,0.12)

function Craters.displacement(direction)
	local height = 0
	local candidates = buckets[key(cell(direction.X),cell(direction.Y),cell(direction.Z))]
	if not candidates then return height end
	for _, crater in candidates do
		local dot = direction:Dot(crater.Direction)
		if dot < math.cos(crater.Angle*1.4) then continue end
		local angle = math.acos(math.clamp(dot,-1,1))
		local variation = 1+0.035*Surface.noise(direction,35,crater.Phase)
		local q = angle/(crater.Angle*variation)
		local bowl = -crater.Depth*(1-Surface.smooth(0.10,1,q))
		local rim = crater.Rim*math.exp(-((q-1.02)/0.21)^2)
		height += bowl+rim
	end
	return height
end

return Craters
