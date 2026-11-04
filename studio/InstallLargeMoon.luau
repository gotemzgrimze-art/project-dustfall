-- Generated from src/moon. Run in Studio Command Bar in EDIT mode.
assert(not game:GetService("RunService"):IsRunning(), "Stop Play first")
local function folder(parent,name)
 local object=parent:FindFirstChild(name)
 if not object then object=Instance.new("Folder"); object.Name=name; object.Parent=parent end
 return object
end
local server=game:GetService("ServerScriptService")
local client=game:GetService("StarterPlayer").StarterPlayerScripts
for _, container in {server,client} do
 for _, name in {"Movement","Cleaning","SpaceEnvironment","VacuumController","CleaningHUD","DustfallPrototypeScripts"} do
  local old=container:FindFirstChild(name)
  if old then
   if old:IsA("BaseScript") then old.Enabled=false end
   for _, child in old:GetDescendants() do if child:IsA("BaseScript") then child.Enabled=false end end
  end
 end
end
local shared=folder(game:GetService("ReplicatedStorage"),"DustfallMoon")
server=folder(server,"MoonRuntime")
client=folder(client,"MoonRuntime")
local function install(parent,class,name,source)
 local old=parent:FindFirstChild(name); if old then old:Destroy() end
 local object=Instance.new(class); object.Name=name; object.Source=source; object.Parent=parent
end
install(shared,"ModuleScript","CraterGenerator",[=[local Config = require(script.Parent.PlanetConfig)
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
]=])
install(shared,"ModuleScript","PlanetConfig",[=[-- All active Moon coordinates and physical tuning originate here.
return {
	Radius = 600,
	Center = Vector3.new(0, 0, 0),
	Seed = 20261104,
	GenerationVersion = 2, -- Region anchors now follow SpawnDirection.
	SpawnDirection = Vector3.yAxis,
	SmoothCapAngle = 0.19,
	Terrain = {
		Resolution = 4, -- Roblox smooth terrain's supported voxel resolution.
		ChunkVoxels = 24,
		HeightLimitFraction = 0.12,
		Rocks = 320,
		MajorCraters = 16,
		MediumCraters = 64,
		SmallCraters = 220,
	},
	Movement = {
		Gravity = 70,
		WalkSpeed = 24,
		JumpVelocity = 28, -- ~5.6 stud apex, ~0.8 second flight on level ground.
		JumpCooldown = 0.32,
		GroundMargin = 0.8,
		MaxSlopeDegrees = 48,
		InputTimeout = 0.45,
		RecoveryHeight = 260,
		MaxFallSpeed = 100,
	},
	Camera = {Distance = 20, MinDistance = 7, MaxDistance = 48, Response = 16},
	-- Can be enabled in Studio for a panel with six surface checkpoint buttons.
	StudioDiagnostics = true,
}
]=])
install(shared,"ModuleScript","PlanetHeight",[=[local Config = require(script.Parent.PlanetConfig)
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
]=])
install(shared,"ModuleScript","PlanetLightingConfig",[=[return {
	Brightness = 2.6,
	Ambient = Color3.fromRGB(126,132,147),
	OutdoorAmbient = Color3.fromRGB(151,157,171),
	ExposureCompensation = 0.08,
	ShadowSoftness = 0.65,
	LightingStyle = Enum.LightingStyle.Soft,
	AtmosphereDensity = 0.018,
}
]=])
install(shared,"ModuleScript","PlanetRegionGenerator",[=[local Config = require(script.Parent.PlanetConfig)
local Surface = require(script.Parent.PlanetSurfaceUtilities)
local Regions = {}

Regions.Definitions = {
	{Name="Starter Grounds",Level=1,Direction=Vector3.yAxis,Color=Color3.fromRGB(174,180,190),Material=Enum.Material.Limestone,AreaBias=0.02,Roughness=0.45,CraterDensity=0.55,RockDensity=0.45},
	{Name="Dust Plains",Level=2,Direction=Vector3.new(1,0.15,0).Unit,Color=Color3.fromRGB(167,155,144),Material=Enum.Material.Sandstone,AreaBias=0,Roughness=0.65,CraterDensity=0.65,RockDensity=0.65},
	{Name="Crater Fields",Level=3,Direction=Vector3.new(-0.7,0.05,0.75).Unit,Color=Color3.fromRGB(127,135,148),Material=Enum.Material.Rock,AreaBias=0,Roughness=0.9,CraterDensity=1.35,RockDensity=0.95},
	{Name="Meteor Highlands",Level=4,Direction=Vector3.new(-0.45,-0.02,-0.9).Unit,Color=Color3.fromRGB(98,105,120),Material=Enum.Material.Slate,AreaBias=0,Roughness=1.25,CraterDensity=1.2,RockDensity=1.3},
	{Name="The Dark Side",Level=5,Direction=-Vector3.yAxis,Color=Color3.fromRGB(48,55,71),Material=Enum.Material.Basalt,AreaBias=0.17,Roughness=1.05,CraterDensity=1.2,RockDensity=1.1},
}

-- Anchor geography to the configured starter direction, not global +Y.
local up = Config.SpawnDirection.Unit
local right = Surface.forward(Vector3.xAxis,up)
local back = right:Cross(up)
for _, region in Regions.Definitions do
	local direction = region.Direction
	region.Direction = right*direction.X+up*direction.Y+back*direction.Z
end

function Regions.sample(direction)
	local best,second,bestScore,secondScore = 1,1,-math.huge,-math.huge
	for index, region in Regions.Definitions do
		local score = direction:Dot(region.Direction)+region.AreaBias
			+Surface.noise(direction,6,index*2.17)*0.09
		if score > bestScore then
			second,secondScore = best,bestScore
			best,bestScore = index,score
		elseif score > secondScore then second,secondScore = index,score end
	end
	local blend = 0.5*(1-Surface.smooth(0,0.13,bestScore-secondScore))
	return best,second,blend
end

function Regions.material(direction)
	local first,second,blend = Regions.sample(direction)
	-- Smooth terrain supports one material per voxel, not vertex colors. Blend
	-- with coherent small material patches within a wide irregular boundary.
	local mix = Surface.noise(direction,85,2.8)*0.5+0.5
	local index = if mix < blend then second else first
	return Regions.Definitions[index].Material
end

function Regions.configureMaterials()
	for _, region in Regions.Definitions do workspace.Terrain:SetMaterialColor(region.Material,region.Color) end
end

return Regions
]=])
install(shared,"ModuleScript","PlanetSurfaceUtilities",[=[local Config = require(script.Parent.PlanetConfig)
local Surface = {}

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

function Surface.raycast(direction)
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = {workspace.Terrain}
	local outer = Config.Radius*(1+Config.Terrain.HeightLimitFraction)+24
	return workspace:Raycast(Config.Center+direction.Unit*outer,-direction.Unit*outer,ray)
end

return Surface
]=])
install(server,"Script","Moon",[=[local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config = require(Shared.PlanetConfig)
local Controller = require(script.Parent.PlanetMovementController)

-- Disable known older entry points even when a previous manual installer left
-- unmanaged instances behind. Archived source files remain in the repository.
for _, container in {game:GetService("ServerScriptService"),game:GetService("StarterPlayer").StarterPlayerScripts} do
	local legacy = container:FindFirstChild("DustfallPrototypeScripts")
	if legacy then
		for _, child in legacy:GetDescendants() do if child:IsA("BaseScript") then child.Enabled=false end end
	end
	for _, name in {"Movement","Cleaning","SpaceEnvironment","VacuumController","CleaningHUD"} do
		local old = container:FindFirstChild(name)
		if old and old:IsA("BaseScript") then old.Enabled=false end
	end
end
Players.CharacterAutoLoads = false
workspace.Gravity = 0
workspace.FallenPartsDestroyHeight = math.min(-10000,Config.Center.Y-Config.Radius*3)
for _, name in {"Baseplate","SpawnLocation","DustfallPrototype"} do
	local old = workspace:FindFirstChild(name)
	if old then old:Destroy() end
end
require(script.Parent.PlanetLighting).apply()

local remote = Instance.new("RemoteEvent")
remote.Name,remote.Parent = "PlanetInput",Shared
remote.OnServerEvent:Connect(Controller.input)

local world = require(script.Parent.PlanetGenerator).build()
local oldSpawn = world:FindFirstChild("MoonSpawnReference")
if oldSpawn then oldSpawn:Destroy() end
require(script.Parent.PlanetSpawnService).createReference(world)

local loading = {}
local function load(player)
	if loading[player] or player.Parent ~= Players then return end
	loading[player] = true
	local ok,message = pcall(function() player:LoadCharacterAsync() end)
	loading[player] = nil
	if not ok and player.Parent == Players then warn("Dustfall character load failed: "..tostring(message)) end
end
local function added(player)
	player.CharacterAdded:Connect(function(character)
		Controller.remove(player)
		local humanoid = Controller.attach(player,character)
		if humanoid then
			local scheduled = false
			local function died()
				if scheduled then return end
				scheduled = true
				task.delay(3,function() if player.Character==character then load(player) end end)
			end
			humanoid.Died:Once(died)
			humanoid.HealthChanged:Connect(function(health) if health<=0 then died() end end)
		end
	end)
	task.spawn(load,player)
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player) Controller.remove(player); loading[player]=nil end)
for _, player in Players:GetPlayers() do added(player) end
RunService.PreSimulation:Connect(Controller.step)

local checkpoints = {Config.SpawnDirection,Vector3.xAxis,-Vector3.xAxis,Vector3.zAxis,-Vector3.zAxis,-Config.SpawnDirection}
local lastCheckpoint = {}
Players.PlayerRemoving:Connect(function(player) lastCheckpoint[player]=nil end)
remote.OnServerEvent:Connect(function(player,action,index)
	if not RunService:IsStudio() or not Config.StudioDiagnostics or action~="Checkpoint" then return end
	if typeof(index)~="number" or index~=index or index%1~=0 or index<1 or index>#checkpoints then return end
	if os.clock()-(lastCheckpoint[player] or 0) < 1 then return end
	lastCheckpoint[player] = os.clock()
	Controller.checkpoint(player,checkpoints[index])
end)
]=])
install(server,"ModuleScript","PlanetGenerator",[=[local Shared = script:FindFirstChild("BakeShared") or game:GetService("ReplicatedStorage").DustfallMoon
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

function Generator.build()
	local terrain = workspace.Terrain
	Regions.configureMaterials()
	local signature = Generator.signature()
	local existing = workspace:FindFirstChild("DustfallMoonWorld")
	if existing and existing:GetAttribute("Signature") == signature
		and terrain:GetAttribute("DustfallSignature") == signature then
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
		local rock = Instance.new("Part")
		rock.Name = if region.Level==5 and i%9==0 then "BlueMineral" else "LunarBoulder"
		rock.Shape = Enum.PartType.Ball
		local width = random:NextNumber(0.0033,0.0133)*Config.Radius
		rock.Size = Vector3.new(width,width*0.65,width*1.2)
		rock.CFrame = Surface.frame(hit.Position+hit.Normal*width*0.17,hit.Normal)*CFrame.Angles(0,random:NextNumber(0,6.28),0)
		rock.Color = if rock.Name=="BlueMineral" then Color3.fromRGB(76,116,143) else region.Color:Lerp(Color3.fromRGB(69,76,93),0.45)
		rock.Material = Enum.Material.Slate
		rock.Anchored = true
		rock.CanCollide,rock.CanTouch,rock.CanQuery = false,false,false
		rock.Parent = rocks
	end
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
]=])
install(server,"ModuleScript","PlanetGravityController",[=[local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Gravity = {}

function Gravity.attach(root)
	local attachment = Instance.new("Attachment")
	attachment.Name,attachment.Parent = "RadialGravityAttachment",root
	local force = Instance.new("VectorForce")
	force.Name = "RadialGravity"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Parent = root
	return force
end

function Gravity.step(root,force)
	local up = Surface.up(root.Position)
	-- Constant inward acceleration remains active in every locomotion state.
	force.Force = -up*Config.Movement.Gravity*root.AssemblyMass
	local velocity = root.AssemblyLinearVelocity
	local inwardSpeed = velocity:Dot(up)
	if inwardSpeed < -Config.Movement.MaxFallSpeed then
		root.AssemblyLinearVelocity = velocity-up*(inwardSpeed+Config.Movement.MaxFallSpeed)
	end
	return up
end

return Gravity
]=])
install(server,"ModuleScript","PlanetLighting",[=[local Config = require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetLightingConfig)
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
]=])
install(server,"ModuleScript","PlanetMovementController",[=[local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Height = require(Shared.PlanetHeight)
local Gravity = require(script.Parent.PlanetGravityController)
local Spawn = require(script.Parent.PlanetSpawnService)
local Controller = {}
local states = {}

function Controller.attach(player, character)
	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")
	if player.Character ~= character then return end
	root.Anchored = true
	humanoid.EvaluateStateMachine,humanoid.AutoRotate = false,false
	local function configurePart(part)
		if part:IsA("BasePart") then
			part.CanCollide = part == root
			if part == root then part.CustomPhysicalProperties = PhysicalProperties.new(1,0,0,0,0) end
		end
	end
	for _, part in character:GetDescendants() do configurePart(part) end
	local collisionConnection = character.DescendantAdded:Connect(configurePart)
	local manager = Instance.new("ControllerManager")
	manager.Name,manager.RootPart = "PlanetLocomotion",root
	manager.BaseMoveSpeed,manager.BaseTurnSpeed = Config.Movement.WalkSpeed,10
	manager.Parent = character
	local sensor = Instance.new("ControllerPartSensor")
	sensor.Name = "PlanetGroundSensor"
	sensor.UpdateType = Enum.SensorUpdateType.Manual
	sensor.Parent = root
	manager.GroundSensor = sensor
	local ground = Instance.new("GroundController")
	ground.Name = "PlanetGround"
	local leg = character:FindFirstChild("Left Leg")
	ground.GroundOffset = root.Size.Y/2+humanoid.HipHeight+(if leg then leg.Size.Y else 0)
	ground.AccelerationTime,ground.DecelerationTime = 0.12,0.10
	ground.Friction,ground.FrictionWeight = 4,100
	ground.BalanceMaxTorque,ground.BalanceSpeed = 1e7,18
	ground.Parent = manager
	local air = Instance.new("AirController")
	air.Name = "PlanetAir"
	air.MaintainLinearMomentum,air.MaintainAngularMomentum = true,false
	air.BalanceMaxTorque,air.BalanceSpeed = 1e7,14
	air.TurnMaxTorque = 1e7
	air.Parent = manager
	local force = Gravity.attach(root)
	local up = Spawn.place(character,ground.GroundOffset)
	manager.UpDirection = up
	manager.FacingDirection = Surface.forward(root.CFrame.LookVector,up)
	manager.ActiveController = air
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = {workspace.Terrain}
	states[player] = {root=root,humanoid=humanoid,character=character,manager=manager,sensor=sensor,
		ground=ground,air=air,force=force,ray=ray,move=Vector3.zero,inputTime=0,lastInput=0,
		lastJump=-math.huge,jumpUntil=0,ignoreGround=0,grounded=false,recoveries=0,collisionConnection=collisionConnection}
	root.Anchored = false
	root:SetNetworkOwner(nil)
	Gravity.step(root,force)
	root:SetAttribute("PlanetControllerReady",true)
	return humanoid
end

local function finite(vector)
	return typeof(vector)=="Vector3" and vector.X==vector.X and vector.Y==vector.Y
		and vector.Z==vector.Z and vector.Magnitude < 10
end

function Controller.input(player,action,value)
	local state = states[player]
	if not state or state.humanoid.Health <= 0 then return end
	local now = os.clock()
	if action == "Move" then
		if now-state.lastInput < 1/35 or not finite(value) then return end
		state.lastInput,state.inputTime = now,now
		state.move = value/math.max(1,value.Magnitude)
	elseif action == "Jump" then
		if now-state.lastJump < Config.Movement.JumpCooldown then return end
		-- Buffer a press briefly, but never turn a held key into repeated jumps.
		state.jumpUntil = now+0.12
	end
end

function Controller.checkpoint(player,direction)
	local state = states[player]
	if not state then return end
	local up = Spawn.place(state.character,state.ground.GroundOffset,direction)
	state.manager.UpDirection = up
	state.manager.FacingDirection = Surface.forward(state.root.CFrame.LookVector,up)
	state.ignoreGround,state.jumpUntil,state.move = os.clock()+0.15,0,Vector3.zero
	state.manager.ActiveController = state.air
	state.sensor.SensedPart = nil
end

function Controller.remove(player)
	local state = states[player]
	if state then state.collisionConnection:Disconnect() end
	states[player] = nil
end

function Controller.step(dt)
	local now = os.clock()
	for player, state in states do
		local root = state.root
		if not root.Parent or state.humanoid.Health <= 0 then continue end
		local up = Gravity.step(root,state.force)
		local radius = (root.Position-Config.Center).Magnitude
		if radius > Config.Radius+Config.Movement.RecoveryHeight
			or radius < Height.sample(up)-16 then
			state.recoveries += 1
			root:SetAttribute("RecoveryCount",state.recoveries)
			warn("Dustfall: surface recovery for "..player.Name.."; inspect collision if repeated")
			Controller.checkpoint(player,Config.SpawnDirection)
			continue
		end
		local smoothUp = Surface.unit(state.manager.UpDirection:Lerp(up,1-math.exp(-dt*18)),up)
		state.manager.UpDirection = smoothUp
		local hit = workspace:Raycast(root.Position,-up*(state.ground.GroundOffset+Config.Movement.GroundMargin),state.ray)
		local floorOK = hit and hit.Normal:Dot(up) >= math.cos(math.rad(Config.Movement.MaxSlopeDegrees))
		state.grounded = floorOK and now >= state.ignoreGround and root.AssemblyLinearVelocity:Dot(hit.Normal) <= 3 or false
		if state.grounded then
			state.sensor.SensedPart = hit.Instance
			state.sensor.HitNormal = hit.Normal
			state.sensor.HitFrame = Surface.frame(hit.Position,hit.Normal)
			state.manager.ActiveController = state.ground
		else
			state.sensor.SensedPart = nil
			state.manager.ActiveController = state.air
		end
		if state.grounded and now < state.jumpUntil then
			local normal = hit.Normal
			local speed = root.AssemblyLinearVelocity:Dot(normal)
			state.manager.ActiveController = state.air
			state.sensor.SensedPart = nil
			root:ApplyImpulse(normal*(Config.Movement.JumpVelocity-speed)*root.AssemblyMass)
			state.lastJump,state.ignoreGround,state.jumpUntil = now,now+0.2,0
			state.grounded = false
		end
		local move = if now-state.inputTime < Config.Movement.InputTimeout then state.move else Vector3.zero
		-- Ground projection follows actual crater slopes; gravity remains radial.
		local movementUp = if state.grounded then hit.Normal else up
		local tangent = Surface.tangent(move,movementUp)
		state.manager.MovingDirection = if tangent.Magnitude>0.001 then tangent.Unit*math.min(1,move.Magnitude) else Vector3.zero
		if tangent.Magnitude > 0.05 then
			state.manager.FacingDirection = Surface.forward(tangent,smoothUp)
		else
			state.manager.FacingDirection = Surface.forward(state.manager.FacingDirection,smoothUp)
		end
		state.air.MoveMaxForce = root.AssemblyMass*12
		root:SetAttribute("Grounded",state.grounded)
		root:SetAttribute("Altitude",radius-Height.sample(up))
	end
end

return Controller
]=])
install(server,"ModuleScript","PlanetSpawnService",[=[local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Spawn = {}

function Spawn.place(character, offset, direction)
	direction = (direction or Config.SpawnDirection).Unit
	local hit = Surface.raycast(direction)
	assert(hit,"Moon surface raycast failed; terrain is not ready")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local position = hit.Position+direction*(offset+2)
	-- Move the model using the root frame, independent of model pivot offsets.
	local target = Surface.frame(position,direction)
	character:PivotTo(target*root.CFrame:Inverse()*character:GetPivot())
	root.AssemblyLinearVelocity,root.AssemblyAngularVelocity = Vector3.zero,Vector3.zero
	return direction
end

function Spawn.createReference(world)
	local hit = Surface.raycast(Config.SpawnDirection)
	assert(hit,"Starter surface missing after generation")
	local location = Instance.new("SpawnLocation")
	location.Name = "MoonSpawnReference"
	location.Size = Vector3.new(4,0.2,4)
	location.CFrame = Surface.frame(hit.Position+Config.SpawnDirection.Unit*6,Config.SpawnDirection.Unit)
	location.Transparency = 1
	location.Anchored = true
	location.CanCollide,location.CanTouch,location.CanQuery = false,false,false
	location.Neutral,location.Duration = true,0
	location.Parent = world
	return location
end

return Spawn
]=])
install(client,"LocalScript","Moon",[=[local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config = require(Shared.PlanetConfig)
local Regions = require(Shared.PlanetRegionGenerator)
local Surface = require(Shared.PlanetSurfaceUtilities)

-- Old manual installs may have unmanaged client controllers. Stop exact known
-- legacy entries before creating the single active camera/input controller.
for _, name in {"Movement","VacuumController","CleaningHUD","DustfallPrototypeScripts"} do
	local old = player.PlayerScripts:FindFirstChild(name)
	if old then
		if old:IsA("BaseScript") then old.Enabled=false end
		for _, child in old:GetDescendants() do if child:IsA("BaseScript") then child.Enabled=false end end
	end
end
RunService:UnbindFromRenderStep("DustfallMovement")
game:GetService("ContextActionService"):UnbindAction("DustfallJump")
for _, name in {"DustfallMovementHUD","DustfallCleaningHUD"} do
	local old = player:WaitForChild("PlayerGui"):FindFirstChild(name)
	if old then old:Destroy() end
end
local gui = Instance.new("ScreenGui")
gui.Name,gui.ResetOnSpawn = "MoonExplorationHUD",false
gui.Parent = player.PlayerGui
local label = Instance.new("TextLabel")
label.Size = UDim2.fromOffset(390,62)
label.Position = UDim2.fromOffset(16,16)
label.BackgroundColor3 = Color3.fromRGB(11,16,32)
label.BackgroundTransparency = 0.2
label.Font,label.TextSize = Enum.Font.GothamMedium,15
label.TextColor3 = Color3.fromRGB(232,237,240)
label.TextWrapped = true
label.Text = "Preparing the Moon…"
label.Parent = gui
Instance.new("UICorner",label).CornerRadius = UDim.new(0,10)
task.spawn(function()
	while gui.Parent do
		local world = workspace:FindFirstChild("DustfallMoonWorld")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not world or not world:GetAttribute("Ready") then
			label.Text = string.format("Generating full-size Moon: %d%%\nFirst generation can take several minutes. See Output.",if world then world:GetAttribute("Progress") or 0 else 0)
		elseif root then
			local region = Regions.Definitions[Regions.sample(Surface.up(root.Position))]
			label.Text = string.format("MOON • %s • %s\nWASD / stick: walk • Space: jump • Right-drag: look",region.Name,if root:GetAttribute("Grounded") then "Grounded" else "Airborne")
		end
		task.wait(0.15)
	end
end)

local remote = Shared:WaitForChild("PlanetInput")
local Camera = require(script.Parent.PlanetCameraController)
Camera.start()
require(script.Parent.PlanetMovementController).start(Camera,remote)

if RunService:IsStudio() and Config.StudioDiagnostics then
	local frame = Instance.new("Frame")
	frame.Size,frame.Position = UDim2.fromOffset(390,32),UDim2.fromOffset(16,84)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	for index, name in {"Start","+X","−X","+Z","−Z","Bottom"} do
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(60,30)
		button.Position = UDim2.fromOffset((index-1)*65,0)
		button.BackgroundColor3 = Color3.fromRGB(50,78,100)
		button.TextColor3 = Color3.fromRGB(232,237,240)
		button.Text = name
		button.Parent = frame
		button.Activated:Connect(function() remote:FireServer("Checkpoint",index) end)
	end
end
]=])
install(client,"ModuleScript","PlanetCameraController",[=[local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Config = require(Shared.PlanetConfig)
local Surface = require(Shared.PlanetSurfaceUtilities)
local Input = game:GetService("UserInputService")
local Camera = {}
local lastRoot,position
local up,forward = Vector3.yAxis,-Vector3.zAxis
local yaw,pitch,zoom = 0,0.28,Config.Camera.Distance
local dragging = false
local touchLook
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude

function Camera.start()
	Input.InputBegan:Connect(function(input,processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton2 then
			dragging = true
			Input.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		end
	end)
	Input.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			dragging = false
			Input.MouseBehavior = Enum.MouseBehavior.Default
		end
	end)
	Input.WindowFocusReleased:Connect(function()
		dragging=false
		Input.MouseBehavior=Enum.MouseBehavior.Default
	end)
	Input.InputChanged:Connect(function(input,processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement and dragging then
			yaw -= input.Delta.X*0.0045
			pitch = math.clamp(pitch+input.Delta.Y*0.0045,-1.15,1.15)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			zoom = math.clamp(zoom-input.Position.Z*2,Config.Camera.MinDistance,Config.Camera.MaxDistance)
		end
	end)
	Input.TouchStarted:Connect(function(touch,processed)
		local camera = workspace.CurrentCamera
		if camera and not processed and not touchLook and touch.Position.X>camera.ViewportSize.X*0.45 then touchLook=touch end
	end)
	Input.TouchMoved:Connect(function(touch)
		if touch~=touchLook then return end
		yaw -= touch.Delta.X*0.0045
		pitch = math.clamp(pitch+touch.Delta.Y*0.0045,-1.15,1.15)
	end)
	Input.TouchEnded:Connect(function(touch) if touch==touchLook then touchLook=nil end end)
end

function Camera.step(root,dt)
	local camera = workspace.CurrentCamera
	if not camera then return end
	local targetUp = Surface.up(root.Position)
	if lastRoot~=root or (position and (position-root.Position).Magnitude>100) then
		lastRoot,up,position = root,targetUp,nil
		forward = Surface.forward(root.CFrame.LookVector,up)
	end
	local axis = up:Cross(targetUp)
	local rotation = CFrame.identity
	if axis.Magnitude>1e-5 then
		rotation = CFrame.fromAxisAngle(axis.Unit,math.acos(math.clamp(up:Dot(targetUp),-1,1))*(1-math.exp(-dt*12)))
	elseif up:Dot(targetUp)<0 then
		rotation = CFrame.fromAxisAngle(forward,math.min(math.pi,dt*12))
	end
	up = rotation:VectorToWorldSpace(up).Unit
	forward = Surface.forward(rotation:VectorToWorldSpace(forward),up)
	if Input.GamepadEnabled then
		for _, input in Input:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode==Enum.KeyCode.Thumbstick2 and input.Position.Magnitude>0.15 then
				yaw -= input.Position.X*dt*2
				pitch = math.clamp(pitch-input.Position.Y*dt*2,-1.15,1.15)
			end
		end
	end
	forward = CFrame.fromAxisAngle(up,yaw):VectorToWorldSpace(forward)
	yaw = 0
	local focus = root.Position+up*1.4
	local look = forward*math.cos(pitch)-up*math.sin(pitch)
	local desired = focus-look*zoom
	ray.FilterDescendantsInstances = {root.Parent}
	local hit = workspace:Raycast(focus,desired-focus,ray)
	if hit then desired=hit.Position+hit.Normal*0.6 end
	position = if position then position:Lerp(desired,1-math.exp(-dt*Config.Camera.Response)) else desired
	local obstruction = workspace:Raycast(focus,position-focus,ray)
	if obstruction then position=obstruction.Position+obstruction.Normal*0.6 end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position,focus,up)
	camera.Focus = CFrame.new(focus)
end

return Camera
]=])
install(client,"ModuleScript","PlanetMovementController",[=[local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Actions = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").DustfallMoon
local Surface = require(Shared.PlanetSurfaceUtilities)
local Movement = {}

function Movement.start(cameraController,remote)
	local player = Players.LocalPlayer
	local controls = require(player.PlayerScripts:WaitForChild("PlayerModule")):GetControls()
	local jumpHeld,focused = false,true
	Actions:BindActionAtPriority("DustfallNormalJump",function(_,state)
		if state==Enum.UserInputState.Begin and not jumpHeld and not Input:GetFocusedTextBox() and focused then
			jumpHeld=true
			remote:FireServer("Jump")
		elseif state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then jumpHeld=false end
		return Enum.ContextActionResult.Sink
	end,true,3000,Enum.KeyCode.Space,Enum.KeyCode.ButtonA)
	Actions:SetTitle("DustfallNormalJump","Jump")
	Actions:SetPosition("DustfallNormalJump",UDim2.new(1,-150,1,-160))
	Input.WindowFocusReleased:Connect(function() focused=false; jumpHeld=false; remote:FireServer("Move",Vector3.zero) end)
	Input.WindowFocused:Connect(function() focused=true end)
	local elapsed = 0
	RunService:BindToRenderStep("DustfallMoonCameraAndInput",Enum.RenderPriority.Camera.Value+1,function(dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:GetAttribute("PlanetControllerReady") or not humanoid or humanoid.Health<=0 then return end
		cameraController.step(root,dt)
		elapsed += dt
		if elapsed < 1/20 then return end
		elapsed = 0
		local up = Surface.up(root.Position)
		local forward = Surface.forward(workspace.CurrentCamera.CFrame.LookVector,up)
		local right = forward:Cross(up).Unit
		local input = controls:GetMoveVector()
		local movement = right*input.X-forward*input.Z
		if Input:GetFocusedTextBox() or not focused then movement=Vector3.zero end
		remote:FireServer("Move",movement)
	end)
end

return Movement
]=])
print("Large Moon source installed. Use BakeMoon in Edit mode, or Play to generate.")
