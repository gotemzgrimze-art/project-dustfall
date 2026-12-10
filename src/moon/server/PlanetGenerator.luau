local Shared = script:FindFirstChild("BakeShared") or game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Height = require(Shared.PlanetHeight)
local Regions = require(Shared.PlanetRegionGenerator)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Generator = {}

function Generator.signature()
	return string.format("moon-%d-%d-%.6f-%.6f-%.6f-%.6f-%d-%d-%d-%d-%d-%.6f-%.6f-%.6f-%.6f-%.6f",Config.GenerationVersion,Config.Seed,
		Config.Radius,Config.Center.X,Config.Center.Y,Config.Center.Z,Config.Terrain.ChunkVoxels,
		Config.Terrain.MajorCraters,Config.Terrain.MediumCraters,Config.Terrain.SmallCraters,Config.Terrain.Rocks,
		Config.SmoothCapAngle,Config.Terrain.HeightLimitFraction,Config.SpawnDirection.X,Config.SpawnDirection.Y,Config.SpawnDirection.Z)
end

local function finish(rock,color,parent,region)
	rock.Name="LunarOutcrop"
	rock.Material=Enum.Material.Slate
	rock.Color=color
	rock.Anchored=true
	rock.CanCollide,rock.CanTouch,rock.CanQuery=false,false,false
	rock:SetAttribute("GeologyRegion",region.Level)
	rock.Parent=parent
end

local heights={.38,.26,.62,.9,.55}
local function formationTemplate()
	local source=game:GetService("ServerStorage"):FindFirstChild("LunarFormation")
	if source and source:IsA("MeshPart") and source.Archivable and #source:GetChildren()==0 then return source end
	return nil
end

local function decorate(world,template)
	local rocks = Instance.new("Folder")
	rocks.Name,rocks.Parent = "Geology",world
	local random = Random.new(Config.Seed+9)
	for i=1,Config.Terrain.Rocks do
		local y = 1-2*(i-0.5)/Config.Terrain.Rocks
		local angle = i*math.pi*(3-math.sqrt(5))
		local direction = Vector3.new(math.sqrt(1-y*y)*math.cos(angle),y,math.sqrt(1-y*y)*math.sin(angle))
		if direction:Dot(Config.SpawnDirection.Unit) > math.cos(Config.SmoothCapAngle) then continue end
		local region = Regions.Definitions[Regions.sample(direction)]
		if random:NextNumber() > region.RockDensity/1.3 then continue end
		local hit = Surface.raycast(direction)
		if not hit then continue end
		local width = random:NextNumber(.0033,.0133)*Config.Radius
		local frame = Surface.frame(hit.Position,hit.Normal)*CFrame.Angles(0,random:NextNumber(0,6.28),0)
		local height = width*heights[region.Level]
		local color = region.Color:Lerp(Color3.fromRGB(96,99,107),.35)
		if template then
			local rock=template:Clone()
			rock.Size=Vector3.new(width,height,width*(.85+.12*(i%4)))
			rock.PivotOffset=CFrame.new(0,-rock.Size.Y/2,0)
			rock:PivotTo(frame)
			finish(rock,color,rocks,region)
		else
			-- A tilted bed of strata and an offset fracture face share one ground frame.
			local bed=Instance.new("WedgePart")
			bed.Size=Vector3.new(width,height,width*1.18)
			bed.CFrame=frame*CFrame.new(Vector3.new(0,height*.43,0))
			finish(bed,color,rocks,region)
			local shard=Instance.new("WedgePart")
			shard.Size=Vector3.new(width*.55,height*.72,width*.76)
			shard.CFrame=frame*CFrame.new(Vector3.new(width*.32,height*.32,width*.1))*CFrame.Angles(0,2.45+i%3*.12,0)
			finish(shard,color:Lerp(region.Color,.5),rocks,region)
		end
	end
	world:SetAttribute("GeologyVersion",2)
	world:SetAttribute("FormationMesh",if template then template.MeshId else "")
end

function Generator.build()
	local terrain = workspace.Terrain
	Regions.configureMaterials()
	local signature = Generator.signature()
	local template=formationTemplate()
	local existing = workspace:FindFirstChild("DustfallMoonWorld")
	if existing and existing:GetAttribute("Signature") == signature
		and terrain:GetAttribute("DustfallSignature") == signature then
		if existing:GetAttribute("GeologyVersion")~=2 or existing:GetAttribute("FormationMesh")~=(if template then template.MeshId else "") then
			local old=existing:FindFirstChild("Geology")
			if old then old:Destroy() end
			decorate(existing,template)
		end
		existing:SetAttribute("Ready",true)
		return existing
	end
	if existing then existing:Destroy() end
	local world = Instance.new("Model")
	world.Name = "DustfallMoonWorld"
	world:SetAttribute("Ready",false)
	world:SetAttribute("Progress",0)
	world.Parent = workspace
	local startTime,lastYield = os.clock(),os.clock()
	local resolution = Config.Terrain.Resolution
	assert(resolution == 4,"Roblox terrain requires 4-stud voxels")
	local n = Config.Terrain.ChunkVoxels
	local size = resolution*n
	local padding = Config.Radius*Config.Terrain.HeightLimitFraction+8
	local inner,outer = Config.Radius-padding,Config.Radius+padding
	assert(inner > 0,"Invalid radius/terrain bounds")
	local minimum = Vector3.new(math.floor((Config.Center.X-outer)/size)*size,
		math.floor((Config.Center.Y-outer)/size)*size,math.floor((Config.Center.Z-outer)/size)*size)
	local maximum = Vector3.new(math.ceil((Config.Center.X+outer)/size)*size,
		math.ceil((Config.Center.Y+outer)/size)*size,math.ceil((Config.Center.Z+outer)/size)*size)
	-- Clear only the previously recorded generated Moon volume, never all terrain.
	local previousMin,previousMax = terrain:GetAttribute("DustfallMin"),terrain:GetAttribute("DustfallMax")
	if typeof(previousMin)=="Vector3" and typeof(previousMax)=="Vector3" then
		terrain:FillBlock(CFrame.new((previousMin+previousMax)/2),previousMax-previousMin,Enum.Material.Air)
	end
	terrain:SetAttribute("DustfallSignature",nil)
	terrain:SetAttribute("DustfallMin",minimum)
	terrain:SetAttribute("DustfallMax",maximum)
	terrain:FillBlock(CFrame.new((minimum+maximum)/2),maximum-minimum,Enum.Material.Air)
	terrain:FillBall(Config.Center,inner,Enum.Material.Rock)
	local total = ((maximum.X-minimum.X)/size)*((maximum.Y-minimum.Y)/size)*((maximum.Z-minimum.Z)/size)
	local visited,written = 0,0
	for x0=minimum.X,maximum.X-size,size do
		for y0=minimum.Y,maximum.Y-size,size do
			for z0=minimum.Z,maximum.Z-size,size do
				visited += 1
				local mid = Vector3.new(x0,y0,z0)+Vector3.one*size/2
				local distance = (mid-Config.Center).Magnitude
				local halfDiagonal = size*math.sqrt(3)/2
				if distance-halfDiagonal > outer or distance+halfDiagonal < inner then continue end
				local materials,occupancies = {},{}
				for x=1,n do
					materials[x],occupancies[x] = {},{}
					for y=1,n do
						materials[x][y],occupancies[x][y] = {},{}
						for z=1,n do
							local offset = Vector3.new(x0+(x-0.5)*resolution,y0+(y-0.5)*resolution,z0+(z-0.5)*resolution)-Config.Center
							local radius = offset.Magnitude
							local occupancy,material = 0,Enum.Material.Air
							if radius <= inner then occupancy,material=1,Enum.Material.Rock
							elseif radius < outer then
								local direction = offset.Unit
								occupancy = math.clamp((Height.sample(direction)-radius)/resolution+0.5,0,1)
								if occupancy > 0 then material = Regions.material(direction) end
							end
							materials[x][y][z],occupancies[x][y][z] = material,occupancy
						end
					end
					if os.clock()-lastYield > 0.012 then task.wait(); lastYield=os.clock() end
				end
				terrain:WriteVoxels(Region3.new(Vector3.new(x0,y0,z0),Vector3.new(x0+size,y0+size,z0+size)),resolution,materials,occupancies)
				written += 1
				world:SetAttribute("Progress",math.floor(visited/total*100))
			end
		end
	end
	decorate(world,template)
	world:SetAttribute("Signature",signature)
	world:SetAttribute("Progress",100)
	world:SetAttribute("GenerationSeconds",os.clock()-startTime)
	world:SetAttribute("WrittenChunks",written)
	world:SetAttribute("Ready",true)
	terrain:SetAttribute("DustfallSignature",signature)
	print(string.format("Dustfall Moon ready: radius %g, %d terrain chunks, %.1fs",Config.Radius,written,os.clock()-startTime))
	return world
end

return Generator
