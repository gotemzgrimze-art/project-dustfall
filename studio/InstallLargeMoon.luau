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
install(client,"ModuleScript","GlassComponents",[=[local TweenService=game:GetService("TweenService")
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass={}
local animations=setmetatable({},{__mode="k"})
local animationCleanup=setmetatable({},{__mode="k"})

function Glass.animate(object,properties,duration)
	if not animationCleanup[object] then
		animationCleanup[object]=true
		object.Destroying:Once(function()
			if animations[object] then animations[object]:Cancel() end
			animations[object],animationCleanup[object]=nil,nil
		end)
	end
	local previous=animations[object]
	if previous then previous:Cancel() end
	local seconds=Theme.duration(duration)
	if seconds==0 then for key,value in properties do object[key]=value end; return end
	local tween=TweenService:Create(object,TweenInfo.new(seconds,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),properties)
	animations[object]=tween
	tween:Play()
	return tween
end

local function corner(parent,radius)
	local value=Instance.new("UICorner")
	value.CornerRadius=UDim.new(0,radius)
	value.Parent=parent
end

function Glass.bind(object,callback)
	local connection=Theme.Changed:Connect(callback)
	object.Destroying:Once(function() connection:Disconnect() end)
	callback()
end

function Glass.panel(parent,name,size,position,button)
	local frame=Instance.new(if button then "TextButton" else "Frame")
	frame.Name,frame.Size,frame.Position=name,size,position
	frame.BorderSizePixel=0
	frame.ZIndex=2
	frame.BackgroundColor3=Color3.new(1,1,1)
	frame.Parent=parent
	corner(frame,if button then Theme.ButtonRadius else Theme.Radius)
	local gradient=Instance.new("UIGradient")
	gradient.Rotation=105
	gradient.Color=ColorSequence.new({
		ColorSequenceKeypoint.new(0,Theme.Colors.Deep:Lerp(Theme.Colors.Tint,0.29)),
		ColorSequenceKeypoint.new(0.5,Theme.Colors.Deep:Lerp(Theme.Colors.Tint,0.08)),
		ColorSequenceKeypoint.new(1,Theme.Colors.Deep),
	})
	gradient.Parent=frame
	local stroke=Instance.new("UIStroke")
	stroke.Name="ReflectiveBorder"
	stroke.Color=Theme.Colors.White
	stroke.Thickness=Theme.Border
	stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
	stroke.Parent=frame
	local borderGradient=Instance.new("UIGradient")
	borderGradient.Rotation=90
	borderGradient.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.05),NumberSequenceKeypoint.new(1,0.65)})
	borderGradient.Parent=stroke
	local reflection=Instance.new("Frame")
	reflection.Name="Reflection"
	reflection.Size=UDim2.fromScale(1,1)
	reflection.BorderSizePixel=0
	reflection.BackgroundColor3=Theme.Colors.White
	reflection.BackgroundTransparency=0.94
	reflection.Parent=frame
	corner(reflection,if button then Theme.ButtonRadius else Theme.Radius)
	local shine=Instance.new("UIGradient")
	shine.Rotation=100
	shine.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.45,0.85),NumberSequenceKeypoint.new(1,1)})
	shine.Parent=reflection
	-- A rounded offset layer simulates a shadow; no optional UIShadow or
	-- external image asset is required. It does not intercept input.
	local shadow=Instance.new("Frame")
	shadow.Name="SoftShadow"
	shadow.Size=UDim2.new(1,4,1,4)
	shadow.Position=UDim2.fromOffset(-2,5)
	shadow.ZIndex=1
	shadow.BackgroundColor3=Color3.fromRGB(5,12,22)
	shadow.BackgroundTransparency=0.88
	shadow.BorderSizePixel=0
	shadow.Parent=frame
	corner(shadow,if button then Theme.ButtonRadius else Theme.Radius)
	local function syncShadow()
		shadow.Size=UDim2.new(1,4,1,4)
		shadow.Position=UDim2.fromOffset(-2,5)
		shadow.AnchorPoint=Vector2.zero
		shadow.ZIndex=1
		shadow.Visible=frame.Visible and not Theme.preferences().simple
	end
	for _,property in {"Size","Position","AnchorPoint","Visible","ZIndex"} do frame:GetPropertyChangedSignal(property):Connect(syncShadow) end
	frame.Destroying:Once(function() shadow:Destroy() end)
	Glass.bind(frame,function()
		local policy=Theme.preferences()
		frame.BackgroundTransparency=Theme.Transparency*policy.transparency
		stroke.Transparency=if policy.transparency==0 then 0.65 else 0.48
		reflection.Visible=not policy.simple and policy.transparency>0
		syncShadow()
	end)
	return frame
end

function Glass.text(parent,name,text,size,position,fontSize,color)
	local label=Instance.new("TextLabel")
	label.Name,label.Text=name,text
	label.Size,label.Position=size,position
	label.BackgroundTransparency=1
	label.TextColor3=color or Theme.Colors.White
	label.Font=Enum.Font.GothamMedium
	label.TextSize=fontSize or 15
	label.TextXAlignment=Enum.TextXAlignment.Left
	label.TextTruncate=Enum.TextTruncate.AtEnd
	label.TextStrokeColor3=Theme.Colors.Deep
	label.TextStrokeTransparency=0.82
	label.ZIndex=3
	label.Parent=parent
	return label
end

function Glass.button(parent,name,text,size,position)
	local button=Glass.panel(parent,name,size,position,true)
	button.AutoButtonColor=false
	button.Text=text
	button.Font=Enum.Font.GothamMedium
	button.TextSize=14
	button.TextColor3=Theme.Colors.White
	local scale=Instance.new("UIScale")
	scale.Parent=button
	local selected,hovered=false,false
	local stroke=button.ReflectiveBorder
	local gradient=button:FindFirstChildOfClass("UIGradient")
	local defaultGradient=gradient.Color
	local function update()
		local policy=Theme.preferences()
		gradient.Color=if selected then ColorSequence.new(Theme.Colors.Deep:Lerp(Theme.Colors.Cyan,0.28),Theme.Colors.Deep) else defaultGradient
		Glass.animate(button,{BackgroundTransparency=math.max(0,(Theme.Transparency-(if hovered then 0.06 else 0))*policy.transparency)},Theme.Animation.Hover)
		Glass.animate(stroke,{Color=if selected then Theme.Colors.Cyan else Theme.Colors.White,Transparency=if selected or hovered then 0.24 else 0.48},Theme.Animation.Hover)
	end
	button.MouseEnter:Connect(function() hovered=true; update() end)
	button.MouseLeave:Connect(function() hovered=false; Glass.animate(scale,{Scale=1},0.12); update() end)
	button.SelectionGained:Connect(function() hovered=true; update() end)
	button.SelectionLost:Connect(function() hovered=false; update() end)
	button.InputBegan:Connect(function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
			Glass.animate(scale,{Scale=if Theme.preferences().simple then 1 else 0.97},0.08)
		end
	end)
	button.InputEnded:Connect(function() Glass.animate(scale,{Scale=1},0.12) end)
	button.Activated:Connect(function() Glass.animate(scale,{Scale=1},0.12) end)
	Glass.bind(button,update)
	return button,function(value) selected=value; update() end
end

function Glass.progress(parent,name,position,size)
	local track=Instance.new("Frame")
	track.Name,track.Position,track.Size=name,position,size
	track.BackgroundColor3=Theme.Colors.Deep
	track.BorderSizePixel=0
	track.ClipsDescendants=true
	track.Parent=parent
	corner(track,8)
	local fill=Instance.new("Frame")
	fill.Name="Fill"
	fill.Size=UDim2.fromScale(0,1)
	fill.BorderSizePixel=0
	fill.BackgroundColor3=Color3.new(1,1,1)
	fill.Parent=track
	corner(fill,8)
	local gradient=Instance.new("UIGradient")
	gradient.Parent=fill
	Glass.bind(track,function() track.BackgroundTransparency=0.28*Theme.preferences().transparency end)
	local previous
	return function(value,full)
		local target=if typeof(value)=="number" and value==value then math.clamp(value,0,1) else 0
		local color=if full then Theme.Colors.Warning else Theme.Colors.Cyan
		gradient.Color=ColorSequence.new(color:Lerp(Theme.Colors.Deep,0.2),color:Lerp(Theme.Colors.White,0.16))
		if target~=previous then Glass.animate(fill,{Size=UDim2.fromScale(target,1)},Theme.Animation.Value); previous=target end
	end
end

return Glass
]=])
install(client,"ModuleScript","HUDLayout",[=[local Layout={}

-- Pixel geometry is relative to a CoreUISafeInsets root, never raw screen size.
function Layout.calculate(width,height)
	local margin=if width<600 then 12 else 20
	local wide=width>=760
	local collapsed=width<600 or height<520
	local creditsWidth=if width<600 then 120 else 160
	local locationWidth=math.min(248,width-creditsWidth-margin*3)
	local progressWidth=if wide then math.min(280,width-locationWidth-creditsWidth-margin*4) else math.min(360,width-margin*2)
	local progressY=if wide then margin else margin+84
	local progressX=if wide then math.clamp((width-progressWidth)/2,margin*2+locationWidth,width-creditsWidth-margin*2-progressWidth) else (width-progressWidth)/2
	local navY=if wide then margin+100 else progressY+84
	local storageWidth=math.min(244,width-margin*2)
	local storageX=width-margin-storageWidth
	local storageY=height-margin-84
	local popupHeight=math.max(48,math.min(282,height-navY-64))
	if margin+150>storageX then popupHeight=math.max(48,math.min(popupHeight,storageY-navY-52-margin)) end
	return {
		location={margin,margin,locationWidth,74},
		credits={width-margin-creditsWidth,margin,creditsWidth,74},
		progress={progressX,progressY,progressWidth,74},
		nav={margin,navY,124,if collapsed then 46 else 282},
		navPopup={margin,navY+52,150,popupHeight},
		storage={storageX,storageY,storageWidth,84},
		menu={math.max(margin,(width-math.min(540,width-margin*2))/2),margin,math.min(540,width-margin*2),math.max(180,math.min(430,height-margin*2))},
		collapsed=collapsed,
	}
end

return Layout
]=])
install(client,"ModuleScript","HUDModel",[=[local Model={}

local function number(value)
	return typeof(value)=="number" and value==value and math.abs(value)<math.huge
end

function Model.values(attributes,toolName,moonProgress)
	local credits=attributes.Credits
	local dust,capacity=attributes.Dust,attributes.DustCapacity
	local storage=number(dust) and number(capacity) and capacity>0 and dust>=0
	local zone=attributes.ZoneCleaningPercent
	local zoneAvailable=number(zone)
	local progress=if zoneAvailable then math.clamp(zone/100,0,1) elseif number(moonProgress) then math.clamp(moonProgress,0,1) else nil
	return {
		credits=if number(credits) then string.format("%s",math.floor(credits)) else "—",
		storage=if storage then string.format("%d / %d",math.floor(dust),math.floor(capacity)) else "— / —",
		storageRatio=if storage then math.clamp(dust/capacity,0,1) else nil,
		full=storage and dust>=capacity,
		tool=toolName or "No vacuum equipped",
		progress=progress,
		progressTitle=if zoneAvailable then "ZONE CLEANING" elseif number(moonProgress) then "MOON CLEANING" else "ZONE CLEANING",
		progressText=if number(progress) then string.format("%.1f%%",progress*100) else "—",
	}
end

return Model
]=])
install(client,"ModuleScript","LiquidGlassHUD",[=[local Players=game:GetService("Players")
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local Layout=require(script.Parent.HUDLayout)
local Model=require(script.Parent.HUDModel)
local HUD={}
HUD.__index=HUD
local singleton

local function rectangle(object,rect)
	object.Position=UDim2.fromOffset(rect[1],rect[2])
	object.Size=UDim2.fromOffset(rect[3],rect[4])
end

function HUD:refresh()
	local player=Players.LocalPlayer
	local character=player.Character
	local tool=character and character:FindFirstChildOfClass("Tool")
	local values=Model.values({Credits=player:GetAttribute("Credits"),Dust=player:GetAttribute("Dust"),
		DustCapacity=player:GetAttribute("DustCapacity"),ZoneCleaningPercent=player:GetAttribute("ZoneCleaningPercent")},tool and tool.Name,self.moonProgress)
	self.values=values
	self.creditValue.Text=values.credits
	self.toolValue.Text=values.tool
	self.storageValue.Text="DUST STORAGE   "..values.storage
	self.storageBar(values.storageRatio,values.full)
	self.progressTitle.Text=if self.loading~=nil then "PREPARING MOON" else values.progressTitle
	self.progressValue.Text=if self.loading~=nil then string.format("%d%%",self.loading) else values.progressText
	self.zoneBar(if self.loading~=nil then self.loading/100 else values.progress,false)
	self.status.Text=self.diagnostic or self.worldStatus or "WASD · Space to jump · Right-drag to look"
	if self.selected=="Tools" and self.menuText then self.menuText.Text="Equipped: "..values.tool.."\n\nEquipment purchases are not available in this build." end
end

function HUD:SetLoading(percent)
	self.loading=percent
	self.zoneName.Text="Preparing lunar surface…"
	self.worldStatus="Generating terrain • please wait"
	self:refresh()
end

function HUD:SetLocation(region,grounded)
	self.loading=nil
	self.locationTitle.Text="MOON   ·   LEVEL "..tostring(region.Level)
	self.zoneName.Text=region.Name
	self.worldStatus=if grounded then "Grounded · Space to jump" else "Airborne · Radial gravity active"
	self:refresh()
end

function HUD:SetDustDiagnostics(faces,mesh,collected,progress)
	self.diagnostic=string.format("Dust %d/6 · %s · Collected %d",faces,if mesh then "Mesh" else "Fallback",collected)
	self.moonProgress=progress
	self:refresh()
end

function HUD:close()
	self.transition+=1
	local token=self.transition
	self.selected=nil
	for _,select in self.selectors do select(false) end
	Glass.animate(self.menuScale,{Scale=0.985},Theme.Animation.Menu)
	task.delay(Theme.duration(Theme.Animation.Menu),function() if self.transition==token then self.menu.Visible=false end end)
end

function HUD:open(name)
	if self.selected==name and self.menu.Visible then self:close(); return end
	self.transition+=1
	self.selected=name
	for key,select in self.selectors do select(key==name) end
	self.menu.Visible=true
	self.menuScale.Scale=if Theme.preferences().reducedMotion then 1 else 0.985
	Glass.animate(self.menuScale,{Scale=1},Theme.Animation.Menu)
	self.menuTitle.Text=({Tools="Equipment",Base="Base construction",Robots="Robot management",Planets="Planets",Settings="Settings"})[name]
	for _,child in self.body:GetChildren() do child:Destroy() end
	local list=Instance.new("UIListLayout")
	list.Padding=UDim.new(0,10)
	list.SortOrder=Enum.SortOrder.LayoutOrder
	list.Parent=self.body
	local function paragraph(text)
		local label=Glass.text(self.body,"Description",text,UDim2.new(1,-10,0,0),UDim2.new(),15,Theme.Colors.Secondary)
		label.TextWrapped=true
		label.TextTruncate=Enum.TextTruncate.None
		label.AutomaticSize=Enum.AutomaticSize.Y
		label.LayoutOrder=#self.body:GetChildren()
		return label
	end
	if name=="Tools" then
		self.menuText=paragraph("Equipped: "..self.values.tool.."\n\nEquipment purchases are not available in this build.")
	elseif name=="Base" then paragraph("Base construction is not available in this build. No purchases or building actions are enabled.")
	elseif name=="Robots" then paragraph("Robot management is not available in this build. Robot purchases and upgrades are not connected.")
	elseif name=="Planets" then
		local config=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetConfig)
		paragraph(string.format("Current world: Moon\nRadius: %g studs\n\nAdditional planetary operations are not available in this build.",config.Radius))
	else
		paragraph("Interface preferences are local to this session. Roblox accessibility preferences remain respected.")
		for _,item in {{"Opaque","Reduce transparency"},{"ReducedMotion","Reduce motion"},{"SimpleEffects","Simplify effects"}} do
			local button=Glass.button(self.body,item[1],"",UDim2.new(1,-12,0,48),UDim2.new())
			button.LayoutOrder=#self.body:GetChildren()
			local function update() button.Text=item[2]..": "..(if Theme.Overrides[item[1]] then "On" else "Auto") end
			update()
			button.Activated:Connect(function() Theme.setOverride(item[1],not Theme.Overrides[item[1]]); update() end)
		end
		paragraph((self.diagnostic or "Dust renderer initializing").."\n"..(self.worldStatus or "Preparing Moon").."\nHold F in Studio to debug-clean dust.")
		if self.checkpointRemote then
			paragraph("Studio surface checkpoints")
			local row=Instance.new("Frame")
			row.Size=UDim2.new(1,-12,0,110)
			row.BackgroundTransparency=1
			row.LayoutOrder=#self.body:GetChildren()
			row.Parent=self.body
			for index,title in {"Start","+X","−X","+Z","−Z","Bottom"} do
				local button=Glass.button(row,"Checkpoint"..index,title,UDim2.new(1/3,-8,0,48),UDim2.new((index-1)%3/3,0,0,math.floor((index-1)/3)*58))
				button.Activated:Connect(function() self.checkpointRemote:FireServer("Checkpoint",index) end)
			end
		end
	end
	self.body.CanvasPosition=Vector2.zero
end

function HUD:checkpoints(remote) self.checkpointRemote=remote end

function HUD:resize()
	if self.root.AbsoluteSize.X<280 or self.root.AbsoluteSize.Y<240 then return end
	local layout=Layout.calculate(self.root.AbsoluteSize.X,self.root.AbsoluteSize.Y)
	self.layout=layout
	rectangle(self.location,layout.location)
	rectangle(self.credits,layout.credits)
	rectangle(self.progress,layout.progress)
	rectangle(self.storage,layout.storage)
	rectangle(self.navToggle,layout.nav)
	self.navToggle.Visible=layout.collapsed
	rectangle(self.nav,if layout.collapsed then layout.navPopup else layout.nav)
	self.nav.Visible=not layout.collapsed or self.navExpanded
	rectangle(self.menu,layout.menu)
end

function HUD.get()
	if singleton and singleton.gui.Parent then return singleton end
	local player=Players.LocalPlayer
	local playerGui=player:WaitForChild("PlayerGui")
	for _,name in {"MoonExplorationHUD","DustDebugHUD","DustfallMovementHUD","DustfallCleaningHUD"} do
		local old=playerGui:FindFirstChild(name)
		if old then old:Destroy() end
	end
	local self=setmetatable({selectors={},connections={},transition=0,navExpanded=false},HUD)
	singleton=self
	local gui=Instance.new("ScreenGui")
	gui.Name,gui.ResetOnSpawn="MoonExplorationHUD",false
	gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
	gui.Parent=playerGui
	self.gui=gui
	local root=Instance.new("Frame")
	root.Name="SafeArea"
	root.BackgroundTransparency=1
	root.Size=UDim2.fromScale(1,1)
	root.Parent=gui
	self.root=root
	local size,position=UDim2.fromOffset(240,74),UDim2.fromOffset(20,20)
	self.location=Glass.panel(root,"Location",size,position)
	self.locationTitle=Glass.text(self.location,"PlanetLevel","MOON   ·   LEVEL —",UDim2.new(1,-32,0,20),UDim2.fromOffset(16,10),12,Theme.Colors.Secondary)
	self.zoneName=Glass.text(self.location,"Zone","Preparing Moon…",UDim2.new(1,-32,0,30),UDim2.fromOffset(16,33),17)
	self.credits=Glass.panel(root,"Credits",size,position)
	Glass.text(self.credits,"Title","CREDITS",UDim2.new(1,-32,0,18),UDim2.fromOffset(16,10),12,Theme.Colors.Secondary)
	self.creditValue=Glass.text(self.credits,"Balance","—",UDim2.new(1,-32,0,30),UDim2.fromOffset(16,32),23,Theme.Colors.Credits)
	self.progress=Glass.panel(root,"ZoneProgress",size,position)
	self.progressTitle=Glass.text(self.progress,"Title","ZONE CLEANING",UDim2.new(0.7,-16,0,18),UDim2.fromOffset(14,10),11,Theme.Colors.Secondary)
	self.progressValue=Glass.text(self.progress,"Percent","—",UDim2.new(0.3,-14,0,18),UDim2.new(0.7,0,0,10),12)
	self.progressValue.TextXAlignment=Enum.TextXAlignment.Right
	self.zoneBar=Glass.progress(self.progress,"ProgressBar",UDim2.fromOffset(14,34),UDim2.new(1,-28,0,7))
	self.status=Glass.text(self.progress,"Status","Preparing Moon",UDim2.new(1,-28,0,18),UDim2.fromOffset(14,48),11,Theme.Colors.Secondary)
	self.storage=Glass.panel(root,"VacuumStorage",size,position)
	self.toolValue=Glass.text(self.storage,"EquippedVacuum","No vacuum equipped",UDim2.new(1,-32,0,22),UDim2.fromOffset(16,10),14)
	self.storageValue=Glass.text(self.storage,"Storage","DUST STORAGE   — / —",UDim2.new(1,-32,0,18),UDim2.fromOffset(16,36),12,Theme.Colors.Secondary)
	self.storageBar=Glass.progress(self.storage,"StorageBar",UDim2.fromOffset(16,64),UDim2.new(1,-32,0,7))
	self.nav=Glass.panel(root,"Navigation",UDim2.fromOffset(124,282),position)
	local scroll=Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency=1
	scroll.Size=UDim2.new(1,-12,1,-12)
	scroll.Position=UDim2.fromOffset(6,6)
	scroll.CanvasSize=UDim2.fromOffset(0,270)
	scroll.ScrollBarThickness=2
	scroll.BorderSizePixel=0
	scroll.Parent=self.nav
	for index,name in {"Tools","Base","Robots","Planets","Settings"} do
		local button,select=Glass.button(scroll,name,name,UDim2.new(1,-4,0,46),UDim2.fromOffset(0,(index-1)*54))
		self.selectors[name]=select
		button.Activated:Connect(function() self:open(name); self.navExpanded=false; self:resize() end)
	end
	self.navToggle=Glass.button(root,"OpenNavigation","Menu",UDim2.fromOffset(124,46),position)
	self.navToggle.Activated:Connect(function() self.navExpanded=not self.navExpanded; self:resize() end)
	self.menu=Glass.panel(root,"Menu",UDim2.fromOffset(540,430),position)
	self.menu.ZIndex=20
	self.menu.Visible=false
	self.menuScale=Instance.new("UIScale")
	self.menuScale.Parent=self.menu
	self.menuTitle=Glass.text(self.menu,"Title","Equipment",UDim2.new(1,-100,0,32),UDim2.fromOffset(20,16),22)
	local close=Glass.button(self.menu,"Close","×",UDim2.fromOffset(44,44),UDim2.new(1,-58,0,14))
	close.Activated:Connect(function() self:close() end)
	self.body=Instance.new("ScrollingFrame")
	self.body.Name="MenuBody"
	self.body.Size,self.body.Position=UDim2.new(1,-40,1,-86),UDim2.fromOffset(20,72)
	self.body.BackgroundTransparency=1
	self.body.BorderSizePixel=0
	self.body.ScrollBarThickness=3
	self.body.CanvasSize=UDim2.new()
	self.body.AutomaticCanvasSize=Enum.AutomaticSize.Y
	self.body.Parent=self.menu
	for _,name in {"Credits","Dust","DustCapacity","ZoneCleaningPercent"} do
		table.insert(self.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	local characterConnections={}
	local function characterAdded(character)
		for _,connection in characterConnections do connection:Disconnect() end
		characterConnections={character.ChildAdded:Connect(function() self:refresh() end),character.ChildRemoved:Connect(function() self:refresh() end)}
		self:refresh()
	end
	table.insert(self.connections,player.CharacterAdded:Connect(characterAdded))
	if player.Character then characterAdded(player.Character) end
	table.insert(self.connections,root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() self:resize() end))
	gui.Destroying:Once(function()
		for _,connection in self.connections do connection:Disconnect() end
		for _,connection in characterConnections do connection:Disconnect() end
	end)
	self:resize()
	self:refresh()
	return self
end

return HUD
]=])
install(client,"ModuleScript","LiquidGlassTheme",[=[local GuiService=game:GetService("GuiService")
local Input=game:GetService("UserInputService")
local Theme={
	Colors={
		Tint=Color3.fromRGB(184,216,237),Deep=Color3.fromRGB(38,60,82),
		White=Color3.fromRGB(243,250,255),Cyan=Color3.fromRGB(131,241,230),
		Secondary=Color3.fromRGB(173,197,212),Credits=Color3.fromRGB(255,213,138),
		Warning=Color3.fromRGB(246,184,93),
	},
	Transparency=0.34,Radius=22,ButtonRadius=18,Border=1,
	Animation={Hover=0.12,Value=0.24,Menu=0.20},
	Overrides={Opaque=false,ReducedMotion=false,SimpleEffects=false},
}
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
	return {
		transparency=if Theme.Overrides.Opaque then 0 else math.clamp(preferred,0,1),
		reducedMotion=reduced or Theme.Overrides.ReducedMotion,
		simple=low or Theme.Overrides.SimpleEffects,
	}
end

function Theme.setOverride(name,value)
	assert(Theme.Overrides[name]~=nil,"Unknown UI preference")
	Theme.Overrides[name]=value==true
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
local hud=require(script.Parent.LiquidGlassHUD).get()
task.spawn(function()
	while hud.gui.Parent do
		local world = workspace:FindFirstChild("DustfallMoonWorld")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not world or not world:GetAttribute("Ready") then
			hud:SetLoading(if world then world:GetAttribute("Progress") or 0 else 0)
		elseif root then
			local region = Regions.Definitions[Regions.sample(Surface.up(root.Position))]
			hud:SetLocation(region,root:GetAttribute("Grounded"))
		end
		task.wait(0.15)
	end
end)

local remote = Shared:WaitForChild("PlanetInput")
local Camera = require(script.Parent.PlanetCameraController)
Camera.start()
require(script.Parent.PlanetMovementController).start(Camera,remote)

if RunService:IsStudio() and Config.StudioDiagnostics then
	hud:checkpoints(remote)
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
local dustshared=folder(game:GetService("ReplicatedStorage"),"DustfallDust")
local dustserver=folder(game:GetService("ServerScriptService"),"DustRuntime")
local dustclient=folder(game:GetService("StarterPlayer").StarterPlayerScripts,"DustRuntime")
install(dustshared,"ModuleScript","DustConfig",[=[return {
	CellsPerFace = 512,
	ChunkCells = 16,
	MeanDepth = 0.65,
	MinDepth = 0.4,
	MaxDepth = 1.0,
	Color = Color3.fromRGB(153,152,154),
	NearDistance = 28,
	FarLevel = 4,
	MeshMaxFarLevel = 5,
	MaxLevel = 9,
	SurfaceError = 0.2,
	MaxQuadsPerFace = 4500,
	FallbackMaxQuadsPerFace = 850,
	FallbackNearDistance = 10,
	RefreshSeconds = 1,
	DebugEnabled = true,
	DebugRadius = 2.5,
	DebugRate = 5,
}
]=])
install(dustshared,"ModuleScript","DustGrid",[=[local Config = require(script.Parent.DustConfig)
local Grid = {}
Grid.Faces = {
	{Vector3.xAxis,-Vector3.zAxis,Vector3.yAxis},
	{-Vector3.xAxis,Vector3.zAxis,Vector3.yAxis},
	{Vector3.yAxis,Vector3.xAxis,-Vector3.zAxis},
	{-Vector3.yAxis,Vector3.xAxis,Vector3.zAxis},
	{Vector3.zAxis,Vector3.xAxis,Vector3.yAxis},
	{-Vector3.zAxis,-Vector3.xAxis,Vector3.yAxis},
}

function Grid.direction(face,x,y)
	local axes = Grid.Faces[face]
	return (axes[1]+axes[2]*(x/Config.CellsPerFace*2-1)+axes[3]*(y/Config.CellsPerFace*2-1)).Unit
end

function Grid.cell(direction)
	local face,best = 1,-math.huge
	for index,axes in Grid.Faces do
		local dot = direction:Dot(axes[1])
		if dot>best then face,best=index,dot end
	end
	local axes = Grid.Faces[face]
	local x = math.floor((direction:Dot(axes[2])/best+1)*0.5*Config.CellsPerFace)
	local y = math.floor((direction:Dot(axes[3])/best+1)*0.5*Config.CellsPerFace)
	return face,math.clamp(x,0,Config.CellsPerFace-1),math.clamp(y,0,Config.CellsPerFace-1)
end

function Grid.address(face,x,y)
	local size = Config.ChunkCells
	local width = Config.CellsPerFace/size
	return (face-1)*width*width+math.floor(y/size)*width+math.floor(x/size)+1,(y%size)*size+x%size
end

return Grid
]=])
install(dustshared,"ModuleScript","DustPlanner",[=[local Config=require(script.Parent.DustConfig)
local Planner={}

-- Returns a complete partition, never a partially built face. The cell state
-- drives subdivision even at a distance, so narrow cleaned paths stay holes.
function Planner.face(face,state,focus,sample,settings)
	local quads={}
	local failed=false
	local function visit(x,y,size,level)
		if failed then return end
		local removed=state:count(face,x,y,size)
		if removed==size*size then return end
		local a=sample(face,x,y)
		local b=sample(face,x+size,y)
		local c=sample(face,x+size,y+size)
		local d=sample(face,x,y+size)
		local mid=sample(face,x+size/2,y+size/2)
		local near=focus and (mid.position-focus).Magnitude<settings.near+(a.position-c.position).Magnitude/2
		local error=(mid.position-(a.position+b.position+c.position+d.position)/4).Magnitude
		local split=removed>0 or level<Config.FarLevel or (near and level<Config.MaxLevel)
			or (level<settings.farLevel and error>Config.SurfaceError)
		if size>1 and split then
			local half=size/2
			visit(x,y,half,level+1); visit(x+half,y,half,level+1)
			visit(x+half,y+half,half,level+1); visit(x,y+half,half,level+1)
		else
			table.insert(quads,{a,b,c,d,face=face,x=x,y=y,size=size})
			if #quads>settings.budget then failed=true end
		end
	end
	visit(0,0,Config.CellsPerFace,0)
	return if failed then nil else quads
end

return Planner
]=])
install(dustshared,"ModuleScript","DustState",[=[local Config = require(script.Parent.DustConfig)
local Grid = require(script.Parent.DustGrid)
local State = {}
State.__index = State

function State.new()
	return setmetatable({chunks={},counts={},version=0},State)
end

function State:removed(face,x,y)
	local id,bit = Grid.address(face,x,y)
	local data = self.chunks[id]
	return data ~= nil and bit32.band(buffer.readu8(data,math.floor(bit/8)),2^(bit%8))~=0
end

function State:remove(face,x,y)
	if self:removed(face,x,y) then return false end
	local id,bit = Grid.address(face,x,y)
	local data = self.chunks[id]
	if not data then data=buffer.create(Config.ChunkCells^2/8); self.chunks[id]=data end
	local offset = math.floor(bit/8)
	buffer.writeu8(data,offset,bit32.bor(buffer.readu8(data,offset),2^(bit%8)))
	self.counts[id] = (self.counts[id] or 0)+1
	self.version += 1
	return true
end

function State:count(face,x,y,size)
	local chunk = Config.ChunkCells
	if size>=chunk then
		local count=0
		for yy=y,y+size-1,chunk do
			for xx=x,x+size-1,chunk do
				local id=Grid.address(face,xx,yy)
				count += self.counts[id] or 0
			end
		end
		return count
	end
	local count=0
	for yy=y,y+size-1 do for xx=x,x+size-1 do if self:removed(face,xx,yy) then count+=1 end end end
	return count
end

function State:snapshot()
	local chunks={}
	for id,data in self.chunks do chunks[id]={buffer.tostring(data),self.counts[id]} end
	return {version=self.version,chunks=chunks}
end

function State.fromSnapshot(snapshot)
	local state=State.new()
	state.version=snapshot.version
	for id,record in snapshot.chunks do
		state.chunks[id]=buffer.fromstring(record[1])
		state.counts[id]=record[2]
	end
	return state
end

return State
]=])
install(dustshared,"ModuleScript","DustSurface",[=[local Moon = game:GetService("ReplicatedStorage").DustfallMoon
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
]=])
install(dustserver,"Script","DustLayer",[=[local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallDust")
local Moon=game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config=require(Shared.DustConfig)
local Planet=require(Moon.PlanetConfig)
local Service=require(script.Parent.DustService)

local world=workspace:WaitForChild("DustfallMoonWorld")
while not world:GetAttribute("Ready") do world:GetAttributeChangedSignal("Ready"):Wait() end
local events=Instance.new("RemoteEvent")
events.Name,events.Parent="DustChanges",Shared
local intent=Instance.new("RemoteEvent")
intent.Name,intent.Parent="DebugClean",Shared
local snapshot=Instance.new("RemoteFunction")
snapshot.Name,snapshot.Parent="DustSnapshot",Shared
local clients={}
Players.PlayerRemoving:Connect(function(player) clients[player]=nil end)
snapshot.OnServerInvoke=function(player)
	local state=clients[player] or {time=0,tokens=0,last=0,snapshot=-math.huge}
	clients[player]=state
	if os.clock()-state.snapshot<5 then return nil end
	state.snapshot=os.clock()
	return Service.state:snapshot()
end
intent.OnServerEvent:Connect(function(player,active)
	if not Config.DebugEnabled or not RunService:IsStudio() or typeof(active)~="boolean" then return end
	local state=clients[player]
	if not state then return end
	local now=os.clock()
	if not active then state.active=false; state.tokens=0; return end
	if now-state.last<0.08 then return end
	state.last,state.time,state.active=now,now,true
end)
local elapsed=0
RunService.Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<0.1 then return end
	local step=elapsed
	elapsed=0
	for player,state in clients do
		local character=player.Character
		local root=character and character:FindFirstChild("HumanoidRootPart")
		local humanoid=character and character:FindFirstChildOfClass("Humanoid")
		if not state.active or os.clock()-state.time>0.6 or not root or not humanoid or humanoid.Health<=0 then state.tokens=0; continue end
		state.tokens=math.min(1,state.tokens+step*Config.DebugRate)
		if state.tokens<1 then continue end
		local up=(root.Position-Planet.Center).Unit
		local ray=RaycastParams.new()
		ray.FilterType=Enum.RaycastFilterType.Include
		ray.FilterDescendantsInstances={workspace.Terrain}
		local hit=workspace:Raycast(root.Position+root.CFrame.LookVector*2.5,-up*10,ray)
		if not hit or (hit.Position-root.Position).Magnitude>8 then continue end
		local removed=Service.cleanAt(hit.Position,Config.DebugRadius,1)
		if #removed>0 then
			state.tokens-=1
			player:SetAttribute("DebugDustCollected",(player:GetAttribute("DebugDustCollected") or 0)+#removed)
			events:FireAllClients(Service.state.version,removed)
		end
	end
end)
]=])
install(dustserver,"ModuleScript","DustService",[=[local Shared = game:GetService("ReplicatedStorage").DustfallDust
local Moon = game:GetService("ReplicatedStorage").DustfallMoon
local Planet = require(Moon.PlanetConfig)
local Grid = require(Shared.DustGrid)
local Surface = require(Shared.DustSurface)
local State = require(Shared.DustState)
local Service = {state=State.new()}

-- Server-internal API for future vacuums. Callers supply a validated position;
-- clients never supply cell IDs, amounts or rewards.
function Service.cleanAt(position,radius,limit)
	local direction=(position-Planet.Center).Unit
	local candidates,seen = {},{}
	-- Sample a small tangent disk, including across cube-face boundaries.
	local tangent=direction:Cross(if math.abs(direction.Y)<0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	local other=direction:Cross(tangent)
	for y=-4,4 do for x=-4,4 do
		local sample=(direction+(tangent*x+other*y)*(radius/4/Planet.Radius)).Unit
		local face,xx,yy=Grid.cell(sample)
		local key=face..":"..xx..":"..yy
		if seen[key] then continue end
		seen[key]=true
		if Service.state:removed(face,xx,yy) then continue end
		local cellDirection=Grid.direction(face,xx+0.5,yy+0.5)
		local _,point=Surface.sample(cellDirection)
		local distance=(point-position).Magnitude
		if distance<=radius then table.insert(candidates,{face,xx,yy,distance,point}) end
	end end
	table.sort(candidates,function(a,b) return a[4]<b[4] end)
	local removed={}
	for _,cell in candidates do
		if #removed>=limit then break end
		if Service.state:remove(cell[1],cell[2],cell[3]) then table.insert(removed,cell) end
	end
	return removed
end

return Service
]=])
install(dustclient,"ModuleScript","DustBackend",[=[local AssetService=game:GetService("AssetService")
local Config=require(game:GetService("ReplicatedStorage").DustfallDust.DustConfig)
local Backend={}

local function decorate(part)
	part.Name="DustVisual"
	part.Anchored=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	part.CastShadow=false
	part.Material=Enum.Material.Sand
	part.Color=Config.Color
	part.Reflectance=0
end

function Backend.probe()
	local ok,mesh=pcall(function() return AssetService:CreateEditableMesh() end)
	if ok and mesh then mesh:Destroy(); return true end
	return false
end

function Backend.mesh(quads,parent)
	local mesh
	local part
	local cells={}
	local ok,message=pcall(function()
		mesh=AssetService:CreateEditableMesh()
		assert(mesh,"EditableMesh memory budget exhausted")
		local anchor=quads[1][1].position
		local vertices={}
		local activeFaces
		local activeColor
		local colors={}
		local function vertex(position)
			local key=string.format("%.7f:%.7f:%.7f",position.X,position.Y,position.Z)
			local id=vertices[key]
			if not id then id=mesh:AddVertex(position-anchor); vertices[key]=id end
			return id
		end
		local function triangle(a,b,c)
			local id=mesh:AddTriangle(vertex(a),vertex(b),vertex(c))
			mesh:SetFaceColors(id,{activeColor,activeColor,activeColor})
			if activeFaces then table.insert(activeFaces,id) end
		end
		for index,q in quads do
			local variation=(q.x*13+q.y*7+q.face)%7-3
			activeColor=colors[variation]
			if not activeColor then
				activeColor=mesh:AddColor(Color3.fromRGB(153+variation,152+variation,154+variation),1)
				colors[variation]=activeColor
			end
			activeFaces=if q.size==1 then {} else nil
			if activeFaces then cells[q.x..":"..q.y]=activeFaces end
			triangle(q[1].position,q[2].position,q[3].position)
			triangle(q[1].position,q[3].position,q[4].position)
			-- Narrow side skirts close LOD T-junctions down to the permanent
			-- surface. They disappear with the same leaf as the top dust face.
			for i=1,4 do
				local j=i%4+1
				triangle(q[i].position,q[i].ground,q[j].position)
				triangle(q[i].ground,q[j].ground,q[j].position)
			end
			if index%100==0 then task.wait() end
		end
		part=AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
		decorate(part)
		part.Color=Color3.new(1,1,1)
		part.CFrame=CFrame.new(anchor+mesh:GetCenter())
		part.Size=mesh:GetSize()
		-- Top faces have verified outward winding; no restricted DoubleSided
		-- authoring-property write is required at runtime.
		part.Parent=parent
	end)
	if not ok then
		if part then part:Destroy() end
		if mesh then mesh:Destroy() end
		return nil,message
	end
	return {
		Destroy=function() part:Destroy(); mesh:Destroy() end,
		RemoveCell=function(_,x,y)
			local key=x..":"..y
			local faces=cells[key]
			if not faces then return false end
			for _,id in faces do mesh:RemoveFace(id) end
			cells[key]=nil
			return true
		end,
	}
end

-- Two thin WedgeParts form one triangle. This uses built-in geometry and needs
-- neither mesh uploads nor Editable APIs. Lower distant detail is explicit.
local function triangle(a,b,c,parent,color)
	local ab,ac,bc=b-a,c-a,c-b
	if ab:Dot(ab)>ac:Dot(ac) and ab:Dot(ab)>bc:Dot(bc) then a,c=c,a
	elseif ac:Dot(ac)>bc:Dot(bc) then a,b=b,a end
	ab,ac,bc=b-a,c-a,c-b
	local normal=ac:Cross(ab)
	if normal.Magnitude<1e-6 or bc.Magnitude<1e-6 then return end
	local right=normal.Unit
	local back=bc.Unit
	local up=back:Cross(right).Unit
	local height=math.abs(ab:Dot(up))
	for _,data in {{(a+b)/2,right,back,math.abs(ab:Dot(back))},{(a+c)/2,-right,-back,math.abs(ac:Dot(back))}} do
		if height<0.001 or data[4]<0.001 then continue end
		local wedge=Instance.new("WedgePart")
		decorate(wedge)
		wedge.Color=color
		wedge.Size=Vector3.new(0.05,height,data[4])
		wedge.CFrame=CFrame.fromMatrix(data[1],data[2],up,data[3])
		wedge.Parent=parent
	end
end

function Backend.wedges(quads,parent)
	local folder=Instance.new("Folder")
	folder.Name="SegmentedDustFallback"
	local cells={}
	for index,q in quads do
		local variation=(q.x*13+q.y*7+q.face)%7-3
		local color=Color3.fromRGB(153+variation,152+variation,154+variation)
		local target=folder
		if q.size==1 then
			target=Instance.new("Folder")
			target.Name="FineCell"
			target.Parent=folder
			cells[q.x..":"..q.y]=target
		end
		triangle(q[1].position,q[2].position,q[3].position,target,color)
		triangle(q[1].position,q[3].position,q[4].position,target,color)
		if index%50==0 then task.wait() end
	end
	folder.Parent=parent
	return {
		Destroy=function() folder:Destroy() end,
		RemoveCell=function(_,x,y)
			local key=x..":"..y
			if not cells[key] then return false end
			cells[key]:Destroy(); cells[key]=nil
			return true
		end,
	}
end

return Backend
]=])
install(dustclient,"LocalScript","DustLayer",[=[local Players=game:GetService("Players")
local Actions=game:GetService("ContextActionService")
local RunService=game:GetService("RunService")
local Debris=game:GetService("Debris")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallDust")
local Config=require(Shared.DustConfig)
local State=require(Shared.DustState)
local Renderer=require(script.Parent.DustRenderer)
local Grid=require(Shared.DustGrid)
local Planet=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetConfig)
local player=Players.LocalPlayer
local events=Shared:WaitForChild("DustChanges")
local snapshot=Shared:WaitForChild("DustSnapshot")
local intent=Shared:WaitForChild("DebugClean")
local pending={}
local renderer

local function changes(version,cells)
	if not renderer then table.insert(pending,{version,cells}); return end
	if version<=renderer.state.version then return end
	for _,cell in cells do
		renderer.state:remove(cell[1],cell[2],cell[3])
		local handle=renderer.faces[cell[1]]
		if handle then handle:RemoveCell(cell[2],cell[3]) end
		renderer.dirty[cell[1]]=true
		local character=player.Character
		local root=character and character:FindFirstChild("HumanoidRootPart")
		if root and (root.Position-cell[5]).Magnitude<60 then
			local puff=Instance.new("Part")
			puff.Anchored=true
			puff.Transparency=1
			puff.CanCollide,puff.CanTouch,puff.CanQuery=false,false,false
			puff.Position=cell[5]
			puff.Parent=workspace
			local emitter=Instance.new("ParticleEmitter")
			emitter.Texture="rbxasset://textures/particles/smoke_main.dds"
			emitter.Color=ColorSequence.new(Config.Color)
			emitter.Size=NumberSequence.new(0.2)
			emitter.Lifetime=NumberRange.new(0.15,0.3)
			emitter.Speed=NumberRange.new(0.5,1)
			emitter.Rate=0
			emitter.Parent=puff
			emitter:Emit(4)
			Debris:AddItem(puff,0.5)
		end
	end
	renderer.state.version=version
end
events.OnClientEvent:Connect(changes)
local data=snapshot:InvokeServer()
assert(data,"Dust snapshot was rate limited; rejoin to initialize")
renderer=Renderer.new(State.fromSnapshot(data))
for _,event in pending do changes(event[1],event[2]) end
pending={}

local hud=require(player.PlayerScripts:WaitForChild("MoonRuntime"):WaitForChild("LiquidGlassHUD")).get()
local gui=hud.gui

local held=false
if Config.DebugEnabled and RunService:IsStudio() then
	Actions:BindAction("DustDebugClean",function(_,state)
		if state==Enum.UserInputState.Begin then held=true; intent:FireServer(true)
		elseif state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then held=false; intent:FireServer(false) end
		return Enum.ContextActionResult.Sink
	end,true,Enum.KeyCode.F)
	Actions:SetTitle("DustDebugClean","Clean dust")
	Actions:SetPosition("DustDebugClean",UDim2.new(1,-70,1,-160))
end
game:GetService("UserInputService").WindowFocusReleased:Connect(function() held=false; intent:FireServer(false) end)
task.spawn(function()
	while gui.Parent do
		if held then intent:FireServer(true) end
		task.wait(0.25)
	end
end)

local built={}
local lastFace=0
local priorNear={}
while gui.Parent do
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local focus=root and root.Position
	local moved=focus and (not renderer.lastFocus or (focus-renderer.lastFocus).Magnitude>6)
	if moved then
		local direction=(focus-Planet.Center).Unit
		local current=Grid.cell(direction)
		local dominant=direction:Dot(Grid.Faces[current][1])
		local near={}
		for face,axes in Grid.Faces do
			if direction:Dot(axes[1])>dominant-0.15 then near[face]=true end
			if near[face] or priorNear[face] then renderer.dirty[face]=true end
		end
		priorNear=near
		renderer.lastFocus=focus
		-- Bounded cache; native samples are reconstructed on the next sweep.
		renderer.cache={}
	end
	local worked=false
	for offset=1,6 do
		local face=(lastFace+offset-1)%6+1
		if not built[face] or renderer.dirty[face] then
			local version=renderer.state.version
			renderer.dirty[face]=nil
			if Renderer.face(renderer,face,focus) then built[face]=true else renderer.dirty[face]=true end
			if renderer.state.version~=version then renderer.dirty[face]=true end
			lastFace=face
			worked=true
			break
		end
	end
	local complete=0
	for _ in built do complete+=1 end
	hud:SetDustDiagnostics(complete,renderer.mesh,player:GetAttribute("DebugDustCollected") or 0,
		renderer.state.version/(6*Config.CellsPerFace^2))
	task.wait(if worked then 0.05 else Config.RefreshSeconds)
end
]=])
install(dustclient,"ModuleScript","DustRenderer",[=[local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Config=require(Shared.DustConfig)
local Grid=require(Shared.DustGrid)
local Surface=require(Shared.DustSurface)
local Planner=require(Shared.DustPlanner)
local Backend=require(script.Parent.DustBackend)
local Renderer={}

function Renderer.new(state)
	local folder=Instance.new("Folder")
	folder.Name="LocalMoonDust"
	folder.Parent=workspace
	return {state=state,folder=folder,faces={},mesh=Backend.probe(),cache={},dirty={},lastFocus=nil}
end

function Renderer.face(renderer,face,focus)
	local cache=renderer.cache
	local lastYield=os.clock()
	local function sample(f,x,y)
		local direction=Grid.direction(f,x,y)
		-- Canonical direction cache shares vertices at cube-face edges.
		local key=string.format("%.7f:%.7f:%.7f",direction.X,direction.Y,direction.Z)
		local record=cache[key]
		local near=focus and (Surface.analytic(direction)-focus).Magnitude<Config.NearDistance*2
		if not record or (near and (not record.native or record.far)) then
			local position,ground,normal,native=Surface.sample(direction)
			record={position=position,ground=ground,normal=normal,native=native,far=not near}
			cache[key]=record
			if os.clock()-lastYield>0.006 then task.wait(); lastYield=os.clock() end
		end
		return record
	end
	local function plan()
		return Planner.face(face,renderer.state,focus,sample,{
			near=if renderer.mesh then Config.NearDistance else Config.FallbackNearDistance,
			farLevel=if renderer.mesh then Config.MeshMaxFarLevel else Config.FarLevel,
			budget=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace,
		})
	end
	local quads=plan()
	if not quads then
		warn("Dust face budget exceeded; retaining previous visual. Masked/prebaked renderer required for very fragmented cleaning.")
		return false
	end
	local replacement
	if #quads>0 then
		if renderer.mesh then
			local message
			replacement,message=Backend.mesh(quads,renderer.folder)
			if not replacement then
				warn("Dust EditableMesh unavailable; using coarse segmented fallback: "..tostring(message))
				renderer.mesh=false
				quads=plan()
				if not quads then return false end
			end
		end
		if not replacement then replacement=Backend.wedges(quads,renderer.folder) end
		-- Events can arrive while mesh creation yields. Do not repaint a cell
		-- that was collected during this build.
		for _,q in quads do
			local removed=renderer.state:count(face,q.x,q.y,q.size)
			if removed>0 then
				if q.size==1 then replacement:RemoveCell(q.x,q.y)
				else replacement:Destroy(); return false end
			end
		end
	end
	local old=renderer.faces[face]
	renderer.faces[face]=replacement
	if old then old:Destroy() end
	return true
end

return Renderer
]=])
print("Moon and dust source installed. BakeMoon is optional; Play generates missing terrain.")
