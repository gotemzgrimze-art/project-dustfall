-- Generated from src/moon. Run in Studio Command Bar in EDIT mode.
assert(not game:GetService("RunService"):IsRunning(), "Stop Play first")
local baseplate=workspace:FindFirstChild("Baseplate")
if baseplate then baseplate:Destroy() end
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

function Surface.raycast(direction)
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = {workspace.Terrain}
	local outer = Config.Radius*(1+Config.Terrain.HeightLimitFraction)+24
	return workspace:Raycast(Config.Center+direction.Unit*outer,-direction.Unit*outer,ray)
end

return Surface
]=])
install(server,"Script","Moon",[=[-- Remove the template floor before any dependency loading can yield or fail.
local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate then baseplate:Destroy() end

local Players = game:GetService("Players")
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
for _, name in {"SpawnLocation","DustfallPrototype"} do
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
local initialized={}
local function load(player)
	if loading[player] or player.Parent ~= Players then return end
	loading[player] = true
	local before=player.Character
	local ok,message = pcall(function() player:LoadCharacterAsync() end)
	loading[player] = nil
	if not ok and player.Parent == Players then
		warn("Dustfall character load failed; retrying: "..tostring(message))
		task.delay(2,function()
			if player.Parent~=Players then return end
			local current=player.Character
			local humanoid=current and current:FindFirstChildOfClass("Humanoid")
			local root=current and current:FindFirstChild("HumanoidRootPart")
			if current==before or not humanoid or not root or humanoid.Health<=0 then load(player) end
		end)
	end
end
local function added(player)
	if initialized[player] or player.Parent~=Players then return end
	initialized[player]=true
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
Players.PlayerRemoving:Connect(function(player) Controller.remove(player); loading[player]=nil; initialized[player]=nil end)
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
	local humanoid = character:WaitForChild("Humanoid",10)
	local root = character:WaitForChild("HumanoidRootPart",10)
	if not humanoid or not root or player.Character ~= character then return end
	Controller.remove(player)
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
	ground.GroundOffset = Surface.characterOffset(character,root,humanoid)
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
	ray.RespectCanCollide = true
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
	if state then
		state.collisionConnection:Disconnect()
		state.root:SetAttribute("PlanetControllerReady",false)
		state.root:SetAttribute("Grounded",false)
		local attachment=state.force.Attachment0
		state.manager:Destroy()
		state.sensor:Destroy()
		state.force:Destroy()
		if attachment then attachment:Destroy() end
	end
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
		state.ground.GroundOffset=Surface.characterOffset(state.character,root,state.humanoid)
		local floors={workspace.Terrain}
		local bases=workspace:FindFirstChild("DustfallBases")
		if bases then table.insert(floors,bases) end
		state.ray.FilterDescendantsInstances=floors
		local hit = workspace:Raycast(root.Position,-up*(state.ground.GroundOffset+Config.Movement.GroundMargin),state.ray)
		local floorOK = hit and hit.Normal:Dot(up) >= math.cos(math.rad(Config.Movement.MaxSlopeDegrees))
		state.grounded = floorOK and now >= state.ignoreGround and root.AssemblyLinearVelocity:Dot(hit.Normal) <= 3 or false
		if state.grounded then
			state.sensor.SensedPart = hit.Instance
			state.sensor.HitNormal = hit.Normal
			state.sensor.SensedMaterial = hit.Material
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

function Glass.button(parent,name,text,size,position,accent)
	local button=Glass.panel(parent,name,size,position,true)
	button.AutoButtonColor=false
	button.Text=text
	button.Font=Enum.Font.GothamMedium
	button.TextSize=14
	button.TextColor3=Theme.Colors.White
	local scale=Instance.new("UIScale")
	scale.Parent=button
	local selected,hovered=false,false
	accent=accent or Theme.Colors.Cyan
	local stroke=button.ReflectiveBorder
	local gradient=button:FindFirstChildOfClass("UIGradient")
	local defaultGradient=gradient.Color
	local function update()
		local policy=Theme.preferences()
		gradient.Color=if selected then ColorSequence.new(Theme.Colors.Deep:Lerp(accent,0.28),Theme.Colors.Deep) else defaultGradient
		Glass.animate(button,{BackgroundTransparency=math.max(0,(Theme.Transparency-(if hovered then 0.06 else 0))*policy.transparency)},Theme.Animation.Hover)
		Glass.animate(stroke,{Color=if selected then accent else Theme.Colors.White,Transparency=if selected or hovered then 0.24 else 0.48},Theme.Animation.Hover)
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
function Layout.calculate(width,height,touch)
	local margin=if width<600 then 12 else 20
	local wide=width>=760
	local collapsed=width<600 or height<520
	local coinsWidth=if width<600 then 120 else 160
	local locationWidth=math.min(248,width-coinsWidth-margin*3)
	local progressWidth=if wide then math.min(280,width-locationWidth-coinsWidth-margin*4) else math.min(360,width-margin*2)
	local progressY=if wide then margin else margin+84
	local progressX=if wide then math.clamp((width-progressWidth)/2,margin*2+locationWidth,width-coinsWidth-margin*2-progressWidth) else (width-progressWidth)/2
	local navY=if wide then margin+100 else progressY+84
	local storageWidth=math.min(244,width-margin*2)
	local storageX=width-margin-storageWidth
	local storageY=height-margin-84
	local sellY=if touch then math.max(height-232,margin+86) else storageY-58
	local popupHeight=math.max(48,math.min(282,height-navY-64))
	if margin+150>storageX then popupHeight=math.max(48,math.min(popupHeight,storageY-navY-52-margin)) end
	return {
		location={margin,margin,locationWidth,74},
		coins={width-margin-coinsWidth,margin,coinsWidth,74},
		progress={progressX,progressY,progressWidth,74},
		nav={margin,navY,124,if collapsed then 46 else 282},
		navPopup={margin,navY+52,150,popupHeight},
		storage={storageX,storageY,storageWidth,84},
		sell={storageX,sellY,storageWidth,48},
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

function Model.values(attributes,toolName,moonProgress,coinRate)
	local coins=attributes.Coins
	local dust,capacity=attributes.Dust,attributes.DustCapacity
	local storage=number(dust) and number(capacity) and capacity>0 and dust>=0
	local zone=attributes.ZoneCleaningPercent
	local zoneAvailable=number(zone)
	local progress=if zoneAvailable then math.clamp(zone/100,0,1) elseif number(moonProgress) then math.clamp(moonProgress,0,1) else nil
	return {
		coins=if number(coins) then string.format("%s",math.floor(coins)) else "—",
		canSell=storage and dust>0 and attributes.CoinsReady==true and attributes.SellingDust~=true,
		earnings=if storage then math.floor(dust*(coinRate or 1)) else 0,
		selling=attributes.SellingDust==true,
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
local EconomyConfig=require(game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum").EconomyConfig)
local SellButton=require(script.Parent.SellButtonController)
local StorageFeedback=require(script.Parent.StorageFeedback)
local Input=game:GetService("UserInputService")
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
	local values=Model.values({Coins=player:GetAttribute("Coins"),Dust=player:GetAttribute("Dust"),
		CoinsReady=player:GetAttribute("CoinsReady"),SellingDust=player:GetAttribute("SellingDust"),
		DustCapacity=player:GetAttribute("DustCapacity"),ZoneCleaningPercent=player:GetAttribute("ZoneCleaningPercent")},tool and tool.Name,self.moonProgress,EconomyConfig.DUST_TO_COIN_RATE)
	self.values=values
	self.coinValue.Text=values.coins
	self.toolValue.Text=values.tool
	self.storageValue.Text=(if values.full then "STORAGE FULL   " else "DUST STORAGE   ")..values.storage
	self.storageValue.TextColor3=if values.full then Theme.Colors.Warning else Theme.Colors.Secondary
	local pending=values.selling or self.sellPending
	self.sellEnabled=values.canSell and self.sellConnected and not pending
	self.sell.Text=if pending then "SAVING SALE…" elseif player:GetAttribute("CoinsReady")~=true then "COINS CONNECTING…" else string.format("SELL DUST — +%d COINS",values.earnings)
	self.sell.TextTransparency=if self.sellEnabled then 0 else 0.45
	self.sell.Active=self.sellEnabled==true
	self.sell.Selectable=self.sellEnabled==true
	self.sellSelect(values.full or self.sellEnabled==true)
	self.storageBar(values.storageRatio,values.full)
	self.storageFeedback:update(player:GetAttribute("Dust"),values.full,pending)
	self.progressTitle.Text=if self.loading~=nil then "PREPARING MOON" else values.progressTitle
	self.progressValue.Text=if self.loading~=nil then string.format("%d%%",self.loading) else values.progressText
	self.zoneBar(if self.loading~=nil then self.loading/100 else values.progress,false)
	self.status.Text=if self.baseNotice and os.clock()<self.baseNotice.untilTime then self.baseNotice.text else self.worldStatus or "WASD · Space to jump · Right-drag to look"
	if self.selected=="Tools" and self.menuText then self.menuText.Text="Equipped: "..values.tool.."\n\nEquipment purchases are not available in this build." end
	if self.selected=="Base" and self.baseText then
		local config=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
		local rows={}
		for _,definition in config.Buildings do table.insert(rows,(if player:GetAttribute(definition.SaveKey)==true then "✓ " else "○ ")..definition.Name) end
		self.baseText.Text=table.concat(rows,"\n")
	end
end

function HUD:notifyBase(text)
	self.baseNotice={text=text,untilTime=os.clock()+4}
	self:refresh()
end

function HUD:notifySale(text,earned)
	self.noticeToken=(self.noticeToken or 0)+1
	local token=self.noticeToken
	self.saleNotice.Text=text
	self.saleNotice.TextColor3=if earned then Theme.Colors.Coins else Theme.Colors.Secondary
	self.saleNotice.TextTransparency=0
	task.delay(4,function()
		if self.gui.Parent and self.noticeToken==token then Glass.animate(self.saleNotice,{TextTransparency=1},.3) end
	end)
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
	self.diagnostic=string.format("Dust %d/6 · %s · Debug cleaned %d",faces,if mesh then "Mesh" else "Fallback",collected)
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
	elseif name=="Base" then
		local config=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
		paragraph("Your lunar habitat • walk onto ground pads to build.\nAll four starter stages are FREE.")
		local rows={}
		for _,definition in config.Buildings do
			table.insert(rows,(if Players.LocalPlayer:GetAttribute(definition.SaveKey) then "✓ " else "○ ")..definition.Name)
		end
		self.baseText=paragraph(table.concat(rows,"\n"))
		paragraph("The collector and Sell Dust button share your 1 Dust = 1 Coin inventory. Future paid expansions are not enabled.")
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
		local debug=require(game:GetService("ReplicatedStorage").DustfallDust.DustConfig).DebugEnabled
		paragraph((self.diagnostic or "Dust renderer initializing").."\n"..(self.worldStatus or "Preparing Moon")..(if debug and game:GetService("RunService"):IsStudio() then "\nHold F in Studio to debug-clean dust (no inventory)." else ""))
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
	local layout=Layout.calculate(self.root.AbsoluteSize.X,self.root.AbsoluteSize.Y,Input.TouchEnabled)
	self.layout=layout
	rectangle(self.location,layout.location)
	rectangle(self.coins,layout.coins)
	rectangle(self.progress,layout.progress)
	rectangle(self.storage,layout.storage)
	rectangle(self.sell,layout.sell)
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
	self.coins=Glass.panel(root,"Coins",size,position)
	Glass.text(self.coins,"Title","COINS",UDim2.new(1,-32,0,18),UDim2.fromOffset(16,7),12,Theme.Colors.Secondary)
	self.coinValue=Glass.text(self.coins,"Balance","—",UDim2.new(1,-32,0,26),UDim2.fromOffset(16,27),23,Theme.Colors.Coins)
	self.saleNotice=Glass.text(self.coins,"SaleNotice","",UDim2.new(1,-24,0,16),UDim2.fromOffset(12,54),11,Theme.Colors.Coins)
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
	self.sell,self.sellSelect=Glass.button(root,"SellDust","COINS CONNECTING…",UDim2.fromOffset(244,48),position,Theme.Colors.Coins)
	self.sell.TextSize=12
	local coin=Glass.text(self.sell,"CoinIcon","C",UDim2.fromOffset(16,18),UDim2.new(0,8,.5,-9),11,Theme.Colors.Coins)
	coin.TextXAlignment=Enum.TextXAlignment.Center
	coin.BackgroundColor3=Theme.Colors.Coins
	coin.BackgroundTransparency=.85
	local coinCorner=Instance.new("UICorner")
	coinCorner.CornerRadius=UDim.new(1,0)
	coinCorner.Parent=coin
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
	self.storageFeedback=StorageFeedback.new(self)
	for _,name in {"Coins","CoinsReady","SellingDust","Dust","DustCapacity","ZoneCleaningPercent"} do
		table.insert(self.connections,player:GetAttributeChangedSignal(name):Connect(function() self:refresh() end))
	end
	for _,definition in require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig).Buildings do
		table.insert(self.connections,player:GetAttributeChangedSignal(definition.SaveKey):Connect(function() self:refresh() end))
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
	SellButton.start(self)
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
		Secondary=Color3.fromRGB(173,197,212),Coins=Color3.fromRGB(255,213,138),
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
install(client,"ModuleScript","SellButtonController",[=[-- The client sends intent only. Inventory and rewards never travel to the server.
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Controller={}

function Controller.start(hud)
	task.spawn(function()
		local request=Shared:WaitForChild("SellDust")
		local result=Shared:WaitForChild("SaleResult")
		if not hud.gui.Parent then return end
		hud.sellConnected=true
		local lastClick=-math.huge
		table.insert(hud.connections,hud.sell.Activated:Connect(function()
			if not hud.sellEnabled or os.clock()-lastClick<.75 then return end
			lastClick=os.clock()
			hud.sellPending=true
			hud:refresh()
			request:FireServer()
		end))
		table.insert(hud.connections,result.OnClientEvent:Connect(function(status,amount)
			hud.sellPending=status=="Pending" or status=="SessionLost"
			if status=="Sold" then
				if hud.storageFeedback then hud.storageFeedback:sold() end
				hud:notifySale(string.format("+%d COINS",amount),true)
			elseif status=="Pending" then hud:notifySale("Saving sale…",false)
			elseif status=="SessionLost" then hud:notifySale("Please rejoin",false)
			elseif status=="Unavailable" then hud:notifySale("Coins reconnecting",false)
			elseif status=="Empty" then hud:notifySale("No dust to sell",false) end
			hud:refresh()
		end))
		hud:refresh()
	end)
end

return Controller
]=])
install(client,"ModuleScript","StorageFeedback",[=[-- Cosmetic feedback only. Dust comes from inventory attributes; sale rewards
-- continue to come from SaleResult. No balances or gameplay requests live here.
local Theme=require(script.Parent.LiquidGlassTheme)
local Glass=require(script.Parent.GlassComponents)
local Feedback={}
Feedback.__index=Feedback

function Feedback.new(hud)
	local self=setmetatable({hud=hud,pending=0,flushToken=0,noticeToken=0,pulseToken=0},Feedback)
	self.notice=Glass.panel(hud.storage,"CollectionNotice",UDim2.new(1,-24,0,28),UDim2.fromOffset(12,8))
	self.notice.ZIndex=5
	self.notice.Visible=false
	self.label=Glass.text(self.notice,"Amount","",UDim2.fromScale(1,1),UDim2.new(),14,Theme.Colors.Cyan)
	self.label.TextXAlignment=Enum.TextXAlignment.Center
	self.barScale=Instance.new("UIScale")
	self.barScale.Scale=1
	self.barScale.Parent=hud.storage.StorageBar
	self.attention=Instance.new("Frame")
	self.attention.Name="FullStorageAttention"
	self.attention.Size=UDim2.fromScale(1,1)
	self.attention.BackgroundTransparency=1
	self.attention.ZIndex=hud.sell.ZIndex+1
	self.attention.Visible=false
	self.attention.Parent=hud.sell
	local corner=Instance.new("UICorner")
	corner.CornerRadius=UDim.new(0,Theme.ButtonRadius)
	corner.Parent=self.attention
	self.stroke=Instance.new("UIStroke")
	self.stroke.Color,self.stroke.Thickness,self.stroke.Transparency=Theme.Colors.Coins,1,1
	self.stroke.Parent=self.attention
	table.insert(hud.connections,Theme.Changed:Connect(function() self:updateAttention() end))
	hud.gui.Destroying:Once(function()
		self.destroyed=true
		self:setPulse(false)
	end)
	return self
end

function Feedback:setPulse(enabled)
	if self.pulsing==enabled then return end
	self.pulsing=enabled
	self.pulseToken+=1
	local token=self.pulseToken
	self.attention.Visible=enabled
	Glass.animate(self.stroke,{Transparency=1},0) -- Cancel an in-flight pulse immediately.
	if not enabled then return end
	local function pulse(bright)
		if self.destroyed or not self.hud.gui.Parent or token~=self.pulseToken then return end
		Glass.animate(self.stroke,{Transparency=if bright then .48 else .88},.8)
		task.delay(.85,function() pulse(not bright) end)
	end
	pulse(true)
end

function Feedback:updateAttention()
	local policy=Theme.preferences()
	self:setPulse(self.full==true and not self.suppressed and not self.selling
		and self.hud.sellEnabled==true and not policy.reducedMotion and not policy.simple and not self.destroyed)
end

function Feedback:showDust(amount)
	self.noticeToken+=1
	local token=self.noticeToken
	self.label.Text=string.format("+%d DUST",amount)
	self.label.TextTransparency=0
	self.hud.toolValue.Visible=false
	self.notice.Visible=true
	self.notice.Position=UDim2.fromOffset(12,8)
	Glass.animate(self.notice,{Position=UDim2.fromOffset(12,2)},.35)
	task.delay(.65,function()
		if self.destroyed or token~=self.noticeToken then return end
		Glass.animate(self.label,{TextTransparency=1},.2)
		task.delay(.22,function()
			if self.destroyed or token~=self.noticeToken then return end
			self.notice.Visible=false
			self.hud.toolValue.Visible=true
		end)
	end)
end

function Feedback:update(dust,full,selling)
	if typeof(dust)=="number" and dust==dust and dust>=0 and dust<math.huge and dust%1==0 then
		if self.lastDust~=nil and dust>self.lastDust then
			self.pending+=dust-self.lastDust
			if not self.flushScheduled then
				self.flushScheduled=true
				local token=self.flushToken
				task.delay(.5,function()
					if self.destroyed or token~=self.flushToken then return end
					self.flushScheduled=false
					local amount=self.pending
					self.pending=0
					if amount>0 then self:showDust(amount) end
				end)
			end
		end
		self.lastDust=dust
	else self.lastDust=nil end
	if not full then self.suppressed=false end
	if full and not self.full and Theme.duration(.12)>0 then
		Glass.animate(self.barScale,{Scale=1.035},.12)
		task.delay(.13,function()
			if not self.destroyed then Glass.animate(self.barScale,{Scale=1},.16) end
		end)
	elseif not full then Glass.animate(self.barScale,{Scale=1},0) end
	self.full,self.selling=full==true,selling==true
	self:updateAttention()
end

function Feedback:sold()
	-- SaleResult may arrive before the replicated zero-Dust attribute.
	self.suppressed=true
	self:setPulse(false)
	Glass.animate(self.barScale,{Scale=1},0)
	self.pending,self.flushScheduled=0,false
	self.flushToken+=1
	self.noticeToken+=1
	self.notice.Visible=false
	self.hud.toolValue.Visible=true
end

return Feedback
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
	DebugEnabled = false, -- Opt in explicitly; ordinary cleaning must award inventory.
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
	local function visit(x,y,size,level)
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
			or (#quads<settings.budget and level<settings.farLevel and error>Config.SurfaceError)
		if size>1 and split then
			local half=size/2
			visit(x,y,half,level+1); visit(x+half,y,half,level+1)
			visit(x+half,y+half,half,level+1); visit(x,y+half,half,level+1)
		else
			table.insert(quads,{a,b,c,d,face=face,x=x,y=y,size=size})
		end
	end
	visit(0,0,Config.CellsPerFace,0)
	-- Budget is a target for optional distant detail, never permission to keep
	-- displaying stale dust over confirmed holes. Backends batch exact geometry.
	return quads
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
Service.subscribe(function(version,cells,silent) events:FireAllClients(version,cells,silent) end)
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
local listeners={}

function Service.subscribe(callback)
	listeners[callback]=true
	return function() listeners[callback]=nil end
end

local function publish(removed,silent)
	local version=Service.state.version
	for callback in listeners do
		-- A failed observer must not abort an already-committed removal before
		-- VacuumInventory receives the units. Observers must not yield.
		local ok,message=pcall(callback,version,removed,silent)
		if not ok then warn("Dustfall dust observer failed: "..tostring(message)) end
	end
end

-- Server-internal API for future vacuums. Callers supply a validated position;
-- clients never supply cell IDs, amounts or rewards.
function Service.cleanAt(position,radius,limit,eligible)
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
		if distance<=radius and (not eligible or eligible(point)) then table.insert(candidates,{face,xx,yy,distance,point}) end
	end end
	table.sort(candidates,function(a,b) return a[4]<b[4] end)
	local removed={}
	for _,cell in candidates do
		if #removed>=limit then break end
		if Service.state:remove(cell[1],cell[2],cell[3]) then table.insert(removed,cell) end
	end
	if #removed>0 then
		publish(removed,false)
	end
	return removed
end

-- Construction removes surface cells without touching inventory or issuing rewards.
function Service.clearFootprint(frame,width,depth)
	assert(width>0 and width<=50 and depth>0 and depth<=60,"Unbounded construction footprint")
	local removed,seen={},{}
	for x=-width/2,width/2,1 do for z=-depth/2,depth/2,1 do
		local direction=(frame:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit
		local face,xx,yy=Grid.cell(direction)
		local key=face..":"..xx..":"..yy
		if seen[key] then continue end
		seen[key]=true
		local _,point=Surface.sample(Grid.direction(face,xx+.5,yy+.5))
		local localPoint=frame:PointToObjectSpace(point)
		if math.abs(localPoint.X)<=width/2+1.5 and math.abs(localPoint.Z)<=depth/2+1.5 and Service.state:remove(face,xx,yy) then
			table.insert(removed,{face,xx,yy,0,point})
		end
	end end
	if #removed>0 then publish(removed,true) end
	return #removed
end
return Service
]=])
install(dustclient,"ModuleScript","DustBackend",[=[local AssetService=game:GetService("AssetService")
local Config=require(game:GetService("ReplicatedStorage").DustfallDust.DustConfig)
local Backend={}
local Index=require(script.Parent.DustVisualIndex)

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

local function meshBatch(quads,parent)
	local mesh
	local part
	local index
	local ok,message=pcall(function()
		mesh=AssetService:CreateEditableMesh()
		assert(mesh,"EditableMesh memory budget exhausted")
		local anchor=quads[1][1].position
		local vertices={}
		local activeColor
		local colors={}
		local count=0
		local vertexCount=0
		local function vertex(position)
			local key=string.format("%.7f:%.7f:%.7f",position.X,position.Y,position.Z)
			local id=vertices[key]
			if not id then id=mesh:AddVertex(position-anchor); vertices[key]=id; vertexCount+=1 end
			return id
		end
		local function triangle(a,b,c,faces)
			local id=mesh:AddTriangle(vertex(a),vertex(b),vertex(c))
			mesh:SetFaceColors(id,{activeColor,activeColor,activeColor})
			table.insert(faces,id)
		end
		local function draw(q)
			local faces={}
			local variation=(q.x*13+q.y*7+q.face)%7-3
			activeColor=colors[variation]
			if not activeColor then
				activeColor=mesh:AddColor(Color3.fromRGB(153+variation,152+variation,154+variation),1)
				colors[variation]=activeColor
			end
			triangle(q[1].position,q[2].position,q[3].position,faces)
			triangle(q[1].position,q[3].position,q[4].position,faces)
			-- Narrow side skirts close LOD T-junctions down to the permanent
			-- surface. They disappear with the same leaf as the top dust face.
			for i=1,4 do
				local j=i%4+1
				triangle(q[i].position,q[i].ground,q[j].position,faces)
				triangle(q[i].ground,q[j].ground,q[j].position,faces)
			end
			count+=1
			return faces
		end
		index=Index.new(draw,function(faces)
			for _,id in faces do mesh:RemoveFace(id) end
			count-=1
		end,function(_,increase) return count+increase<=1900 and vertexCount+math.max(0,increase+1)*8<58000 end)
		for number,q in quads do
			index:insert(q)
			if number%100==0 then task.wait() end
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
		RemoveCell=function(_,x,y) return index:remove(x,y) end,
	}
end

function Backend.mesh(quads,parent)
	-- Ten triangles per leaf including skirts: never exceed EditableMesh's
	-- documented 20,000-triangle limit, and reserve room for local subdivision.
	local batches={}
	for first=1,#quads,900 do
		local batch={}
		for i=first,math.min(first+899,#quads) do table.insert(batch,quads[i]) end
		local result,message=meshBatch(batch,parent)
		if not result then for _,handle in batches do handle:Destroy() end; return nil,message end
		table.insert(batches,result)
	end
	return {
		Destroy=function() for _,handle in batches do handle:Destroy() end end,
		RemoveCell=function(_,x,y)
			local removed=true
			for _,handle in batches do if not handle:RemoveCell(x,y) then removed=false end end
			return removed
		end,
	}
end

-- Two thin WedgeParts form one triangle. This uses built-in geometry and needs
-- neither mesh uploads nor Editable APIs. Lower distant detail is explicit.
local function triangle(a,b,c,parent,color,created)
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
		table.insert(created,wedge)
	end
end

function Backend.wedges(quads,parent)
	local folder=Instance.new("Folder")
	folder.Name="SegmentedDustFallback"
	local leaves=Index.new(function(q)
		local variation=(q.x*13+q.y*7+q.face)%7-3
		local color=Color3.fromRGB(153+variation,152+variation,154+variation)
		local parts={}
		triangle(q[1].position,q[2].position,q[3].position,folder,color,parts)
		triangle(q[1].position,q[3].position,q[4].position,folder,color,parts)
		return parts
	end,function(parts) for _,part in parts do part:Destroy() end end)
	for number,q in quads do
		leaves:insert(q)
		if number%50==0 then task.wait() end
	end
	folder.Parent=parent
	return {
		Destroy=function() folder:Destroy() end,
		RemoveCell=function(_,x,y) return leaves:remove(x,y) end,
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
local resync=false
local lastSnapshot=-math.huge

local function changes(version,cells,silent)
	if not renderer or resync then table.insert(pending,{version,cells,silent}); return end
	local applied,changed=Renderer.changes(renderer,version,cells)
	if not applied then resync=true; table.insert(pending,{version,cells,silent}); return end
	if not changed then return end
	for _,cell in cells do
		local character=player.Character
		local root=character and character:FindFirstChild("HumanoidRootPart")
		if not silent and root and (root.Position-cell[5]).Magnitude<60 then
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
end
events.OnClientEvent:Connect(changes)
local function getSnapshot()
	lastSnapshot=os.clock()
	local ok,data=pcall(function() return snapshot:InvokeServer() end)
	if ok and data then return data end
	warn("Dustfall: dust snapshot unavailable; retrying without resetting progress")
	return nil
end
local data=getSnapshot()
while not data do task.wait(5.1); data=getSnapshot() end
renderer=Renderer.new(State.fromSnapshot(data))
local function drain()
	local queued=pending
	pending={}
	for _,event in queued do changes(event[1],event[2],event[3]) end
end
drain()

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
	if resync and os.clock()-lastSnapshot>=5.1 then
		local refreshed=getSnapshot()
		if refreshed and refreshed.version>=renderer.state.version then
			renderer.state=State.fromSnapshot(refreshed)
			for face=1,6 do renderer.dirty[face]=true end
			resync=false
			drain()
		end
	end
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
			renderer.dirty[face]=nil
			if Renderer.face(renderer,face,focus) then built[face]=true else renderer.dirty[face]=true end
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

function Renderer.changes(renderer,version,cells)
	if version<=renderer.state.version then return true,false end
	-- Version is the number of removed cells, not the number of messages.
	-- Do not skip a lost batch and silently declare a divergent state current.
	if version~=renderer.state.version+#cells then return false,false end
	for _,cell in cells do
		renderer.state:remove(cell[1],cell[2],cell[3])
		local handle=renderer.faces[cell[1]]
		local ok,removed=false,false
		if handle then ok,removed=pcall(handle.RemoveCell,handle,cell[2],cell[3]) end
		if not ok or not removed then renderer.dirty[cell[1]]=true end
	end
	return true,true
end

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
	local target=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace
	if #quads>target and not renderer.complexityWarning then
		renderer.complexityWarning=true
		warn("Dustfall: fragmented cleaning exceeds the visual detail target; exact holes are retained. Profile this session's rendering cost.")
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
				for y=q.y,q.y+q.size-1 do for x=q.x,q.x+q.size-1 do
					if renderer.state:removed(face,x,y) then
						local ok,erased=pcall(replacement.RemoveCell,replacement,x,y)
						if not ok or not erased then replacement:Destroy(); return false end
					end
				end end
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
install(dustclient,"ModuleScript","DustVisualIndex",[=[-- Index every rendered leaf, including coarse LOD leaves. A cleaned cell can
-- split its containing leaf without waiting for a whole-face async rebuild.
local Index={}
Index.__index=Index
local function key(x,y,size) return x..":"..y..":"..size end
function Index.new(draw,erase,capacity)
	return setmetatable({leaves={},draw=draw,erase=erase,capacity=capacity},Index)
end
function Index:insert(q,group)
	local record={q=q,group=group,visual=self.draw(q,group)}
	self.leaves[key(q.x,q.y,q.size)]=record
end
local function child(q,x,y,size)
	local function point(xx,yy)
		local u,v=(xx-q.x)/q.size,(yy-q.y)/q.size
		local function interpolate(field) return q[1][field]:Lerp(q[2][field],u):Lerp(q[4][field]:Lerp(q[3][field],u),v) end
		return {position=interpolate("position"),ground=interpolate("ground")}
	end
	return {point(x,y),point(x+size,y),point(x+size,y+size),point(x,y+size),face=q.face,x=x,y=y,size=size}
end
function Index:remove(x,y)
	local record
	for level=0,9 do
		local size=2^level
		record=self.leaves[key(math.floor(x/size)*size,math.floor(y/size)*size,size)]
		if record then break end
	end
	if not record then return true end -- Already absent, or removed during this build.
	local siblings={}
	local function split(q)
		if q.size==1 then return end
		local half=q.size/2
		for _,offset in {{0,0},{half,0},{half,half},{0,half}} do
			local leaf=child(q,q.x+offset[1],q.y+offset[2],half)
			if x>=leaf.x and x<leaf.x+half and y>=leaf.y and y<leaf.y+half then split(leaf)
			else table.insert(siblings,leaf) end
		end
	end
	split(record.q)
	if self.capacity and not self.capacity(record.group,#siblings-1) then return false end
	self.erase(record.visual,record.group)
	self.leaves[key(record.q.x,record.q.y,record.q.size)]=nil
	for _,q in siblings do self:insert(q,record.group) end
	return true
end
return Index
]=])
local vacuumshared=folder(game:GetService("ReplicatedStorage"),"DustfallVacuum")
local vacuumserver=folder(game:GetService("ServerScriptService"),"VacuumRuntime")
local vacuumclient=folder(game:GetService("StarterPlayer").StarterPlayerScripts,"VacuumRuntime")
install(vacuumshared,"ModuleScript","CollectionBudget",[=[local Budget={}
function Budget.advance(tokens,dt,rate,active)
	if not active then return 0 end
	-- Carry the fractional part when a simulation tick crosses one unit.
	-- Capping before consumption loses that fraction at 30/60/144 Hz.
	-- Idle/full buckets and long stalls still never bank catch-up bursts.
	if tokens>=1 then return 1 end
	return tokens+math.clamp(dt,0,1/rate)*rate
end
return Budget
]=])
install(vacuumshared,"ModuleScript","EconomyConfig",[=[return {
	DUST_TO_COIN_RATE=1,
	StoreName="DustfallPlayerData_v1",
	StudioSuffix="_Studio",
	LeaseSeconds=120,
	RefreshSeconds=30,
	RetrySeconds=5,
	RequestCooldown=0.75,
	MaxCoins=9000000000000000,
}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry",[=[-- Generated index; components are split to avoid oversized Source properties.
return {parts={require(script.Parent.MK1Geometry_MotorHousing),require(script.Parent.MK1Geometry_WhiteShell),require(script.Parent.MK1Geometry_Mechanicals),require(script.Parent.MK1Geometry_ChamberGlass),require(script.Parent.MK1Geometry_SafetyTrim),require(script.Parent.MK1Geometry_Turbine),require(script.Parent.MK1Geometry_StatusLights),require(script.Parent.MK1Geometry_Trigger),require(script.Parent.MK1Geometry_DustFill),require(script.Parent.MK1Geometry_LogoPlate)},nozzle={0,-0.4,-1.66}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_ChamberGlass",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="ChamberGlass",["color"]={170,193,207,78},["center"]={0.0,0.12999999999999998,-0.72},["size"]={0.72,0.8299999999999998,0.7200000000000001},["vertices"]={0.36,-0.285,-0.72,0.358267,-0.285,-0.755286,0.353083,-0.285,-0.790233,0.344499,-0.285,-0.824502,0.332597,-0.285,-0.857766,0.317492,-0.285,-0.889703,0.299329,-0.285,-0.920005,0.278284,-0.285,-0.948382,0.254558,-0.285,-0.974558,0.228382,-0.285,-0.998284,0.200005,-0.285,-1.019329,0.169703,-0.285,-1.037492,0.137766,-0.285,-1.052597,0.104502,-0.285,-1.064499,0.070233,-0.285,-1.073083,0.035286,-0.285,-1.078267,0.0,-0.285,-1.08,-0.035286,-0.285,-1.078267,-0.070233,-0.285,-1.073083,-0.104502,-0.285,-1.064499,-0.137766,-0.285,-1.052597,-0.169703,-0.285,-1.037492,-0.200005,-0.285,-1.019329,-0.228382,-0.285,-0.998284,-0.254558,-0.285,-0.974558,-0.278284,-0.285,-0.948382,-0.299329,-0.285,-0.920005,-0.317492,-0.285,-0.889703,-0.332597,-0.285,-0.857766,-0.344499,-0.285,-0.824502,-0.353083,-0.285,-0.790233,-0.358267,-0.285,-0.755286,-0.36,-0.285,-0.72,-0.358267,-0.285,-0.684714,-0.353083,-0.285,-0.649767,-0.344499,-0.285,-0.615498,-0.332597,-0.285,-0.582234,-0.317492,-0.285,-0.550297,-0.299329,-0.285,-0.519995,-0.278284,-0.285,-0.491618,-0.254558,-0.285,-0.465442,-0.228382,-0.285,-0.441716,-0.200005,-0.285,-0.420671,-0.169703,-0.285,-0.402508,-0.137766,-0.285,-0.387403,-0.104502,-0.285,-0.375501,-0.070233,-0.285,-0.366917,-0.035286,-0.285,-0.361733,-0.0,-0.285,-0.36,0.035286,-0.285,-0.361733,0.070233,-0.285,-0.366917,0.104502,-0.285,-0.375501,0.137766,-0.285,-0.387403,0.169703,-0.285,-0.402508,0.200005,-0.285,-0.420671,0.228382,-0.285,-0.441716,0.254558,-0.285,-0.465442,0.278284,-0.285,-0.491618,0.299329,-0.285,-0.519995,0.317492,-0.285,-0.550297,0.332597,-0.285,-0.582234,0.344499,-0.285,-0.615498,0.353083,-0.285,-0.649767,0.358267,-0.285,-0.684714,0.36,0.545,-0.72,0.358267,0.545,-0.755286,0.353083,0.545,-0.790233,0.344499,0.545,-0.824502,0.332597,0.545,-0.857766,0.317492,0.545,-0.889703,0.299329,0.545,-0.920005,0.278284,0.545,-0.948382,0.254558,0.545,-0.974558,0.228382,0.545,-0.998284,0.200005,0.545,-1.019329,0.169703,0.545,-1.037492,0.137766,0.545,-1.052597,0.104502,0.545,-1.064499,0.070233,0.545,-1.073083,0.035286,0.545,-1.078267,0.0,0.545,-1.08,-0.035286,0.545,-1.078267,-0.070233,0.545,-1.073083,-0.104502,0.545,-1.064499,-0.137766,0.545,-1.052597,-0.169703,0.545,-1.037492,-0.200005,0.545,-1.019329,-0.228382,0.545,-0.998284,-0.254558,0.545,-0.974558,-0.278284,0.545,-0.948382,-0.299329,0.545,-0.920005,-0.317492,0.545,-0.889703,-0.332597,0.545,-0.857766,-0.344499,0.545,-0.824502,-0.353083,0.545,-0.790233,-0.358267,0.545,-0.755286,-0.36,0.545,-0.72,-0.358267,0.545,-0.684714,-0.353083,0.545,-0.649767,-0.344499,0.545,-0.615498,-0.332597,0.545,-0.582234,-0.317492,0.545,-0.550297,-0.299329,0.545,-0.519995,-0.278284,0.545,-0.491618,-0.254558,0.545,-0.465442,-0.228382,0.545,-0.441716,-0.200005,0.545,-0.420671,-0.169703,0.545,-0.402508,-0.137766,0.545,-0.387403,-0.104502,0.545,-0.375501,-0.070233,0.545,-0.366917,-0.035286,0.545,-0.361733,-0.0,0.545,-0.36,0.035286,0.545,-0.361733,0.070233,0.545,-0.366917,0.104502,0.545,-0.375501,0.137766,0.545,-0.387403,0.169703,0.545,-0.402508,0.200005,0.545,-0.420671,0.228382,0.545,-0.441716,0.254558,0.545,-0.465442,0.278284,0.545,-0.491618,0.299329,0.545,-0.519995,0.317492,0.545,-0.550297,0.332597,0.545,-0.582234,0.344499,0.545,-0.615498,0.353083,0.545,-0.649767,0.358267,0.545,-0.684714,0.335,0.545,-0.72,0.333387,0.545,-0.752836,0.328563,0.545,-0.785355,0.320575,0.545,-0.817245,0.3095,0.545,-0.848199,0.295444,0.545,-0.877918,0.278542,0.545,-0.906116,0.258959,0.545,-0.932522,0.236881,0.545,-0.956881,0.212522,0.545,-0.978959,0.186116,0.545,-0.998542,0.157918,0.545,-1.015444,0.128199,0.545,-1.0295,0.097245,0.545,-1.040575,0.065355,0.545,-1.048563,0.032836,0.545,-1.053387,0.0,0.545,-1.055,-0.032836,0.545,-1.053387,-0.065355,0.545,-1.048563,-0.097245,0.545,-1.040575,-0.128199,0.545,-1.0295,-0.157918,0.545,-1.015444,-0.186116,0.545,-0.998542,-0.212522,0.545,-0.978959,-0.236881,0.545,-0.956881,-0.258959,0.545,-0.932522,-0.278542,0.545,-0.906116,-0.295444,0.545,-0.877918,-0.3095,0.545,-0.848199,-0.320575,0.545,-0.817245,-0.328563,0.545,-0.785355,-0.333387,0.545,-0.752836,-0.335,0.545,-0.72,-0.333387,0.545,-0.687164,-0.328563,0.545,-0.654645,-0.320575,0.545,-0.622755,-0.3095,0.545,-0.591801,-0.295444,0.545,-0.562082,-0.278542,0.545,-0.533884,-0.258959,0.545,-0.507478,-0.236881,0.545,-0.483119,-0.212522,0.545,-0.461041,-0.186116,0.545,-0.441458,-0.157918,0.545,-0.424556,-0.128199,0.545,-0.4105,-0.097245,0.545,-0.399425,-0.065355,0.545,-0.391437,-0.032836,0.545,-0.386613,-0.0,0.545,-0.385,0.032836,0.545,-0.386613,0.065355,0.545,-0.391437,0.097245,0.545,-0.399425,0.128199,0.545,-0.4105,0.157918,0.545,-0.424556,0.186116,0.545,-0.441458,0.212522,0.545,-0.461041,0.236881,0.545,-0.483119,0.258959,0.545,-0.507478,0.278542,0.545,-0.533884,0.295444,0.545,-0.562082,0.3095,0.545,-0.591801,0.320575,0.545,-0.622755,0.328563,0.545,-0.654645,0.333387,0.545,-0.687164,0.335,-0.285,-0.72,0.333387,-0.285,-0.752836,0.328563,-0.285,-0.785355,0.320575,-0.285,-0.817245,0.3095,-0.285,-0.848199,0.295444,-0.285,-0.877918,0.278542,-0.285,-0.906116,0.258959,-0.285,-0.932522,0.236881,-0.285,-0.956881,0.212522,-0.285,-0.978959,0.186116,-0.285,-0.998542,0.157918,-0.285,-1.015444,0.128199,-0.285,-1.0295,0.097245,-0.285,-1.040575,0.065355,-0.285,-1.048563,0.032836,-0.285,-1.053387,0.0,-0.285,-1.055,-0.032836,-0.285,-1.053387,-0.065355,-0.285,-1.048563,-0.097245,-0.285,-1.040575,-0.128199,-0.285,-1.0295,-0.157918,-0.285,-1.015444,-0.186116,-0.285,-0.998542,-0.212522,-0.285,-0.978959,-0.236881,-0.285,-0.956881,-0.258959,-0.285,-0.932522,-0.278542,-0.285,-0.906116,-0.295444,-0.285,-0.877918,-0.3095,-0.285,-0.848199,-0.320575,-0.285,-0.817245,-0.328563,-0.285,-0.785355,-0.333387,-0.285,-0.752836,-0.335,-0.285,-0.72,-0.333387,-0.285,-0.687164,-0.328563,-0.285,-0.654645,-0.320575,-0.285,-0.622755,-0.3095,-0.285,-0.591801,-0.295444,-0.285,-0.562082,-0.278542,-0.285,-0.533884,-0.258959,-0.285,-0.507478,-0.236881,-0.285,-0.483119,-0.212522,-0.285,-0.461041,-0.186116,-0.285,-0.441458,-0.157918,-0.285,-0.424556,-0.128199,-0.285,-0.4105,-0.097245,-0.285,-0.399425,-0.065355,-0.285,-0.391437,-0.032836,-0.285,-0.386613,-0.0,-0.285,-0.385,0.032836,-0.285,-0.386613,0.065355,-0.285,-0.391437,0.097245,-0.285,-0.399425,0.128199,-0.285,-0.4105,0.157918,-0.285,-0.424556,0.186116,-0.285,-0.441458,0.212522,-0.285,-0.461041,0.236881,-0.285,-0.483119,0.258959,-0.285,-0.507478,0.278542,-0.285,-0.533884,0.295444,-0.285,-0.562082,0.3095,-0.285,-0.591801,0.320575,-0.285,-0.622755,0.328563,-0.285,-0.654645,0.333387,-0.285,-0.687164,0.36,-0.285,-0.72,0.358267,-0.285,-0.755286,0.353083,-0.285,-0.790233,0.344499,-0.285,-0.824502,0.332597,-0.285,-0.857766,0.317492,-0.285,-0.889703,0.299329,-0.285,-0.920005,0.278284,-0.285,-0.948382,0.254558,-0.285,-0.974558,0.228382,-0.285,-0.998284,0.200005,-0.285,-1.019329,0.169703,-0.285,-1.037492,0.137766,-0.285,-1.052597,0.104502,-0.285,-1.064499,0.070233,-0.285,-1.073083,0.035286,-0.285,-1.078267,0.0,-0.285,-1.08,-0.035286,-0.285,-1.078267,-0.070233,-0.285,-1.073083,-0.104502,-0.285,-1.064499,-0.137766,-0.285,-1.052597,-0.169703,-0.285,-1.037492,-0.200005,-0.285,-1.019329,-0.228382,-0.285,-0.998284,-0.254558,-0.285,-0.974558,-0.278284,-0.285,-0.948382,-0.299329,-0.285,-0.920005,-0.317492,-0.285,-0.889703,-0.332597,-0.285,-0.857766,-0.344499,-0.285,-0.824502,-0.353083,-0.285,-0.790233,-0.358267,-0.285,-0.755286,-0.36,-0.285,-0.72,-0.358267,-0.285,-0.684714,-0.353083,-0.285,-0.649767,-0.344499,-0.285,-0.615498,-0.332597,-0.285,-0.582234,-0.317492,-0.285,-0.550297,-0.299329,-0.285,-0.519995,-0.278284,-0.285,-0.491618,-0.254558,-0.285,-0.465442,-0.228382,-0.285,-0.441716,-0.200005,-0.285,-0.420671,-0.169703,-0.285,-0.402508,-0.137766,-0.285,-0.387403,-0.104502,-0.285,-0.375501,-0.070233,-0.285,-0.366917,-0.035286,-0.285,-0.361733,-0.0,-0.285,-0.36,0.035286,-0.285,-0.361733,0.070233,-0.285,-0.366917,0.104502,-0.285,-0.375501,0.137766,-0.285,-0.387403,0.169703,-0.285,-0.402508,0.200005,-0.285,-0.420671,0.228382,-0.285,-0.441716,0.254558,-0.285,-0.465442,0.278284,-0.285,-0.491618,0.299329,-0.285,-0.519995,0.317492,-0.285,-0.550297,0.332597,-0.285,-0.582234,0.344499,-0.285,-0.615498,0.353083,-0.285,-0.649767,0.358267,-0.285,-0.684714},["normals"]={1.0,0.0,-0.0,0.995185,0.0,-0.098017,0.980785,0.0,-0.19509,0.95694,0.0,-0.290285,0.92388,0.0,-0.382683,0.881921,0.0,-0.471397,0.83147,0.0,-0.55557,0.77301,0.0,-0.634393,0.707107,0.0,-0.707107,0.634393,0.0,-0.77301,0.55557,0.0,-0.83147,0.471397,0.0,-0.881921,0.382683,0.0,-0.92388,0.290285,0.0,-0.95694,0.19509,0.0,-0.980785,0.098017,0.0,-0.995185,-0.0,0.0,-1.0,-0.098017,0.0,-0.995185,-0.19509,0.0,-0.980785,-0.290285,0.0,-0.95694,-0.382683,0.0,-0.92388,-0.471397,0.0,-0.881921,-0.55557,0.0,-0.83147,-0.634393,0.0,-0.77301,-0.707107,0.0,-0.707107,-0.77301,0.0,-0.634393,-0.83147,0.0,-0.55557,-0.881921,0.0,-0.471397,-0.92388,0.0,-0.382683,-0.95694,0.0,-0.290285,-0.980785,0.0,-0.19509,-0.995185,0.0,-0.098017,-1.0,0.0,0.0,-0.995185,0.0,0.098017,-0.980785,0.0,0.19509,-0.95694,0.0,0.290285,-0.92388,0.0,0.382683,-0.881921,0.0,0.471397,-0.83147,0.0,0.55557,-0.77301,0.0,0.634393,-0.707107,0.0,0.707107,-0.634393,0.0,0.77301,-0.55557,0.0,0.83147,-0.471397,0.0,0.881921,-0.382683,0.0,0.92388,-0.290285,0.0,0.95694,-0.19509,0.0,0.980785,-0.098017,0.0,0.995185,0.0,0.0,1.0,0.098017,0.0,0.995185,0.19509,0.0,0.980785,0.290285,0.0,0.95694,0.382683,0.0,0.92388,0.471397,0.0,0.881921,0.55557,0.0,0.83147,0.634393,0.0,0.77301,0.707107,0.0,0.707107,0.77301,0.0,0.634393,0.83147,0.0,0.55557,0.881921,0.0,0.471397,0.92388,0.0,0.382683,0.95694,0.0,0.290285,0.980785,0.0,0.19509,0.995185,0.0,0.098017,0.717821,0.696228,-0.0,0.714364,0.696228,-0.070359,0.704028,0.696228,-0.14004,0.686912,0.696228,-0.208372,0.66318,0.696228,-0.274698,0.633062,0.696228,-0.338378,0.596846,0.696228,-0.3988,0.554883,0.696228,-0.455381,0.507576,0.696228,-0.507576,0.455381,0.696228,-0.554883,0.3988,0.696228,-0.596846,0.338378,0.696228,-0.633062,0.274698,0.696228,-0.66318,0.208372,0.696228,-0.686912,0.14004,0.696228,-0.704028,0.070359,0.696228,-0.714364,-0.0,0.696228,-0.717821,-0.070359,0.696228,-0.714364,-0.14004,0.696228,-0.704028,-0.208372,0.696228,-0.686912,-0.274698,0.696228,-0.66318,-0.338378,0.696228,-0.633062,-0.3988,0.696228,-0.596846,-0.455381,0.696228,-0.554883,-0.507576,0.696228,-0.507576,-0.554883,0.696228,-0.455381,-0.596846,0.696228,-0.3988,-0.633062,0.696228,-0.338378,-0.66318,0.696228,-0.274698,-0.686912,0.696228,-0.208372,-0.704028,0.696228,-0.14004,-0.714364,0.696228,-0.070359,-0.717821,0.696228,0.0,-0.714364,0.696228,0.070359,-0.704028,0.696228,0.14004,-0.686912,0.696228,0.208372,-0.66318,0.696228,0.274698,-0.633062,0.696228,0.338378,-0.596846,0.696228,0.3988,-0.554883,0.696228,0.455381,-0.507576,0.696228,0.507576,-0.455381,0.696228,0.554883,-0.3988,0.696228,0.596846,-0.338378,0.696228,0.633062,-0.274698,0.696228,0.66318,-0.208372,0.696228,0.686912,-0.14004,0.696228,0.704028,-0.070359,0.696228,0.714364,0.0,0.696228,0.717821,0.070359,0.696228,0.714364,0.14004,0.696228,0.704028,0.208372,0.696228,0.686912,0.274698,0.696228,0.66318,0.338378,0.696228,0.633062,0.3988,0.696228,0.596846,0.455381,0.696228,0.554883,0.507576,0.696228,0.507576,0.554883,0.696228,0.455381,0.596846,0.696228,0.3988,0.633062,0.696228,0.338378,0.66318,0.696228,0.274698,0.686912,0.696228,0.208372,0.704028,0.696228,0.14004,0.714364,0.696228,0.070359,-0.695713,0.71832,-0.0,-0.692363,0.71832,0.068192,-0.682345,0.71832,0.135727,-0.665756,0.71832,0.201955,-0.642755,0.71832,0.266238,-0.613564,0.71832,0.327957,-0.578464,0.71832,0.386518,-0.537794,0.71832,0.441356,-0.491944,0.71832,0.491944,-0.441356,0.71832,0.537794,-0.386518,0.71832,0.578464,-0.327957,0.71832,0.613564,-0.266238,0.71832,0.642755,-0.201955,0.71832,0.665756,-0.135727,0.71832,0.682345,-0.068192,0.71832,0.692363,-0.0,0.71832,0.695713,0.068192,0.71832,0.692363,0.135727,0.71832,0.682345,0.201955,0.71832,0.665756,0.266238,0.71832,0.642755,0.327957,0.71832,0.613564,0.386518,0.71832,0.578464,0.441356,0.71832,0.537794,0.491944,0.71832,0.491944,0.537794,0.71832,0.441356,0.578464,0.71832,0.386518,0.613564,0.71832,0.327957,0.642755,0.71832,0.266238,0.665756,0.71832,0.201955,0.682345,0.71832,0.135727,0.692363,0.71832,0.068192,0.695713,0.71832,0.0,0.692363,0.71832,-0.068192,0.682345,0.71832,-0.135727,0.665756,0.71832,-0.201955,0.642755,0.71832,-0.266238,0.613564,0.71832,-0.327957,0.578464,0.71832,-0.386518,0.537794,0.71832,-0.441356,0.491944,0.71832,-0.491944,0.441356,0.71832,-0.537794,0.386518,0.71832,-0.578464,0.327957,0.71832,-0.613564,0.266238,0.71832,-0.642755,0.201955,0.71832,-0.665756,0.135727,0.71832,-0.682345,0.068192,0.71832,-0.692363,0.0,0.71832,-0.695713,-0.068192,0.71832,-0.692363,-0.135727,0.71832,-0.682345,-0.201955,0.71832,-0.665756,-0.266238,0.71832,-0.642755,-0.327957,0.71832,-0.613564,-0.386518,0.71832,-0.578464,-0.441356,0.71832,-0.537794,-0.491944,0.71832,-0.491944,-0.537794,0.71832,-0.441356,-0.578464,0.71832,-0.386518,-0.613564,0.71832,-0.327957,-0.642755,0.71832,-0.266238,-0.665756,0.71832,-0.201955,-0.682345,0.71832,-0.135727,-0.692363,0.71832,-0.068192,-0.695713,-0.71832,-0.0,-0.692363,-0.71832,0.068192,-0.682345,-0.71832,0.135727,-0.665756,-0.71832,0.201955,-0.642755,-0.71832,0.266238,-0.613564,-0.71832,0.327957,-0.578464,-0.71832,0.386518,-0.537794,-0.71832,0.441356,-0.491944,-0.71832,0.491944,-0.441356,-0.71832,0.537794,-0.386518,-0.71832,0.578464,-0.327957,-0.71832,0.613564,-0.266238,-0.71832,0.642755,-0.201955,-0.71832,0.665756,-0.135727,-0.71832,0.682345,-0.068192,-0.71832,0.692363,-0.0,-0.71832,0.695713,0.068192,-0.71832,0.692363,0.135727,-0.71832,0.682345,0.201955,-0.71832,0.665756,0.266238,-0.71832,0.642755,0.327957,-0.71832,0.613564,0.386518,-0.71832,0.578464,0.441356,-0.71832,0.537794,0.491944,-0.71832,0.491944,0.537794,-0.71832,0.441356,0.578464,-0.71832,0.386518,0.613564,-0.71832,0.327957,0.642755,-0.71832,0.266238,0.665756,-0.71832,0.201955,0.682345,-0.71832,0.135727,0.692363,-0.71832,0.068192,0.695713,-0.71832,0.0,0.692363,-0.71832,-0.068192,0.682345,-0.71832,-0.135727,0.665756,-0.71832,-0.201955,0.642755,-0.71832,-0.266238,0.613564,-0.71832,-0.327957,0.578464,-0.71832,-0.386518,0.537794,-0.71832,-0.441356,0.491944,-0.71832,-0.491944,0.441356,-0.71832,-0.537794,0.386518,-0.71832,-0.578464,0.327957,-0.71832,-0.613564,0.266238,-0.71832,-0.642755,0.201955,-0.71832,-0.665756,0.135727,-0.71832,-0.682345,0.068192,-0.71832,-0.692363,0.0,-0.71832,-0.695713,-0.068192,-0.71832,-0.692363,-0.135727,-0.71832,-0.682345,-0.201955,-0.71832,-0.665756,-0.266238,-0.71832,-0.642755,-0.327957,-0.71832,-0.613564,-0.386518,-0.71832,-0.578464,-0.441356,-0.71832,-0.537794,-0.491944,-0.71832,-0.491944,-0.537794,-0.71832,-0.441356,-0.578464,-0.71832,-0.386518,-0.613564,-0.71832,-0.327957,-0.642755,-0.71832,-0.266238,-0.665756,-0.71832,-0.201955,-0.682345,-0.71832,-0.135727,-0.692363,-0.71832,-0.068192,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0},["faces"]={1,2,65,2,66,65,2,3,66,3,67,66,3,4,67,4,68,67,4,5,68,5,69,68,5,6,69,6,70,69,6,7,70,7,71,70,7,8,71,8,72,71,8,9,72,9,73,72,9,10,73,10,74,73,10,11,74,11,75,74,11,12,75,12,76,75,12,13,76,13,77,76,13,14,77,14,78,77,14,15,78,15,79,78,15,16,79,16,80,79,16,17,80,17,81,80,17,18,81,18,82,81,18,19,82,19,83,82,19,20,83,20,84,83,20,21,84,21,85,84,21,22,85,22,86,85,22,23,86,23,87,86,23,24,87,24,88,87,24,25,88,25,89,88,25,26,89,26,90,89,26,27,90,27,91,90,27,28,91,28,92,91,28,29,92,29,93,92,29,30,93,30,94,93,30,31,94,31,95,94,31,32,95,32,96,95,32,33,96,33,97,96,33,34,97,34,98,97,34,35,98,35,99,98,35,36,99,36,100,99,36,37,100,37,101,100,37,38,101,38,102,101,38,39,102,39,103,102,39,40,103,40,104,103,40,41,104,41,105,104,41,42,105,42,106,105,42,43,106,43,107,106,43,44,107,44,108,107,44,45,108,45,109,108,45,46,109,46,110,109,46,47,110,47,111,110,47,48,111,48,112,111,48,49,112,49,113,112,49,50,113,50,114,113,50,51,114,51,115,114,51,52,115,52,116,115,52,53,116,53,117,116,53,54,117,54,118,117,54,55,118,55,119,118,55,56,119,56,120,119,56,57,120,57,121,120,57,58,121,58,122,121,58,59,122,59,123,122,59,60,123,60,124,123,60,61,124,61,125,124,61,62,125,62,126,125,62,63,126,63,127,126,63,64,127,64,128,127,64,1,128,1,65,128,65,66,129,66,130,129,66,67,130,67,131,130,67,68,131,68,132,131,68,69,132,69,133,132,69,70,133,70,134,133,70,71,134,71,135,134,71,72,135,72,136,135,72,73,136,73,137,136,73,74,137,74,138,137,74,75,138,75,139,138,75,76,139,76,140,139,76,77,140,77,141,140,77,78,141,78,142,141,78,79,142,79,143,142,79,80,143,80,144,143,80,81,144,81,145,144,81,82,145,82,146,145,82,83,146,83,147,146,83,84,147,84,148,147,84,85,148,85,149,148,85,86,149,86,150,149,86,87,150,87,151,150,87,88,151,88,152,151,88,89,152,89,153,152,89,90,153,90,154,153,90,91,154,91,155,154,91,92,155,92,156,155,92,93,156,93,157,156,93,94,157,94,158,157,94,95,158,95,159,158,95,96,159,96,160,159,96,97,160,97,161,160,97,98,161,98,162,161,98,99,162,99,163,162,99,100,163,100,164,163,100,101,164,101,165,164,101,102,165,102,166,165,102,103,166,103,167,166,103,104,167,104,168,167,104,105,168,105,169,168,105,106,169,106,170,169,106,107,170,107,171,170,107,108,171,108,172,171,108,109,172,109,173,172,109,110,173,110,174,173,110,111,174,111,175,174,111,112,175,112,176,175,112,113,176,113,177,176,113,114,177,114,178,177,114,115,178,115,179,178,115,116,179,116,180,179,116,117,180,117,181,180,117,118,181,118,182,181,118,119,182,119,183,182,119,120,183,120,184,183,120,121,184,121,185,184,121,122,185,122,186,185,122,123,186,123,187,186,123,124,187,124,188,187,124,125,188,125,189,188,125,126,189,126,190,189,126,127,190,127,191,190,127,128,191,128,192,191,128,65,192,65,129,192,129,130,193,130,194,193,130,131,194,131,195,194,131,132,195,132,196,195,132,133,196,133,197,196,133,134,197,134,198,197,134,135,198,135,199,198,135,136,199,136,200,199,136,137,200,137,201,200,137,138,201,138,202,201,138,139,202,139,203,202,139,140,203,140,204,203,140,141,204,141,205,204,141,142,205,142,206,205,142,143,206,143,207,206,143,144,207,144,208,207,144,145,208,145,209,208,145,146,209,146,210,209,146,147,210,147,211,210,147,148,211,148,212,211,148,149,212,149,213,212,149,150,213,150,214,213,150,151,214,151,215,214,151,152,215,152,216,215,152,153,216,153,217,216,153,154,217,154,218,217,154,155,218,155,219,218,155,156,219,156,220,219,156,157,220,157,221,220,157,158,221,158,222,221,158,159,222,159,223,222,159,160,223,160,224,223,160,161,224,161,225,224,161,162,225,162,226,225,162,163,226,163,227,226,163,164,227,164,228,227,164,165,228,165,229,228,165,166,229,166,230,229,166,167,230,167,231,230,167,168,231,168,232,231,168,169,232,169,233,232,169,170,233,170,234,233,170,171,234,171,235,234,171,172,235,172,236,235,172,173,236,173,237,236,173,174,237,174,238,237,174,175,238,175,239,238,175,176,239,176,240,239,176,177,240,177,241,240,177,178,241,178,242,241,178,179,242,179,243,242,179,180,243,180,244,243,180,181,244,181,245,244,181,182,245,182,246,245,182,183,246,183,247,246,183,184,247,184,248,247,184,185,248,185,249,248,185,186,249,186,250,249,186,187,250,187,251,250,187,188,251,188,252,251,188,189,252,189,253,252,189,190,253,190,254,253,190,191,254,191,255,254,191,192,255,192,256,255,192,129,256,129,193,256,193,194,257,194,258,257,194,195,258,195,259,258,195,196,259,196,260,259,196,197,260,197,261,260,197,198,261,198,262,261,198,199,262,199,263,262,199,200,263,200,264,263,200,201,264,201,265,264,201,202,265,202,266,265,202,203,266,203,267,266,203,204,267,204,268,267,204,205,268,205,269,268,205,206,269,206,270,269,206,207,270,207,271,270,207,208,271,208,272,271,208,209,272,209,273,272,209,210,273,210,274,273,210,211,274,211,275,274,211,212,275,212,276,275,212,213,276,213,277,276,213,214,277,214,278,277,214,215,278,215,279,278,215,216,279,216,280,279,216,217,280,217,281,280,217,218,281,218,282,281,218,219,282,219,283,282,219,220,283,220,284,283,220,221,284,221,285,284,221,222,285,222,286,285,222,223,286,223,287,286,223,224,287,224,288,287,224,225,288,225,289,288,225,226,289,226,290,289,226,227,290,227,291,290,227,228,291,228,292,291,228,229,292,229,293,292,229,230,293,230,294,293,230,231,294,231,295,294,231,232,295,232,296,295,232,233,296,233,297,296,233,234,297,234,298,297,234,235,298,235,299,298,235,236,299,236,300,299,236,237,300,237,301,300,237,238,301,238,302,301,238,239,302,239,303,302,239,240,303,240,304,303,240,241,304,241,305,304,241,242,305,242,306,305,242,243,306,243,307,306,243,244,307,244,308,307,244,245,308,245,309,308,245,246,309,246,310,309,246,247,310,247,311,310,247,248,311,248,312,311,248,249,312,249,313,312,249,250,313,250,314,313,250,251,314,251,315,314,251,252,315,252,316,315,252,253,316,253,317,316,253,254,317,254,318,317,254,255,318,255,319,318,255,256,319,256,320,319,256,193,320,193,257,320},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_DustFill",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="DustFill",["color"]={153,152,154,255},["center"]={0.0,0.020000000000000018,-0.72},["size"]={0.6,0.6,0.6000000000000001},["vertices"]={0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.0,-0.28,-0.72,0.3,-0.28,-0.72,0.289778,-0.28,-0.797646,0.259808,-0.28,-0.87,0.212132,-0.28,-0.932132,0.15,-0.28,-0.979808,0.077646,-0.28,-1.009778,0.0,-0.28,-1.02,-0.077646,-0.28,-1.009778,-0.15,-0.28,-0.979808,-0.212132,-0.28,-0.932132,-0.259808,-0.28,-0.87,-0.289778,-0.28,-0.797646,-0.3,-0.28,-0.72,-0.289778,-0.28,-0.642354,-0.259808,-0.28,-0.57,-0.212132,-0.28,-0.507868,-0.15,-0.28,-0.460192,-0.077646,-0.28,-0.430222,-0.0,-0.28,-0.42,0.077646,-0.28,-0.430222,0.15,-0.28,-0.460192,0.212132,-0.28,-0.507868,0.259808,-0.28,-0.57,0.289778,-0.28,-0.642354,0.3,0.32,-0.72,0.289778,0.32,-0.797646,0.259808,0.32,-0.87,0.212132,0.32,-0.932132,0.15,0.32,-0.979808,0.077646,0.32,-1.009778,0.0,0.32,-1.02,-0.077646,0.32,-1.009778,-0.15,0.32,-0.979808,-0.212132,0.32,-0.932132,-0.259808,0.32,-0.87,-0.289778,0.32,-0.797646,-0.3,0.32,-0.72,-0.289778,0.32,-0.642354,-0.259808,0.32,-0.57,-0.212132,0.32,-0.507868,-0.15,0.32,-0.460192,-0.077646,0.32,-0.430222,-0.0,0.32,-0.42,0.077646,0.32,-0.430222,0.15,0.32,-0.460192,0.212132,0.32,-0.507868,0.259808,0.32,-0.57,0.289778,0.32,-0.642354,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72,0.0,0.32,-0.72},["normals"]={0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.734254,-0.678874,0.0,0.709235,-0.678874,-0.190039,0.635883,-0.678874,-0.367127,0.519196,-0.678874,-0.519196,0.367127,-0.678874,-0.635883,0.190039,-0.678874,-0.709235,0.0,-0.678874,-0.734254,-0.190039,-0.678874,-0.709235,-0.367127,-0.678874,-0.635883,-0.519196,-0.678874,-0.519196,-0.635883,-0.678874,-0.367127,-0.709235,-0.678874,-0.190039,-0.734254,-0.678874,-0.0,-0.709235,-0.678874,0.190039,-0.635883,-0.678874,0.367127,-0.519196,-0.678874,0.519196,-0.367127,-0.678874,0.635883,-0.190039,-0.678874,0.709235,-0.0,-0.678874,0.734254,0.190039,-0.678874,0.709235,0.367127,-0.678874,0.635883,0.519196,-0.678874,0.519196,0.635883,-0.678874,0.367127,0.709235,-0.678874,0.190039,0.734254,0.678874,0.0,0.709235,0.678874,-0.190039,0.635883,0.678874,-0.367127,0.519196,0.678874,-0.519196,0.367127,0.678874,-0.635883,0.190039,0.678874,-0.709235,0.0,0.678874,-0.734254,-0.190039,0.678874,-0.709235,-0.367127,0.678874,-0.635883,-0.519196,0.678874,-0.519196,-0.635883,0.678874,-0.367127,-0.709235,0.678874,-0.190039,-0.734254,0.678874,-0.0,-0.709235,0.678874,0.190039,-0.635883,0.678874,0.367127,-0.519196,0.678874,0.519196,-0.367127,0.678874,0.635883,-0.190039,0.678874,0.709235,-0.0,0.678874,0.734254,0.190039,0.678874,0.709235,0.367127,0.678874,0.635883,0.519196,0.678874,0.519196,0.635883,0.678874,0.367127,0.709235,0.678874,0.190039,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0},["faces"]={2,26,25,3,27,26,4,28,27,5,29,28,6,30,29,7,31,30,8,32,31,9,33,32,10,34,33,11,35,34,12,36,35,13,37,36,14,38,37,15,39,38,16,40,39,17,41,40,18,42,41,19,43,42,20,44,43,21,45,44,22,46,45,23,47,46,24,48,47,1,25,48,25,26,49,26,50,49,26,27,50,27,51,50,27,28,51,28,52,51,28,29,52,29,53,52,29,30,53,30,54,53,30,31,54,31,55,54,31,32,55,32,56,55,32,33,56,33,57,56,33,34,57,34,58,57,34,35,58,35,59,58,35,36,59,36,60,59,36,37,60,37,61,60,37,38,61,38,62,61,38,39,62,39,63,62,39,40,63,40,64,63,40,41,64,41,65,64,41,42,65,42,66,65,42,43,66,43,67,66,43,44,67,44,68,67,44,45,68,45,69,68,45,46,69,46,70,69,46,47,70,47,71,70,47,48,71,48,72,71,48,25,72,25,49,72,49,50,73,50,51,74,51,52,75,52,53,76,53,54,77,54,55,78,55,56,79,56,57,80,57,58,81,58,59,82,59,60,83,60,61,84,61,62,85,62,63,86,63,64,87,64,65,88,65,66,89,66,67,90,67,68,91,68,69,92,69,70,93,70,71,94,71,72,95,72,49,96},["pivot"]={0,-0.28,-0.72},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_LogoPlate",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="LogoPlate",["color"]={232,237,240,255},["center"]={0.49,0.48,-0.01999999999999999},["size"]={0.008000000000000007,0.12999999999999995,0.33},["vertices"]={0.486,0.415,-0.185,0.486,0.415,0.145,0.486,0.545,-0.185,0.486,0.545,0.145,0.494,0.415,-0.185,0.494,0.415,0.145,0.494,0.545,-0.185,0.494,0.545,0.145},["normals"]={-0.57735,-0.57735,-0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735},["faces"]={2,4,1,5,2,1,1,4,3,3,5,1,2,8,4,6,2,5,6,8,2,4,8,3,7,5,3,3,8,7,7,6,5,8,6,7},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_Mechanicals",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="Mechanicals",["color"]={37,44,56,255},["center"]={0.0,0.016411024775090877,-0.1225},["size"]={0.9500000000000001,1.852822049550182,1.5350000000000001},["vertices"]={0.13,-0.91,0.13,0.127502,-0.91,0.167067,0.120104,-0.91,0.20271,0.108091,-0.91,0.235558,0.091924,-0.91,0.26435,0.072224,-0.91,0.287979,0.049749,-0.91,0.305537,0.025362,-0.91,0.316349,0.0,-0.91,0.32,-0.025362,-0.91,0.316349,-0.049749,-0.91,0.305537,-0.072224,-0.91,0.287979,-0.091924,-0.91,0.26435,-0.108091,-0.91,0.235558,-0.120104,-0.91,0.20271,-0.127502,-0.91,0.167067,-0.13,-0.91,0.13,-0.127502,-0.91,0.092933,-0.120104,-0.91,0.05729,-0.108091,-0.91,0.024442,-0.091924,-0.91,-0.00435,-0.072224,-0.91,-0.027979,-0.049749,-0.91,-0.045537,-0.025362,-0.91,-0.056349,-0.0,-0.91,-0.06,0.025362,-0.91,-0.056349,0.049749,-0.91,-0.045537,0.072224,-0.91,-0.027979,0.091924,-0.91,-0.00435,0.108091,-0.91,0.024442,0.120104,-0.91,0.05729,0.127502,-0.91,0.092933,0.1425,-0.723333,0.175,0.139762,-0.723333,0.212067,0.131653,-0.723333,0.24771,0.118484,-0.723333,0.280558,0.100763,-0.723333,0.30935,0.079169,-0.723333,0.332979,0.054532,-0.723333,0.350537,0.0278,-0.723333,0.361349,0.0,-0.723333,0.365,-0.0278,-0.723333,0.361349,-0.054532,-0.723333,0.350537,-0.079169,-0.723333,0.332979,-0.100763,-0.723333,0.30935,-0.118484,-0.723333,0.280558,-0.131653,-0.723333,0.24771,-0.139762,-0.723333,0.212067,-0.1425,-0.723333,0.175,-0.139762,-0.723333,0.137933,-0.131653,-0.723333,0.10229,-0.118484,-0.723333,0.069442,-0.100763,-0.723333,0.04065,-0.079169,-0.723333,0.017021,-0.054532,-0.723333,-0.000537,-0.0278,-0.723333,-0.011349,-0.0,-0.723333,-0.015,0.0278,-0.723333,-0.011349,0.054532,-0.723333,-0.000537,0.079169,-0.723333,0.017021,0.100763,-0.723333,0.04065,0.118484,-0.723333,0.069442,0.131653,-0.723333,0.10229,0.139762,-0.723333,0.137933,0.151651,-0.536667,0.207942,0.148737,-0.536667,0.245009,0.140107,-0.536667,0.280652,0.126093,-0.536667,0.313501,0.107233,-0.536667,0.342293,0.084253,-0.536667,0.365922,0.058034,-0.536667,0.383479,0.029586,-0.536667,0.394291,0.0,-0.536667,0.397942,-0.029586,-0.536667,0.394291,-0.058034,-0.536667,0.383479,-0.084253,-0.536667,0.365922,-0.107233,-0.536667,0.342293,-0.126093,-0.536667,0.313501,-0.140107,-0.536667,0.280652,-0.148737,-0.536667,0.245009,-0.151651,-0.536667,0.207942,-0.148737,-0.536667,0.170875,-0.140107,-0.536667,0.135232,-0.126093,-0.536667,0.102384,-0.107233,-0.536667,0.073592,-0.084253,-0.536667,0.049963,-0.058034,-0.536667,0.032405,-0.029586,-0.536667,0.021593,-0.0,-0.536667,0.017942,0.029586,-0.536667,0.021593,0.058034,-0.536667,0.032405,0.084253,-0.536667,0.049963,0.107233,-0.536667,0.073592,0.126093,-0.536667,0.102384,0.140107,-0.536667,0.135232,0.148737,-0.536667,0.170875,0.155,-0.35,0.22,0.152022,-0.35,0.257067,0.143201,-0.35,0.29271,0.128878,-0.35,0.325558,0.109602,-0.35,0.35435,0.086113,-0.35,0.377979,0.059316,-0.35,0.395537,0.030239,-0.35,0.406349,0.0,-0.35,0.41,-0.030239,-0.35,0.406349,-0.059316,-0.35,0.395537,-0.086113,-0.35,0.377979,-0.109602,-0.35,0.35435,-0.128878,-0.35,0.325558,-0.143201,-0.35,0.29271,-0.152022,-0.35,0.257067,-0.155,-0.35,0.22,-0.152022,-0.35,0.182933,-0.143201,-0.35,0.14729,-0.128878,-0.35,0.114442,-0.109602,-0.35,0.08565,-0.086113,-0.35,0.062021,-0.059316,-0.35,0.044463,-0.030239,-0.35,0.033651,-0.0,-0.35,0.03,0.030239,-0.35,0.033651,0.059316,-0.35,0.044463,0.086113,-0.35,0.062021,0.109602,-0.35,0.08565,0.128878,-0.35,0.114442,0.143201,-0.35,0.14729,0.152022,-0.35,0.182933,0.151651,-0.163333,0.207942,0.148737,-0.163333,0.245009,0.140107,-0.163333,0.280652,0.126093,-0.163333,0.313501,0.107233,-0.163333,0.342293,0.084253,-0.163333,0.365922,0.058034,-0.163333,0.383479,0.029586,-0.163333,0.394291,0.0,-0.163333,0.397942,-0.029586,-0.163333,0.394291,-0.058034,-0.163333,0.383479,-0.084253,-0.163333,0.365922,-0.107233,-0.163333,0.342293,-0.126093,-0.163333,0.313501,-0.140107,-0.163333,0.280652,-0.148737,-0.163333,0.245009,-0.151651,-0.163333,0.207942,-0.148737,-0.163333,0.170875,-0.140107,-0.163333,0.135232,-0.126093,-0.163333,0.102384,-0.107233,-0.163333,0.073592,-0.084253,-0.163333,0.049963,-0.058034,-0.163333,0.032405,-0.029586,-0.163333,0.021593,-0.0,-0.163333,0.017942,0.029586,-0.163333,0.021593,0.058034,-0.163333,0.032405,0.084253,-0.163333,0.049963,0.107233,-0.163333,0.073592,0.126093,-0.163333,0.102384,0.140107,-0.163333,0.135232,0.148737,-0.163333,0.170875,0.1425,0.023333,0.175,0.139762,0.023333,0.212067,0.131653,0.023333,0.24771,0.118484,0.023333,0.280558,0.100763,0.023333,0.30935,0.079169,0.023333,0.332979,0.054532,0.023333,0.350537,0.0278,0.023333,0.361349,0.0,0.023333,0.365,-0.0278,0.023333,0.361349,-0.054532,0.023333,0.350537,-0.079169,0.023333,0.332979,-0.100763,0.023333,0.30935,-0.118484,0.023333,0.280558,-0.131653,0.023333,0.24771,-0.139762,0.023333,0.212067,-0.1425,0.023333,0.175,-0.139762,0.023333,0.137933,-0.131653,0.023333,0.10229,-0.118484,0.023333,0.069442,-0.100763,0.023333,0.04065,-0.079169,0.023333,0.017021,-0.054532,0.023333,-0.000537,-0.0278,0.023333,-0.011349,-0.0,0.023333,-0.015,0.0278,0.023333,-0.011349,0.054532,0.023333,-0.000537,0.079169,0.023333,0.017021,0.100763,0.023333,0.04065,0.118484,0.023333,0.069442,0.131653,0.023333,0.10229,0.139762,0.023333,0.137933,0.13,0.21,0.13,0.127502,0.21,0.167067,0.120104,0.21,0.20271,0.108091,0.21,0.235558,0.091924,0.21,0.26435,0.072224,0.21,0.287979,0.049749,0.21,0.305537,0.025362,0.21,0.316349,0.0,0.21,0.32,-0.025362,0.21,0.316349,-0.049749,0.21,0.305537,-0.072224,0.21,0.287979,-0.091924,0.21,0.26435,-0.108091,0.21,0.235558,-0.120104,0.21,0.20271,-0.127502,0.21,0.167067,-0.13,0.21,0.13,-0.127502,0.21,0.092933,-0.120104,0.21,0.05729,-0.108091,0.21,0.024442,-0.091924,0.21,-0.00435,-0.072224,0.21,-0.027979,-0.049749,0.21,-0.045537,-0.025362,0.21,-0.056349,-0.0,0.21,-0.06,0.025362,0.21,-0.056349,0.049749,0.21,-0.045537,0.072224,0.21,-0.027979,0.091924,0.21,-0.00435,0.108091,0.21,0.024442,0.120104,0.21,0.05729,0.127502,0.21,0.092933,-0.0,-0.91,0.13,-0.0,0.21,0.13,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.0,0.36,-0.72,0.17,0.36,-0.72,0.169181,0.36,-0.736663,0.166733,0.36,-0.753165,0.16268,0.36,-0.769348,0.15706,0.36,-0.785056,0.149927,0.36,-0.800137,0.14135,0.36,-0.814447,0.131412,0.36,-0.827847,0.120208,0.36,-0.840208,0.107847,0.36,-0.851412,0.094447,0.36,-0.86135,0.080137,0.36,-0.869927,0.065056,0.36,-0.87706,0.049348,0.36,-0.88268,0.033165,0.36,-0.886733,0.016663,0.36,-0.889181,0.0,0.36,-0.89,-0.016663,0.36,-0.889181,-0.033165,0.36,-0.886733,-0.049348,0.36,-0.88268,-0.065056,0.36,-0.87706,-0.080137,0.36,-0.869927,-0.094447,0.36,-0.86135,-0.107847,0.36,-0.851412,-0.120208,0.36,-0.840208,-0.131412,0.36,-0.827847,-0.14135,0.36,-0.814447,-0.149927,0.36,-0.800137,-0.15706,0.36,-0.785056,-0.16268,0.36,-0.769348,-0.166733,0.36,-0.753165,-0.169181,0.36,-0.736663,-0.17,0.36,-0.72,-0.169181,0.36,-0.703337,-0.166733,0.36,-0.686835,-0.16268,0.36,-0.670652,-0.15706,0.36,-0.654944,-0.149927,0.36,-0.639863,-0.14135,0.36,-0.625553,-0.131412,0.36,-0.612153,-0.120208,0.36,-0.599792,-0.107847,0.36,-0.588588,-0.094447,0.36,-0.57865,-0.080137,0.36,-0.570073,-0.065056,0.36,-0.56294,-0.049348,0.36,-0.55732,-0.033165,0.36,-0.553267,-0.016663,0.36,-0.550819,-0.0,0.36,-0.55,0.016663,0.36,-0.550819,0.033165,0.36,-0.553267,0.049348,0.36,-0.55732,0.065056,0.36,-0.56294,0.080137,0.36,-0.570073,0.094447,0.36,-0.57865,0.107847,0.36,-0.588588,0.120208,0.36,-0.599792,0.131412,0.36,-0.612153,0.14135,0.36,-0.625553,0.149927,0.36,-0.639863,0.15706,0.36,-0.654944,0.16268,0.36,-0.670652,0.166733,0.36,-0.686835,0.169181,0.36,-0.703337,0.17,0.44,-0.72,0.169181,0.44,-0.736663,0.166733,0.44,-0.753165,0.16268,0.44,-0.769348,0.15706,0.44,-0.785056,0.149927,0.44,-0.800137,0.14135,0.44,-0.814447,0.131412,0.44,-0.827847,0.120208,0.44,-0.840208,0.107847,0.44,-0.851412,0.094447,0.44,-0.86135,0.080137,0.44,-0.869927,0.065056,0.44,-0.87706,0.049348,0.44,-0.88268,0.033165,0.44,-0.886733,0.016663,0.44,-0.889181,0.0,0.44,-0.89,-0.016663,0.44,-0.889181,-0.033165,0.44,-0.886733,-0.049348,0.44,-0.88268,-0.065056,0.44,-0.87706,-0.080137,0.44,-0.869927,-0.094447,0.44,-0.86135,-0.107847,0.44,-0.851412,-0.120208,0.44,-0.840208,-0.131412,0.44,-0.827847,-0.14135,0.44,-0.814447,-0.149927,0.44,-0.800137,-0.15706,0.44,-0.785056,-0.16268,0.44,-0.769348,-0.166733,0.44,-0.753165,-0.169181,0.44,-0.736663,-0.17,0.44,-0.72,-0.169181,0.44,-0.703337,-0.166733,0.44,-0.686835,-0.16268,0.44,-0.670652,-0.15706,0.44,-0.654944,-0.149927,0.44,-0.639863,-0.14135,0.44,-0.625553,-0.131412,0.44,-0.612153,-0.120208,0.44,-0.599792,-0.107847,0.44,-0.588588,-0.094447,0.44,-0.57865,-0.080137,0.44,-0.570073,-0.065056,0.44,-0.56294,-0.049348,0.44,-0.55732,-0.033165,0.44,-0.553267,-0.016663,0.44,-0.550819,-0.0,0.44,-0.55,0.016663,0.44,-0.550819,0.033165,0.44,-0.553267,0.049348,0.44,-0.55732,0.065056,0.44,-0.56294,0.080137,0.44,-0.570073,0.094447,0.44,-0.57865,0.107847,0.44,-0.588588,0.120208,0.44,-0.599792,0.131412,0.44,-0.612153,0.14135,0.44,-0.625553,0.149927,0.44,-0.639863,0.15706,0.44,-0.654944,0.16268,0.44,-0.670652,0.166733,0.44,-0.686835,0.169181,0.44,-0.703337,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.0,0.44,-0.72,0.2425,0.485,0.515,0.2425,0.485,0.645,0.2425,0.775,0.515,0.2425,0.775,0.645,0.2775,0.485,0.515,0.2775,0.485,0.645,0.2775,0.775,0.515,0.2775,0.775,0.645,0.277468,0.576684,0.515,0.277468,0.576684,0.645,0.178283,0.849195,0.515,0.178283,0.849195,0.645,0.310358,0.588655,0.515,0.310358,0.588655,0.645,0.211172,0.861166,0.515,0.211172,0.861166,0.645,0.27897,0.6748,0.515,0.27897,0.6748,0.645,0.092562,0.896952,0.515,0.092562,0.896952,0.645,0.305782,0.697297,0.515,0.305782,0.697297,0.645,0.119373,0.91945,0.515,0.119373,0.91945,0.645,0.246824,0.767511,0.515,0.246824,0.767511,0.645,-0.004324,0.912511,0.515,-0.004324,0.912511,0.645,0.264324,0.797822,0.515,0.264324,0.797822,0.645,0.013176,0.942822,0.515,0.013176,0.942822,0.645,0.184907,0.843637,0.515,0.184907,0.843637,0.645,-0.100687,0.893995,0.515,-0.100687,0.893995,0.645,0.190984,0.878105,0.515,0.190984,0.878105,0.645,-0.09461,0.928463,0.515,-0.09461,0.928463,0.645,0.100687,0.893995,0.515,0.100687,0.893995,0.645,-0.184907,0.843637,0.515,-0.184907,0.843637,0.645,0.09461,0.928463,0.515,0.09461,0.928463,0.645,-0.190984,0.878105,0.515,-0.190984,0.878105,0.645,0.004324,0.912511,0.515,0.004324,0.912511,0.645,-0.246824,0.767511,0.515,-0.246824,0.767511,0.645,-0.013176,0.942822,0.515,-0.013176,0.942822,0.645,-0.264324,0.797822,0.515,-0.264324,0.797822,0.645,-0.092562,0.896952,0.515,-0.092562,0.896952,0.645,-0.27897,0.6748,0.515,-0.27897,0.6748,0.645,-0.119373,0.91945,0.515,-0.119373,0.91945,0.645,-0.305782,0.697297,0.515,-0.305782,0.697297,0.645,-0.178283,0.849195,0.515,-0.178283,0.849195,0.645,-0.277468,0.576684,0.515,-0.277468,0.576684,0.645,-0.211172,0.861166,0.515,-0.211172,0.861166,0.645,-0.310358,0.588655,0.515,-0.310358,0.588655,0.645,-0.2425,0.775,0.515,-0.2425,0.775,0.645,-0.2425,0.485,0.515,-0.2425,0.485,0.645,-0.2775,0.775,0.515,-0.2775,0.775,0.645,-0.2775,0.485,0.515,-0.2775,0.485,0.645,-0.277468,0.683316,0.515,-0.277468,0.683316,0.645,-0.178283,0.410805,0.515,-0.178283,0.410805,0.645,-0.310358,0.671345,0.515,-0.310358,0.671345,0.645,-0.211172,0.398834,0.515,-0.211172,0.398834,0.645,-0.27897,0.5852,0.515,-0.27897,0.5852,0.645,-0.092562,0.363048,0.515,-0.092562,0.363048,0.645,-0.305782,0.562703,0.515,-0.305782,0.562703,0.645,-0.119373,0.34055,0.515,-0.119373,0.34055,0.645,-0.246824,0.492489,0.515,-0.246824,0.492489,0.645,0.004324,0.347489,0.515,0.004324,0.347489,0.645,-0.264324,0.462178,0.515,-0.264324,0.462178,0.645,-0.013176,0.317178,0.515,-0.013176,0.317178,0.645,-0.184907,0.416363,0.515,-0.184907,0.416363,0.645,0.100687,0.366005,0.515,0.100687,0.366005,0.645,-0.190984,0.381895,0.515,-0.190984,0.381895,0.645,0.09461,0.331537,0.515,0.09461,0.331537,0.645,-0.100687,0.366005,0.515,-0.100687,0.366005,0.645,0.184907,0.416363,0.515,0.184907,0.416363,0.645,-0.09461,0.331537,0.515,-0.09461,0.331537,0.645,0.190984,0.381895,0.515,0.190984,0.381895,0.645,-0.004324,0.347489,0.515,-0.004324,0.347489,0.645,0.246824,0.492489,0.515,0.246824,0.492489,0.645,0.013176,0.317178,0.515,0.013176,0.317178,0.645,0.264324,0.462178,0.515,0.264324,0.462178,0.645,0.092562,0.363048,0.515,0.092562,0.363048,0.645,0.27897,0.5852,0.515,0.27897,0.5852,0.645,0.119373,0.34055,0.515,0.119373,0.34055,0.645,0.305782,0.562703,0.515,0.305782,0.562703,0.645,0.178283,0.410805,0.515,0.178283,0.410805,0.645,0.277468,0.683316,0.515,0.277468,0.683316,0.645,0.211172,0.398834,0.515,0.211172,0.398834,0.645,0.310358,0.671345,0.515,0.310358,0.671345,0.645,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.12,-0.475,0.72,-0.155,-0.475,0.744749,-0.144749,-0.475,0.755,-0.12,-0.475,0.744749,-0.095251,-0.475,0.72,-0.085,-0.475,0.695251,-0.095251,-0.475,0.685,-0.12,-0.475,0.695251,-0.144749,-0.445,0.72,-0.155,-0.445,0.744749,-0.144749,-0.445,0.755,-0.12,-0.445,0.744749,-0.095251,-0.445,0.72,-0.085,-0.445,0.695251,-0.095251,-0.445,0.685,-0.12,-0.445,0.695251,-0.144749,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.445,0.72,-0.12,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.22,-0.475,0.72,0.185,-0.475,0.744749,0.195251,-0.475,0.755,0.22,-0.475,0.744749,0.244749,-0.475,0.72,0.255,-0.475,0.695251,0.244749,-0.475,0.685,0.22,-0.475,0.695251,0.195251,-0.445,0.72,0.185,-0.445,0.744749,0.195251,-0.445,0.755,0.22,-0.445,0.744749,0.244749,-0.445,0.72,0.255,-0.445,0.695251,0.244749,-0.445,0.685,0.22,-0.445,0.695251,0.195251,-0.445,0.72,0.22,-0.445,0.72,0.22,-0.445,0.72,0.22,-0.445,0.72,0.22,-0.445,0.72,0.22,-0.445,0.72,0.22,-0.445,0.72,0.22,-0.445,0.72,0.22,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.12,0.445,0.72,-0.155,0.445,0.744749,-0.144749,0.445,0.755,-0.12,0.445,0.744749,-0.095251,0.445,0.72,-0.085,0.445,0.695251,-0.095251,0.445,0.685,-0.12,0.445,0.695251,-0.144749,0.475,0.72,-0.155,0.475,0.744749,-0.144749,0.475,0.755,-0.12,0.475,0.744749,-0.095251,0.475,0.72,-0.085,0.475,0.695251,-0.095251,0.475,0.685,-0.12,0.475,0.695251,-0.144749,0.475,0.72,-0.12,0.475,0.72,-0.12,0.475,0.72,-0.12,0.475,0.72,-0.12,0.475,0.72,-0.12,0.475,0.72,-0.12,0.475,0.72,-0.12,0.475,0.72,-0.12,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.22,0.445,0.72,0.185,0.445,0.744749,0.195251,0.445,0.755,0.22,0.445,0.744749,0.244749,0.445,0.72,0.255,0.445,0.695251,0.244749,0.445,0.685,0.22,0.445,0.695251,0.195251,0.475,0.72,0.185,0.475,0.744749,0.195251,0.475,0.755,0.22,0.475,0.744749,0.244749,0.475,0.72,0.255,0.475,0.695251,0.244749,0.475,0.685,0.22,0.475,0.695251,0.195251,0.475,0.72,0.22,0.475,0.72,0.22,0.475,0.72,0.22,0.475,0.72,0.22,0.475,0.72,0.22,0.475,0.72,0.22,0.475,0.72,0.22,0.475,0.72,0.22},["normals"]={0.699195,-0.714893,-0.007374,0.682398,-0.725812,0.086772,0.653812,-0.734882,0.180219,0.61092,-0.742373,0.275061,0.548922,-0.748495,0.372075,0.460856,-0.753346,0.469128,0.339335,-0.756873,0.558565,0.181992,-0.758889,0.625273,-0.000384,-0.759214,0.650841,-0.182976,-0.757863,0.62623,-0.3408,-0.755081,0.560096,-0.462739,-0.751175,0.470754,-0.550933,-0.746322,0.373464,-0.612715,-0.740507,0.276096,-0.655106,-0.733551,0.180941,-0.683012,-0.725169,0.087316,-0.699066,-0.715024,-0.006836,-0.703759,-0.70276,-0.104174,-0.695365,-0.688047,-0.207506,-0.669543,-0.670681,-0.319216,-0.618758,-0.650801,-0.439996,-0.532328,-0.629341,-0.566178,-0.399242,-0.60867,-0.685658,-0.216434,-0.59288,-0.775661,0.000449,-0.586525,-0.809931,0.21739,-0.59176,-0.776248,0.400389,-0.606665,-0.686765,0.533755,-0.626849,-0.567597,0.620395,-0.648256,-0.441446,0.671171,-0.668451,-0.320472,0.696709,-0.686395,-0.208468,0.704575,-0.701838,-0.104867,0.998326,-0.057827,0.001025,0.985126,-0.086507,0.148467,0.948358,-0.112075,0.296743,0.884637,-0.135063,0.44629,0.788253,-0.155856,0.595286,0.652256,-0.174384,0.737667,0.471594,-0.189794,0.861149,0.248843,-0.20039,0.947587,-0.000441,-0.204289,0.97891,-0.249585,-0.200642,0.947339,-0.472005,-0.190286,0.860815,-0.652321,-0.175072,0.737446,-0.788083,-0.156658,0.595301,-0.884374,-0.135877,0.446565,-0.948119,-0.112797,0.297234,-0.984984,-0.087047,0.149093,-0.998309,-0.058111,0.00169,-0.988914,-0.025559,-0.146274,-0.955146,0.010756,-0.295941,-0.892968,0.050449,-0.447285,-0.796338,0.092238,-0.597778,-0.658524,0.133458,-0.740631,-0.475327,0.169674,-0.863293,-0.250374,0.195023,-0.948303,0.00045,0.204051,-0.97896,0.251177,0.194519,-0.948194,0.475885,0.168824,-0.863153,0.658791,0.132489,-0.740568,0.796366,0.091355,-0.597876,0.892856,0.049795,-0.447581,0.955,0.010407,-0.296422,0.988822,-0.025581,-0.146887,0.999427,-0.033748,0.00251,0.9859,-0.051179,0.159316,0.946383,-0.066643,0.316099,0.877911,-0.080355,0.472033,0.775942,-0.092461,0.623991,0.635687,-0.102903,0.765057,0.454946,-0.111298,0.883536,0.23823,-0.116957,0.964141,-0.000243,-0.119151,0.992876,-0.238634,-0.11753,0.963971,-0.455153,-0.112343,0.883298,-0.635684,-0.104243,0.764879,-0.775794,-0.093887,0.623962,-0.877713,-0.081664,0.472176,-0.946214,-0.067664,0.316386,-0.985808,-0.051785,0.159689,-0.999422,-0.033861,0.002902,-0.987949,-0.013789,-0.154166,-0.95016,0.008358,-0.311651,-0.882833,0.03218,-0.468583,-0.781249,0.056765,-0.621633,-0.640568,0.080471,-0.763674,-0.458666,0.100803,-0.882872,-0.240241,0.1147,-0.963913,0.000252,0.119462,-0.992839,0.240701,0.114032,-0.963877,0.459012,0.099616,-0.882828,0.640765,0.079007,-0.763661,0.781307,0.055288,-0.621693,0.882793,0.030916,-0.468744,0.95008,0.007475,-0.311916,0.987888,-0.014191,-0.154517,0.999995,1.4e-05,0.003283,0.986531,0.000305,0.163571,0.946211,0.000561,0.323551,0.876214,0.000749,0.481923,0.772426,0.000838,0.635104,0.630811,0.000804,0.775936,0.450066,0.000638,0.892995,0.235221,0.000354,0.971942,0.0,-0.0,1.0,-0.235221,-0.000354,0.971942,-0.450066,-0.000638,0.892995,-0.630811,-0.000804,0.775936,-0.772426,-0.000838,0.635104,-0.876214,-0.000749,0.481923,-0.946211,-0.000561,0.323551,-0.986531,-0.000305,0.163571,-0.999995,-1.4e-05,0.003283,-0.987584,0.00028,-0.157092,-0.948307,0.000543,-0.317355,-0.879293,0.000742,-0.476281,-0.776289,0.000843,-0.630377,-0.634995,0.000818,-0.772516,-0.453767,0.000654,-0.89112,-0.237441,0.000365,-0.971402,-0.0,-0.0,-1.0,0.237441,-0.000365,-0.971402,0.453767,-0.000654,-0.89112,0.634995,-0.000818,-0.772516,0.776289,-0.000843,-0.630377,0.879293,-0.000742,-0.476281,0.948307,-0.000543,-0.317355,0.987584,-0.00028,-0.157092,0.999422,0.033861,0.002902,0.985808,0.051785,0.159689,0.946214,0.067664,0.316386,0.877713,0.081664,0.472176,0.775794,0.093887,0.623962,0.635684,0.104243,0.764879,0.455153,0.112343,0.883298,0.238634,0.11753,0.963971,0.000243,0.119151,0.992876,-0.23823,0.116957,0.964141,-0.454946,0.111298,0.883536,-0.635687,0.102903,0.765057,-0.775942,0.092461,0.623991,-0.877911,0.080355,0.472033,-0.946383,0.066643,0.316099,-0.9859,0.051179,0.159316,-0.999427,0.033748,0.00251,-0.987888,0.014191,-0.154517,-0.95008,-0.007475,-0.311916,-0.882793,-0.030916,-0.468744,-0.781307,-0.055288,-0.621693,-0.640765,-0.079007,-0.763661,-0.459012,-0.099616,-0.882828,-0.240701,-0.114032,-0.963877,-0.000252,-0.119462,-0.992839,0.240241,-0.1147,-0.963913,0.458666,-0.100803,-0.882872,0.640568,-0.080471,-0.763674,0.781249,-0.056765,-0.621633,0.882833,-0.03218,-0.468583,0.95016,-0.008358,-0.311651,0.987949,0.013789,-0.154166,0.998309,0.058111,0.00169,0.984984,0.087047,0.149093,0.948119,0.112797,0.297234,0.884374,0.135877,0.446565,0.788083,0.156658,0.595301,0.652321,0.175072,0.737446,0.472005,0.190286,0.860815,0.249585,0.200642,0.947339,0.000441,0.204289,0.97891,-0.248843,0.20039,0.947587,-0.471594,0.189794,0.861149,-0.652256,0.174384,0.737667,-0.788253,0.155856,0.595286,-0.884637,0.135063,0.44629,-0.948358,0.112075,0.296743,-0.985126,0.086507,0.148467,-0.998326,0.057827,0.001025,-0.988822,0.025581,-0.146887,-0.955,-0.010407,-0.296422,-0.892856,-0.049795,-0.447581,-0.796366,-0.091355,-0.597876,-0.658791,-0.132489,-0.740568,-0.475885,-0.168824,-0.863153,-0.251177,-0.194519,-0.948194,-0.00045,-0.204051,-0.97896,0.250374,-0.195023,-0.948303,0.475327,-0.169674,-0.863293,0.658524,-0.133458,-0.740631,0.796338,-0.092238,-0.597778,0.892968,-0.050449,-0.447285,0.955146,-0.010756,-0.295941,0.988914,0.025559,-0.146274,0.699066,0.715024,-0.006836,0.683012,0.725169,0.087316,0.655106,0.733551,0.180941,0.612715,0.740507,0.276096,0.550933,0.746322,0.373464,0.462739,0.751175,0.470754,0.3408,0.755081,0.560096,0.182976,0.757863,0.62623,0.000384,0.759214,0.650841,-0.181992,0.758889,0.625273,-0.339335,0.756873,0.558565,-0.460856,0.753346,0.469128,-0.548922,0.748495,0.372075,-0.61092,0.742373,0.275061,-0.653812,0.734882,0.180219,-0.682398,0.725812,0.086772,-0.699195,0.714893,-0.007374,-0.704575,0.701838,-0.104867,-0.696709,0.686395,-0.208468,-0.671171,0.668451,-0.320472,-0.620395,0.648256,-0.441446,-0.533755,0.626849,-0.567597,-0.400389,0.606665,-0.686765,-0.21739,0.59176,-0.776248,-0.000449,0.586525,-0.809931,0.216434,0.59288,-0.775661,0.399242,0.60867,-0.685658,0.532328,0.629341,-0.566178,0.618758,0.650801,-0.439996,0.669543,0.670681,-0.319216,0.695365,0.688047,-0.207506,0.703759,0.70276,-0.104174,0.0,-1.0,0.0,0.0,1.0,-0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.717821,-0.696228,-0.0,0.714364,-0.696228,-0.070359,0.704028,-0.696228,-0.14004,0.686912,-0.696228,-0.208372,0.66318,-0.696228,-0.274698,0.633062,-0.696228,-0.338378,0.596846,-0.696228,-0.3988,0.554883,-0.696228,-0.455381,0.507576,-0.696228,-0.507576,0.455381,-0.696228,-0.554883,0.3988,-0.696228,-0.596846,0.338378,-0.696228,-0.633062,0.274698,-0.696228,-0.66318,0.208372,-0.696228,-0.686912,0.14004,-0.696228,-0.704028,0.070359,-0.696228,-0.714364,0.0,-0.696228,-0.717821,-0.070359,-0.696228,-0.714364,-0.14004,-0.696228,-0.704028,-0.208372,-0.696228,-0.686912,-0.274698,-0.696228,-0.66318,-0.338378,-0.696228,-0.633062,-0.3988,-0.696228,-0.596846,-0.455381,-0.696228,-0.554883,-0.507576,-0.696228,-0.507576,-0.554883,-0.696228,-0.455381,-0.596846,-0.696228,-0.3988,-0.633062,-0.696228,-0.338378,-0.66318,-0.696228,-0.274698,-0.686912,-0.696228,-0.208372,-0.704028,-0.696228,-0.14004,-0.714364,-0.696228,-0.070359,-0.717821,-0.696228,-0.0,-0.714364,-0.696228,0.070359,-0.704028,-0.696228,0.14004,-0.686912,-0.696228,0.208372,-0.66318,-0.696228,0.274698,-0.633062,-0.696228,0.338378,-0.596846,-0.696228,0.3988,-0.554883,-0.696228,0.455381,-0.507576,-0.696228,0.507576,-0.455381,-0.696228,0.554883,-0.3988,-0.696228,0.596846,-0.338378,-0.696228,0.633062,-0.274698,-0.696228,0.66318,-0.208372,-0.696228,0.686912,-0.14004,-0.696228,0.704028,-0.070359,-0.696228,0.714364,-0.0,-0.696228,0.717821,0.070359,-0.696228,0.714364,0.14004,-0.696228,0.704028,0.208372,-0.696228,0.686912,0.274698,-0.696228,0.66318,0.338378,-0.696228,0.633062,0.3988,-0.696228,0.596846,0.455381,-0.696228,0.554883,0.507576,-0.696228,0.507576,0.554883,-0.696228,0.455381,0.596846,-0.696228,0.3988,0.633062,-0.696228,0.338378,0.66318,-0.696228,0.274698,0.686912,-0.696228,0.208372,0.704028,-0.696228,0.14004,0.714364,-0.696228,0.070359,0.717821,0.696228,-0.0,0.714364,0.696228,-0.070359,0.704028,0.696228,-0.14004,0.686912,0.696228,-0.208372,0.66318,0.696228,-0.274698,0.633062,0.696228,-0.338378,0.596846,0.696228,-0.3988,0.554883,0.696228,-0.455381,0.507576,0.696228,-0.507576,0.455381,0.696228,-0.554883,0.3988,0.696228,-0.596846,0.338378,0.696228,-0.633062,0.274698,0.696228,-0.66318,0.208372,0.696228,-0.686912,0.14004,0.696228,-0.704028,0.070359,0.696228,-0.714364,0.0,0.696228,-0.717821,-0.070359,0.696228,-0.714364,-0.14004,0.696228,-0.704028,-0.208372,0.696228,-0.686912,-0.274698,0.696228,-0.66318,-0.338378,0.696228,-0.633062,-0.3988,0.696228,-0.596846,-0.455381,0.696228,-0.554883,-0.507576,0.696228,-0.507576,-0.554883,0.696228,-0.455381,-0.596846,0.696228,-0.3988,-0.633062,0.696228,-0.338378,-0.66318,0.696228,-0.274698,-0.686912,0.696228,-0.208372,-0.704028,0.696228,-0.14004,-0.714364,0.696228,-0.070359,-0.717821,0.696228,-0.0,-0.714364,0.696228,0.070359,-0.704028,0.696228,0.14004,-0.686912,0.696228,0.208372,-0.66318,0.696228,0.274698,-0.633062,0.696228,0.338378,-0.596846,0.696228,0.3988,-0.554883,0.696228,0.455381,-0.507576,0.696228,0.507576,-0.455381,0.696228,0.554883,-0.3988,0.696228,0.596846,-0.338378,0.696228,0.633062,-0.274698,0.696228,0.66318,-0.208372,0.696228,0.686912,-0.14004,0.696228,0.704028,-0.070359,0.696228,0.714364,-0.0,0.696228,0.717821,0.070359,0.696228,0.714364,0.14004,0.696228,0.704028,0.208372,0.696228,0.686912,0.274698,0.696228,0.66318,0.338378,0.696228,0.633062,0.3988,0.696228,0.596846,0.455381,0.696228,0.554883,0.507576,0.696228,0.507576,0.554883,0.696228,0.455381,0.596846,0.696228,0.3988,0.633062,0.696228,0.338378,0.66318,0.696228,0.274698,0.686912,0.696228,0.208372,0.704028,0.696228,0.14004,0.714364,0.696228,0.070359,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,-0.57735,-0.57735,-0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.345066,-0.739997,-0.57735,-0.345066,-0.739997,0.57735,-0.739997,0.345066,-0.57735,-0.739997,0.345066,0.57735,0.739997,-0.345066,-0.57735,0.739997,-0.345066,0.57735,0.345066,0.739997,-0.57735,0.345066,0.739997,0.57735,-0.071162,-0.81339,-0.57735,-0.071162,-0.81339,0.57735,-0.81339,0.071162,-0.57735,-0.81339,0.071162,0.57735,0.81339,-0.071162,-0.57735,0.81339,-0.071162,0.57735,0.071162,0.81339,-0.57735,0.071162,0.81339,0.57735,0.211325,-0.788675,-0.57735,0.211325,-0.788675,0.57735,-0.788675,-0.211325,-0.57735,-0.788675,-0.211325,0.57735,0.788675,0.211325,-0.57735,0.788675,0.211325,0.57735,-0.211325,0.788675,-0.57735,-0.211325,0.788675,0.57735,0.468323,-0.668835,-0.57735,0.468323,-0.668835,0.57735,-0.668835,-0.468323,-0.57735,-0.668835,-0.468323,0.57735,0.668835,0.468323,-0.57735,0.668835,0.468323,0.57735,-0.468323,0.668835,-0.57735,-0.468323,0.668835,0.57735,0.668835,-0.468323,-0.57735,0.668835,-0.468323,0.57735,-0.468323,-0.668835,-0.57735,-0.468323,-0.668835,0.57735,0.468323,0.668835,-0.57735,0.468323,0.668835,0.57735,-0.668835,0.468323,-0.57735,-0.668835,0.468323,0.57735,0.788675,-0.211325,-0.57735,0.788675,-0.211325,0.57735,-0.211325,-0.788675,-0.57735,-0.211325,-0.788675,0.57735,0.211325,0.788675,-0.57735,0.211325,0.788675,0.57735,-0.788675,0.211325,-0.57735,-0.788675,0.211325,0.57735,0.81339,0.071162,-0.57735,0.81339,0.071162,0.57735,0.071162,-0.81339,-0.57735,0.071162,-0.81339,0.57735,-0.071162,0.81339,-0.57735,-0.071162,0.81339,0.57735,-0.81339,-0.071162,-0.57735,-0.81339,-0.071162,0.57735,0.739997,0.345066,-0.57735,0.739997,0.345066,0.57735,0.345066,-0.739997,-0.57735,0.345066,-0.739997,0.57735,-0.345066,0.739997,-0.57735,-0.345066,0.739997,0.57735,-0.739997,-0.345066,-0.57735,-0.739997,-0.345066,0.57735,0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,-0.57735,0.57735,0.57735,-0.57735,-0.57735,-0.57735,-0.57735,-0.57735,0.57735,0.345066,0.739997,-0.57735,0.345066,0.739997,0.57735,0.739997,-0.345066,-0.57735,0.739997,-0.345066,0.57735,-0.739997,0.345066,-0.57735,-0.739997,0.345066,0.57735,-0.345066,-0.739997,-0.57735,-0.345066,-0.739997,0.57735,0.071162,0.81339,-0.57735,0.071162,0.81339,0.57735,0.81339,-0.071162,-0.57735,0.81339,-0.071162,0.57735,-0.81339,0.071162,-0.57735,-0.81339,0.071162,0.57735,-0.071162,-0.81339,-0.57735,-0.071162,-0.81339,0.57735,-0.211325,0.788675,-0.57735,-0.211325,0.788675,0.57735,0.788675,0.211325,-0.57735,0.788675,0.211325,0.57735,-0.788675,-0.211325,-0.57735,-0.788675,-0.211325,0.57735,0.211325,-0.788675,-0.57735,0.211325,-0.788675,0.57735,-0.468323,0.668835,-0.57735,-0.468323,0.668835,0.57735,0.668835,0.468323,-0.57735,0.668835,0.468323,0.57735,-0.668835,-0.468323,-0.57735,-0.668835,-0.468323,0.57735,0.468323,-0.668835,-0.57735,0.468323,-0.668835,0.57735,-0.668835,0.468323,-0.57735,-0.668835,0.468323,0.57735,0.468323,0.668835,-0.57735,0.468323,0.668835,0.57735,-0.468323,-0.668835,-0.57735,-0.468323,-0.668835,0.57735,0.668835,-0.468323,-0.57735,0.668835,-0.468323,0.57735,-0.788675,0.211325,-0.57735,-0.788675,0.211325,0.57735,0.211325,0.788675,-0.57735,0.211325,0.788675,0.57735,-0.211325,-0.788675,-0.57735,-0.211325,-0.788675,0.57735,0.788675,-0.211325,-0.57735,0.788675,-0.211325,0.57735,-0.81339,-0.071162,-0.57735,-0.81339,-0.071162,0.57735,-0.071162,0.81339,-0.57735,-0.071162,0.81339,0.57735,0.071162,-0.81339,-0.57735,0.071162,-0.81339,0.57735,0.81339,0.071162,-0.57735,0.81339,0.071162,0.57735,-0.739997,-0.345066,-0.57735,-0.739997,-0.345066,0.57735,-0.345066,0.739997,-0.57735,-0.345066,0.739997,0.57735,0.345066,-0.739997,-0.57735,0.345066,-0.739997,0.57735,0.739997,0.345066,-0.57735,0.739997,0.345066,0.57735,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-0.630262,0.0,-0.776382,-0.630262,0.548985,-0.548985,-0.630262,0.776382,0.0,-0.630262,0.548985,0.548985,-0.630262,0.0,0.776382,-0.630262,-0.548985,0.548985,-0.630262,-0.776382,-0.0,-0.630262,-0.548985,-0.548985,0.630262,0.0,-0.776382,0.630262,0.548985,-0.548985,0.630262,0.776382,0.0,0.630262,0.548985,0.548985,0.630262,0.0,0.776382,0.630262,-0.548985,0.548985,0.630262,-0.776382,0.0,0.630262,-0.548985,-0.548985,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-0.630262,0.0,-0.776382,-0.630262,0.548985,-0.548985,-0.630262,0.776382,0.0,-0.630262,0.548985,0.548985,-0.630262,0.0,0.776382,-0.630262,-0.548985,0.548985,-0.630262,-0.776382,-0.0,-0.630262,-0.548985,-0.548985,0.630262,0.0,-0.776382,0.630262,0.548985,-0.548985,0.630262,0.776382,0.0,0.630262,0.548985,0.548985,0.630262,0.0,0.776382,0.630262,-0.548985,0.548985,0.630262,-0.776382,-0.0,0.630262,-0.548985,-0.548985,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-0.630262,0.0,-0.776382,-0.630262,0.548985,-0.548985,-0.630262,0.776382,0.0,-0.630262,0.548985,0.548985,-0.630262,0.0,0.776382,-0.630262,-0.548985,0.548985,-0.630262,-0.776382,-0.0,-0.630262,-0.548985,-0.548985,0.630262,0.0,-0.776382,0.630262,0.548985,-0.548985,0.630262,0.776382,0.0,0.630262,0.548985,0.548985,0.630262,0.0,0.776382,0.630262,-0.548985,0.548985,0.630262,-0.776382,0.0,0.630262,-0.548985,-0.548985,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-0.630262,0.0,-0.776382,-0.630262,0.548985,-0.548985,-0.630262,0.776382,0.0,-0.630262,0.548985,0.548985,-0.630262,0.0,0.776382,-0.630262,-0.548985,0.548985,-0.630262,-0.776382,-0.0,-0.630262,-0.548985,-0.548985,0.630262,0.0,-0.776382,0.630262,0.548985,-0.548985,0.630262,0.776382,0.0,0.630262,0.548985,0.548985,0.630262,0.0,0.776382,0.630262,-0.548985,0.548985,0.630262,-0.776382,-0.0,0.630262,-0.548985,-0.548985,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0},["faces"]={1,33,2,2,33,34,2,34,3,3,34,35,3,35,4,4,35,36,4,36,5,5,36,37,5,37,6,6,37,38,6,38,7,7,38,39,7,39,8,8,39,40,8,40,9,9,40,41,9,41,10,10,41,42,10,42,11,11,42,43,11,43,12,12,43,44,12,44,13,13,44,45,13,45,14,14,45,46,14,46,15,15,46,47,15,47,16,16,47,48,16,48,17,17,48,49,17,49,18,18,49,50,18,50,19,19,50,51,19,51,20,20,51,52,20,52,21,21,52,53,21,53,22,22,53,54,22,54,23,23,54,55,23,55,24,24,55,56,24,56,25,25,56,57,25,57,26,26,57,58,26,58,27,27,58,59,27,59,28,28,59,60,28,60,29,29,60,61,29,61,30,30,61,62,30,62,31,31,62,63,31,63,32,32,63,64,32,64,1,1,64,33,33,65,34,34,65,66,34,66,35,35,66,67,35,67,36,36,67,68,36,68,37,37,68,69,37,69,38,38,69,70,38,70,39,39,70,71,39,71,40,40,71,72,40,72,41,41,72,73,41,73,42,42,73,74,42,74,43,43,74,75,43,75,44,44,75,76,44,76,45,45,76,77,45,77,46,46,77,78,46,78,47,47,78,79,47,79,48,48,79,80,48,80,49,49,80,81,49,81,50,50,81,82,50,82,51,51,82,83,51,83,52,52,83,84,52,84,53,53,84,85,53,85,54,54,85,86,54,86,55,55,86,87,55,87,56,56,87,88,56,88,57,57,88,89,57,89,58,58,89,90,58,90,59,59,90,91,59,91,60,60,91,92,60,92,61,61,92,93,61,93,62,62,93,94,62,94,63,63,94,95,63,95,64,64,95,96,64,96,33,33,96,65,65,97,66,66,97,98,66,98,67,67,98,99,67,99,68,68,99,100,68,100,69,69,100,101,69,101,70,70,101,102,70,102,71,71,102,103,71,103,72,72,103,104,72,104,73,73,104,105,73,105,74,74,105,106,74,106,75,75,106,107,75,107,76,76,107,108,76,108,77,77,108,109,77,109,78,78,109,110,78,110,79,79,110,111,79,111,80,80,111,112,80,112,81,81,112,113,81,113,82,82,113,114,82,114,83,83,114,115,83,115,84,84,115,116,84,116,85,85,116,117,85,117,86,86,117,118,86,118,87,87,118,119,87,119,88,88,119,120,88,120,89,89,120,121,89,121,90,90,121,122,90,122,91,91,122,123,91,123,92,92,123,124,92,124,93,93,124,125,93,125,94,94,125,126,94,126,95,95,126,127,95,127,96,96,127,128,96,128,65,65,128,97,97,129,98,98,129,130,98,130,99,99,130,131,99,131,100,100,131,132,100,132,101,101,132,133,101,133,102,102,133,134,102,134,103,103,134,135,103,135,104,104,135,136,104,136,105,105,136,137,105,137,106,106,137,138,106,138,107,107,138,139,107,139,108,108,139,140,108,140,109,109,140,141,109,141,110,110,141,142,110,142,111,111,142,143,111,143,112,112,143,144,112,144,113,113,144,145,113,145,114,114,145,146,114,146,115,115,146,147,115,147,116,116,147,148,116,148,117,117,148,149,117,149,118,118,149,150,118,150,119,119,150,151,119,151,120,120,151,152,120,152,121,121,152,153,121,153,122,122,153,154,122,154,123,123,154,155,123,155,124,124,155,156,124,156,125,125,156,157,125,157,126,126,157,158,126,158,127,127,158,159,127,159,128,128,159,160,128,160,97,97,160,129,129,161,130,130,161,162,130,162,131,131,162,163,131,163,132,132,163,164,132,164,133,133,164,165,133,165,134,134,165,166,134,166,135,135,166,167,135,167,136,136,167,168,136,168,137,137,168,169,137,169,138,138,169,170,138,170,139,139,170,171,139,171,140,140,171,172,140,172,141,141,172,173,141,173,142,142,173,174,142,174,143,143,174,175,143,175,144,144,175,176,144,176,145,145,176,177,145,177,146,146,177,178,146,178,147,147,178,179,147,179,148,148,179,180,148,180,149,149,180,181,149,181,150,150,181,182,150,182,151,151,182,183,151,183,152,152,183,184,152,184,153,153,184,185,153,185,154,154,185,186,154,186,155,155,186,187,155,187,156,156,187,188,156,188,157,157,188,189,157,189,158,158,189,190,158,190,159,159,190,191,159,191,160,160,191,192,160,192,129,129,192,161,161,193,162,162,193,194,162,194,163,163,194,195,163,195,164,164,195,196,164,196,165,165,196,197,165,197,166,166,197,198,166,198,167,167,198,199,167,199,168,168,199,200,168,200,169,169,200,201,169,201,170,170,201,202,170,202,171,171,202,203,171,203,172,172,203,204,172,204,173,173,204,205,173,205,174,174,205,206,174,206,175,175,206,207,175,207,176,176,207,208,176,208,177,177,208,209,177,209,178,178,209,210,178,210,179,179,210,211,179,211,180,180,211,212,180,212,181,181,212,213,181,213,182,182,213,214,182,214,183,183,214,215,183,215,184,184,215,216,184,216,185,185,216,217,185,217,186,186,217,218,186,218,187,187,218,219,187,219,188,188,219,220,188,220,189,189,220,221,189,221,190,190,221,222,190,222,191,191,222,223,191,223,192,192,223,224,192,224,161,161,224,193,225,1,2,225,2,3,225,3,4,225,4,5,225,5,6,225,6,7,225,7,8,225,8,9,225,9,10,225,10,11,225,11,12,225,12,13,225,13,14,225,14,15,225,15,16,225,16,17,225,17,18,225,18,19,225,19,20,225,20,21,225,21,22,225,22,23,225,23,24,225,24,25,225,25,26,225,26,27,225,27,28,225,28,29,225,29,30,225,30,31,225,31,32,225,32,1,226,194,193,226,195,194,226,196,195,226,197,196,226,198,197,226,199,198,226,200,199,226,201,200,226,202,201,226,203,202,226,204,203,226,205,204,226,206,205,226,207,206,226,208,207,226,209,208,226,210,209,226,211,210,226,212,211,226,213,212,226,214,213,226,215,214,226,216,215,226,217,216,226,218,217,226,219,218,226,220,219,226,221,220,226,222,221,226,223,222,226,224,223,226,193,224,228,292,291,229,293,292,230,294,293,231,295,294,232,296,295,233,297,296,234,298,297,235,299,298,236,300,299,237,301,300,238,302,301,239,303,302,240,304,303,241,305,304,242,306,305,243,307,306,244,308,307,245,309,308,246,310,309,247,311,310,248,312,311,249,313,312,250,314,313,251,315,314,252,316,315,253,317,316,254,318,317,255,319,318,256,320,319,257,321,320,258,322,321,259,323,322,260,324,323,261,325,324,262,326,325,263,327,326,264,328,327,265,329,328,266,330,329,267,331,330,268,332,331,269,333,332,270,334,333,271,335,334,272,336,335,273,337,336,274,338,337,275,339,338,276,340,339,277,341,340,278,342,341,279,343,342,280,344,343,281,345,344,282,346,345,283,347,346,284,348,347,285,349,348,286,350,349,287,351,350,288,352,351,289,353,352,290,354,353,227,291,354,291,292,355,292,356,355,292,293,356,293,357,356,293,294,357,294,358,357,294,295,358,295,359,358,295,296,359,296,360,359,296,297,360,297,361,360,297,298,361,298,362,361,298,299,362,299,363,362,299,300,363,300,364,363,300,301,364,301,365,364,301,302,365,302,366,365,302,303,366,303,367,366,303,304,367,304,368,367,304,305,368,305,369,368,305,306,369,306,370,369,306,307,370,307,371,370,307,308,371,308,372,371,308,309,372,309,373,372,309,310,373,310,374,373,310,311,374,311,375,374,311,312,375,312,376,375,312,313,376,313,377,376,313,314,377,314,378,377,314,315,378,315,379,378,315,316,379,316,380,379,316,317,380,317,381,380,317,318,381,318,382,381,318,319,382,319,383,382,319,320,383,320,384,383,320,321,384,321,385,384,321,322,385,322,386,385,322,323,386,323,387,386,323,324,387,324,388,387,324,325,388,325,389,388,325,326,389,326,390,389,326,327,390,327,391,390,327,328,391,328,392,391,328,329,392,329,393,392,329,330,393,330,394,393,330,331,394,331,395,394,331,332,395,332,396,395,332,333,396,333,397,396,333,334,397,334,398,397,334,335,398,335,399,398,335,336,399,336,400,399,336,337,400,337,401,400,337,338,401,338,402,401,338,339,402,339,403,402,339,340,403,340,404,403,340,341,404,341,405,404,341,342,405,342,406,405,342,343,406,343,407,406,343,344,407,344,408,407,344,345,408,345,409,408,345,346,409,346,410,409,346,347,410,347,411,410,347,348,411,348,412,411,348,349,412,349,413,412,349,350,413,350,414,413,350,351,414,351,415,414,351,352,415,352,416,415,352,353,416,353,417,416,353,354,417,354,418,417,354,291,418,291,355,418,355,356,419,356,357,420,357,358,421,358,359,422,359,360,423,360,361,424,361,362,425,362,363,426,363,364,427,364,365,428,365,366,429,366,367,430,367,368,431,368,369,432,369,370,433,370,371,434,371,372,435,372,373,436,373,374,437,374,375,438,375,376,439,376,377,440,377,378,441,378,379,442,379,380,443,380,381,444,381,382,445,382,383,446,383,384,447,384,385,448,385,386,449,386,387,450,387,388,451,388,389,452,389,390,453,390,391,454,391,392,455,392,393,456,393,394,457,394,395,458,395,396,459,396,397,460,397,398,461,398,399,462,399,400,463,400,401,464,401,402,465,402,403,466,403,404,467,404,405,468,405,406,469,406,407,470,407,408,471,408,409,472,409,410,473,410,411,474,411,412,475,412,413,476,413,414,477,414,415,478,415,416,479,416,417,480,417,418,481,418,355,482,484,486,483,487,484,483,483,486,485,485,487,483,484,490,486,488,484,487,488,490,484,486,490,485,489,487,485,485,490,489,489,488,487,490,488,489,492,494,491,495,492,491,491,494,493,493,495,491,492,498,494,496,492,495,496,498,492,494,498,493,497,495,493,493,498,497,497,496,495,498,496,497,500,502,499,503,500,499,499,502,501,501,503,499,500,506,502,504,500,503,504,506,500,502,506,501,505,503,501,501,506,505,505,504,503,506,504,505,508,510,507,511,508,507,507,510,509,509,511,507,508,514,510,512,508,511,512,514,508,510,514,509,513,511,509,509,514,513,513,512,511,514,512,513,516,518,515,519,516,515,515,518,517,517,519,515,516,522,518,520,516,519,520,522,516,518,522,517,521,519,517,517,522,521,521,520,519,522,520,521,524,526,523,527,524,523,523,526,525,525,527,523,524,530,526,528,524,527,528,530,524,526,530,525,529,527,525,525,530,529,529,528,527,530,528,529,532,534,531,535,532,531,531,534,533,533,535,531,532,538,534,536,532,535,536,538,532,534,538,533,537,535,533,533,538,537,537,536,535,538,536,537,540,542,539,543,540,539,539,542,541,541,543,539,540,546,542,544,540,543,544,546,540,542,546,541,545,543,541,541,546,545,545,544,543,546,544,545,548,550,547,551,548,547,547,550,549,549,551,547,548,554,550,552,548,551,552,554,548,550,554,549,553,551,549,549,554,553,553,552,551,554,552,553,556,558,555,559,556,555,555,558,557,557,559,555,556,562,558,560,556,559,560,562,556,558,562,557,561,559,557,557,562,561,561,560,559,562,560,561,564,566,563,567,564,563,563,566,565,565,567,563,564,570,566,568,564,567,568,570,564,566,570,565,569,567,565,565,570,569,569,568,567,570,568,569,572,574,571,575,572,571,571,574,573,573,575,571,572,578,574,576,572,575,576,578,572,574,578,573,577,575,573,573,578,577,577,576,575,578,576,577,580,582,579,583,580,579,579,582,581,581,583,579,580,586,582,584,580,583,584,586,580,582,586,581,585,583,581,581,586,585,585,584,583,586,584,585,588,590,587,591,588,587,587,590,589,589,591,587,588,594,590,592,588,591,592,594,588,590,594,589,593,591,589,589,594,593,593,592,591,594,592,593,596,598,595,599,596,595,595,598,597,597,599,595,596,602,598,600,596,599,600,602,596,598,602,597,601,599,597,597,602,601,601,600,599,602,600,601,604,606,603,607,604,603,603,606,605,605,607,603,604,610,606,608,604,607,608,610,604,606,610,605,609,607,605,605,610,609,609,608,607,610,608,609,612,614,611,615,612,611,611,614,613,613,615,611,612,618,614,616,612,615,616,618,612,614,618,613,617,615,613,613,618,617,617,616,615,618,616,617,620,622,619,623,620,619,619,622,621,621,623,619,620,626,622,624,620,623,624,626,620,622,626,621,625,623,621,621,626,625,625,624,623,626,624,625,628,636,635,629,637,636,630,638,637,631,639,638,632,640,639,633,641,640,634,642,641,627,635,642,635,636,643,636,644,643,636,637,644,637,645,644,637,638,645,638,646,645,638,639,646,639,647,646,639,640,647,640,648,647,640,641,648,641,649,648,641,642,649,642,650,649,642,635,650,635,643,650,643,644,651,644,645,652,645,646,653,646,647,654,647,648,655,648,649,656,649,650,657,650,643,658,660,668,667,661,669,668,662,670,669,663,671,670,664,672,671,665,673,672,666,674,673,659,667,674,667,668,675,668,676,675,668,669,676,669,677,676,669,670,677,670,678,677,670,671,678,671,679,678,671,672,679,672,680,679,672,673,680,673,681,680,673,674,681,674,682,681,674,667,682,667,675,682,675,676,683,676,677,684,677,678,685,678,679,686,679,680,687,680,681,688,681,682,689,682,675,690,692,700,699,693,701,700,694,702,701,695,703,702,696,704,703,697,705,704,698,706,705,691,699,706,699,700,707,700,708,707,700,701,708,701,709,708,701,702,709,702,710,709,702,703,710,703,711,710,703,704,711,704,712,711,704,705,712,705,713,712,705,706,713,706,714,713,706,699,714,699,707,714,707,708,715,708,709,716,709,710,717,710,711,718,711,712,719,712,713,720,713,714,721,714,707,722,724,732,731,725,733,732,726,734,733,727,735,734,728,736,735,729,737,736,730,738,737,723,731,738,731,732,739,732,740,739,732,733,740,733,741,740,733,734,741,734,742,741,734,735,742,735,743,742,735,736,743,736,744,743,736,737,744,737,745,744,737,738,745,738,746,745,738,731,746,731,739,746,739,740,747,740,741,748,741,742,749,742,743,750,743,744,751,744,745,752,745,746,753,746,739,754},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_MotorHousing",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="MotorHousing",["color"]={50,78,100,255},["center"]={0.0,0.1848038475772933,-0.5148445554337723},["size"]={0.96,1.8503923048454132,2.2503108891324555},["vertices"]={0.33,0.63,-0.3,0.328411,0.662346,-0.3,0.323659,0.69438,-0.3,0.31579,0.725794,-0.3,0.30488,0.756286,-0.3,0.291034,0.785561,-0.3,0.274385,0.813338,-0.3,0.255093,0.83935,-0.3,0.233345,0.863345,-0.3,0.20935,0.885093,-0.3,0.183338,0.904385,-0.3,0.155561,0.921034,-0.3,0.126286,0.93488,-0.3,0.095794,0.94579,-0.3,0.06438,0.953659,-0.3,0.032346,0.958411,-0.3,0.0,0.96,-0.3,-0.032346,0.958411,-0.3,-0.06438,0.953659,-0.3,-0.095794,0.94579,-0.3,-0.126286,0.93488,-0.3,-0.155561,0.921034,-0.3,-0.183338,0.904385,-0.3,-0.20935,0.885093,-0.3,-0.233345,0.863345,-0.3,-0.255093,0.83935,-0.3,-0.274385,0.813338,-0.3,-0.291034,0.785561,-0.3,-0.30488,0.756286,-0.3,-0.31579,0.725794,-0.3,-0.323659,0.69438,-0.3,-0.328411,0.662346,-0.3,-0.33,0.63,-0.3,-0.328411,0.597654,-0.3,-0.323659,0.56562,-0.3,-0.31579,0.534206,-0.3,-0.30488,0.503714,-0.3,-0.291034,0.474439,-0.3,-0.274385,0.446662,-0.3,-0.255093,0.42065,-0.3,-0.233345,0.396655,-0.3,-0.20935,0.374907,-0.3,-0.183338,0.355615,-0.3,-0.155561,0.338966,-0.3,-0.126286,0.32512,-0.3,-0.095794,0.31421,-0.3,-0.06438,0.306341,-0.3,-0.032346,0.301589,-0.3,-0.0,0.3,-0.3,0.032346,0.301589,-0.3,0.06438,0.306341,-0.3,0.095794,0.31421,-0.3,0.126286,0.32512,-0.3,0.155561,0.338966,-0.3,0.183338,0.355615,-0.3,0.20935,0.374907,-0.3,0.233345,0.396655,-0.3,0.255093,0.42065,-0.3,0.274385,0.446662,-0.3,0.291034,0.474439,-0.3,0.30488,0.503714,-0.3,0.31579,0.534206,-0.3,0.323659,0.56562,-0.3,0.328411,0.597654,-0.3,0.41,0.63,-0.27,0.408026,0.670187,-0.27,0.402122,0.709987,-0.27,0.392346,0.749017,-0.27,0.378791,0.7869,-0.27,0.361588,0.823273,-0.27,0.340903,0.857784,-0.27,0.316934,0.890101,-0.27,0.289914,0.919914,-0.27,0.260101,0.946934,-0.27,0.227784,0.970903,-0.27,0.193273,0.991588,-0.27,0.1569,1.008791,-0.27,0.119017,1.022346,-0.27,0.079987,1.032122,-0.27,0.040187,1.038026,-0.27,0.0,1.04,-0.27,-0.040187,1.038026,-0.27,-0.079987,1.032122,-0.27,-0.119017,1.022346,-0.27,-0.1569,1.008791,-0.27,-0.193273,0.991588,-0.27,-0.227784,0.970903,-0.27,-0.260101,0.946934,-0.27,-0.289914,0.919914,-0.27,-0.316934,0.890101,-0.27,-0.340903,0.857784,-0.27,-0.361588,0.823273,-0.27,-0.378791,0.7869,-0.27,-0.392346,0.749017,-0.27,-0.402122,0.709987,-0.27,-0.408026,0.670187,-0.27,-0.41,0.63,-0.27,-0.408026,0.589813,-0.27,-0.402122,0.550013,-0.27,-0.392346,0.510983,-0.27,-0.378791,0.4731,-0.27,-0.361588,0.436727,-0.27,-0.340903,0.402216,-0.27,-0.316934,0.369899,-0.27,-0.289914,0.340086,-0.27,-0.260101,0.313066,-0.27,-0.227784,0.289097,-0.27,-0.193273,0.268412,-0.27,-0.1569,0.251209,-0.27,-0.119017,0.237654,-0.27,-0.079987,0.227878,-0.27,-0.040187,0.221974,-0.27,-0.0,0.22,-0.27,0.040187,0.221974,-0.27,0.079987,0.227878,-0.27,0.119017,0.237654,-0.27,0.1569,0.251209,-0.27,0.193273,0.268412,-0.27,0.227784,0.289097,-0.27,0.260101,0.313066,-0.27,0.289914,0.340086,-0.27,0.316934,0.369899,-0.27,0.340903,0.402216,-0.27,0.361588,0.436727,-0.27,0.378791,0.4731,-0.27,0.392346,0.510983,-0.27,0.402122,0.550013,-0.27,0.408026,0.589813,-0.27,0.46,0.63,-0.22,0.457785,0.675088,-0.22,0.451161,0.719742,-0.22,0.440193,0.763531,-0.22,0.424985,0.806034,-0.22,0.405684,0.846842,-0.22,0.382476,0.885562,-0.22,0.355585,0.921821,-0.22,0.325269,0.955269,-0.22,0.291821,0.985585,-0.22,0.255562,1.012476,-0.22,0.216842,1.035684,-0.22,0.176034,1.054985,-0.22,0.133531,1.070193,-0.22,0.089742,1.081161,-0.22,0.045088,1.087785,-0.22,0.0,1.09,-0.22,-0.045088,1.087785,-0.22,-0.089742,1.081161,-0.22,-0.133531,1.070193,-0.22,-0.176034,1.054985,-0.22,-0.216842,1.035684,-0.22,-0.255562,1.012476,-0.22,-0.291821,0.985585,-0.22,-0.325269,0.955269,-0.22,-0.355585,0.921821,-0.22,-0.382476,0.885562,-0.22,-0.405684,0.846842,-0.22,-0.424985,0.806034,-0.22,-0.440193,0.763531,-0.22,-0.451161,0.719742,-0.22,-0.457785,0.675088,-0.22,-0.46,0.63,-0.22,-0.457785,0.584912,-0.22,-0.451161,0.540258,-0.22,-0.440193,0.496469,-0.22,-0.424985,0.453966,-0.22,-0.405684,0.413158,-0.22,-0.382476,0.374438,-0.22,-0.355585,0.338179,-0.22,-0.325269,0.304731,-0.22,-0.291821,0.274415,-0.22,-0.255562,0.247524,-0.22,-0.216842,0.224316,-0.22,-0.176034,0.205015,-0.22,-0.133531,0.189807,-0.22,-0.089742,0.178839,-0.22,-0.045088,0.172215,-0.22,-0.0,0.17,-0.22,0.045088,0.172215,-0.22,0.089742,0.178839,-0.22,0.133531,0.189807,-0.22,0.176034,0.205015,-0.22,0.216842,0.224316,-0.22,0.255562,0.247524,-0.22,0.291821,0.274415,-0.22,0.325269,0.304731,-0.22,0.355585,0.338179,-0.22,0.382476,0.374438,-0.22,0.405684,0.413158,-0.22,0.424985,0.453966,-0.22,0.440193,0.496469,-0.22,0.451161,0.540258,-0.22,0.457785,0.584912,-0.22,0.48,0.63,-0.15,0.477689,0.677048,-0.15,0.470777,0.723643,-0.15,0.459331,0.769337,-0.15,0.443462,0.813688,-0.15,0.423322,0.85627,-0.15,0.399105,0.896674,-0.15,0.371045,0.934509,-0.15,0.339411,0.969411,-0.15,0.304509,1.001045,-0.15,0.266674,1.029105,-0.15,0.22627,1.053322,-0.15,0.183688,1.073462,-0.15,0.139337,1.089331,-0.15,0.093643,1.100777,-0.15,0.047048,1.107689,-0.15,0.0,1.11,-0.15,-0.047048,1.107689,-0.15,-0.093643,1.100777,-0.15,-0.139337,1.089331,-0.15,-0.183688,1.073462,-0.15,-0.22627,1.053322,-0.15,-0.266674,1.029105,-0.15,-0.304509,1.001045,-0.15,-0.339411,0.969411,-0.15,-0.371045,0.934509,-0.15,-0.399105,0.896674,-0.15,-0.423322,0.85627,-0.15,-0.443462,0.813688,-0.15,-0.459331,0.769337,-0.15,-0.470777,0.723643,-0.15,-0.477689,0.677048,-0.15,-0.48,0.63,-0.15,-0.477689,0.582952,-0.15,-0.470777,0.536357,-0.15,-0.459331,0.490663,-0.15,-0.443462,0.446312,-0.15,-0.423322,0.40373,-0.15,-0.399105,0.363326,-0.15,-0.371045,0.325491,-0.15,-0.339411,0.290589,-0.15,-0.304509,0.258955,-0.15,-0.266674,0.230895,-0.15,-0.22627,0.206678,-0.15,-0.183688,0.186538,-0.15,-0.139337,0.170669,-0.15,-0.093643,0.159223,-0.15,-0.047048,0.152311,-0.15,-0.0,0.15,-0.15,0.047048,0.152311,-0.15,0.093643,0.159223,-0.15,0.139337,0.170669,-0.15,0.183688,0.186538,-0.15,0.22627,0.206678,-0.15,0.266674,0.230895,-0.15,0.304509,0.258955,-0.15,0.339411,0.290589,-0.15,0.371045,0.325491,-0.15,0.399105,0.363326,-0.15,0.423322,0.40373,-0.15,0.443462,0.446312,-0.15,0.459331,0.490663,-0.15,0.470777,0.536357,-0.15,0.477689,0.582952,-0.15,0.48,0.63,0.3,0.477689,0.677048,0.3,0.470777,0.723643,0.3,0.459331,0.769337,0.3,0.443462,0.813688,0.3,0.423322,0.85627,0.3,0.399105,0.896674,0.3,0.371045,0.934509,0.3,0.339411,0.969411,0.3,0.304509,1.001045,0.3,0.266674,1.029105,0.3,0.22627,1.053322,0.3,0.183688,1.073462,0.3,0.139337,1.089331,0.3,0.093643,1.100777,0.3,0.047048,1.107689,0.3,0.0,1.11,0.3,-0.047048,1.107689,0.3,-0.093643,1.100777,0.3,-0.139337,1.089331,0.3,-0.183688,1.073462,0.3,-0.22627,1.053322,0.3,-0.266674,1.029105,0.3,-0.304509,1.001045,0.3,-0.339411,0.969411,0.3,-0.371045,0.934509,0.3,-0.399105,0.896674,0.3,-0.423322,0.85627,0.3,-0.443462,0.813688,0.3,-0.459331,0.769337,0.3,-0.470777,0.723643,0.3,-0.477689,0.677048,0.3,-0.48,0.63,0.3,-0.477689,0.582952,0.3,-0.470777,0.536357,0.3,-0.459331,0.490663,0.3,-0.443462,0.446312,0.3,-0.423322,0.40373,0.3,-0.399105,0.363326,0.3,-0.371045,0.325491,0.3,-0.339411,0.290589,0.3,-0.304509,0.258955,0.3,-0.266674,0.230895,0.3,-0.22627,0.206678,0.3,-0.183688,0.186538,0.3,-0.139337,0.170669,0.3,-0.093643,0.159223,0.3,-0.047048,0.152311,0.3,-0.0,0.15,0.3,0.047048,0.152311,0.3,0.093643,0.159223,0.3,0.139337,0.170669,0.3,0.183688,0.186538,0.3,0.22627,0.206678,0.3,0.266674,0.230895,0.3,0.304509,0.258955,0.3,0.339411,0.290589,0.3,0.371045,0.325491,0.3,0.399105,0.363326,0.3,0.423322,0.40373,0.3,0.443462,0.446312,0.3,0.459331,0.490663,0.3,0.470777,0.536357,0.3,0.477689,0.582952,0.3,0.465,0.63,0.37,0.462761,0.675578,0.37,0.456065,0.720717,0.37,0.444977,0.764982,0.37,0.429604,0.807948,0.37,0.410093,0.849199,0.37,0.386633,0.88834,0.37,0.35945,0.924993,0.37,0.328805,0.958805,0.37,0.294993,0.98945,0.37,0.25834,1.016633,0.37,0.219199,1.040093,0.37,0.177948,1.059604,0.37,0.134982,1.074977,0.37,0.090717,1.086065,0.37,0.045578,1.092761,0.37,0.0,1.095,0.37,-0.045578,1.092761,0.37,-0.090717,1.086065,0.37,-0.134982,1.074977,0.37,-0.177948,1.059604,0.37,-0.219199,1.040093,0.37,-0.25834,1.016633,0.37,-0.294993,0.98945,0.37,-0.328805,0.958805,0.37,-0.35945,0.924993,0.37,-0.386633,0.88834,0.37,-0.410093,0.849199,0.37,-0.429604,0.807948,0.37,-0.444977,0.764982,0.37,-0.456065,0.720717,0.37,-0.462761,0.675578,0.37,-0.465,0.63,0.37,-0.462761,0.584422,0.37,-0.456065,0.539283,0.37,-0.444977,0.495018,0.37,-0.429604,0.452052,0.37,-0.410093,0.410801,0.37,-0.386633,0.37166,0.37,-0.35945,0.335007,0.37,-0.328805,0.301195,0.37,-0.294993,0.27055,0.37,-0.25834,0.243367,0.37,-0.219199,0.219907,0.37,-0.177948,0.200396,0.37,-0.134982,0.185023,0.37,-0.090717,0.173935,0.37,-0.045578,0.167239,0.37,-0.0,0.165,0.37,0.045578,0.167239,0.37,0.090717,0.173935,0.37,0.134982,0.185023,0.37,0.177948,0.200396,0.37,0.219199,0.219907,0.37,0.25834,0.243367,0.37,0.294993,0.27055,0.37,0.328805,0.301195,0.37,0.35945,0.335007,0.37,0.386633,0.37166,0.37,0.410093,0.410801,0.37,0.429604,0.452052,0.37,0.444977,0.495018,0.37,0.456065,0.539283,0.37,0.462761,0.584422,0.37,0.43,0.63,0.43,0.427929,0.672147,0.43,0.421738,0.713889,0.43,0.411484,0.754822,0.43,0.397268,0.794554,0.43,0.379226,0.832701,0.43,0.357532,0.868895,0.43,0.332394,0.902789,0.43,0.304056,0.934056,0.43,0.272789,0.962394,0.43,0.238895,0.987532,0.43,0.202701,1.009226,0.43,0.164554,1.027268,0.43,0.124822,1.041484,0.43,0.083889,1.051738,0.43,0.042147,1.057929,0.43,0.0,1.06,0.43,-0.042147,1.057929,0.43,-0.083889,1.051738,0.43,-0.124822,1.041484,0.43,-0.164554,1.027268,0.43,-0.202701,1.009226,0.43,-0.238895,0.987532,0.43,-0.272789,0.962394,0.43,-0.304056,0.934056,0.43,-0.332394,0.902789,0.43,-0.357532,0.868895,0.43,-0.379226,0.832701,0.43,-0.397268,0.794554,0.43,-0.411484,0.754822,0.43,-0.421738,0.713889,0.43,-0.427929,0.672147,0.43,-0.43,0.63,0.43,-0.427929,0.587853,0.43,-0.421738,0.546111,0.43,-0.411484,0.505178,0.43,-0.397268,0.465446,0.43,-0.379226,0.427299,0.43,-0.357532,0.391105,0.43,-0.332394,0.357211,0.43,-0.304056,0.325944,0.43,-0.272789,0.297606,0.43,-0.238895,0.272468,0.43,-0.202701,0.250774,0.43,-0.164554,0.232732,0.43,-0.124822,0.218516,0.43,-0.083889,0.208262,0.43,-0.042147,0.202071,0.43,-0.0,0.2,0.43,0.042147,0.202071,0.43,0.083889,0.208262,0.43,0.124822,0.218516,0.43,0.164554,0.232732,0.43,0.202701,0.250774,0.43,0.238895,0.272468,0.43,0.272789,0.297606,0.43,0.304056,0.325944,0.43,0.332394,0.357211,0.43,0.357532,0.391105,0.43,0.379226,0.427299,0.43,0.397268,0.465446,0.43,0.411484,0.505178,0.43,0.421738,0.546111,0.43,0.427929,0.587853,0.43,0.35,0.63,0.45,0.348315,0.664306,0.45,0.343275,0.698282,0.45,0.334929,0.7316,0.45,0.323358,0.763939,0.45,0.308672,0.794989,0.45,0.291014,0.82445,0.45,0.270554,0.852038,0.45,0.247487,0.877487,0.45,0.222038,0.900554,0.45,0.19445,0.921014,0.45,0.164989,0.938672,0.45,0.133939,0.953358,0.45,0.1016,0.964929,0.45,0.068282,0.973275,0.45,0.034306,0.978315,0.45,0.0,0.98,0.45,-0.034306,0.978315,0.45,-0.068282,0.973275,0.45,-0.1016,0.964929,0.45,-0.133939,0.953358,0.45,-0.164989,0.938672,0.45,-0.19445,0.921014,0.45,-0.222038,0.900554,0.45,-0.247487,0.877487,0.45,-0.270554,0.852038,0.45,-0.291014,0.82445,0.45,-0.308672,0.794989,0.45,-0.323358,0.763939,0.45,-0.334929,0.7316,0.45,-0.343275,0.698282,0.45,-0.348315,0.664306,0.45,-0.35,0.63,0.45,-0.348315,0.595694,0.45,-0.343275,0.561718,0.45,-0.334929,0.5284,0.45,-0.323358,0.496061,0.45,-0.308672,0.465011,0.45,-0.291014,0.43555,0.45,-0.270554,0.407962,0.45,-0.247487,0.382513,0.45,-0.222038,0.359446,0.45,-0.19445,0.338986,0.45,-0.164989,0.321328,0.45,-0.133939,0.306642,0.45,-0.1016,0.295071,0.45,-0.068282,0.286725,0.45,-0.034306,0.281685,0.45,-0.0,0.28,0.45,0.034306,0.281685,0.45,0.068282,0.286725,0.45,0.1016,0.295071,0.45,0.133939,0.306642,0.45,0.164989,0.321328,0.45,0.19445,0.338986,0.45,0.222038,0.359446,0.45,0.247487,0.382513,0.45,0.270554,0.407962,0.45,0.291014,0.43555,0.45,0.308672,0.465011,0.45,0.323358,0.496061,0.45,0.334929,0.5284,0.45,0.343275,0.561718,0.45,0.348315,0.595694,0.45,0.167,-0.73,0.17,0.161,-0.719608,0.17,0.149,-0.719608,0.17,0.143,-0.73,0.17,0.149,-0.740392,0.17,0.161,-0.740392,0.17,0.163791,-0.73,0.13742,0.157906,-0.719608,0.13859,0.146137,-0.719608,0.140932,0.140252,-0.73,0.142102,0.146137,-0.740392,0.140932,0.157906,-0.740392,0.13859,0.154288,-0.73,0.106092,0.148745,-0.719608,0.108388,0.137658,-0.719608,0.11298,0.132115,-0.73,0.115276,0.137658,-0.740392,0.11298,0.148745,-0.740392,0.108388,0.138855,-0.73,0.07722,0.133867,-0.719608,0.080553,0.123889,-0.719608,0.08722,0.1189,-0.73,0.090553,0.123889,-0.740392,0.08722,0.133867,-0.740392,0.080553,0.118087,-0.73,0.051913,0.113844,-0.719608,0.056156,0.105359,-0.719608,0.064641,0.101116,-0.73,0.068884,0.105359,-0.740392,0.064641,0.113844,-0.740392,0.056156,0.09278,-0.73,0.031145,0.089447,-0.719608,0.036133,0.08278,-0.719608,0.046111,0.079447,-0.73,0.0511,0.08278,-0.740392,0.046111,0.089447,-0.740392,0.036133,0.063908,-0.73,0.015712,0.061612,-0.719608,0.021255,0.05702,-0.719608,0.032342,0.054724,-0.73,0.037885,0.05702,-0.740392,0.032342,0.061612,-0.740392,0.021255,0.03258,-0.73,0.006209,0.03141,-0.719608,0.012094,0.029068,-0.719608,0.023863,0.027898,-0.73,0.029748,0.029068,-0.740392,0.023863,0.03141,-0.740392,0.012094,0.0,-0.73,0.003,0.0,-0.719608,0.009,0.0,-0.719608,0.021,0.0,-0.73,0.027,0.0,-0.740392,0.021,0.0,-0.740392,0.009,-0.03258,-0.73,0.006209,-0.03141,-0.719608,0.012094,-0.029068,-0.719608,0.023863,-0.027898,-0.73,0.029748,-0.029068,-0.740392,0.023863,-0.03141,-0.740392,0.012094,-0.063908,-0.73,0.015712,-0.061612,-0.719608,0.021255,-0.05702,-0.719608,0.032342,-0.054724,-0.73,0.037885,-0.05702,-0.740392,0.032342,-0.061612,-0.740392,0.021255,-0.09278,-0.73,0.031145,-0.089447,-0.719608,0.036133,-0.08278,-0.719608,0.046111,-0.079447,-0.73,0.0511,-0.08278,-0.740392,0.046111,-0.089447,-0.740392,0.036133,-0.118087,-0.73,0.051913,-0.113844,-0.719608,0.056156,-0.105359,-0.719608,0.064641,-0.101116,-0.73,0.068884,-0.105359,-0.740392,0.064641,-0.113844,-0.740392,0.056156,-0.138855,-0.73,0.07722,-0.133867,-0.719608,0.080553,-0.123889,-0.719608,0.08722,-0.1189,-0.73,0.090553,-0.123889,-0.740392,0.08722,-0.133867,-0.740392,0.080553,-0.154288,-0.73,0.106092,-0.148745,-0.719608,0.108388,-0.137658,-0.719608,0.11298,-0.132115,-0.73,0.115276,-0.137658,-0.740392,0.11298,-0.148745,-0.740392,0.108388,-0.163791,-0.73,0.13742,-0.157906,-0.719608,0.13859,-0.146137,-0.719608,0.140932,-0.140252,-0.73,0.142102,-0.146137,-0.740392,0.140932,-0.157906,-0.740392,0.13859,-0.167,-0.73,0.17,-0.161,-0.719608,0.17,-0.149,-0.719608,0.17,-0.143,-0.73,0.17,-0.149,-0.740392,0.17,-0.161,-0.740392,0.17,-0.163791,-0.73,0.20258,-0.157906,-0.719608,0.20141,-0.146137,-0.719608,0.199068,-0.140252,-0.73,0.197898,-0.146137,-0.740392,0.199068,-0.157906,-0.740392,0.20141,-0.154288,-0.73,0.233908,-0.148745,-0.719608,0.231612,-0.137658,-0.719608,0.22702,-0.132115,-0.73,0.224724,-0.137658,-0.740392,0.22702,-0.148745,-0.740392,0.231612,-0.138855,-0.73,0.26278,-0.133867,-0.719608,0.259447,-0.123889,-0.719608,0.25278,-0.1189,-0.73,0.249447,-0.123889,-0.740392,0.25278,-0.133867,-0.740392,0.259447,-0.118087,-0.73,0.288087,-0.113844,-0.719608,0.283844,-0.105359,-0.719608,0.275359,-0.101116,-0.73,0.271116,-0.105359,-0.740392,0.275359,-0.113844,-0.740392,0.283844,-0.09278,-0.73,0.308855,-0.089447,-0.719608,0.303867,-0.08278,-0.719608,0.293889,-0.079447,-0.73,0.2889,-0.08278,-0.740392,0.293889,-0.089447,-0.740392,0.303867,-0.063908,-0.73,0.324288,-0.061612,-0.719608,0.318745,-0.05702,-0.719608,0.307658,-0.054724,-0.73,0.302115,-0.05702,-0.740392,0.307658,-0.061612,-0.740392,0.318745,-0.03258,-0.73,0.333791,-0.03141,-0.719608,0.327906,-0.029068,-0.719608,0.316137,-0.027898,-0.73,0.310252,-0.029068,-0.740392,0.316137,-0.03141,-0.740392,0.327906,-0.0,-0.73,0.337,-0.0,-0.719608,0.331,-0.0,-0.719608,0.319,-0.0,-0.73,0.313,-0.0,-0.740392,0.319,-0.0,-0.740392,0.331,0.03258,-0.73,0.333791,0.03141,-0.719608,0.327906,0.029068,-0.719608,0.316137,0.027898,-0.73,0.310252,0.029068,-0.740392,0.316137,0.03141,-0.740392,0.327906,0.063908,-0.73,0.324288,0.061612,-0.719608,0.318745,0.05702,-0.719608,0.307658,0.054724,-0.73,0.302115,0.05702,-0.740392,0.307658,0.061612,-0.740392,0.318745,0.09278,-0.73,0.308855,0.089447,-0.719608,0.303867,0.08278,-0.719608,0.293889,0.079447,-0.73,0.2889,0.08278,-0.740392,0.293889,0.089447,-0.740392,0.303867,0.118087,-0.73,0.288087,0.113844,-0.719608,0.283844,0.105359,-0.719608,0.275359,0.101116,-0.73,0.271116,0.105359,-0.740392,0.275359,0.113844,-0.740392,0.283844,0.138855,-0.73,0.26278,0.133867,-0.719608,0.259447,0.123889,-0.719608,0.25278,0.1189,-0.73,0.249447,0.123889,-0.740392,0.25278,0.133867,-0.740392,0.259447,0.154288,-0.73,0.233908,0.148745,-0.719608,0.231612,0.137658,-0.719608,0.22702,0.132115,-0.73,0.224724,0.137658,-0.740392,0.22702,0.148745,-0.740392,0.231612,0.163791,-0.73,0.20258,0.157906,-0.719608,0.20141,0.146137,-0.719608,0.199068,0.140252,-0.73,0.197898,0.146137,-0.740392,0.199068,0.157906,-0.740392,0.20141,0.167,-0.61,0.17,0.161,-0.599608,0.17,0.149,-0.599608,0.17,0.143,-0.61,0.17,0.149,-0.620392,0.17,0.161,-0.620392,0.17,0.163791,-0.61,0.13742,0.157906,-0.599608,0.13859,0.146137,-0.599608,0.140932,0.140252,-0.61,0.142102,0.146137,-0.620392,0.140932,0.157906,-0.620392,0.13859,0.154288,-0.61,0.106092,0.148745,-0.599608,0.108388,0.137658,-0.599608,0.11298,0.132115,-0.61,0.115276,0.137658,-0.620392,0.11298,0.148745,-0.620392,0.108388,0.138855,-0.61,0.07722,0.133867,-0.599608,0.080553,0.123889,-0.599608,0.08722,0.1189,-0.61,0.090553,0.123889,-0.620392,0.08722,0.133867,-0.620392,0.080553,0.118087,-0.61,0.051913,0.113844,-0.599608,0.056156,0.105359,-0.599608,0.064641,0.101116,-0.61,0.068884,0.105359,-0.620392,0.064641,0.113844,-0.620392,0.056156,0.09278,-0.61,0.031145,0.089447,-0.599608,0.036133,0.08278,-0.599608,0.046111,0.079447,-0.61,0.0511,0.08278,-0.620392,0.046111,0.089447,-0.620392,0.036133,0.063908,-0.61,0.015712,0.061612,-0.599608,0.021255,0.05702,-0.599608,0.032342,0.054724,-0.61,0.037885,0.05702,-0.620392,0.032342,0.061612,-0.620392,0.021255,0.03258,-0.61,0.006209,0.03141,-0.599608,0.012094,0.029068,-0.599608,0.023863,0.027898,-0.61,0.029748,0.029068,-0.620392,0.023863,0.03141,-0.620392,0.012094,0.0,-0.61,0.003,0.0,-0.599608,0.009,0.0,-0.599608,0.021,0.0,-0.61,0.027,0.0,-0.620392,0.021,0.0,-0.620392,0.009,-0.03258,-0.61,0.006209,-0.03141,-0.599608,0.012094,-0.029068,-0.599608,0.023863,-0.027898,-0.61,0.029748,-0.029068,-0.620392,0.023863,-0.03141,-0.620392,0.012094,-0.063908,-0.61,0.015712,-0.061612,-0.599608,0.021255,-0.05702,-0.599608,0.032342,-0.054724,-0.61,0.037885,-0.05702,-0.620392,0.032342,-0.061612,-0.620392,0.021255,-0.09278,-0.61,0.031145,-0.089447,-0.599608,0.036133,-0.08278,-0.599608,0.046111,-0.079447,-0.61,0.0511,-0.08278,-0.620392,0.046111,-0.089447,-0.620392,0.036133,-0.118087,-0.61,0.051913,-0.113844,-0.599608,0.056156,-0.105359,-0.599608,0.064641,-0.101116,-0.61,0.068884,-0.105359,-0.620392,0.064641,-0.113844,-0.620392,0.056156,-0.138855,-0.61,0.07722,-0.133867,-0.599608,0.080553,-0.123889,-0.599608,0.08722,-0.1189,-0.61,0.090553,-0.123889,-0.620392,0.08722,-0.133867,-0.620392,0.080553,-0.154288,-0.61,0.106092,-0.148745,-0.599608,0.108388,-0.137658,-0.599608,0.11298,-0.132115,-0.61,0.115276,-0.137658,-0.620392,0.11298,-0.148745,-0.620392,0.108388,-0.163791,-0.61,0.13742,-0.157906,-0.599608,0.13859,-0.146137,-0.599608,0.140932,-0.140252,-0.61,0.142102,-0.146137,-0.620392,0.140932,-0.157906,-0.620392,0.13859,-0.167,-0.61,0.17,-0.161,-0.599608,0.17,-0.149,-0.599608,0.17,-0.143,-0.61,0.17,-0.149,-0.620392,0.17,-0.161,-0.620392,0.17,-0.163791,-0.61,0.20258,-0.157906,-0.599608,0.20141,-0.146137,-0.599608,0.199068,-0.140252,-0.61,0.197898,-0.146137,-0.620392,0.199068,-0.157906,-0.620392,0.20141,-0.154288,-0.61,0.233908,-0.148745,-0.599608,0.231612,-0.137658,-0.599608,0.22702,-0.132115,-0.61,0.224724,-0.137658,-0.620392,0.22702,-0.148745,-0.620392,0.231612,-0.138855,-0.61,0.26278,-0.133867,-0.599608,0.259447,-0.123889,-0.599608,0.25278,-0.1189,-0.61,0.249447,-0.123889,-0.620392,0.25278,-0.133867,-0.620392,0.259447,-0.118087,-0.61,0.288087,-0.113844,-0.599608,0.283844,-0.105359,-0.599608,0.275359,-0.101116,-0.61,0.271116,-0.105359,-0.620392,0.275359,-0.113844,-0.620392,0.283844,-0.09278,-0.61,0.308855,-0.089447,-0.599608,0.303867,-0.08278,-0.599608,0.293889,-0.079447,-0.61,0.2889,-0.08278,-0.620392,0.293889,-0.089447,-0.620392,0.303867,-0.063908,-0.61,0.324288,-0.061612,-0.599608,0.318745,-0.05702,-0.599608,0.307658,-0.054724,-0.61,0.302115,-0.05702,-0.620392,0.307658,-0.061612,-0.620392,0.318745,-0.03258,-0.61,0.333791,-0.03141,-0.599608,0.327906,-0.029068,-0.599608,0.316137,-0.027898,-0.61,0.310252,-0.029068,-0.620392,0.316137,-0.03141,-0.620392,0.327906,-0.0,-0.61,0.337,-0.0,-0.599608,0.331,-0.0,-0.599608,0.319,-0.0,-0.61,0.313,-0.0,-0.620392,0.319,-0.0,-0.620392,0.331,0.03258,-0.61,0.333791,0.03141,-0.599608,0.327906,0.029068,-0.599608,0.316137,0.027898,-0.61,0.310252,0.029068,-0.620392,0.316137,0.03141,-0.620392,0.327906,0.063908,-0.61,0.324288,0.061612,-0.599608,0.318745,0.05702,-0.599608,0.307658,0.054724,-0.61,0.302115,0.05702,-0.620392,0.307658,0.061612,-0.620392,0.318745,0.09278,-0.61,0.308855,0.089447,-0.599608,0.303867,0.08278,-0.599608,0.293889,0.079447,-0.61,0.2889,0.08278,-0.620392,0.293889,0.089447,-0.620392,0.303867,0.118087,-0.61,0.288087,0.113844,-0.599608,0.283844,0.105359,-0.599608,0.275359,0.101116,-0.61,0.271116,0.105359,-0.620392,0.275359,0.113844,-0.620392,0.283844,0.138855,-0.61,0.26278,0.133867,-0.599608,0.259447,0.123889,-0.599608,0.25278,0.1189,-0.61,0.249447,0.123889,-0.620392,0.25278,0.133867,-0.620392,0.259447,0.154288,-0.61,0.233908,0.148745,-0.599608,0.231612,0.137658,-0.599608,0.22702,0.132115,-0.61,0.224724,0.137658,-0.620392,0.22702,0.148745,-0.620392,0.231612,0.163791,-0.61,0.20258,0.157906,-0.599608,0.20141,0.146137,-0.599608,0.199068,0.140252,-0.61,0.197898,0.146137,-0.620392,0.199068,0.157906,-0.620392,0.20141,0.167,-0.49,0.17,0.161,-0.479608,0.17,0.149,-0.479608,0.17,0.143,-0.49,0.17,0.149,-0.500392,0.17,0.161,-0.500392,0.17,0.163791,-0.49,0.13742,0.157906,-0.479608,0.13859,0.146137,-0.479608,0.140932,0.140252,-0.49,0.142102,0.146137,-0.500392,0.140932,0.157906,-0.500392,0.13859,0.154288,-0.49,0.106092,0.148745,-0.479608,0.108388,0.137658,-0.479608,0.11298,0.132115,-0.49,0.115276,0.137658,-0.500392,0.11298,0.148745,-0.500392,0.108388,0.138855,-0.49,0.07722,0.133867,-0.479608,0.080553,0.123889,-0.479608,0.08722,0.1189,-0.49,0.090553,0.123889,-0.500392,0.08722,0.133867,-0.500392,0.080553,0.118087,-0.49,0.051913,0.113844,-0.479608,0.056156,0.105359,-0.479608,0.064641,0.101116,-0.49,0.068884,0.105359,-0.500392,0.064641,0.113844,-0.500392,0.056156,0.09278,-0.49,0.031145,0.089447,-0.479608,0.036133,0.08278,-0.479608,0.046111,0.079447,-0.49,0.0511,0.08278,-0.500392,0.046111,0.089447,-0.500392,0.036133,0.063908,-0.49,0.015712,0.061612,-0.479608,0.021255,0.05702,-0.479608,0.032342,0.054724,-0.49,0.037885,0.05702,-0.500392,0.032342,0.061612,-0.500392,0.021255,0.03258,-0.49,0.006209,0.03141,-0.479608,0.012094,0.029068,-0.479608,0.023863,0.027898,-0.49,0.029748,0.029068,-0.500392,0.023863,0.03141,-0.500392,0.012094,0.0,-0.49,0.003,0.0,-0.479608,0.009,0.0,-0.479608,0.021,0.0,-0.49,0.027,0.0,-0.500392,0.021,0.0,-0.500392,0.009,-0.03258,-0.49,0.006209,-0.03141,-0.479608,0.012094,-0.029068,-0.479608,0.023863,-0.027898,-0.49,0.029748,-0.029068,-0.500392,0.023863,-0.03141,-0.500392,0.012094,-0.063908,-0.49,0.015712,-0.061612,-0.479608,0.021255,-0.05702,-0.479608,0.032342,-0.054724,-0.49,0.037885,-0.05702,-0.500392,0.032342,-0.061612,-0.500392,0.021255,-0.09278,-0.49,0.031145,-0.089447,-0.479608,0.036133,-0.08278,-0.479608,0.046111,-0.079447,-0.49,0.0511,-0.08278,-0.500392,0.046111,-0.089447,-0.500392,0.036133,-0.118087,-0.49,0.051913,-0.113844,-0.479608,0.056156,-0.105359,-0.479608,0.064641,-0.101116,-0.49,0.068884,-0.105359,-0.500392,0.064641,-0.113844,-0.500392,0.056156,-0.138855,-0.49,0.07722,-0.133867,-0.479608,0.080553,-0.123889,-0.479608,0.08722,-0.1189,-0.49,0.090553,-0.123889,-0.500392,0.08722,-0.133867,-0.500392,0.080553,-0.154288,-0.49,0.106092,-0.148745,-0.479608,0.108388,-0.137658,-0.479608,0.11298,-0.132115,-0.49,0.115276,-0.137658,-0.500392,0.11298,-0.148745,-0.500392,0.108388,-0.163791,-0.49,0.13742,-0.157906,-0.479608,0.13859,-0.146137,-0.479608,0.140932,-0.140252,-0.49,0.142102,-0.146137,-0.500392,0.140932,-0.157906,-0.500392,0.13859,-0.167,-0.49,0.17,-0.161,-0.479608,0.17,-0.149,-0.479608,0.17,-0.143,-0.49,0.17,-0.149,-0.500392,0.17,-0.161,-0.500392,0.17,-0.163791,-0.49,0.20258,-0.157906,-0.479608,0.20141,-0.146137,-0.479608,0.199068,-0.140252,-0.49,0.197898,-0.146137,-0.500392,0.199068,-0.157906,-0.500392,0.20141,-0.154288,-0.49,0.233908,-0.148745,-0.479608,0.231612,-0.137658,-0.479608,0.22702,-0.132115,-0.49,0.224724,-0.137658,-0.500392,0.22702,-0.148745,-0.500392,0.231612,-0.138855,-0.49,0.26278,-0.133867,-0.479608,0.259447,-0.123889,-0.479608,0.25278,-0.1189,-0.49,0.249447,-0.123889,-0.500392,0.25278,-0.133867,-0.500392,0.259447,-0.118087,-0.49,0.288087,-0.113844,-0.479608,0.283844,-0.105359,-0.479608,0.275359,-0.101116,-0.49,0.271116,-0.105359,-0.500392,0.275359,-0.113844,-0.500392,0.283844,-0.09278,-0.49,0.308855,-0.089447,-0.479608,0.303867,-0.08278,-0.479608,0.293889,-0.079447,-0.49,0.2889,-0.08278,-0.500392,0.293889,-0.089447,-0.500392,0.303867,-0.063908,-0.49,0.324288,-0.061612,-0.479608,0.318745,-0.05702,-0.479608,0.307658,-0.054724,-0.49,0.302115,-0.05702,-0.500392,0.307658,-0.061612,-0.500392,0.318745,-0.03258,-0.49,0.333791,-0.03141,-0.479608,0.327906,-0.029068,-0.479608,0.316137,-0.027898,-0.49,0.310252,-0.029068,-0.500392,0.316137,-0.03141,-0.500392,0.327906,-0.0,-0.49,0.337,-0.0,-0.479608,0.331,-0.0,-0.479608,0.319,-0.0,-0.49,0.313,-0.0,-0.500392,0.319,-0.0,-0.500392,0.331,0.03258,-0.49,0.333791,0.03141,-0.479608,0.327906,0.029068,-0.479608,0.316137,0.027898,-0.49,0.310252,0.029068,-0.500392,0.316137,0.03141,-0.500392,0.327906,0.063908,-0.49,0.324288,0.061612,-0.479608,0.318745,0.05702,-0.479608,0.307658,0.054724,-0.49,0.302115,0.05702,-0.500392,0.307658,0.061612,-0.500392,0.318745,0.09278,-0.49,0.308855,0.089447,-0.479608,0.303867,0.08278,-0.479608,0.293889,0.079447,-0.49,0.2889,0.08278,-0.500392,0.293889,0.089447,-0.500392,0.303867,0.118087,-0.49,0.288087,0.113844,-0.479608,0.283844,0.105359,-0.479608,0.275359,0.101116,-0.49,0.271116,0.105359,-0.500392,0.275359,0.113844,-0.500392,0.283844,0.138855,-0.49,0.26278,0.133867,-0.479608,0.259447,0.123889,-0.479608,0.25278,0.1189,-0.49,0.249447,0.123889,-0.500392,0.25278,0.133867,-0.500392,0.259447,0.154288,-0.49,0.233908,0.148745,-0.479608,0.231612,0.137658,-0.479608,0.22702,0.132115,-0.49,0.224724,0.137658,-0.500392,0.22702,0.148745,-0.500392,0.231612,0.163791,-0.49,0.20258,0.157906,-0.479608,0.20141,0.146137,-0.479608,0.199068,0.140252,-0.49,0.197898,0.146137,-0.500392,0.199068,0.157906,-0.500392,0.20141,0.167,-0.37,0.17,0.161,-0.359608,0.17,0.149,-0.359608,0.17,0.143,-0.37,0.17,0.149,-0.380392,0.17,0.161,-0.380392,0.17,0.163791,-0.37,0.13742,0.157906,-0.359608,0.13859,0.146137,-0.359608,0.140932,0.140252,-0.37,0.142102,0.146137,-0.380392,0.140932,0.157906,-0.380392,0.13859,0.154288,-0.37,0.106092,0.148745,-0.359608,0.108388,0.137658,-0.359608,0.11298,0.132115,-0.37,0.115276,0.137658,-0.380392,0.11298,0.148745,-0.380392,0.108388,0.138855,-0.37,0.07722,0.133867,-0.359608,0.080553,0.123889,-0.359608,0.08722,0.1189,-0.37,0.090553,0.123889,-0.380392,0.08722,0.133867,-0.380392,0.080553,0.118087,-0.37,0.051913,0.113844,-0.359608,0.056156,0.105359,-0.359608,0.064641,0.101116,-0.37,0.068884,0.105359,-0.380392,0.064641,0.113844,-0.380392,0.056156,0.09278,-0.37,0.031145,0.089447,-0.359608,0.036133,0.08278,-0.359608,0.046111,0.079447,-0.37,0.0511,0.08278,-0.380392,0.046111,0.089447,-0.380392,0.036133,0.063908,-0.37,0.015712,0.061612,-0.359608,0.021255,0.05702,-0.359608,0.032342,0.054724,-0.37,0.037885,0.05702,-0.380392,0.032342,0.061612,-0.380392,0.021255,0.03258,-0.37,0.006209,0.03141,-0.359608,0.012094,0.029068,-0.359608,0.023863,0.027898,-0.37,0.029748,0.029068,-0.380392,0.023863,0.03141,-0.380392,0.012094,0.0,-0.37,0.003,0.0,-0.359608,0.009,0.0,-0.359608,0.021,0.0,-0.37,0.027,0.0,-0.380392,0.021,0.0,-0.380392,0.009,-0.03258,-0.37,0.006209,-0.03141,-0.359608,0.012094,-0.029068,-0.359608,0.023863,-0.027898,-0.37,0.029748,-0.029068,-0.380392,0.023863,-0.03141,-0.380392,0.012094,-0.063908,-0.37,0.015712,-0.061612,-0.359608,0.021255,-0.05702,-0.359608,0.032342,-0.054724,-0.37,0.037885,-0.05702,-0.380392,0.032342,-0.061612,-0.380392,0.021255,-0.09278,-0.37,0.031145,-0.089447,-0.359608,0.036133,-0.08278,-0.359608,0.046111,-0.079447,-0.37,0.0511,-0.08278,-0.380392,0.046111,-0.089447,-0.380392,0.036133,-0.118087,-0.37,0.051913,-0.113844,-0.359608,0.056156,-0.105359,-0.359608,0.064641,-0.101116,-0.37,0.068884,-0.105359,-0.380392,0.064641,-0.113844,-0.380392,0.056156,-0.138855,-0.37,0.07722,-0.133867,-0.359608,0.080553,-0.123889,-0.359608,0.08722,-0.1189,-0.37,0.090553,-0.123889,-0.380392,0.08722,-0.133867,-0.380392,0.080553,-0.154288,-0.37,0.106092,-0.148745,-0.359608,0.108388,-0.137658,-0.359608,0.11298,-0.132115,-0.37,0.115276,-0.137658,-0.380392,0.11298,-0.148745,-0.380392,0.108388,-0.163791,-0.37,0.13742,-0.157906,-0.359608,0.13859,-0.146137,-0.359608,0.140932,-0.140252,-0.37,0.142102,-0.146137,-0.380392,0.140932,-0.157906,-0.380392,0.13859,-0.167,-0.37,0.17,-0.161,-0.359608,0.17,-0.149,-0.359608,0.17,-0.143,-0.37,0.17,-0.149,-0.380392,0.17,-0.161,-0.380392,0.17,-0.163791,-0.37,0.20258,-0.157906,-0.359608,0.20141,-0.146137,-0.359608,0.199068,-0.140252,-0.37,0.197898,-0.146137,-0.380392,0.199068,-0.157906,-0.380392,0.20141,-0.154288,-0.37,0.233908,-0.148745,-0.359608,0.231612,-0.137658,-0.359608,0.22702,-0.132115,-0.37,0.224724,-0.137658,-0.380392,0.22702,-0.148745,-0.380392,0.231612,-0.138855,-0.37,0.26278,-0.133867,-0.359608,0.259447,-0.123889,-0.359608,0.25278,-0.1189,-0.37,0.249447,-0.123889,-0.380392,0.25278,-0.133867,-0.380392,0.259447,-0.118087,-0.37,0.288087,-0.113844,-0.359608,0.283844,-0.105359,-0.359608,0.275359,-0.101116,-0.37,0.271116,-0.105359,-0.380392,0.275359,-0.113844,-0.380392,0.283844,-0.09278,-0.37,0.308855,-0.089447,-0.359608,0.303867,-0.08278,-0.359608,0.293889,-0.079447,-0.37,0.2889,-0.08278,-0.380392,0.293889,-0.089447,-0.380392,0.303867,-0.063908,-0.37,0.324288,-0.061612,-0.359608,0.318745,-0.05702,-0.359608,0.307658,-0.054724,-0.37,0.302115,-0.05702,-0.380392,0.307658,-0.061612,-0.380392,0.318745,-0.03258,-0.37,0.333791,-0.03141,-0.359608,0.327906,-0.029068,-0.359608,0.316137,-0.027898,-0.37,0.310252,-0.029068,-0.380392,0.316137,-0.03141,-0.380392,0.327906,-0.0,-0.37,0.337,-0.0,-0.359608,0.331,-0.0,-0.359608,0.319,-0.0,-0.37,0.313,-0.0,-0.380392,0.319,-0.0,-0.380392,0.331,0.03258,-0.37,0.333791,0.03141,-0.359608,0.327906,0.029068,-0.359608,0.316137,0.027898,-0.37,0.310252,0.029068,-0.380392,0.316137,0.03141,-0.380392,0.327906,0.063908,-0.37,0.324288,0.061612,-0.359608,0.318745,0.05702,-0.359608,0.307658,0.054724,-0.37,0.302115,0.05702,-0.380392,0.307658,0.061612,-0.380392,0.318745,0.09278,-0.37,0.308855,0.089447,-0.359608,0.303867,0.08278,-0.359608,0.293889,0.079447,-0.37,0.2889,0.08278,-0.380392,0.293889,0.089447,-0.380392,0.303867,0.118087,-0.37,0.288087,0.113844,-0.359608,0.283844,0.105359,-0.359608,0.275359,0.101116,-0.37,0.271116,0.105359,-0.380392,0.275359,0.113844,-0.380392,0.283844,0.138855,-0.37,0.26278,0.133867,-0.359608,0.259447,0.123889,-0.359608,0.25278,0.1189,-0.37,0.249447,0.123889,-0.380392,0.25278,0.133867,-0.380392,0.259447,0.154288,-0.37,0.233908,0.148745,-0.359608,0.231612,0.137658,-0.359608,0.22702,0.132115,-0.37,0.224724,0.137658,-0.380392,0.22702,0.148745,-0.380392,0.231612,0.163791,-0.37,0.20258,0.157906,-0.359608,0.20141,0.146137,-0.359608,0.199068,0.140252,-0.37,0.197898,0.146137,-0.380392,0.199068,0.157906,-0.380392,0.20141,0.167,-0.25,0.17,0.161,-0.239608,0.17,0.149,-0.239608,0.17,0.143,-0.25,0.17,0.149,-0.260392,0.17,0.161,-0.260392,0.17,0.163791,-0.25,0.13742,0.157906,-0.239608,0.13859,0.146137,-0.239608,0.140932,0.140252,-0.25,0.142102,0.146137,-0.260392,0.140932,0.157906,-0.260392,0.13859,0.154288,-0.25,0.106092,0.148745,-0.239608,0.108388,0.137658,-0.239608,0.11298,0.132115,-0.25,0.115276,0.137658,-0.260392,0.11298,0.148745,-0.260392,0.108388,0.138855,-0.25,0.07722,0.133867,-0.239608,0.080553,0.123889,-0.239608,0.08722,0.1189,-0.25,0.090553,0.123889,-0.260392,0.08722,0.133867,-0.260392,0.080553,0.118087,-0.25,0.051913,0.113844,-0.239608,0.056156,0.105359,-0.239608,0.064641,0.101116,-0.25,0.068884,0.105359,-0.260392,0.064641,0.113844,-0.260392,0.056156,0.09278,-0.25,0.031145,0.089447,-0.239608,0.036133,0.08278,-0.239608,0.046111,0.079447,-0.25,0.0511,0.08278,-0.260392,0.046111,0.089447,-0.260392,0.036133,0.063908,-0.25,0.015712,0.061612,-0.239608,0.021255,0.05702,-0.239608,0.032342,0.054724,-0.25,0.037885,0.05702,-0.260392,0.032342,0.061612,-0.260392,0.021255,0.03258,-0.25,0.006209,0.03141,-0.239608,0.012094,0.029068,-0.239608,0.023863,0.027898,-0.25,0.029748,0.029068,-0.260392,0.023863,0.03141,-0.260392,0.012094,0.0,-0.25,0.003,0.0,-0.239608,0.009,0.0,-0.239608,0.021,0.0,-0.25,0.027,0.0,-0.260392,0.021,0.0,-0.260392,0.009,-0.03258,-0.25,0.006209,-0.03141,-0.239608,0.012094,-0.029068,-0.239608,0.023863,-0.027898,-0.25,0.029748,-0.029068,-0.260392,0.023863,-0.03141,-0.260392,0.012094,-0.063908,-0.25,0.015712,-0.061612,-0.239608,0.021255,-0.05702,-0.239608,0.032342,-0.054724,-0.25,0.037885,-0.05702,-0.260392,0.032342,-0.061612,-0.260392,0.021255,-0.09278,-0.25,0.031145,-0.089447,-0.239608,0.036133,-0.08278,-0.239608,0.046111,-0.079447,-0.25,0.0511,-0.08278,-0.260392,0.046111,-0.089447,-0.260392,0.036133,-0.118087,-0.25,0.051913,-0.113844,-0.239608,0.056156,-0.105359,-0.239608,0.064641,-0.101116,-0.25,0.068884,-0.105359,-0.260392,0.064641,-0.113844,-0.260392,0.056156,-0.138855,-0.25,0.07722,-0.133867,-0.239608,0.080553,-0.123889,-0.239608,0.08722,-0.1189,-0.25,0.090553,-0.123889,-0.260392,0.08722,-0.133867,-0.260392,0.080553,-0.154288,-0.25,0.106092,-0.148745,-0.239608,0.108388,-0.137658,-0.239608,0.11298,-0.132115,-0.25,0.115276,-0.137658,-0.260392,0.11298,-0.148745,-0.260392,0.108388,-0.163791,-0.25,0.13742,-0.157906,-0.239608,0.13859,-0.146137,-0.239608,0.140932,-0.140252,-0.25,0.142102,-0.146137,-0.260392,0.140932,-0.157906,-0.260392,0.13859,-0.167,-0.25,0.17,-0.161,-0.239608,0.17,-0.149,-0.239608,0.17,-0.143,-0.25,0.17,-0.149,-0.260392,0.17,-0.161,-0.260392,0.17,-0.163791,-0.25,0.20258,-0.157906,-0.239608,0.20141,-0.146137,-0.239608,0.199068,-0.140252,-0.25,0.197898,-0.146137,-0.260392,0.199068,-0.157906,-0.260392,0.20141,-0.154288,-0.25,0.233908,-0.148745,-0.239608,0.231612,-0.137658,-0.239608,0.22702,-0.132115,-0.25,0.224724,-0.137658,-0.260392,0.22702,-0.148745,-0.260392,0.231612,-0.138855,-0.25,0.26278,-0.133867,-0.239608,0.259447,-0.123889,-0.239608,0.25278,-0.1189,-0.25,0.249447,-0.123889,-0.260392,0.25278,-0.133867,-0.260392,0.259447,-0.118087,-0.25,0.288087,-0.113844,-0.239608,0.283844,-0.105359,-0.239608,0.275359,-0.101116,-0.25,0.271116,-0.105359,-0.260392,0.275359,-0.113844,-0.260392,0.283844,-0.09278,-0.25,0.308855,-0.089447,-0.239608,0.303867,-0.08278,-0.239608,0.293889,-0.079447,-0.25,0.2889,-0.08278,-0.260392,0.293889,-0.089447,-0.260392,0.303867,-0.063908,-0.25,0.324288,-0.061612,-0.239608,0.318745,-0.05702,-0.239608,0.307658,-0.054724,-0.25,0.302115,-0.05702,-0.260392,0.307658,-0.061612,-0.260392,0.318745,-0.03258,-0.25,0.333791,-0.03141,-0.239608,0.327906,-0.029068,-0.239608,0.316137,-0.027898,-0.25,0.310252,-0.029068,-0.260392,0.316137,-0.03141,-0.260392,0.327906,-0.0,-0.25,0.337,-0.0,-0.239608,0.331,-0.0,-0.239608,0.319,-0.0,-0.25,0.313,-0.0,-0.260392,0.319,-0.0,-0.260392,0.331,0.03258,-0.25,0.333791,0.03141,-0.239608,0.327906,0.029068,-0.239608,0.316137,0.027898,-0.25,0.310252,0.029068,-0.260392,0.316137,0.03141,-0.260392,0.327906,0.063908,-0.25,0.324288,0.061612,-0.239608,0.318745,0.05702,-0.239608,0.307658,0.054724,-0.25,0.302115,0.05702,-0.260392,0.307658,0.061612,-0.260392,0.318745,0.09278,-0.25,0.308855,0.089447,-0.239608,0.303867,0.08278,-0.239608,0.293889,0.079447,-0.25,0.2889,0.08278,-0.260392,0.293889,0.089447,-0.260392,0.303867,0.118087,-0.25,0.288087,0.113844,-0.239608,0.283844,0.105359,-0.239608,0.275359,0.101116,-0.25,0.271116,0.105359,-0.260392,0.275359,0.113844,-0.260392,0.283844,0.138855,-0.25,0.26278,0.133867,-0.239608,0.259447,0.123889,-0.239608,0.25278,0.1189,-0.25,0.249447,0.123889,-0.260392,0.25278,0.133867,-0.260392,0.259447,0.154288,-0.25,0.233908,0.148745,-0.239608,0.231612,0.137658,-0.239608,0.22702,0.132115,-0.25,0.224724,0.137658,-0.260392,0.22702,0.148745,-0.260392,0.231612,0.163791,-0.25,0.20258,0.157906,-0.239608,0.20141,0.146137,-0.239608,0.199068,0.140252,-0.25,0.197898,0.146137,-0.260392,0.199068,0.157906,-0.260392,0.20141,0.19,-0.11,-0.84,0.187615,-0.091883,-0.84,0.180622,-0.075,-0.84,0.169497,-0.060503,-0.84,0.155,-0.049378,-0.84,0.138117,-0.042385,-0.84,-0.12,-0.04,-0.84,-0.138117,-0.042385,-0.84,-0.155,-0.049378,-0.84,-0.169497,-0.060503,-0.84,-0.180622,-0.075,-0.84,-0.187615,-0.091883,-0.84,-0.19,-0.27,-0.84,-0.187615,-0.288117,-0.84,-0.180622,-0.305,-0.84,-0.169497,-0.319497,-0.84,-0.155,-0.330622,-0.84,-0.138117,-0.337615,-0.84,0.12,-0.34,-0.84,0.138117,-0.337615,-0.84,0.155,-0.330622,-0.84,0.169497,-0.319497,-0.84,0.180622,-0.305,-0.84,0.187615,-0.288117,-0.84,0.24,-0.275,-1.14,0.237785,-0.258177,-1.14,0.231292,-0.2425,-1.14,0.220962,-0.229038,-1.14,0.2075,-0.218708,-1.14,0.191823,-0.212215,-1.14,-0.175,-0.21,-1.14,-0.191823,-0.212215,-1.14,-0.2075,-0.218708,-1.14,-0.220962,-0.229038,-1.14,-0.231292,-0.2425,-1.14,-0.237785,-0.258177,-1.14,-0.24,-0.425,-1.14,-0.237785,-0.441823,-1.14,-0.231292,-0.4575,-1.14,-0.220962,-0.470962,-1.14,-0.2075,-0.481292,-1.14,-0.191823,-0.487785,-1.14,0.175,-0.49,-1.14,0.191823,-0.487785,-1.14,0.2075,-0.481292,-1.14,0.220962,-0.470962,-1.14,0.231292,-0.4575,-1.14,0.237785,-0.441823,-1.14,0.435,-0.33,-1.58,0.433126,-0.315765,-1.58,0.427631,-0.3025,-1.58,0.418891,-0.291109,-1.58,0.4075,-0.282369,-1.58,0.394235,-0.276874,-1.58,-0.38,-0.275,-1.58,-0.394235,-0.276874,-1.58,-0.4075,-0.282369,-1.58,-0.418891,-0.291109,-1.58,-0.427631,-0.3025,-1.58,-0.433126,-0.315765,-1.58,-0.435,-0.47,-1.58,-0.433126,-0.484235,-1.58,-0.427631,-0.4975,-1.58,-0.418891,-0.508891,-1.58,-0.4075,-0.517631,-1.58,-0.394235,-0.523126,-1.58,0.38,-0.525,-1.58,0.394235,-0.523126,-1.58,0.4075,-0.517631,-1.58,0.418891,-0.508891,-1.58,0.427631,-0.4975,-1.58,0.433126,-0.484235,-1.58,0.435,-0.33,-1.64,0.433126,-0.315765,-1.64,0.427631,-0.3025,-1.64,0.418891,-0.291109,-1.64,0.4075,-0.282369,-1.64,0.394235,-0.276874,-1.64,-0.38,-0.275,-1.64,-0.394235,-0.276874,-1.64,-0.4075,-0.282369,-1.64,-0.418891,-0.291109,-1.64,-0.427631,-0.3025,-1.64,-0.433126,-0.315765,-1.64,-0.435,-0.47,-1.64,-0.433126,-0.484235,-1.64,-0.427631,-0.4975,-1.64,-0.418891,-0.508891,-1.64,-0.4075,-0.517631,-1.64,-0.394235,-0.523126,-1.64,0.38,-0.525,-1.64,0.394235,-0.523126,-1.64,0.4075,-0.517631,-1.64,0.418891,-0.508891,-1.64,0.427631,-0.4975,-1.64,0.433126,-0.484235,-1.64,0.385,-0.36,-1.64,0.383807,-0.350941,-1.64,0.380311,-0.3425,-1.64,0.374749,-0.335251,-1.64,0.3675,-0.329689,-1.64,0.359059,-0.326193,-1.64,-0.35,-0.325,-1.64,-0.359059,-0.326193,-1.64,-0.3675,-0.329689,-1.64,-0.374749,-0.335251,-1.64,-0.380311,-0.3425,-1.64,-0.383807,-0.350941,-1.64,-0.385,-0.44,-1.64,-0.383807,-0.449059,-1.64,-0.380311,-0.4575,-1.64,-0.374749,-0.464749,-1.64,-0.3675,-0.470311,-1.64,-0.359059,-0.473807,-1.64,0.35,-0.475,-1.64,0.359059,-0.473807,-1.64,0.3675,-0.470311,-1.64,0.374749,-0.464749,-1.64,0.380311,-0.4575,-1.64,0.383807,-0.449059,-1.64,0.19,-0.3,-1.14,0.188637,-0.289647,-1.14,0.184641,-0.28,-1.14,0.178284,-0.271716,-1.14,0.17,-0.265359,-1.14,0.160353,-0.261363,-1.14,-0.15,-0.26,-1.14,-0.160353,-0.261363,-1.14,-0.17,-0.265359,-1.14,-0.178284,-0.271716,-1.14,-0.184641,-0.28,-1.14,-0.188637,-0.289647,-1.14,-0.19,-0.4,-1.14,-0.188637,-0.410353,-1.14,-0.184641,-0.42,-1.14,-0.178284,-0.428284,-1.14,-0.17,-0.434641,-1.14,-0.160353,-0.438637,-1.14,0.15,-0.44,-1.14,0.160353,-0.438637,-1.14,0.17,-0.434641,-1.14,0.178284,-0.428284,-1.14,0.184641,-0.42,-1.14,0.188637,-0.410353,-1.14,0.14,-0.13,-0.84,0.138637,-0.119647,-0.84,0.134641,-0.11,-0.84,0.128284,-0.101716,-0.84,0.12,-0.095359,-0.84,0.110353,-0.091363,-0.84,-0.1,-0.09,-0.84,-0.110353,-0.091363,-0.84,-0.12,-0.095359,-0.84,-0.128284,-0.101716,-0.84,-0.134641,-0.11,-0.84,-0.138637,-0.119647,-0.84,-0.14,-0.25,-0.84,-0.138637,-0.260353,-0.84,-0.134641,-0.27,-0.84,-0.128284,-0.278284,-0.84,-0.12,-0.284641,-0.84,-0.110353,-0.288637,-0.84,0.1,-0.29,-0.84,0.110353,-0.288637,-0.84,0.12,-0.284641,-0.84,0.128284,-0.278284,-0.84,0.134641,-0.27,-0.84,0.138637,-0.260353,-0.84,0.465,0.63,0.58,0.4475,0.63,0.610311,0.4125,0.63,0.610311,0.395,0.63,0.58,0.4125,0.63,0.549689,0.4475,0.63,0.549689,0.456065,0.720717,0.58,0.438901,0.717303,0.610311,0.404574,0.710475,0.610311,0.38741,0.707061,0.58,0.404574,0.710475,0.549689,0.438901,0.717303,0.549689,0.429604,0.807948,0.58,0.413436,0.801251,0.610311,0.3811,0.787857,0.610311,0.364932,0.78116,0.58,0.3811,0.787857,0.549689,0.413436,0.801251,0.549689,0.386633,0.88834,0.58,0.372083,0.878618,0.610311,0.342981,0.859173,0.610311,0.32843,0.84945,0.58,0.342981,0.859173,0.549689,0.372083,0.878618,0.549689,0.328805,0.958805,0.58,0.31643,0.94643,0.610311,0.291682,0.921682,0.610311,0.279307,0.909307,0.58,0.291682,0.921682,0.549689,0.31643,0.94643,0.549689,0.25834,1.016633,0.58,0.248618,1.002083,0.610311,0.229173,0.972981,0.610311,0.21945,0.95843,0.58,0.229173,0.972981,0.549689,0.248618,1.002083,0.549689,0.177948,1.059604,0.58,0.171251,1.043436,0.610311,0.157857,1.0111,0.610311,0.15116,0.994932,0.58,0.157857,1.0111,0.549689,0.171251,1.043436,0.549689,0.090717,1.086065,0.58,0.087303,1.068901,0.610311,0.080475,1.034574,0.610311,0.077061,1.01741,0.58,0.080475,1.034574,0.549689,0.087303,1.068901,0.549689,0.0,1.095,0.58,0.0,1.0775,0.610311,0.0,1.0425,0.610311,0.0,1.025,0.58,0.0,1.0425,0.549689,0.0,1.0775,0.549689,-0.090717,1.086065,0.58,-0.087303,1.068901,0.610311,-0.080475,1.034574,0.610311,-0.077061,1.01741,0.58,-0.080475,1.034574,0.549689,-0.087303,1.068901,0.549689,-0.177948,1.059604,0.58,-0.171251,1.043436,0.610311,-0.157857,1.0111,0.610311,-0.15116,0.994932,0.58,-0.157857,1.0111,0.549689,-0.171251,1.043436,0.549689,-0.25834,1.016633,0.58,-0.248618,1.002083,0.610311,-0.229173,0.972981,0.610311,-0.21945,0.95843,0.58,-0.229173,0.972981,0.549689,-0.248618,1.002083,0.549689,-0.328805,0.958805,0.58,-0.31643,0.94643,0.610311,-0.291682,0.921682,0.610311,-0.279307,0.909307,0.58,-0.291682,0.921682,0.549689,-0.31643,0.94643,0.549689,-0.386633,0.88834,0.58,-0.372083,0.878618,0.610311,-0.342981,0.859173,0.610311,-0.32843,0.84945,0.58,-0.342981,0.859173,0.549689,-0.372083,0.878618,0.549689,-0.429604,0.807948,0.58,-0.413436,0.801251,0.610311,-0.3811,0.787857,0.610311,-0.364932,0.78116,0.58,-0.3811,0.787857,0.549689,-0.413436,0.801251,0.549689,-0.456065,0.720717,0.58,-0.438901,0.717303,0.610311,-0.404574,0.710475,0.610311,-0.38741,0.707061,0.58,-0.404574,0.710475,0.549689,-0.438901,0.717303,0.549689,-0.465,0.63,0.58,-0.4475,0.63,0.610311,-0.4125,0.63,0.610311,-0.395,0.63,0.58,-0.4125,0.63,0.549689,-0.4475,0.63,0.549689,-0.456065,0.539283,0.58,-0.438901,0.542697,0.610311,-0.404574,0.549525,0.610311,-0.38741,0.552939,0.58,-0.404574,0.549525,0.549689,-0.438901,0.542697,0.549689,-0.429604,0.452052,0.58,-0.413436,0.458749,0.610311,-0.3811,0.472143,0.610311,-0.364932,0.47884,0.58,-0.3811,0.472143,0.549689,-0.413436,0.458749,0.549689,-0.386633,0.37166,0.58,-0.372083,0.381382,0.610311,-0.342981,0.400827,0.610311,-0.32843,0.41055,0.58,-0.342981,0.400827,0.549689,-0.372083,0.381382,0.549689,-0.328805,0.301195,0.58,-0.31643,0.31357,0.610311,-0.291682,0.338318,0.610311,-0.279307,0.350693,0.58,-0.291682,0.338318,0.549689,-0.31643,0.31357,0.549689,-0.25834,0.243367,0.58,-0.248618,0.257917,0.610311,-0.229173,0.287019,0.610311,-0.21945,0.30157,0.58,-0.229173,0.287019,0.549689,-0.248618,0.257917,0.549689,-0.177948,0.200396,0.58,-0.171251,0.216564,0.610311,-0.157857,0.2489,0.610311,-0.15116,0.265068,0.58,-0.157857,0.2489,0.549689,-0.171251,0.216564,0.549689,-0.090717,0.173935,0.58,-0.087303,0.191099,0.610311,-0.080475,0.225426,0.610311,-0.077061,0.24259,0.58,-0.080475,0.225426,0.549689,-0.087303,0.191099,0.549689,-0.0,0.165,0.58,-0.0,0.1825,0.610311,-0.0,0.2175,0.610311,-0.0,0.235,0.58,-0.0,0.2175,0.549689,-0.0,0.1825,0.549689,0.090717,0.173935,0.58,0.087303,0.191099,0.610311,0.080475,0.225426,0.610311,0.077061,0.24259,0.58,0.080475,0.225426,0.549689,0.087303,0.191099,0.549689,0.177948,0.200396,0.58,0.171251,0.216564,0.610311,0.157857,0.2489,0.610311,0.15116,0.265068,0.58,0.157857,0.2489,0.549689,0.171251,0.216564,0.549689,0.25834,0.243367,0.58,0.248618,0.257917,0.610311,0.229173,0.287019,0.610311,0.21945,0.30157,0.58,0.229173,0.287019,0.549689,0.248618,0.257917,0.549689,0.328805,0.301195,0.58,0.31643,0.31357,0.610311,0.291682,0.338318,0.610311,0.279307,0.350693,0.58,0.291682,0.338318,0.549689,0.31643,0.31357,0.549689,0.386633,0.37166,0.58,0.372083,0.381382,0.610311,0.342981,0.400827,0.610311,0.32843,0.41055,0.58,0.342981,0.400827,0.549689,0.372083,0.381382,0.549689,0.429604,0.452052,0.58,0.413436,0.458749,0.610311,0.3811,0.472143,0.610311,0.364932,0.47884,0.58,0.3811,0.472143,0.549689,0.413436,0.458749,0.549689,0.456065,0.539283,0.58,0.438901,0.542697,0.610311,0.404574,0.549525,0.610311,0.38741,0.552939,0.58,0.404574,0.549525,0.549689,0.438901,0.542697,0.549689},["normals"]={0.351123,-0.0,-0.936329,0.349433,0.034416,-0.936329,0.344377,0.068501,-0.936329,0.336004,0.101926,-0.936329,0.324396,0.134369,-0.936329,0.309663,0.165518,-0.936329,0.291948,0.195074,-0.936329,0.271422,0.22275,-0.936329,0.248282,0.248282,-0.936329,0.22275,0.271422,-0.936329,0.195074,0.291948,-0.936329,0.165518,0.309663,-0.936329,0.134369,0.324396,-0.936329,0.101926,0.336004,-0.936329,0.068501,0.344377,-0.936329,0.034416,0.349433,-0.936329,0.0,0.351123,-0.936329,-0.034416,0.349433,-0.936329,-0.068501,0.344377,-0.936329,-0.101926,0.336004,-0.936329,-0.134369,0.324396,-0.936329,-0.165518,0.309663,-0.936329,-0.195074,0.291948,-0.936329,-0.22275,0.271422,-0.936329,-0.248282,0.248282,-0.936329,-0.271422,0.22275,-0.936329,-0.291948,0.195074,-0.936329,-0.309663,0.165518,-0.936329,-0.324396,0.134369,-0.936329,-0.336004,0.101926,-0.936329,-0.344377,0.068501,-0.936329,-0.349433,0.034416,-0.936329,-0.351123,0.0,-0.936329,-0.349433,-0.034416,-0.936329,-0.344377,-0.068501,-0.936329,-0.336004,-0.101926,-0.936329,-0.324396,-0.134369,-0.936329,-0.309663,-0.165518,-0.936329,-0.291948,-0.195074,-0.936329,-0.271422,-0.22275,-0.936329,-0.248282,-0.248282,-0.936329,-0.22275,-0.271422,-0.936329,-0.195074,-0.291948,-0.936329,-0.165518,-0.309663,-0.936329,-0.134369,-0.324396,-0.936329,-0.101926,-0.336004,-0.936329,-0.068501,-0.344377,-0.936329,-0.034416,-0.349433,-0.936329,-0.0,-0.351123,-0.936329,0.034416,-0.349433,-0.936329,0.068501,-0.344377,-0.936329,0.101926,-0.336004,-0.936329,0.134369,-0.324396,-0.936329,0.165518,-0.309663,-0.936329,0.195074,-0.291948,-0.936329,0.22275,-0.271422,-0.936329,0.248282,-0.248282,-0.936329,0.271422,-0.22275,-0.936329,0.291948,-0.195074,-0.936329,0.309663,-0.165518,-0.936329,0.324396,-0.134369,-0.936329,0.336004,-0.101926,-0.936329,0.344377,-0.068501,-0.936329,0.349433,-0.034416,-0.936329,0.546029,0.0,-0.837766,0.5434,0.05352,-0.837766,0.535537,0.106525,-0.837766,0.522517,0.158504,-0.837766,0.504465,0.208956,-0.837766,0.481555,0.257396,-0.837766,0.454006,0.303357,-0.837766,0.422086,0.346397,-0.837766,0.386101,0.386101,-0.837766,0.346397,0.422086,-0.837766,0.303357,0.454006,-0.837766,0.257396,0.481555,-0.837766,0.208956,0.504465,-0.837766,0.158504,0.522517,-0.837766,0.106525,0.535537,-0.837766,0.05352,0.5434,-0.837766,0.0,0.546029,-0.837766,-0.05352,0.5434,-0.837766,-0.106525,0.535537,-0.837766,-0.158504,0.522517,-0.837766,-0.208956,0.504465,-0.837766,-0.257396,0.481555,-0.837766,-0.303357,0.454006,-0.837766,-0.346397,0.422086,-0.837766,-0.386101,0.386101,-0.837766,-0.422086,0.346397,-0.837766,-0.454006,0.303357,-0.837766,-0.481555,0.257396,-0.837766,-0.504465,0.208956,-0.837766,-0.522517,0.158504,-0.837766,-0.535537,0.106525,-0.837766,-0.5434,0.05352,-0.837766,-0.546029,0.0,-0.837766,-0.5434,-0.05352,-0.837766,-0.535537,-0.106525,-0.837766,-0.522517,-0.158504,-0.837766,-0.504465,-0.208956,-0.837766,-0.481555,-0.257396,-0.837766,-0.454006,-0.303357,-0.837766,-0.422086,-0.346397,-0.837766,-0.386101,-0.386101,-0.837766,-0.346397,-0.422086,-0.837766,-0.303357,-0.454006,-0.837766,-0.257396,-0.481555,-0.837766,-0.208956,-0.504465,-0.837766,-0.158504,-0.522517,-0.837766,-0.106525,-0.535537,-0.837766,-0.05352,-0.5434,-0.837766,0.0,-0.546029,-0.837766,0.05352,-0.5434,-0.837766,0.106525,-0.535537,-0.837766,0.158504,-0.522517,-0.837766,0.208956,-0.504465,-0.837766,0.257396,-0.481555,-0.837766,0.303357,-0.454006,-0.837766,0.346397,-0.422086,-0.837766,0.386101,-0.386101,-0.837766,0.422086,-0.346397,-0.837766,0.454006,-0.303357,-0.837766,0.481555,-0.257396,-0.837766,0.504465,-0.208956,-0.837766,0.522517,-0.158504,-0.837766,0.535537,-0.106525,-0.837766,0.5434,-0.05352,-0.837766,0.86386,-0.0,-0.503732,0.8597,0.084673,-0.503732,0.847261,0.168531,-0.503732,0.826662,0.250765,-0.503732,0.798102,0.330585,-0.503732,0.761856,0.407221,-0.503732,0.718273,0.479935,-0.503732,0.667773,0.548027,-0.503732,0.610841,0.610841,-0.503732,0.548027,0.667773,-0.503732,0.479935,0.718273,-0.503732,0.407221,0.761856,-0.503732,0.330585,0.798102,-0.503732,0.250765,0.826662,-0.503732,0.168531,0.847261,-0.503732,0.084673,0.8597,-0.503732,0.0,0.86386,-0.503732,-0.084673,0.8597,-0.503732,-0.168531,0.847261,-0.503732,-0.250765,0.826662,-0.503732,-0.330585,0.798102,-0.503732,-0.407221,0.761856,-0.503732,-0.479935,0.718273,-0.503732,-0.548027,0.667773,-0.503732,-0.610841,0.610841,-0.503732,-0.667773,0.548027,-0.503732,-0.718273,0.479935,-0.503732,-0.761856,0.407221,-0.503732,-0.798102,0.330585,-0.503732,-0.826662,0.250765,-0.503732,-0.847261,0.168531,-0.503732,-0.8597,0.084673,-0.503732,-0.86386,0.0,-0.503732,-0.8597,-0.084673,-0.503732,-0.847261,-0.168531,-0.503732,-0.826662,-0.250765,-0.503732,-0.798102,-0.330585,-0.503732,-0.761856,-0.407221,-0.503732,-0.718273,-0.479935,-0.503732,-0.667773,-0.548027,-0.503732,-0.610841,-0.610841,-0.503732,-0.548027,-0.667773,-0.503732,-0.479935,-0.718273,-0.503732,-0.407221,-0.761856,-0.503732,-0.330585,-0.798102,-0.503732,-0.250765,-0.826662,-0.503732,-0.168531,-0.847261,-0.503732,-0.084673,-0.8597,-0.503732,-0.0,-0.86386,-0.503732,0.084673,-0.8597,-0.503732,0.168531,-0.847261,-0.503732,0.250765,-0.826662,-0.503732,0.330585,-0.798102,-0.503732,0.407221,-0.761856,-0.503732,0.479935,-0.718273,-0.503732,0.548027,-0.667773,-0.503732,0.610841,-0.610841,-0.503732,0.667773,-0.548027,-0.503732,0.718273,-0.479935,-0.503732,0.761856,-0.407221,-0.503732,0.798102,-0.330585,-0.503732,0.826662,-0.250765,-0.503732,0.847261,-0.168531,-0.503732,0.8597,-0.084673,-0.503732,0.990417,-0.0,-0.13811,0.985648,0.097078,-0.13811,0.971386,0.193221,-0.13811,0.94777,0.287503,-0.13811,0.915026,0.379016,-0.13811,0.87347,0.466879,-0.13811,0.823502,0.550246,-0.13811,0.765603,0.628314,-0.13811,0.700331,0.700331,-0.13811,0.628314,0.765603,-0.13811,0.550246,0.823502,-0.13811,0.466879,0.87347,-0.13811,0.379016,0.915026,-0.13811,0.287503,0.94777,-0.13811,0.193221,0.971386,-0.13811,0.097078,0.985648,-0.13811,-0.0,0.990417,-0.13811,-0.097078,0.985648,-0.13811,-0.193221,0.971386,-0.13811,-0.287503,0.94777,-0.13811,-0.379016,0.915026,-0.13811,-0.466879,0.87347,-0.13811,-0.550246,0.823502,-0.13811,-0.628314,0.765603,-0.13811,-0.700331,0.700331,-0.13811,-0.765603,0.628314,-0.13811,-0.823502,0.550246,-0.13811,-0.87347,0.466879,-0.13811,-0.915026,0.379016,-0.13811,-0.94777,0.287503,-0.13811,-0.971386,0.193221,-0.13811,-0.985648,0.097078,-0.13811,-0.990417,0.0,-0.13811,-0.985648,-0.097078,-0.13811,-0.971386,-0.193221,-0.13811,-0.94777,-0.287503,-0.13811,-0.915026,-0.379016,-0.13811,-0.87347,-0.466879,-0.13811,-0.823502,-0.550246,-0.13811,-0.765603,-0.628314,-0.13811,-0.700331,-0.700331,-0.13811,-0.628314,-0.765603,-0.13811,-0.550246,-0.823502,-0.13811,-0.466879,-0.87347,-0.13811,-0.379016,-0.915026,-0.13811,-0.287503,-0.94777,-0.13811,-0.193221,-0.971386,-0.13811,-0.097078,-0.985648,-0.13811,-0.0,-0.990417,-0.13811,0.097078,-0.985648,-0.13811,0.193221,-0.971386,-0.13811,0.287503,-0.94777,-0.13811,0.379016,-0.915026,-0.13811,0.466879,-0.87347,-0.13811,0.550246,-0.823502,-0.13811,0.628314,-0.765603,-0.13811,0.700331,-0.700331,-0.13811,0.765603,-0.628314,-0.13811,0.823502,-0.550246,-0.13811,0.87347,-0.466879,-0.13811,0.915026,-0.379016,-0.13811,0.94777,-0.287503,-0.13811,0.971386,-0.193221,-0.13811,0.985648,-0.097078,-0.13811,0.994471,0.0,0.105008,0.989683,0.097475,0.105008,0.975363,0.194012,0.105008,0.95165,0.28868,0.105008,0.918772,0.380568,0.105008,0.877045,0.468791,0.105008,0.826873,0.552499,0.105008,0.768737,0.630886,0.105008,0.703197,0.703197,0.105008,0.630886,0.768737,0.105008,0.552499,0.826873,0.105008,0.468791,0.877045,0.105008,0.380568,0.918772,0.105008,0.28868,0.95165,0.105008,0.194012,0.975363,0.105008,0.097475,0.989683,0.105008,0.0,0.994471,0.105008,-0.097475,0.989683,0.105008,-0.194012,0.975363,0.105008,-0.28868,0.95165,0.105008,-0.380568,0.918772,0.105008,-0.468791,0.877045,0.105008,-0.552499,0.826873,0.105008,-0.630886,0.768737,0.105008,-0.703197,0.703197,0.105008,-0.768737,0.630886,0.105008,-0.826873,0.552499,0.105008,-0.877045,0.468791,0.105008,-0.918772,0.380568,0.105008,-0.95165,0.28868,0.105008,-0.975363,0.194012,0.105008,-0.989683,0.097475,0.105008,-0.994471,0.0,0.105008,-0.989683,-0.097475,0.105008,-0.975363,-0.194012,0.105008,-0.95165,-0.28868,0.105008,-0.918772,-0.380568,0.105008,-0.877045,-0.468791,0.105008,-0.826873,-0.552499,0.105008,-0.768737,-0.630886,0.105008,-0.703197,-0.703197,0.105008,-0.630886,-0.768737,0.105008,-0.552499,-0.826873,0.105008,-0.468791,-0.877045,0.105008,-0.380568,-0.918772,0.105008,-0.28868,-0.95165,0.105008,-0.194012,-0.975363,0.105008,-0.097475,-0.989683,0.105008,0.0,-0.994471,0.105008,0.097475,-0.989683,0.105008,0.194012,-0.975363,0.105008,0.28868,-0.95165,0.105008,0.380568,-0.918772,0.105008,0.468791,-0.877045,0.105008,0.552499,-0.826873,0.105008,0.630886,-0.768737,0.105008,0.703197,-0.703197,0.105008,0.768737,-0.630886,0.105008,0.826873,-0.552499,0.105008,0.877045,-0.468791,0.105008,0.918772,-0.380568,0.105008,0.95165,-0.28868,0.105008,0.975363,-0.194012,0.105008,0.989683,-0.097475,0.105008,0.933115,0.0,0.359577,0.928622,0.091461,0.359577,0.915186,0.182042,0.359577,0.892936,0.270869,0.359577,0.862086,0.357088,0.359577,0.822934,0.439868,0.359577,0.775857,0.518411,0.359577,0.721308,0.591962,0.359577,0.659812,0.659812,0.359577,0.591962,0.721308,0.359577,0.518411,0.775857,0.359577,0.439868,0.822934,0.359577,0.357088,0.862086,0.359577,0.270869,0.892936,0.359577,0.182042,0.915186,0.359577,0.091461,0.928622,0.359577,0.0,0.933115,0.359577,-0.091461,0.928622,0.359577,-0.182042,0.915186,0.359577,-0.270869,0.892936,0.359577,-0.357088,0.862086,0.359577,-0.439868,0.822934,0.359577,-0.518411,0.775857,0.359577,-0.591962,0.721308,0.359577,-0.659812,0.659812,0.359577,-0.721308,0.591962,0.359577,-0.775857,0.518411,0.359577,-0.822934,0.439868,0.359577,-0.862086,0.357088,0.359577,-0.892936,0.270869,0.359577,-0.915186,0.182042,0.359577,-0.928622,0.091461,0.359577,-0.933115,0.0,0.359577,-0.928622,-0.091461,0.359577,-0.915186,-0.182042,0.359577,-0.892936,-0.270869,0.359577,-0.862086,-0.357088,0.359577,-0.822934,-0.439868,0.359577,-0.775857,-0.518411,0.359577,-0.721308,-0.591962,0.359577,-0.659812,-0.659812,0.359577,-0.591962,-0.721308,0.359577,-0.518411,-0.775857,0.359577,-0.439868,-0.822934,0.359577,-0.357088,-0.862086,0.359577,-0.270869,-0.892936,0.359577,-0.182042,-0.915186,0.359577,-0.091461,-0.928622,0.359577,0.0,-0.933115,0.359577,0.091461,-0.928622,0.359577,0.182042,-0.915186,0.359577,0.270869,-0.892936,0.359577,0.357088,-0.862086,0.359577,0.439868,-0.822934,0.359577,0.518411,-0.775857,0.359577,0.591962,-0.721308,0.359577,0.659812,-0.659812,0.359577,0.721308,-0.591962,0.359577,0.775857,-0.518411,0.359577,0.822934,-0.439868,0.359577,0.862086,-0.357088,0.359577,0.892936,-0.270869,0.359577,0.915186,-0.182042,0.359577,0.928622,-0.091461,0.359577,0.607931,0.0,0.79399,0.605004,0.059588,0.79399,0.59625,0.118602,0.79399,0.581754,0.176473,0.79399,0.561655,0.232645,0.79399,0.536148,0.286577,0.79399,0.505476,0.337749,0.79399,0.469937,0.385668,0.79399,0.429872,0.429872,0.79399,0.385668,0.469937,0.79399,0.337749,0.505476,0.79399,0.286577,0.536148,0.79399,0.232645,0.561655,0.79399,0.176473,0.581754,0.79399,0.118602,0.59625,0.79399,0.059588,0.605004,0.79399,0.0,0.607931,0.79399,-0.059588,0.605004,0.79399,-0.118602,0.59625,0.79399,-0.176473,0.581754,0.79399,-0.232645,0.561655,0.79399,-0.286577,0.536148,0.79399,-0.337749,0.505476,0.79399,-0.385668,0.469937,0.79399,-0.429872,0.429872,0.79399,-0.469937,0.385668,0.79399,-0.505476,0.337749,0.79399,-0.536148,0.286577,0.79399,-0.561655,0.232645,0.79399,-0.581754,0.176473,0.79399,-0.59625,0.118602,0.79399,-0.605004,0.059588,0.79399,-0.607931,0.0,0.79399,-0.605004,-0.059588,0.79399,-0.59625,-0.118602,0.79399,-0.581754,-0.176473,0.79399,-0.561655,-0.232645,0.79399,-0.536148,-0.286577,0.79399,-0.505476,-0.337749,0.79399,-0.469937,-0.385668,0.79399,-0.429872,-0.429872,0.79399,-0.385668,-0.469937,0.79399,-0.337749,-0.505476,0.79399,-0.286577,-0.536148,0.79399,-0.232645,-0.561655,0.79399,-0.176473,-0.581754,0.79399,-0.118602,-0.59625,0.79399,-0.059588,-0.605004,0.79399,0.0,-0.607931,0.79399,0.059588,-0.605004,0.79399,0.118602,-0.59625,0.79399,0.176473,-0.581754,0.79399,0.232645,-0.561655,0.79399,0.286577,-0.536148,0.79399,0.337749,-0.505476,0.79399,0.385668,-0.469937,0.79399,0.429872,-0.429872,0.79399,0.469937,-0.385668,0.79399,0.505476,-0.337749,0.79399,0.536148,-0.286577,0.79399,0.561655,-0.232645,0.79399,0.581754,-0.176473,0.79399,0.59625,-0.118602,0.79399,0.605004,-0.059588,0.79399,0.242536,0.0,0.970143,0.241368,0.023773,0.970143,0.237875,0.047316,0.970143,0.232092,0.070404,0.970143,0.224074,0.092814,0.970143,0.213897,0.114331,0.970143,0.201661,0.134746,0.970143,0.187483,0.153863,0.970143,0.171499,0.171499,0.970143,0.153863,0.187483,0.970143,0.134746,0.201661,0.970143,0.114331,0.213897,0.970143,0.092814,0.224074,0.970143,0.070404,0.232092,0.970143,0.047316,0.237875,0.970143,0.023773,0.241368,0.970143,0.0,0.242536,0.970143,-0.023773,0.241368,0.970143,-0.047316,0.237875,0.970143,-0.070404,0.232092,0.970143,-0.092814,0.224074,0.970143,-0.114331,0.213897,0.970143,-0.134746,0.201661,0.970143,-0.153863,0.187483,0.970143,-0.171499,0.171499,0.970143,-0.187483,0.153863,0.970143,-0.201661,0.134746,0.970143,-0.213897,0.114331,0.970143,-0.224074,0.092814,0.970143,-0.232092,0.070404,0.970143,-0.237875,0.047316,0.970143,-0.241368,0.023773,0.970143,-0.242536,0.0,0.970143,-0.241368,-0.023773,0.970143,-0.237875,-0.047316,0.970143,-0.232092,-0.070404,0.970143,-0.224074,-0.092814,0.970143,-0.213897,-0.114331,0.970143,-0.201661,-0.134746,0.970143,-0.187483,-0.153863,0.970143,-0.171499,-0.171499,0.970143,-0.153863,-0.187483,0.970143,-0.134746,-0.201661,0.970143,-0.114331,-0.213897,0.970143,-0.092814,-0.224074,0.970143,-0.070404,-0.232092,0.970143,-0.047316,-0.237875,0.970143,-0.023773,-0.241368,0.970143,0.0,-0.242536,0.970143,0.023773,-0.241368,0.970143,0.047316,-0.237875,0.970143,0.070404,-0.232092,0.970143,0.092814,-0.224074,0.970143,0.114331,-0.213897,0.970143,0.134746,-0.201661,0.970143,0.153863,-0.187483,0.970143,0.171499,-0.171499,0.970143,0.187483,-0.153863,0.970143,0.201661,-0.134746,0.970143,0.213897,-0.114331,0.970143,0.224074,-0.092814,0.970143,0.232092,-0.070404,0.970143,0.237875,-0.047316,0.970143,0.241368,-0.023773,0.970143,1.0,-0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,-0.0,0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,-0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,-0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,-0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,-0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,-0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,-0.0,0.0,-1.0,0.0,0.852508,-0.522714,0.0,0.879528,0.475846,0.0,0.0,1.0,-0.0,-0.879528,0.475846,-0.0,-0.852508,-0.522714,-0.19509,-0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,-0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,-0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,-0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,-0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,-0.0,-0.0,-0.522714,0.852508,-0.0,0.475846,0.879528,-0.0,1.0,-0.0,0.0,0.475846,-0.879528,0.0,-0.522714,-0.852508,0.0,-0.980785,-0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,-0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,-0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,-0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,-0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,-0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,-0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,-0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,-0.0,0.0,1.0,0.0,0.852508,0.522714,0.0,0.879528,-0.475846,0.0,0.0,-1.0,0.0,-0.879528,-0.475846,0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,-0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,-0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,-0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,-0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,-0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,-0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,-0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,1.0,-0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,-0.0,0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,-0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,-0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,-0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,-0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,-0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,-0.0,0.0,-1.0,0.0,0.852508,-0.522714,0.0,0.879528,0.475846,0.0,0.0,1.0,-0.0,-0.879528,0.475846,-0.0,-0.852508,-0.522714,-0.19509,-0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,-0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,-0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,-0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,-0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,-0.0,-0.0,-0.522714,0.852508,-0.0,0.475846,0.879528,-0.0,1.0,-0.0,0.0,0.475846,-0.879528,0.0,-0.522714,-0.852508,0.0,-0.980785,-0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,-0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,-0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,-0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,-0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,-0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,-0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,-0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,-0.0,0.0,1.0,0.0,0.852508,0.522714,0.0,0.879528,-0.475846,0.0,0.0,-1.0,0.0,-0.879528,-0.475846,0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,-0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,-0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,-0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,-0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,-0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,-0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,-0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,1.0,0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,0.0,0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,-0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,-0.0,0.0,-1.0,0.0,0.852508,-0.522714,0.0,0.879528,0.475846,-0.0,0.0,1.0,-0.0,-0.879528,0.475846,-0.0,-0.852508,-0.522714,-0.19509,0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,0.0,-0.0,-0.522714,0.852508,-0.0,0.475846,0.879528,-0.0,1.0,0.0,0.0,0.475846,-0.879528,0.0,-0.522714,-0.852508,0.0,-0.980785,0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,0.0,0.0,1.0,0.0,0.852508,0.522714,-0.0,0.879528,-0.475846,0.0,0.0,-1.0,0.0,-0.879528,-0.475846,0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,1.0,-0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,-0.0,0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,-0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,-0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,-0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,-0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,-0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,-0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,-0.0,-0.0,-1.0,0.0,0.852508,-0.522714,0.0,0.879528,0.475846,-0.0,-0.0,1.0,-0.0,-0.879528,0.475846,-0.0,-0.852508,-0.522714,-0.19509,0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,-0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,-0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,-0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,-0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,-0.0,-0.0,-0.522714,0.852508,-0.0,0.475846,0.879528,-0.0,1.0,-0.0,0.0,0.475846,-0.879528,0.0,-0.522714,-0.852508,0.0,-0.980785,0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,-0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,-0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,-0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,-0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,-0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,-0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,0.0,0.0,1.0,0.0,0.852508,0.522714,-0.0,0.879528,-0.475846,0.0,-0.0,-1.0,0.0,-0.879528,-0.475846,0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,-0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,-0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,-0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,-0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,-0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,-0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,1.0,-0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,-0.0,0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,-0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,-0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,-0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,-0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,-0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,-0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,-0.0,-0.0,-1.0,0.0,0.852508,-0.522714,0.0,0.879528,0.475846,-0.0,-0.0,1.0,-0.0,-0.879528,0.475846,-0.0,-0.852508,-0.522714,-0.19509,0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,-0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,-0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,-0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,-0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,-0.0,-0.0,-0.522714,0.852508,-0.0,0.475846,0.879528,-0.0,1.0,-0.0,0.0,0.475846,-0.879528,0.0,-0.522714,-0.852508,0.0,-0.980785,0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,-0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,-0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,-0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,-0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,-0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,-0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,0.0,0.0,1.0,0.0,0.852508,0.522714,-0.0,0.879528,-0.475846,0.0,-0.0,-1.0,0.0,-0.879528,-0.475846,0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,-0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,-0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,-0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,-0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,-0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,-0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,0.989412,0.081485,0.1201,0.953698,0.30068,-0.00718,0.834158,0.529389,-0.154686,0.652432,0.703016,-0.28302,0.437368,0.813754,-0.382771,0.152174,0.871531,-0.46613,-0.046845,0.873118,-0.485253,-0.211866,0.866254,-0.452457,-0.437368,0.813754,-0.382771,-0.652432,0.703016,-0.28302,-0.834158,0.529389,-0.154686,-0.964684,0.262949,0.015572,-0.982473,-0.036725,0.182751,-0.938793,-0.216519,0.267933,-0.81933,-0.443209,0.363682,-0.650615,-0.627142,0.428244,-0.449246,-0.764371,0.46251,-0.169041,-0.86891,0.46521,0.04947,-0.889308,0.454625,0.225832,-0.85434,0.468084,0.449246,-0.764371,0.46251,0.650615,-0.627142,0.428244,0.81933,-0.443209,0.363682,0.961096,-0.145068,0.235055,0.960003,0.048268,0.275798,0.94773,0.241109,0.208985,0.866097,0.490291,0.097418,0.709171,0.704609,-0.024567,0.492745,0.858107,-0.144416,0.179776,0.943504,-0.278355,-0.054397,0.948554,-0.311906,-0.243601,0.936849,-0.250942,-0.492745,0.858107,-0.144416,-0.709171,0.704609,-0.024567,-0.866097,0.490291,0.097418,-0.954972,0.178168,0.237243,-0.948765,-0.06454,0.309321,-0.898122,-0.257289,0.356622,-0.789899,-0.475462,0.387293,-0.638524,-0.662749,0.391217,-0.449876,-0.813052,0.369537,-0.166103,-0.937996,0.304257,0.053598,-0.95821,0.280998,0.229581,-0.917832,0.323848,0.449876,-0.813052,0.369537,0.638524,-0.662749,0.391217,0.789899,-0.475462,0.387293,0.912889,-0.210574,0.349702,0.97777,0.055287,0.202259,0.951171,0.246397,0.185909,0.861443,0.483532,0.155285,0.713323,0.691763,0.112403,0.514325,0.855586,0.058673,0.223739,0.974552,-0.013751,-0.07346,0.995825,-0.054178,-0.276842,0.960912,-0.002416,-0.514325,0.855586,0.058673,-0.713323,0.691763,0.112403,-0.861443,0.483532,0.155285,-0.963689,0.187292,0.190329,-0.976447,-0.05946,0.207403,-0.945015,-0.252471,0.20786,-0.850964,-0.485744,0.199781,-0.701803,-0.689367,0.179569,-0.505336,-0.850304,0.147029,-0.218864,-0.971359,0.092521,0.073026,-0.995622,0.058347,0.272488,-0.956683,0.102506,0.505336,-0.850304,0.147029,0.701803,-0.689367,0.179569,0.850964,-0.485744,0.199781,0.958423,-0.196999,0.206437,0.721228,0.042873,-0.69137,0.709235,0.190039,-0.678874,0.635883,0.367127,-0.678874,0.519196,0.519196,-0.678874,0.367127,0.635883,-0.678874,0.146421,0.73148,-0.665956,-0.046317,0.720009,-0.692417,-0.190039,0.709235,-0.678874,-0.367127,0.635883,-0.678874,-0.519196,0.519196,-0.678874,-0.635883,0.367127,-0.678874,-0.729922,0.149806,-0.666912,-0.721228,-0.042873,-0.69137,-0.709235,-0.190039,-0.678874,-0.635883,-0.367127,-0.678874,-0.519196,-0.519196,-0.678874,-0.367127,-0.635883,-0.678874,-0.146421,-0.73148,-0.665956,0.046317,-0.720009,-0.692417,0.190039,-0.709235,-0.678874,0.367127,-0.635883,-0.678874,0.519196,-0.519196,-0.678874,0.635883,-0.367127,-0.678874,0.729922,-0.149806,-0.666912,-0.547768,-0.028994,-0.836128,-0.528881,-0.132488,-0.838291,-0.499349,-0.273227,-0.822191,-0.436759,-0.412818,-0.799264,-0.336538,-0.542533,-0.769675,-0.162845,-0.648186,-0.743866,0.058422,-0.723334,-0.688022,0.19705,-0.649149,-0.734695,0.336538,-0.542533,-0.769675,0.436759,-0.412818,-0.799264,0.499349,-0.273227,-0.822191,0.515618,-0.094935,-0.851543,0.543563,0.033302,-0.838708,0.510226,0.135654,-0.849274,0.465783,0.262929,-0.844935,0.396088,0.382887,-0.834573,0.299259,0.491577,-0.8178,0.141748,0.579091,-0.802845,-0.052232,0.651981,-0.756434,-0.173684,0.582111,-0.794343,-0.299259,0.491577,-0.8178,-0.396088,0.382887,-0.834573,-0.465783,0.262929,-0.844935,-0.50098,0.102985,-0.859309,-0.966238,-0.04886,-0.252977,-0.952468,-0.241366,-0.185869,-0.868405,-0.490029,-0.075788,-0.709983,-0.703008,0.041279,-0.493703,-0.856025,0.153228,-0.180792,-0.944129,0.275563,0.055322,-0.95056,0.305574,0.245372,-0.936539,0.250376,0.493703,-0.856025,0.153228,0.709983,-0.703008,0.041279,0.868405,-0.490029,-0.075788,0.960479,-0.177424,-0.214479,0.955955,0.065433,-0.286126,0.907054,0.259574,-0.331474,0.798944,0.480151,-0.362139,0.645835,0.668825,-0.368197,0.454628,0.818644,-0.350908,0.167776,0.940783,-0.294582,-0.054568,0.960041,-0.274489,-0.232263,0.921238,-0.31205,-0.454628,0.818644,-0.350908,-0.645835,0.668825,-0.368197,-0.798944,0.480151,-0.362139,-0.92183,0.212057,-0.32444,-0.989551,-0.083043,-0.117868,-0.953442,-0.301344,0.011855,-0.833143,-0.529113,0.160974,-0.651266,-0.701642,0.289053,-0.436856,-0.8119,0.387267,-0.15124,-0.870369,0.468598,0.047872,-0.872426,0.486396,0.212286,-0.864946,0.454755,0.436856,-0.8119,0.387267,0.651266,-0.701642,0.289053,0.833143,-0.529113,0.160974,0.964678,-0.263167,-0.011835,0.982276,0.039175,-0.1833,0.939335,0.217437,-0.265274,0.820746,0.444407,-0.358995,0.652372,0.62879,-0.423124,0.450759,0.76609,-0.458172,0.168686,0.870303,-0.462729,-0.050611,0.889881,-0.453376,-0.226957,0.855431,-0.465541,-0.450759,0.76609,-0.458172,-0.652372,0.62879,-0.423124,-0.820746,0.444407,-0.358995,-0.961668,0.144641,-0.232966,1.0,-0.0,0.0,0.522714,-0.0,0.852508,-0.475846,0.0,0.879528,-1.0,0.0,0.0,-0.475846,0.0,-0.879528,0.522714,0.0,-0.852508,0.980785,0.19509,0.0,0.51267,0.101976,0.852508,-0.466703,-0.092833,0.879528,-0.980785,-0.19509,-0.0,-0.466703,-0.092833,-0.879528,0.51267,0.101976,-0.852508,0.92388,0.382683,-0.0,0.482924,0.200034,0.852508,-0.439625,-0.182099,0.879528,-0.92388,-0.382683,0.0,-0.439625,-0.182099,-0.879528,0.482924,0.200034,-0.852508,0.83147,0.55557,0.0,0.43462,0.290404,0.852508,-0.395652,-0.264366,0.879528,-0.83147,-0.55557,0.0,-0.395652,-0.264366,-0.879528,0.43462,0.290404,-0.852508,0.707107,0.707107,-0.0,0.369614,0.369614,0.852508,-0.336474,-0.336474,0.879528,-0.707107,-0.707107,-0.0,-0.336474,-0.336474,-0.879528,0.369614,0.369614,-0.852508,0.55557,0.83147,-0.0,0.290404,0.43462,0.852508,-0.264366,-0.395652,0.879528,-0.55557,-0.83147,-0.0,-0.264366,-0.395652,-0.879528,0.290404,0.43462,-0.852508,0.382683,0.92388,0.0,0.200034,0.482924,0.852508,-0.182099,-0.439625,0.879528,-0.382683,-0.92388,0.0,-0.182099,-0.439625,-0.879528,0.200034,0.482924,-0.852508,0.19509,0.980785,0.0,0.101976,0.51267,0.852508,-0.092833,-0.466703,0.879528,-0.19509,-0.980785,0.0,-0.092833,-0.466703,-0.879528,0.101976,0.51267,-0.852508,-0.0,1.0,-0.0,-0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,0.0,-0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,-0.19509,0.980785,-0.0,-0.101976,0.51267,0.852508,0.092833,-0.466703,0.879528,0.19509,-0.980785,-0.0,0.092833,-0.466703,-0.879528,-0.101976,0.51267,-0.852508,-0.382683,0.92388,-0.0,-0.200034,0.482924,0.852508,0.182099,-0.439625,0.879528,0.382683,-0.92388,0.0,0.182099,-0.439625,-0.879528,-0.200034,0.482924,-0.852508,-0.55557,0.83147,0.0,-0.290404,0.43462,0.852508,0.264366,-0.395652,0.879528,0.55557,-0.83147,0.0,0.264366,-0.395652,-0.879528,-0.290404,0.43462,-0.852508,-0.707107,0.707107,-0.0,-0.369614,0.369614,0.852508,0.336474,-0.336474,0.879528,0.707107,-0.707107,-0.0,0.336474,-0.336474,-0.879528,-0.369614,0.369614,-0.852508,-0.83147,0.55557,0.0,-0.43462,0.290404,0.852508,0.395652,-0.264366,0.879528,0.83147,-0.55557,-0.0,0.395652,-0.264366,-0.879528,-0.43462,0.290404,-0.852508,-0.92388,0.382683,-0.0,-0.482924,0.200034,0.852508,0.439625,-0.182099,0.879528,0.92388,-0.382683,-0.0,0.439625,-0.182099,-0.879528,-0.482924,0.200034,-0.852508,-0.980785,0.19509,-0.0,-0.51267,0.101976,0.852508,0.466703,-0.092833,0.879528,0.980785,-0.19509,0.0,0.466703,-0.092833,-0.879528,-0.51267,0.101976,-0.852508,-1.0,0.0,0.0,-0.522714,0.0,0.852508,0.475846,0.0,0.879528,1.0,0.0,0.0,0.475846,0.0,-0.879528,-0.522714,-0.0,-0.852508,-0.980785,-0.19509,0.0,-0.51267,-0.101976,0.852508,0.466703,0.092833,0.879528,0.980785,0.19509,0.0,0.466703,0.092833,-0.879528,-0.51267,-0.101976,-0.852508,-0.92388,-0.382683,0.0,-0.482924,-0.200034,0.852508,0.439625,0.182099,0.879528,0.92388,0.382683,0.0,0.439625,0.182099,-0.879528,-0.482924,-0.200034,-0.852508,-0.83147,-0.55557,-0.0,-0.43462,-0.290404,0.852508,0.395652,0.264366,0.879528,0.83147,0.55557,-0.0,0.395652,0.264366,-0.879528,-0.43462,-0.290404,-0.852508,-0.707107,-0.707107,0.0,-0.369614,-0.369614,0.852508,0.336474,0.336474,0.879528,0.707107,0.707107,-0.0,0.336474,0.336474,-0.879528,-0.369614,-0.369614,-0.852508,-0.55557,-0.83147,-0.0,-0.290404,-0.43462,0.852508,0.264366,0.395652,0.879528,0.55557,0.83147,-0.0,0.264366,0.395652,-0.879528,-0.290404,-0.43462,-0.852508,-0.382683,-0.92388,0.0,-0.200034,-0.482924,0.852508,0.182099,0.439625,0.879528,0.382683,0.92388,-0.0,0.182099,0.439625,-0.879528,-0.200034,-0.482924,-0.852508,-0.19509,-0.980785,-0.0,-0.101976,-0.51267,0.852508,0.092833,0.466703,0.879528,0.19509,0.980785,-0.0,0.092833,0.466703,-0.879528,-0.101976,-0.51267,-0.852508,-0.0,-1.0,-0.0,-0.0,-0.522714,0.852508,0.0,0.475846,0.879528,0.0,1.0,-0.0,0.0,0.475846,-0.879528,-0.0,-0.522714,-0.852508,0.19509,-0.980785,0.0,0.101976,-0.51267,0.852508,-0.092833,0.466703,0.879528,-0.19509,0.980785,-0.0,-0.092833,0.466703,-0.879528,0.101976,-0.51267,-0.852508,0.382683,-0.92388,0.0,0.200034,-0.482924,0.852508,-0.182099,0.439625,0.879528,-0.382683,0.92388,0.0,-0.182099,0.439625,-0.879528,0.200034,-0.482924,-0.852508,0.55557,-0.83147,-0.0,0.290404,-0.43462,0.852508,-0.264366,0.395652,0.879528,-0.55557,0.83147,0.0,-0.264366,0.395652,-0.879528,0.290404,-0.43462,-0.852508,0.707107,-0.707107,0.0,0.369614,-0.369614,0.852508,-0.336474,0.336474,0.879528,-0.707107,0.707107,-0.0,-0.336474,0.336474,-0.879528,0.369614,-0.369614,-0.852508,0.83147,-0.55557,0.0,0.43462,-0.290404,0.852508,-0.395652,0.264366,0.879528,-0.83147,0.55557,0.0,-0.395652,0.264366,-0.879528,0.43462,-0.290404,-0.852508,0.92388,-0.382683,0.0,0.482924,-0.200034,0.852508,-0.439625,0.182099,0.879528,-0.92388,0.382683,-0.0,-0.439625,0.182099,-0.879528,0.482924,-0.200034,-0.852508,0.980785,-0.19509,0.0,0.51267,-0.101976,0.852508,-0.466703,0.092833,0.879528,-0.980785,0.19509,-0.0,-0.466703,0.092833,-0.879528,0.51267,-0.101976,-0.852508},["faces"]={1,2,65,2,66,65,2,3,66,3,67,66,3,4,67,4,68,67,4,5,68,5,69,68,5,6,69,6,70,69,6,7,70,7,71,70,7,8,71,8,72,71,8,9,72,9,73,72,9,10,73,10,74,73,10,11,74,11,75,74,11,12,75,12,76,75,12,13,76,13,77,76,13,14,77,14,78,77,14,15,78,15,79,78,15,16,79,16,80,79,16,17,80,17,81,80,17,18,81,18,82,81,18,19,82,19,83,82,19,20,83,20,84,83,20,21,84,21,85,84,21,22,85,22,86,85,22,23,86,23,87,86,23,24,87,24,88,87,24,25,88,25,89,88,25,26,89,26,90,89,26,27,90,27,91,90,27,28,91,28,92,91,28,29,92,29,93,92,29,30,93,30,94,93,30,31,94,31,95,94,31,32,95,32,96,95,32,33,96,33,97,96,33,34,97,34,98,97,34,35,98,35,99,98,35,36,99,36,100,99,36,37,100,37,101,100,37,38,101,38,102,101,38,39,102,39,103,102,39,40,103,40,104,103,40,41,104,41,105,104,41,42,105,42,106,105,42,43,106,43,107,106,43,44,107,44,108,107,44,45,108,45,109,108,45,46,109,46,110,109,46,47,110,47,111,110,47,48,111,48,112,111,48,49,112,49,113,112,49,50,113,50,114,113,50,51,114,51,115,114,51,52,115,52,116,115,52,53,116,53,117,116,53,54,117,54,118,117,54,55,118,55,119,118,55,56,119,56,120,119,56,57,120,57,121,120,57,58,121,58,122,121,58,59,122,59,123,122,59,60,123,60,124,123,60,61,124,61,125,124,61,62,125,62,126,125,62,63,126,63,127,126,63,64,127,64,128,127,64,1,128,1,65,128,65,66,129,66,130,129,66,67,130,67,131,130,67,68,131,68,132,131,68,69,132,69,133,132,69,70,133,70,134,133,70,71,134,71,135,134,71,72,135,72,136,135,72,73,136,73,137,136,73,74,137,74,138,137,74,75,138,75,139,138,75,76,139,76,140,139,76,77,140,77,141,140,77,78,141,78,142,141,78,79,142,79,143,142,79,80,143,80,144,143,80,81,144,81,145,144,81,82,145,82,146,145,82,83,146,83,147,146,83,84,147,84,148,147,84,85,148,85,149,148,85,86,149,86,150,149,86,87,150,87,151,150,87,88,151,88,152,151,88,89,152,89,153,152,89,90,153,90,154,153,90,91,154,91,155,154,91,92,155,92,156,155,92,93,156,93,157,156,93,94,157,94,158,157,94,95,158,95,159,158,95,96,159,96,160,159,96,97,160,97,161,160,97,98,161,98,162,161,98,99,162,99,163,162,99,100,163,100,164,163,100,101,164,101,165,164,101,102,165,102,166,165,102,103,166,103,167,166,103,104,167,104,168,167,104,105,168,105,169,168,105,106,169,106,170,169,106,107,170,107,171,170,107,108,171,108,172,171,108,109,172,109,173,172,109,110,173,110,174,173,110,111,174,111,175,174,111,112,175,112,176,175,112,113,176,113,177,176,113,114,177,114,178,177,114,115,178,115,179,178,115,116,179,116,180,179,116,117,180,117,181,180,117,118,181,118,182,181,118,119,182,119,183,182,119,120,183,120,184,183,120,121,184,121,185,184,121,122,185,122,186,185,122,123,186,123,187,186,123,124,187,124,188,187,124,125,188,125,189,188,125,126,189,126,190,189,126,127,190,127,191,190,127,128,191,128,192,191,128,65,192,65,129,192,129,130,193,130,194,193,130,131,194,131,195,194,131,132,195,132,196,195,132,133,196,133,197,196,133,134,197,134,198,197,134,135,198,135,199,198,135,136,199,136,200,199,136,137,200,137,201,200,137,138,201,138,202,201,138,139,202,139,203,202,139,140,203,140,204,203,140,141,204,141,205,204,141,142,205,142,206,205,142,143,206,143,207,206,143,144,207,144,208,207,144,145,208,145,209,208,145,146,209,146,210,209,146,147,210,147,211,210,147,148,211,148,212,211,148,149,212,149,213,212,149,150,213,150,214,213,150,151,214,151,215,214,151,152,215,152,216,215,152,153,216,153,217,216,153,154,217,154,218,217,154,155,218,155,219,218,155,156,219,156,220,219,156,157,220,157,221,220,157,158,221,158,222,221,158,159,222,159,223,222,159,160,223,160,224,223,160,161,224,161,225,224,161,162,225,162,226,225,162,163,226,163,227,226,163,164,227,164,228,227,164,165,228,165,229,228,165,166,229,166,230,229,166,167,230,167,231,230,167,168,231,168,232,231,168,169,232,169,233,232,169,170,233,170,234,233,170,171,234,171,235,234,171,172,235,172,236,235,172,173,236,173,237,236,173,174,237,174,238,237,174,175,238,175,239,238,175,176,239,176,240,239,176,177,240,177,241,240,177,178,241,178,242,241,178,179,242,179,243,242,179,180,243,180,244,243,180,181,244,181,245,244,181,182,245,182,246,245,182,183,246,183,247,246,183,184,247,184,248,247,184,185,248,185,249,248,185,186,249,186,250,249,186,187,250,187,251,250,187,188,251,188,252,251,188,189,252,189,253,252,189,190,253,190,254,253,190,191,254,191,255,254,191,192,255,192,256,255,192,129,256,129,193,256,193,194,257,194,258,257,194,195,258,195,259,258,195,196,259,196,260,259,196,197,260,197,261,260,197,198,261,198,262,261,198,199,262,199,263,262,199,200,263,200,264,263,200,201,264,201,265,264,201,202,265,202,266,265,202,203,266,203,267,266,203,204,267,204,268,267,204,205,268,205,269,268,205,206,269,206,270,269,206,207,270,207,271,270,207,208,271,208,272,271,208,209,272,209,273,272,209,210,273,210,274,273,210,211,274,211,275,274,211,212,275,212,276,275,212,213,276,213,277,276,213,214,277,214,278,277,214,215,278,215,279,278,215,216,279,216,280,279,216,217,280,217,281,280,217,218,281,218,282,281,218,219,282,219,283,282,219,220,283,220,284,283,220,221,284,221,285,284,221,222,285,222,286,285,222,223,286,223,287,286,223,224,287,224,288,287,224,225,288,225,289,288,225,226,289,226,290,289,226,227,290,227,291,290,227,228,291,228,292,291,228,229,292,229,293,292,229,230,293,230,294,293,230,231,294,231,295,294,231,232,295,232,296,295,232,233,296,233,297,296,233,234,297,234,298,297,234,235,298,235,299,298,235,236,299,236,300,299,236,237,300,237,301,300,237,238,301,238,302,301,238,239,302,239,303,302,239,240,303,240,304,303,240,241,304,241,305,304,241,242,305,242,306,305,242,243,306,243,307,306,243,244,307,244,308,307,244,245,308,245,309,308,245,246,309,246,310,309,246,247,310,247,311,310,247,248,311,248,312,311,248,249,312,249,313,312,249,250,313,250,314,313,250,251,314,251,315,314,251,252,315,252,316,315,252,253,316,253,317,316,253,254,317,254,318,317,254,255,318,255,319,318,255,256,319,256,320,319,256,193,320,193,257,320,257,258,321,258,322,321,258,259,322,259,323,322,259,260,323,260,324,323,260,261,324,261,325,324,261,262,325,262,326,325,262,263,326,263,327,326,263,264,327,264,328,327,264,265,328,265,329,328,265,266,329,266,330,329,266,267,330,267,331,330,267,268,331,268,332,331,268,269,332,269,333,332,269,270,333,270,334,333,270,271,334,271,335,334,271,272,335,272,336,335,272,273,336,273,337,336,273,274,337,274,338,337,274,275,338,275,339,338,275,276,339,276,340,339,276,277,340,277,341,340,277,278,341,278,342,341,278,279,342,279,343,342,279,280,343,280,344,343,280,281,344,281,345,344,281,282,345,282,346,345,282,283,346,283,347,346,283,284,347,284,348,347,284,285,348,285,349,348,285,286,349,286,350,349,286,287,350,287,351,350,287,288,351,288,352,351,288,289,352,289,353,352,289,290,353,290,354,353,290,291,354,291,355,354,291,292,355,292,356,355,292,293,356,293,357,356,293,294,357,294,358,357,294,295,358,295,359,358,295,296,359,296,360,359,296,297,360,297,361,360,297,298,361,298,362,361,298,299,362,299,363,362,299,300,363,300,364,363,300,301,364,301,365,364,301,302,365,302,366,365,302,303,366,303,367,366,303,304,367,304,368,367,304,305,368,305,369,368,305,306,369,306,370,369,306,307,370,307,371,370,307,308,371,308,372,371,308,309,372,309,373,372,309,310,373,310,374,373,310,311,374,311,375,374,311,312,375,312,376,375,312,313,376,313,377,376,313,314,377,314,378,377,314,315,378,315,379,378,315,316,379,316,380,379,316,317,380,317,381,380,317,318,381,318,382,381,318,319,382,319,383,382,319,320,383,320,384,383,320,257,384,257,321,384,321,322,385,322,386,385,322,323,386,323,387,386,323,324,387,324,388,387,324,325,388,325,389,388,325,326,389,326,390,389,326,327,390,327,391,390,327,328,391,328,392,391,328,329,392,329,393,392,329,330,393,330,394,393,330,331,394,331,395,394,331,332,395,332,396,395,332,333,396,333,397,396,333,334,397,334,398,397,334,335,398,335,399,398,335,336,399,336,400,399,336,337,400,337,401,400,337,338,401,338,402,401,338,339,402,339,403,402,339,340,403,340,404,403,340,341,404,341,405,404,341,342,405,342,406,405,342,343,406,343,407,406,343,344,407,344,408,407,344,345,408,345,409,408,345,346,409,346,410,409,346,347,410,347,411,410,347,348,411,348,412,411,348,349,412,349,413,412,349,350,413,350,414,413,350,351,414,351,415,414,351,352,415,352,416,415,352,353,416,353,417,416,353,354,417,354,418,417,354,355,418,355,419,418,355,356,419,356,420,419,356,357,420,357,421,420,357,358,421,358,422,421,358,359,422,359,423,422,359,360,423,360,424,423,360,361,424,361,425,424,361,362,425,362,426,425,362,363,426,363,427,426,363,364,427,364,428,427,364,365,428,365,429,428,365,366,429,366,430,429,366,367,430,367,431,430,367,368,431,368,432,431,368,369,432,369,433,432,369,370,433,370,434,433,370,371,434,371,435,434,371,372,435,372,436,435,372,373,436,373,437,436,373,374,437,374,438,437,374,375,438,375,439,438,375,376,439,376,440,439,376,377,440,377,441,440,377,378,441,378,442,441,378,379,442,379,443,442,379,380,443,380,444,443,380,381,444,381,445,444,381,382,445,382,446,445,382,383,446,383,447,446,383,384,447,384,448,447,384,321,448,321,385,448,385,386,449,386,450,449,386,387,450,387,451,450,387,388,451,388,452,451,388,389,452,389,453,452,389,390,453,390,454,453,390,391,454,391,455,454,391,392,455,392,456,455,392,393,456,393,457,456,393,394,457,394,458,457,394,395,458,395,459,458,395,396,459,396,460,459,396,397,460,397,461,460,397,398,461,398,462,461,398,399,462,399,463,462,399,400,463,400,464,463,400,401,464,401,465,464,401,402,465,402,466,465,402,403,466,403,467,466,403,404,467,404,468,467,404,405,468,405,469,468,405,406,469,406,470,469,406,407,470,407,471,470,407,408,471,408,472,471,408,409,472,409,473,472,409,410,473,410,474,473,410,411,474,411,475,474,411,412,475,412,476,475,412,413,476,413,477,476,413,414,477,414,478,477,414,415,478,415,479,478,415,416,479,416,480,479,416,417,480,417,481,480,417,418,481,418,482,481,418,419,482,419,483,482,419,420,483,420,484,483,420,421,484,421,485,484,421,422,485,422,486,485,422,423,486,423,487,486,423,424,487,424,488,487,424,425,488,425,489,488,425,426,489,426,490,489,426,427,490,427,491,490,427,428,491,428,492,491,428,429,492,429,493,492,429,430,493,430,494,493,430,431,494,431,495,494,431,432,495,432,496,495,432,433,496,433,497,496,433,434,497,434,498,497,434,435,498,435,499,498,435,436,499,436,500,499,436,437,500,437,501,500,437,438,501,438,502,501,438,439,502,439,503,502,439,440,503,440,504,503,440,441,504,441,505,504,441,442,505,442,506,505,442,443,506,443,507,506,443,444,507,444,508,507,444,445,508,445,509,508,445,446,509,446,510,509,446,447,510,447,511,510,447,448,511,448,512,511,448,385,512,385,449,512,513,519,514,519,520,514,514,520,515,520,521,515,515,521,516,521,522,516,516,522,517,522,523,517,517,523,518,523,524,518,518,524,513,524,519,513,519,525,520,525,526,520,520,526,521,526,527,521,521,527,522,527,528,522,522,528,523,528,529,523,523,529,524,529,530,524,524,530,519,530,525,519,525,531,526,531,532,526,526,532,527,532,533,527,527,533,528,533,534,528,528,534,529,534,535,529,529,535,530,535,536,530,530,536,525,536,531,525,531,537,532,537,538,532,532,538,533,538,539,533,533,539,534,539,540,534,534,540,535,540,541,535,535,541,536,541,542,536,536,542,531,542,537,531,537,543,538,543,544,538,538,544,539,544,545,539,539,545,540,545,546,540,540,546,541,546,547,541,541,547,542,547,548,542,542,548,537,548,543,537,543,549,544,549,550,544,544,550,545,550,551,545,545,551,546,551,552,546,546,552,547,552,553,547,547,553,548,553,554,548,548,554,543,554,549,543,549,555,550,555,556,550,550,556,551,556,557,551,551,557,552,557,558,552,552,558,553,558,559,553,553,559,554,559,560,554,554,560,549,560,555,549,555,561,556,561,562,556,556,562,557,562,563,557,557,563,558,563,564,558,558,564,559,564,565,559,559,565,560,565,566,560,560,566,555,566,561,555,561,567,562,567,568,562,562,568,563,568,569,563,563,569,564,569,570,564,564,570,565,570,571,565,565,571,566,571,572,566,566,572,561,572,567,561,567,573,568,573,574,568,568,574,569,574,575,569,569,575,570,575,576,570,570,576,571,576,577,571,571,577,572,577,578,572,572,578,567,578,573,567,573,579,574,579,580,574,574,580,575,580,581,575,575,581,576,581,582,576,576,582,577,582,583,577,577,583,578,583,584,578,578,584,573,584,579,573,579,585,580,585,586,580,580,586,581,586,587,581,581,587,582,587,588,582,582,588,583,588,589,583,583,589,584,589,590,584,584,590,579,590,585,579,585,591,586,591,592,586,586,592,587,592,593,587,587,593,588,593,594,588,588,594,589,594,595,589,589,595,590,595,596,590,590,596,585,596,591,585,591,597,592,597,598,592,592,598,593,598,599,593,593,599,594,599,600,594,594,600,595,600,601,595,595,601,596,601,602,596,596,602,591,602,597,591,597,603,598,603,604,598,598,604,599,604,605,599,599,605,600,605,606,600,600,606,601,606,607,601,601,607,602,607,608,602,602,608,597,608,603,597,603,609,604,609,610,604,604,610,605,610,611,605,605,611,606,611,612,606,606,612,607,612,613,607,607,613,608,613,614,608,608,614,603,614,609,603,609,615,610,615,616,610,610,616,611,616,617,611,611,617,612,617,618,612,612,618,613,618,619,613,613,619,614,619,620,614,614,620,609,620,615,609,615,621,616,621,622,616,616,622,617,622,623,617,617,623,618,623,624,618,618,624,619,624,625,619,619,625,620,625,626,620,620,626,615,626,621,615,621,627,622,627,628,622,622,628,623,628,629,623,623,629,624,629,630,624,624,630,625,630,631,625,625,631,626,631,632,626,626,632,621,632,627,621,627,633,628,633,634,628,628,634,629,634,635,629,629,635,630,635,636,630,630,636,631,636,637,631,631,637,632,637,638,632,632,638,627,638,633,627,633,639,634,639,640,634,634,640,635,640,641,635,635,641,636,641,642,636,636,642,637,642,643,637,637,643,638,643,644,638,638,644,633,644,639,633,639,645,640,645,646,640,640,646,641,646,647,641,641,647,642,647,648,642,642,648,643,648,649,643,643,649,644,649,650,644,644,650,639,650,645,639,645,651,646,651,652,646,646,652,647,652,653,647,647,653,648,653,654,648,648,654,649,654,655,649,649,655,650,655,656,650,650,656,645,656,651,645,651,657,652,657,658,652,652,658,653,658,659,653,653,659,654,659,660,654,654,660,655,660,661,655,655,661,656,661,662,656,656,662,651,662,657,651,657,663,658,663,664,658,658,664,659,664,665,659,659,665,660,665,666,660,660,666,661,666,667,661,661,667,662,667,668,662,662,668,657,668,663,657,663,669,664,669,670,664,664,670,665,670,671,665,665,671,666,671,672,666,666,672,667,672,673,667,667,673,668,673,674,668,668,674,663,674,669,663,669,675,670,675,676,670,670,676,671,676,677,671,671,677,672,677,678,672,672,678,673,678,679,673,673,679,674,679,680,674,674,680,669,680,675,669,675,681,676,681,682,676,676,682,677,682,683,677,677,683,678,683,684,678,678,684,679,684,685,679,679,685,680,685,686,680,680,686,675,686,681,675,681,687,682,687,688,682,682,688,683,688,689,683,683,689,684,689,690,684,684,690,685,690,691,685,685,691,686,691,692,686,686,692,681,692,687,681,687,693,688,693,694,688,688,694,689,694,695,689,689,695,690,695,696,690,690,696,691,696,697,691,691,697,692,697,698,692,692,698,687,698,693,687,693,699,694,699,700,694,694,700,695,700,701,695,695,701,696,701,702,696,696,702,697,702,703,697,697,703,698,703,704,698,698,704,693,704,699,693,699,513,700,513,514,700,700,514,701,514,515,701,701,515,702,515,516,702,702,516,703,516,517,703,703,517,704,517,518,704,704,518,699,518,513,699,705,711,706,711,712,706,706,712,707,712,713,707,707,713,708,713,714,708,708,714,709,714,715,709,709,715,710,715,716,710,710,716,705,716,711,705,711,717,712,717,718,712,712,718,713,718,719,713,713,719,714,719,720,714,714,720,715,720,721,715,715,721,716,721,722,716,716,722,711,722,717,711,717,723,718,723,724,718,718,724,719,724,725,719,719,725,720,725,726,720,720,726,721,726,727,721,721,727,722,727,728,722,722,728,717,728,723,717,723,729,724,729,730,724,724,730,725,730,731,725,725,731,726,731,732,726,726,732,727,732,733,727,727,733,728,733,734,728,728,734,723,734,729,723,729,735,730,735,736,730,730,736,731,736,737,731,731,737,732,737,738,732,732,738,733,738,739,733,733,739,734,739,740,734,734,740,729,740,735,729,735,741,736,741,742,736,736,742,737,742,743,737,737,743,738,743,744,738,738,744,739,744,745,739,739,745,740,745,746,740,740,746,735,746,741,735,741,747,742,747,748,742,742,748,743,748,749,743,743,749,744,749,750,744,744,750,745,750,751,745,745,751,746,751,752,746,746,752,741,752,747,741,747,753,748,753,754,748,748,754,749,754,755,749,749,755,750,755,756,750,750,756,751,756,757,751,751,757,752,757,758,752,752,758,747,758,753,747,753,759,754,759,760,754,754,760,755,760,761,755,755,761,756,761,762,756,756,762,757,762,763,757,757,763,758,763,764,758,758,764,753,764,759,753,759,765,760,765,766,760,760,766,761,766,767,761,761,767,762,767,768,762,762,768,763,768,769,763,763,769,764,769,770,764,764,770,759,770,765,759,765,771,766,771,772,766,766,772,767,772,773,767,767,773,768,773,774,768,768,774,769,774,775,769,769,775,770,775,776,770,770,776,765,776,771,765,771,777,772,777,778,772,772,778,773,778,779,773,773,779,774,779,780,774,774,780,775,780,781,775,775,781,776,781,782,776,776,782,771,782,777,771,777,783,778,783,784,778,778,784,779,784,785,779,779,785,780,785,786,780,780,786,781,786,787,781,781,787,782,787,788,782,782,788,777,788,783,777,783,789,784,789,790,784,784,790,785,790,791,785,785,791,786,791,792,786,786,792,787,792,793,787,787,793,788,793,794,788,788,794,783,794,789,783,789,795,790,795,796,790,790,796,791,796,797,791,791,797,792,797,798,792,792,798,793,798,799,793,793,799,794,799,800,794,794,800,789,800,795,789,795,801,796,801,802,796,796,802,797,802,803,797,797,803,798,803,804,798,798,804,799,804,805,799,799,805,800,805,806,800,800,806,795,806,801,795,801,807,802,807,808,802,802,808,803,808,809,803,803,809,804,809,810,804,804,810,805,810,811,805,805,811,806,811,812,806,806,812,801,812,807,801,807,813,808,813,814,808,808,814,809,814,815,809,809,815,810,815,816,810,810,816,811,816,817,811,811,817,812,817,818,812,812,818,807,818,813,807,813,819,814,819,820,814,814,820,815,820,821,815,815,821,816,821,822,816,816,822,817,822,823,817,817,823,818,823,824,818,818,824,813,824,819,813,819,825,820,825,826,820,820,826,821,826,827,821,821,827,822,827,828,822,822,828,823,828,829,823,823,829,824,829,830,824,824,830,819,830,825,819,825,831,826,831,832,826,826,832,827,832,833,827,827,833,828,833,834,828,828,834,829,834,835,829,829,835,830,835,836,830,830,836,825,836,831,825,831,837,832,837,838,832,832,838,833,838,839,833,833,839,834,839,840,834,834,840,835,840,841,835,835,841,836,841,842,836,836,842,831,842,837,831,837,843,838,843,844,838,838,844,839,844,845,839,839,845,840,845,846,840,840,846,841,846,847,841,841,847,842,847,848,842,842,848,837,848,843,837,843,849,844,849,850,844,844,850,845,850,851,845,845,851,846,851,852,846,846,852,847,852,853,847,847,853,848,853,854,848,848,854,843,854,849,843,849,855,850,855,856,850,850,856,851,856,857,851,851,857,852,857,858,852,852,858,853,858,859,853,853,859,854,859,860,854,854,860,849,860,855,849,855,861,856,861,862,856,856,862,857,862,863,857,857,863,858,863,864,858,858,864,859,864,865,859,859,865,860,865,866,860,860,866,855,866,861,855,861,867,862,867,868,862,862,868,863,868,869,863,863,869,864,869,870,864,864,870,865,870,871,865,865,871,866,871,872,866,866,872,861,872,867,861,867,873,868,873,874,868,868,874,869,874,875,869,869,875,870,875,876,870,870,876,871,876,877,871,871,877,872,877,878,872,872,878,867,878,873,867,873,879,874,879,880,874,874,880,875,880,881,875,875,881,876,881,882,876,876,882,877,882,883,877,877,883,878,883,884,878,878,884,873,884,879,873,879,885,880,885,886,880,880,886,881,886,887,881,881,887,882,887,888,882,882,888,883,888,889,883,883,889,884,889,890,884,884,890,879,890,885,879,885,891,886,891,892,886,886,892,887,892,893,887,887,893,888,893,894,888,888,894,889,894,895,889,889,895,890,895,896,890,890,896,885,896,891,885,891,705,892,705,706,892,892,706,893,706,707,893,893,707,894,707,708,894,894,708,895,708,709,895,895,709,896,709,710,896,896,710,891,710,705,891,897,903,898,903,904,898,898,904,899,904,905,899,899,905,900,905,906,900,900,906,901,906,907,901,901,907,902,907,908,902,902,908,897,908,903,897,903,909,904,909,910,904,904,910,905,910,911,905,905,911,906,911,912,906,906,912,907,912,913,907,907,913,908,913,914,908,908,914,903,914,909,903,909,915,910,915,916,910,910,916,911,916,917,911,911,917,912,917,918,912,912,918,913,918,919,913,913,919,914,919,920,914,914,920,909,920,915,909,915,921,916,921,922,916,916,922,917,922,923,917,917,923,918,923,924,918,918,924,919,924,925,919,919,925,920,925,926,920,920,926,915,926,921,915,921,927,922,927,928,922,922,928,923,928,929,923,923,929,924,929,930,924,924,930,925,930,931,925,925,931,926,931,932,926,926,932,921,932,927,921,927,933,928,933,934,928,928,934,929,934,935,929,929,935,930,935,936,930,930,936,931,936,937,931,931,937,932,937,938,932,932,938,927,938,933,927,933,939,934,939,940,934,934,940,935,940,941,935,935,941,936,941,942,936,936,942,937,942,943,937,937,943,938,943,944,938,938,944,933,944,939,933,939,945,940,945,946,940,940,946,941,946,947,941,941,947,942,947,948,942,942,948,943,948,949,943,943,949,944,949,950,944,944,950,939,950,945,939,945,951,946,951,952,946,946,952,947,952,953,947,947,953,948,953,954,948,948,954,949,954,955,949,949,955,950,955,956,950,950,956,945,956,951,945,951,957,952,957,958,952,952,958,953,958,959,953,953,959,954,959,960,954,954,960,955,960,961,955,955,961,956,961,962,956,956,962,951,962,957,951,957,963,958,963,964,958,958,964,959,964,965,959,959,965,960,965,966,960,960,966,961,966,967,961,961,967,962,967,968,962,962,968,957,968,963,957,963,969,964,969,970,964,964,970,965,970,971,965,965,971,966,971,972,966,966,972,967,972,973,967,967,973,968,973,974,968,968,974,963,974,969,963,969,975,970,975,976,970,970,976,971,976,977,971,971,977,972,977,978,972,972,978,973,978,979,973,973,979,974,979,980,974,974,980,969,980,975,969,975,981,976,981,982,976,976,982,977,982,983,977,977,983,978,983,984,978,978,984,979,984,985,979,979,985,980,985,986,980,980,986,975,986,981,975,981,987,982,987,988,982,982,988,983,988,989,983,983,989,984,989,990,984,984,990,985,990,991,985,985,991,986,991,992,986,986,992,981,992,987,981,987,993,988,993,994,988,988,994,989,994,995,989,989,995,990,995,996,990,990,996,991,996,997,991,991,997,992,997,998,992,992,998,987,998,993,987,993,999,994,999,1000,994,994,1000,995,1000,1001,995,995,1001,996,1001,1002,996,996,1002,997,1002,1003,997,997,1003,998,1003,1004,998,998,1004,993,1004,999,993,999,1005,1000,1005,1006,1000,1000,1006,1001,1006,1007,1001,1001,1007,1002,1007,1008,1002,1002,1008,1003,1008,1009,1003,1003,1009,1004,1009,1010,1004,1004,1010,999,1010,1005,999,1005,1011,1006,1011,1012,1006,1006,1012,1007,1012,1013,1007,1007,1013,1008,1013,1014,1008,1008,1014,1009,1014,1015,1009,1009,1015,1010,1015,1016,1010,1010,1016,1005,1016,1011,1005,1011,1017,1012,1017,1018,1012,1012,1018,1013,1018,1019,1013,1013,1019,1014,1019,1020,1014,1014,1020,1015,1020,1021,1015,1015,1021,1016,1021,1022,1016,1016,1022,1011,1022,1017,1011,1017,1023,1018,1023,1024,1018,1018,1024,1019,1024,1025,1019,1019,1025,1020,1025,1026,1020,1020,1026,1021,1026,1027,1021,1021,1027,1022,1027,1028,1022,1022,1028,1017,1028,1023,1017,1023,1029,1024,1029,1030,1024,1024,1030,1025,1030,1031,1025,1025,1031,1026,1031,1032,1026,1026,1032,1027,1032,1033,1027,1027,1033,1028,1033,1034,1028,1028,1034,1023,1034,1029,1023,1029,1035,1030,1035,1036,1030,1030,1036,1031,1036,1037,1031,1031,1037,1032,1037,1038,1032,1032,1038,1033,1038,1039,1033,1033,1039,1034,1039,1040,1034,1034,1040,1029,1040,1035,1029,1035,1041,1036,1041,1042,1036,1036,1042,1037,1042,1043,1037,1037,1043,1038,1043,1044,1038,1038,1044,1039,1044,1045,1039,1039,1045,1040,1045,1046,1040,1040,1046,1035,1046,1041,1035,1041,1047,1042,1047,1048,1042,1042,1048,1043,1048,1049,1043,1043,1049,1044,1049,1050,1044,1044,1050,1045,1050,1051,1045,1045,1051,1046,1051,1052,1046,1046,1052,1041,1052,1047,1041,1047,1053,1048,1053,1054,1048,1048,1054,1049,1054,1055,1049,1049,1055,1050,1055,1056,1050,1050,1056,1051,1056,1057,1051,1051,1057,1052,1057,1058,1052,1052,1058,1047,1058,1053,1047,1053,1059,1054,1059,1060,1054,1054,1060,1055,1060,1061,1055,1055,1061,1056,1061,1062,1056,1056,1062,1057,1062,1063,1057,1057,1063,1058,1063,1064,1058,1058,1064,1053,1064,1059,1053,1059,1065,1060,1065,1066,1060,1060,1066,1061,1066,1067,1061,1061,1067,1062,1067,1068,1062,1062,1068,1063,1068,1069,1063,1063,1069,1064,1069,1070,1064,1064,1070,1059,1070,1065,1059,1065,1071,1066,1071,1072,1066,1066,1072,1067,1072,1073,1067,1067,1073,1068,1073,1074,1068,1068,1074,1069,1074,1075,1069,1069,1075,1070,1075,1076,1070,1070,1076,1065,1076,1071,1065,1071,1077,1072,1077,1078,1072,1072,1078,1073,1078,1079,1073,1073,1079,1074,1079,1080,1074,1074,1080,1075,1080,1081,1075,1075,1081,1076,1081,1082,1076,1076,1082,1071,1082,1077,1071,1077,1083,1078,1083,1084,1078,1078,1084,1079,1084,1085,1079,1079,1085,1080,1085,1086,1080,1080,1086,1081,1086,1087,1081,1081,1087,1082,1087,1088,1082,1082,1088,1077,1088,1083,1077,1083,897,1084,897,898,1084,1084,898,1085,898,899,1085,1085,899,1086,899,900,1086,1086,900,1087,900,901,1087,1087,901,1088,901,902,1088,1088,902,1083,902,897,1083,1089,1095,1090,1095,1096,1090,1090,1096,1091,1096,1097,1091,1091,1097,1092,1097,1098,1092,1092,1098,1093,1098,1099,1093,1093,1099,1094,1099,1100,1094,1094,1100,1089,1100,1095,1089,1095,1101,1096,1101,1102,1096,1096,1102,1097,1102,1103,1097,1097,1103,1098,1103,1104,1098,1098,1104,1099,1104,1105,1099,1099,1105,1100,1105,1106,1100,1100,1106,1095,1106,1101,1095,1101,1107,1102,1107,1108,1102,1102,1108,1103,1108,1109,1103,1103,1109,1104,1109,1110,1104,1104,1110,1105,1110,1111,1105,1105,1111,1106,1111,1112,1106,1106,1112,1101,1112,1107,1101,1107,1113,1108,1113,1114,1108,1108,1114,1109,1114,1115,1109,1109,1115,1110,1115,1116,1110,1110,1116,1111,1116,1117,1111,1111,1117,1112,1117,1118,1112,1112,1118,1107,1118,1113,1107,1113,1119,1114,1119,1120,1114,1114,1120,1115,1120,1121,1115,1115,1121,1116,1121,1122,1116,1116,1122,1117,1122,1123,1117,1117,1123,1118,1123,1124,1118,1118,1124,1113,1124,1119,1113,1119,1125,1120,1125,1126,1120,1120,1126,1121,1126,1127,1121,1121,1127,1122,1127,1128,1122,1122,1128,1123,1128,1129,1123,1123,1129,1124,1129,1130,1124,1124,1130,1119,1130,1125,1119,1125,1131,1126,1131,1132,1126,1126,1132,1127,1132,1133,1127,1127,1133,1128,1133,1134,1128,1128,1134,1129,1134,1135,1129,1129,1135,1130,1135,1136,1130,1130,1136,1125,1136,1131,1125,1131,1137,1132,1137,1138,1132,1132,1138,1133,1138,1139,1133,1133,1139,1134,1139,1140,1134,1134,1140,1135,1140,1141,1135,1135,1141,1136,1141,1142,1136,1136,1142,1131,1142,1137,1131,1137,1143,1138,1143,1144,1138,1138,1144,1139,1144,1145,1139,1139,1145,1140,1145,1146,1140,1140,1146,1141,1146,1147,1141,1141,1147,1142,1147,1148,1142,1142,1148,1137,1148,1143,1137,1143,1149,1144,1149,1150,1144,1144,1150,1145,1150,1151,1145,1145,1151,1146,1151,1152,1146,1146,1152,1147,1152,1153,1147,1147,1153,1148,1153,1154,1148,1148,1154,1143,1154,1149,1143,1149,1155,1150,1155,1156,1150,1150,1156,1151,1156,1157,1151,1151,1157,1152,1157,1158,1152,1152,1158,1153,1158,1159,1153,1153,1159,1154,1159,1160,1154,1154,1160,1149,1160,1155,1149,1155,1161,1156,1161,1162,1156,1156,1162,1157,1162,1163,1157,1157,1163,1158,1163,1164,1158,1158,1164,1159,1164,1165,1159,1159,1165,1160,1165,1166,1160,1160,1166,1155,1166,1161,1155,1161,1167,1162,1167,1168,1162,1162,1168,1163,1168,1169,1163,1163,1169,1164,1169,1170,1164,1164,1170,1165,1170,1171,1165,1165,1171,1166,1171,1172,1166,1166,1172,1161,1172,1167,1161,1167,1173,1168,1173,1174,1168,1168,1174,1169,1174,1175,1169,1169,1175,1170,1175,1176,1170,1170,1176,1171,1176,1177,1171,1171,1177,1172,1177,1178,1172,1172,1178,1167,1178,1173,1167,1173,1179,1174,1179,1180,1174,1174,1180,1175,1180,1181,1175,1175,1181,1176,1181,1182,1176,1176,1182,1177,1182,1183,1177,1177,1183,1178,1183,1184,1178,1178,1184,1173,1184,1179,1173,1179,1185,1180,1185,1186,1180,1180,1186,1181,1186,1187,1181,1181,1187,1182,1187,1188,1182,1182,1188,1183,1188,1189,1183,1183,1189,1184,1189,1190,1184,1184,1190,1179,1190,1185,1179,1185,1191,1186,1191,1192,1186,1186,1192,1187,1192,1193,1187,1187,1193,1188,1193,1194,1188,1188,1194,1189,1194,1195,1189,1189,1195,1190,1195,1196,1190,1190,1196,1185,1196,1191,1185,1191,1197,1192,1197,1198,1192,1192,1198,1193,1198,1199,1193,1193,1199,1194,1199,1200,1194,1194,1200,1195,1200,1201,1195,1195,1201,1196,1201,1202,1196,1196,1202,1191,1202,1197,1191,1197,1203,1198,1203,1204,1198,1198,1204,1199,1204,1205,1199,1199,1205,1200,1205,1206,1200,1200,1206,1201,1206,1207,1201,1201,1207,1202,1207,1208,1202,1202,1208,1197,1208,1203,1197,1203,1209,1204,1209,1210,1204,1204,1210,1205,1210,1211,1205,1205,1211,1206,1211,1212,1206,1206,1212,1207,1212,1213,1207,1207,1213,1208,1213,1214,1208,1208,1214,1203,1214,1209,1203,1209,1215,1210,1215,1216,1210,1210,1216,1211,1216,1217,1211,1211,1217,1212,1217,1218,1212,1212,1218,1213,1218,1219,1213,1213,1219,1214,1219,1220,1214,1214,1220,1209,1220,1215,1209,1215,1221,1216,1221,1222,1216,1216,1222,1217,1222,1223,1217,1217,1223,1218,1223,1224,1218,1218,1224,1219,1224,1225,1219,1219,1225,1220,1225,1226,1220,1220,1226,1215,1226,1221,1215,1221,1227,1222,1227,1228,1222,1222,1228,1223,1228,1229,1223,1223,1229,1224,1229,1230,1224,1224,1230,1225,1230,1231,1225,1225,1231,1226,1231,1232,1226,1226,1232,1221,1232,1227,1221,1227,1233,1228,1233,1234,1228,1228,1234,1229,1234,1235,1229,1229,1235,1230,1235,1236,1230,1230,1236,1231,1236,1237,1231,1231,1237,1232,1237,1238,1232,1232,1238,1227,1238,1233,1227,1233,1239,1234,1239,1240,1234,1234,1240,1235,1240,1241,1235,1235,1241,1236,1241,1242,1236,1236,1242,1237,1242,1243,1237,1237,1243,1238,1243,1244,1238,1238,1244,1233,1244,1239,1233,1239,1245,1240,1245,1246,1240,1240,1246,1241,1246,1247,1241,1241,1247,1242,1247,1248,1242,1242,1248,1243,1248,1249,1243,1243,1249,1244,1249,1250,1244,1244,1250,1239,1250,1245,1239,1245,1251,1246,1251,1252,1246,1246,1252,1247,1252,1253,1247,1247,1253,1248,1253,1254,1248,1248,1254,1249,1254,1255,1249,1249,1255,1250,1255,1256,1250,1250,1256,1245,1256,1251,1245,1251,1257,1252,1257,1258,1252,1252,1258,1253,1258,1259,1253,1253,1259,1254,1259,1260,1254,1254,1260,1255,1260,1261,1255,1255,1261,1256,1261,1262,1256,1256,1262,1251,1262,1257,1251,1257,1263,1258,1263,1264,1258,1258,1264,1259,1264,1265,1259,1259,1265,1260,1265,1266,1260,1260,1266,1261,1266,1267,1261,1261,1267,1262,1267,1268,1262,1262,1268,1257,1268,1263,1257,1263,1269,1264,1269,1270,1264,1264,1270,1265,1270,1271,1265,1265,1271,1266,1271,1272,1266,1266,1272,1267,1272,1273,1267,1267,1273,1268,1273,1274,1268,1268,1274,1263,1274,1269,1263,1269,1275,1270,1275,1276,1270,1270,1276,1271,1276,1277,1271,1271,1277,1272,1277,1278,1272,1272,1278,1273,1278,1279,1273,1273,1279,1274,1279,1280,1274,1274,1280,1269,1280,1275,1269,1275,1089,1276,1089,1090,1276,1276,1090,1277,1090,1091,1277,1277,1091,1278,1091,1092,1278,1278,1092,1279,1092,1093,1279,1279,1093,1280,1093,1094,1280,1280,1094,1275,1094,1089,1275,1281,1287,1282,1287,1288,1282,1282,1288,1283,1288,1289,1283,1283,1289,1284,1289,1290,1284,1284,1290,1285,1290,1291,1285,1285,1291,1286,1291,1292,1286,1286,1292,1281,1292,1287,1281,1287,1293,1288,1293,1294,1288,1288,1294,1289,1294,1295,1289,1289,1295,1290,1295,1296,1290,1290,1296,1291,1296,1297,1291,1291,1297,1292,1297,1298,1292,1292,1298,1287,1298,1293,1287,1293,1299,1294,1299,1300,1294,1294,1300,1295,1300,1301,1295,1295,1301,1296,1301,1302,1296,1296,1302,1297,1302,1303,1297,1297,1303,1298,1303,1304,1298,1298,1304,1293,1304,1299,1293,1299,1305,1300,1305,1306,1300,1300,1306,1301,1306,1307,1301,1301,1307,1302,1307,1308,1302,1302,1308,1303,1308,1309,1303,1303,1309,1304,1309,1310,1304,1304,1310,1299,1310,1305,1299,1305,1311,1306,1311,1312,1306,1306,1312,1307,1312,1313,1307,1307,1313,1308,1313,1314,1308,1308,1314,1309,1314,1315,1309,1309,1315,1310,1315,1316,1310,1310,1316,1305,1316,1311,1305,1311,1317,1312,1317,1318,1312,1312,1318,1313,1318,1319,1313,1313,1319,1314,1319,1320,1314,1314,1320,1315,1320,1321,1315,1315,1321,1316,1321,1322,1316,1316,1322,1311,1322,1317,1311,1317,1323,1318,1323,1324,1318,1318,1324,1319,1324,1325,1319,1319,1325,1320,1325,1326,1320,1320,1326,1321,1326,1327,1321,1321,1327,1322,1327,1328,1322,1322,1328,1317,1328,1323,1317,1323,1329,1324,1329,1330,1324,1324,1330,1325,1330,1331,1325,1325,1331,1326,1331,1332,1326,1326,1332,1327,1332,1333,1327,1327,1333,1328,1333,1334,1328,1328,1334,1323,1334,1329,1323,1329,1335,1330,1335,1336,1330,1330,1336,1331,1336,1337,1331,1331,1337,1332,1337,1338,1332,1332,1338,1333,1338,1339,1333,1333,1339,1334,1339,1340,1334,1334,1340,1329,1340,1335,1329,1335,1341,1336,1341,1342,1336,1336,1342,1337,1342,1343,1337,1337,1343,1338,1343,1344,1338,1338,1344,1339,1344,1345,1339,1339,1345,1340,1345,1346,1340,1340,1346,1335,1346,1341,1335,1341,1347,1342,1347,1348,1342,1342,1348,1343,1348,1349,1343,1343,1349,1344,1349,1350,1344,1344,1350,1345,1350,1351,1345,1345,1351,1346,1351,1352,1346,1346,1352,1341,1352,1347,1341,1347,1353,1348,1353,1354,1348,1348,1354,1349,1354,1355,1349,1349,1355,1350,1355,1356,1350,1350,1356,1351,1356,1357,1351,1351,1357,1352,1357,1358,1352,1352,1358,1347,1358,1353,1347,1353,1359,1354,1359,1360,1354,1354,1360,1355,1360,1361,1355,1355,1361,1356,1361,1362,1356,1356,1362,1357,1362,1363,1357,1357,1363,1358,1363,1364,1358,1358,1364,1353,1364,1359,1353,1359,1365,1360,1365,1366,1360,1360,1366,1361,1366,1367,1361,1361,1367,1362,1367,1368,1362,1362,1368,1363,1368,1369,1363,1363,1369,1364,1369,1370,1364,1364,1370,1359,1370,1365,1359,1365,1371,1366,1371,1372,1366,1366,1372,1367,1372,1373,1367,1367,1373,1368,1373,1374,1368,1368,1374,1369,1374,1375,1369,1369,1375,1370,1375,1376,1370,1370,1376,1365,1376,1371,1365,1371,1377,1372,1377,1378,1372,1372,1378,1373,1378,1379,1373,1373,1379,1374,1379,1380,1374,1374,1380,1375,1380,1381,1375,1375,1381,1376,1381,1382,1376,1376,1382,1371,1382,1377,1371,1377,1383,1378,1383,1384,1378,1378,1384,1379,1384,1385,1379,1379,1385,1380,1385,1386,1380,1380,1386,1381,1386,1387,1381,1381,1387,1382,1387,1388,1382,1382,1388,1377,1388,1383,1377,1383,1389,1384,1389,1390,1384,1384,1390,1385,1390,1391,1385,1385,1391,1386,1391,1392,1386,1386,1392,1387,1392,1393,1387,1387,1393,1388,1393,1394,1388,1388,1394,1383,1394,1389,1383,1389,1395,1390,1395,1396,1390,1390,1396,1391,1396,1397,1391,1391,1397,1392,1397,1398,1392,1392,1398,1393,1398,1399,1393,1393,1399,1394,1399,1400,1394,1394,1400,1389,1400,1395,1389,1395,1401,1396,1401,1402,1396,1396,1402,1397,1402,1403,1397,1397,1403,1398,1403,1404,1398,1398,1404,1399,1404,1405,1399,1399,1405,1400,1405,1406,1400,1400,1406,1395,1406,1401,1395,1401,1407,1402,1407,1408,1402,1402,1408,1403,1408,1409,1403,1403,1409,1404,1409,1410,1404,1404,1410,1405,1410,1411,1405,1405,1411,1406,1411,1412,1406,1406,1412,1401,1412,1407,1401,1407,1413,1408,1413,1414,1408,1408,1414,1409,1414,1415,1409,1409,1415,1410,1415,1416,1410,1410,1416,1411,1416,1417,1411,1411,1417,1412,1417,1418,1412,1412,1418,1407,1418,1413,1407,1413,1419,1414,1419,1420,1414,1414,1420,1415,1420,1421,1415,1415,1421,1416,1421,1422,1416,1416,1422,1417,1422,1423,1417,1417,1423,1418,1423,1424,1418,1418,1424,1413,1424,1419,1413,1419,1425,1420,1425,1426,1420,1420,1426,1421,1426,1427,1421,1421,1427,1422,1427,1428,1422,1422,1428,1423,1428,1429,1423,1423,1429,1424,1429,1430,1424,1424,1430,1419,1430,1425,1419,1425,1431,1426,1431,1432,1426,1426,1432,1427,1432,1433,1427,1427,1433,1428,1433,1434,1428,1428,1434,1429,1434,1435,1429,1429,1435,1430,1435,1436,1430,1430,1436,1425,1436,1431,1425,1431,1437,1432,1437,1438,1432,1432,1438,1433,1438,1439,1433,1433,1439,1434,1439,1440,1434,1434,1440,1435,1440,1441,1435,1435,1441,1436,1441,1442,1436,1436,1442,1431,1442,1437,1431,1437,1443,1438,1443,1444,1438,1438,1444,1439,1444,1445,1439,1439,1445,1440,1445,1446,1440,1440,1446,1441,1446,1447,1441,1441,1447,1442,1447,1448,1442,1442,1448,1437,1448,1443,1437,1443,1449,1444,1449,1450,1444,1444,1450,1445,1450,1451,1445,1445,1451,1446,1451,1452,1446,1446,1452,1447,1452,1453,1447,1447,1453,1448,1453,1454,1448,1448,1454,1443,1454,1449,1443,1449,1455,1450,1455,1456,1450,1450,1456,1451,1456,1457,1451,1451,1457,1452,1457,1458,1452,1452,1458,1453,1458,1459,1453,1453,1459,1454,1459,1460,1454,1454,1460,1449,1460,1455,1449,1455,1461,1456,1461,1462,1456,1456,1462,1457,1462,1463,1457,1457,1463,1458,1463,1464,1458,1458,1464,1459,1464,1465,1459,1459,1465,1460,1465,1466,1460,1460,1466,1455,1466,1461,1455,1461,1467,1462,1467,1468,1462,1462,1468,1463,1468,1469,1463,1463,1469,1464,1469,1470,1464,1464,1470,1465,1470,1471,1465,1465,1471,1466,1471,1472,1466,1466,1472,1461,1472,1467,1461,1467,1281,1468,1281,1282,1468,1468,1282,1469,1282,1283,1469,1469,1283,1470,1283,1284,1470,1470,1284,1471,1284,1285,1471,1471,1285,1472,1285,1286,1472,1472,1286,1467,1286,1281,1467,1497,1474,1473,1497,1498,1474,1498,1475,1474,1498,1499,1475,1499,1476,1475,1499,1500,1476,1500,1477,1476,1500,1501,1477,1501,1478,1477,1501,1502,1478,1502,1479,1478,1502,1503,1479,1503,1480,1479,1503,1504,1480,1504,1481,1480,1504,1505,1481,1505,1482,1481,1505,1506,1482,1506,1483,1482,1506,1507,1483,1507,1484,1483,1507,1508,1484,1508,1485,1484,1508,1509,1485,1509,1486,1485,1509,1510,1486,1510,1487,1486,1510,1511,1487,1511,1488,1487,1511,1512,1488,1512,1489,1488,1512,1513,1489,1513,1490,1489,1513,1514,1490,1514,1491,1490,1514,1515,1491,1515,1492,1491,1515,1516,1492,1516,1493,1492,1516,1517,1493,1517,1494,1493,1517,1518,1494,1518,1495,1494,1518,1519,1495,1519,1496,1495,1519,1520,1496,1520,1473,1496,1520,1497,1473,1521,1498,1497,1521,1522,1498,1522,1499,1498,1522,1523,1499,1523,1500,1499,1523,1524,1500,1524,1501,1500,1524,1525,1501,1525,1502,1501,1525,1526,1502,1526,1503,1502,1526,1527,1503,1527,1504,1503,1527,1528,1504,1528,1505,1504,1528,1529,1505,1529,1506,1505,1529,1530,1506,1530,1507,1506,1530,1531,1507,1531,1508,1507,1531,1532,1508,1532,1509,1508,1532,1533,1509,1533,1510,1509,1533,1534,1510,1534,1511,1510,1534,1535,1511,1535,1512,1511,1535,1536,1512,1536,1513,1512,1536,1537,1513,1537,1514,1513,1537,1538,1514,1538,1515,1514,1538,1539,1515,1539,1516,1515,1539,1540,1516,1540,1517,1516,1540,1541,1517,1541,1518,1517,1541,1542,1518,1542,1519,1518,1542,1543,1519,1543,1520,1519,1543,1544,1520,1544,1497,1520,1544,1521,1497,1545,1522,1521,1545,1546,1522,1546,1523,1522,1546,1547,1523,1547,1524,1523,1547,1548,1524,1548,1525,1524,1548,1549,1525,1549,1526,1525,1549,1550,1526,1550,1527,1526,1550,1551,1527,1551,1528,1527,1551,1552,1528,1552,1529,1528,1552,1553,1529,1553,1530,1529,1553,1554,1530,1554,1531,1530,1554,1555,1531,1555,1532,1531,1555,1556,1532,1556,1533,1532,1556,1557,1533,1557,1534,1533,1557,1558,1534,1558,1535,1534,1558,1559,1535,1559,1536,1535,1559,1560,1536,1560,1537,1536,1560,1561,1537,1561,1538,1537,1561,1562,1538,1562,1539,1538,1562,1563,1539,1563,1540,1539,1563,1564,1540,1564,1541,1540,1564,1565,1541,1565,1542,1541,1565,1566,1542,1566,1543,1542,1566,1567,1543,1567,1544,1543,1567,1568,1544,1568,1521,1544,1568,1545,1521,1569,1546,1545,1569,1570,1546,1570,1547,1546,1570,1571,1547,1571,1548,1547,1571,1572,1548,1572,1549,1548,1572,1573,1549,1573,1550,1549,1573,1574,1550,1574,1551,1550,1574,1575,1551,1575,1552,1551,1575,1576,1552,1576,1553,1552,1576,1577,1553,1577,1554,1553,1577,1578,1554,1578,1555,1554,1578,1579,1555,1579,1556,1555,1579,1580,1556,1580,1557,1556,1580,1581,1557,1581,1558,1557,1581,1582,1558,1582,1559,1558,1582,1583,1559,1583,1560,1559,1583,1584,1560,1584,1561,1560,1584,1585,1561,1585,1562,1561,1585,1586,1562,1586,1563,1562,1586,1587,1563,1587,1564,1563,1587,1588,1564,1588,1565,1564,1588,1589,1565,1589,1566,1565,1589,1590,1566,1590,1567,1566,1590,1591,1567,1591,1568,1567,1591,1592,1568,1592,1545,1568,1592,1569,1545,1593,1570,1569,1593,1594,1570,1594,1571,1570,1594,1595,1571,1595,1572,1571,1595,1596,1572,1596,1573,1572,1596,1597,1573,1597,1574,1573,1597,1598,1574,1598,1575,1574,1598,1599,1575,1599,1576,1575,1599,1600,1576,1600,1577,1576,1600,1601,1577,1601,1578,1577,1601,1602,1578,1602,1579,1578,1602,1603,1579,1603,1580,1579,1603,1604,1580,1604,1581,1580,1604,1605,1581,1605,1582,1581,1605,1606,1582,1606,1583,1582,1606,1607,1583,1607,1584,1583,1607,1608,1584,1608,1585,1584,1608,1609,1585,1609,1586,1585,1609,1610,1586,1610,1587,1586,1610,1611,1587,1611,1588,1587,1611,1612,1588,1612,1589,1588,1612,1613,1589,1613,1590,1589,1613,1614,1590,1614,1591,1590,1614,1615,1591,1615,1592,1591,1615,1616,1592,1616,1569,1592,1616,1593,1569,1617,1594,1593,1617,1618,1594,1618,1595,1594,1618,1619,1595,1619,1596,1595,1619,1620,1596,1620,1597,1596,1620,1621,1597,1621,1598,1597,1621,1622,1598,1622,1599,1598,1622,1623,1599,1623,1600,1599,1623,1624,1600,1624,1601,1600,1624,1625,1601,1625,1602,1601,1625,1626,1602,1626,1603,1602,1626,1627,1603,1627,1604,1603,1627,1628,1604,1628,1605,1604,1628,1629,1605,1629,1606,1605,1629,1630,1606,1630,1607,1606,1630,1631,1607,1631,1608,1607,1631,1632,1608,1632,1609,1608,1632,1633,1609,1633,1610,1609,1633,1634,1610,1634,1611,1610,1634,1635,1611,1635,1612,1611,1635,1636,1612,1636,1613,1612,1636,1637,1613,1637,1614,1613,1637,1638,1614,1638,1615,1614,1638,1639,1615,1639,1616,1615,1639,1640,1616,1640,1593,1616,1640,1617,1593,1641,1647,1642,1647,1648,1642,1642,1648,1643,1648,1649,1643,1643,1649,1644,1649,1650,1644,1644,1650,1645,1650,1651,1645,1645,1651,1646,1651,1652,1646,1646,1652,1641,1652,1647,1641,1647,1653,1648,1653,1654,1648,1648,1654,1649,1654,1655,1649,1649,1655,1650,1655,1656,1650,1650,1656,1651,1656,1657,1651,1651,1657,1652,1657,1658,1652,1652,1658,1647,1658,1653,1647,1653,1659,1654,1659,1660,1654,1654,1660,1655,1660,1661,1655,1655,1661,1656,1661,1662,1656,1656,1662,1657,1662,1663,1657,1657,1663,1658,1663,1664,1658,1658,1664,1653,1664,1659,1653,1659,1665,1660,1665,1666,1660,1660,1666,1661,1666,1667,1661,1661,1667,1662,1667,1668,1662,1662,1668,1663,1668,1669,1663,1663,1669,1664,1669,1670,1664,1664,1670,1659,1670,1665,1659,1665,1671,1666,1671,1672,1666,1666,1672,1667,1672,1673,1667,1667,1673,1668,1673,1674,1668,1668,1674,1669,1674,1675,1669,1669,1675,1670,1675,1676,1670,1670,1676,1665,1676,1671,1665,1671,1677,1672,1677,1678,1672,1672,1678,1673,1678,1679,1673,1673,1679,1674,1679,1680,1674,1674,1680,1675,1680,1681,1675,1675,1681,1676,1681,1682,1676,1676,1682,1671,1682,1677,1671,1677,1683,1678,1683,1684,1678,1678,1684,1679,1684,1685,1679,1679,1685,1680,1685,1686,1680,1680,1686,1681,1686,1687,1681,1681,1687,1682,1687,1688,1682,1682,1688,1677,1688,1683,1677,1683,1689,1684,1689,1690,1684,1684,1690,1685,1690,1691,1685,1685,1691,1686,1691,1692,1686,1686,1692,1687,1692,1693,1687,1687,1693,1688,1693,1694,1688,1688,1694,1683,1694,1689,1683,1689,1695,1690,1695,1696,1690,1690,1696,1691,1696,1697,1691,1691,1697,1692,1697,1698,1692,1692,1698,1693,1698,1699,1693,1693,1699,1694,1699,1700,1694,1694,1700,1689,1700,1695,1689,1695,1701,1696,1701,1702,1696,1696,1702,1697,1702,1703,1697,1697,1703,1698,1703,1704,1698,1698,1704,1699,1704,1705,1699,1699,1705,1700,1705,1706,1700,1700,1706,1695,1706,1701,1695,1701,1707,1702,1707,1708,1702,1702,1708,1703,1708,1709,1703,1703,1709,1704,1709,1710,1704,1704,1710,1705,1710,1711,1705,1705,1711,1706,1711,1712,1706,1706,1712,1701,1712,1707,1701,1707,1713,1708,1713,1714,1708,1708,1714,1709,1714,1715,1709,1709,1715,1710,1715,1716,1710,1710,1716,1711,1716,1717,1711,1711,1717,1712,1717,1718,1712,1712,1718,1707,1718,1713,1707,1713,1719,1714,1719,1720,1714,1714,1720,1715,1720,1721,1715,1715,1721,1716,1721,1722,1716,1716,1722,1717,1722,1723,1717,1717,1723,1718,1723,1724,1718,1718,1724,1713,1724,1719,1713,1719,1725,1720,1725,1726,1720,1720,1726,1721,1726,1727,1721,1721,1727,1722,1727,1728,1722,1722,1728,1723,1728,1729,1723,1723,1729,1724,1729,1730,1724,1724,1730,1719,1730,1725,1719,1725,1731,1726,1731,1732,1726,1726,1732,1727,1732,1733,1727,1727,1733,1728,1733,1734,1728,1728,1734,1729,1734,1735,1729,1729,1735,1730,1735,1736,1730,1730,1736,1725,1736,1731,1725,1731,1737,1732,1737,1738,1732,1732,1738,1733,1738,1739,1733,1733,1739,1734,1739,1740,1734,1734,1740,1735,1740,1741,1735,1735,1741,1736,1741,1742,1736,1736,1742,1731,1742,1737,1731,1737,1743,1738,1743,1744,1738,1738,1744,1739,1744,1745,1739,1739,1745,1740,1745,1746,1740,1740,1746,1741,1746,1747,1741,1741,1747,1742,1747,1748,1742,1742,1748,1737,1748,1743,1737,1743,1749,1744,1749,1750,1744,1744,1750,1745,1750,1751,1745,1745,1751,1746,1751,1752,1746,1746,1752,1747,1752,1753,1747,1747,1753,1748,1753,1754,1748,1748,1754,1743,1754,1749,1743,1749,1755,1750,1755,1756,1750,1750,1756,1751,1756,1757,1751,1751,1757,1752,1757,1758,1752,1752,1758,1753,1758,1759,1753,1753,1759,1754,1759,1760,1754,1754,1760,1749,1760,1755,1749,1755,1761,1756,1761,1762,1756,1756,1762,1757,1762,1763,1757,1757,1763,1758,1763,1764,1758,1758,1764,1759,1764,1765,1759,1759,1765,1760,1765,1766,1760,1760,1766,1755,1766,1761,1755,1761,1767,1762,1767,1768,1762,1762,1768,1763,1768,1769,1763,1763,1769,1764,1769,1770,1764,1764,1770,1765,1770,1771,1765,1765,1771,1766,1771,1772,1766,1766,1772,1761,1772,1767,1761,1767,1773,1768,1773,1774,1768,1768,1774,1769,1774,1775,1769,1769,1775,1770,1775,1776,1770,1770,1776,1771,1776,1777,1771,1771,1777,1772,1777,1778,1772,1772,1778,1767,1778,1773,1767,1773,1779,1774,1779,1780,1774,1774,1780,1775,1780,1781,1775,1775,1781,1776,1781,1782,1776,1776,1782,1777,1782,1783,1777,1777,1783,1778,1783,1784,1778,1778,1784,1773,1784,1779,1773,1779,1785,1780,1785,1786,1780,1780,1786,1781,1786,1787,1781,1781,1787,1782,1787,1788,1782,1782,1788,1783,1788,1789,1783,1783,1789,1784,1789,1790,1784,1784,1790,1779,1790,1785,1779,1785,1791,1786,1791,1792,1786,1786,1792,1787,1792,1793,1787,1787,1793,1788,1793,1794,1788,1788,1794,1789,1794,1795,1789,1789,1795,1790,1795,1796,1790,1790,1796,1785,1796,1791,1785,1791,1797,1792,1797,1798,1792,1792,1798,1793,1798,1799,1793,1793,1799,1794,1799,1800,1794,1794,1800,1795,1800,1801,1795,1795,1801,1796,1801,1802,1796,1796,1802,1791,1802,1797,1791,1797,1803,1798,1803,1804,1798,1798,1804,1799,1804,1805,1799,1799,1805,1800,1805,1806,1800,1800,1806,1801,1806,1807,1801,1801,1807,1802,1807,1808,1802,1802,1808,1797,1808,1803,1797,1803,1809,1804,1809,1810,1804,1804,1810,1805,1810,1811,1805,1805,1811,1806,1811,1812,1806,1806,1812,1807,1812,1813,1807,1807,1813,1808,1813,1814,1808,1808,1814,1803,1814,1809,1803,1809,1815,1810,1815,1816,1810,1810,1816,1811,1816,1817,1811,1811,1817,1812,1817,1818,1812,1812,1818,1813,1818,1819,1813,1813,1819,1814,1819,1820,1814,1814,1820,1809,1820,1815,1809,1815,1821,1816,1821,1822,1816,1816,1822,1817,1822,1823,1817,1817,1823,1818,1823,1824,1818,1818,1824,1819,1824,1825,1819,1819,1825,1820,1825,1826,1820,1820,1826,1815,1826,1821,1815,1821,1827,1822,1827,1828,1822,1822,1828,1823,1828,1829,1823,1823,1829,1824,1829,1830,1824,1824,1830,1825,1830,1831,1825,1825,1831,1826,1831,1832,1826,1826,1832,1821,1832,1827,1821,1827,1641,1828,1641,1642,1828,1828,1642,1829,1642,1643,1829,1829,1643,1830,1643,1644,1830,1830,1644,1831,1644,1645,1831,1831,1645,1832,1645,1646,1832,1832,1646,1827,1646,1641,1827},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_SafetyTrim",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="SafetyTrim",["color"]={246,184,93,255},["center"]={0.0,0.09487499999999999,-0.5082},["size"]={0.8787,1.2502499999999999,2.2963999999999998},["vertices"]={0.385,-0.29,-0.72,0.3675,-0.259689,-0.72,0.3325,-0.259689,-0.72,0.315,-0.29,-0.72,0.3325,-0.320311,-0.72,0.3675,-0.320311,-0.72,0.377602,-0.29,-0.79511,0.360439,-0.259689,-0.791696,0.326111,-0.259689,-0.784868,0.308947,-0.29,-0.781453,0.326111,-0.320311,-0.784868,0.360439,-0.320311,-0.791696,0.355694,-0.29,-0.867333,0.339526,-0.259689,-0.860636,0.30719,-0.259689,-0.847242,0.291022,-0.29,-0.840545,0.30719,-0.320311,-0.847242,0.339526,-0.320311,-0.860636,0.320116,-0.29,-0.933895,0.305565,-0.259689,-0.924172,0.276464,-0.259689,-0.904727,0.261913,-0.29,-0.895005,0.276464,-0.320311,-0.904727,0.305565,-0.320311,-0.924172,0.272236,-0.29,-0.992236,0.259862,-0.259689,-0.979862,0.235113,-0.259689,-0.955113,0.222739,-0.29,-0.942739,0.235113,-0.320311,-0.955113,0.259862,-0.320311,-0.979862,0.213895,-0.29,-1.040116,0.204172,-0.259689,-1.025565,0.184727,-0.259689,-0.996464,0.175005,-0.29,-0.981913,0.184727,-0.320311,-0.996464,0.204172,-0.320311,-1.025565,0.147333,-0.29,-1.075694,0.140636,-0.259689,-1.059526,0.127242,-0.259689,-1.02719,0.120545,-0.29,-1.011022,0.127242,-0.320311,-1.02719,0.140636,-0.320311,-1.059526,0.07511,-0.29,-1.097602,0.071696,-0.259689,-1.080439,0.064868,-0.259689,-1.046111,0.061453,-0.29,-1.028947,0.064868,-0.320311,-1.046111,0.071696,-0.320311,-1.080439,0.0,-0.29,-1.105,0.0,-0.259689,-1.0875,0.0,-0.259689,-1.0525,0.0,-0.29,-1.035,0.0,-0.320311,-1.0525,0.0,-0.320311,-1.0875,-0.07511,-0.29,-1.097602,-0.071696,-0.259689,-1.080439,-0.064868,-0.259689,-1.046111,-0.061453,-0.29,-1.028947,-0.064868,-0.320311,-1.046111,-0.071696,-0.320311,-1.080439,-0.147333,-0.29,-1.075694,-0.140636,-0.259689,-1.059526,-0.127242,-0.259689,-1.02719,-0.120545,-0.29,-1.011022,-0.127242,-0.320311,-1.02719,-0.140636,-0.320311,-1.059526,-0.213895,-0.29,-1.040116,-0.204172,-0.259689,-1.025565,-0.184727,-0.259689,-0.996464,-0.175005,-0.29,-0.981913,-0.184727,-0.320311,-0.996464,-0.204172,-0.320311,-1.025565,-0.272236,-0.29,-0.992236,-0.259862,-0.259689,-0.979862,-0.235113,-0.259689,-0.955113,-0.222739,-0.29,-0.942739,-0.235113,-0.320311,-0.955113,-0.259862,-0.320311,-0.979862,-0.320116,-0.29,-0.933895,-0.305565,-0.259689,-0.924172,-0.276464,-0.259689,-0.904727,-0.261913,-0.29,-0.895005,-0.276464,-0.320311,-0.904727,-0.305565,-0.320311,-0.924172,-0.355694,-0.29,-0.867333,-0.339526,-0.259689,-0.860636,-0.30719,-0.259689,-0.847242,-0.291022,-0.29,-0.840545,-0.30719,-0.320311,-0.847242,-0.339526,-0.320311,-0.860636,-0.377602,-0.29,-0.79511,-0.360439,-0.259689,-0.791696,-0.326111,-0.259689,-0.784868,-0.308947,-0.29,-0.781453,-0.326111,-0.320311,-0.784868,-0.360439,-0.320311,-0.791696,-0.385,-0.29,-0.72,-0.3675,-0.259689,-0.72,-0.3325,-0.259689,-0.72,-0.315,-0.29,-0.72,-0.3325,-0.320311,-0.72,-0.3675,-0.320311,-0.72,-0.377602,-0.29,-0.64489,-0.360439,-0.259689,-0.648304,-0.326111,-0.259689,-0.655132,-0.308947,-0.29,-0.658547,-0.326111,-0.320311,-0.655132,-0.360439,-0.320311,-0.648304,-0.355694,-0.29,-0.572667,-0.339526,-0.259689,-0.579364,-0.30719,-0.259689,-0.592758,-0.291022,-0.29,-0.599455,-0.30719,-0.320311,-0.592758,-0.339526,-0.320311,-0.579364,-0.320116,-0.29,-0.506105,-0.305565,-0.259689,-0.515828,-0.276464,-0.259689,-0.535273,-0.261913,-0.29,-0.544995,-0.276464,-0.320311,-0.535273,-0.305565,-0.320311,-0.515828,-0.272236,-0.29,-0.447764,-0.259862,-0.259689,-0.460138,-0.235113,-0.259689,-0.484887,-0.222739,-0.29,-0.497261,-0.235113,-0.320311,-0.484887,-0.259862,-0.320311,-0.460138,-0.213895,-0.29,-0.399884,-0.204172,-0.259689,-0.414435,-0.184727,-0.259689,-0.443536,-0.175005,-0.29,-0.458087,-0.184727,-0.320311,-0.443536,-0.204172,-0.320311,-0.414435,-0.147333,-0.29,-0.364306,-0.140636,-0.259689,-0.380474,-0.127242,-0.259689,-0.41281,-0.120545,-0.29,-0.428978,-0.127242,-0.320311,-0.41281,-0.140636,-0.320311,-0.380474,-0.07511,-0.29,-0.342398,-0.071696,-0.259689,-0.359561,-0.064868,-0.259689,-0.393889,-0.061453,-0.29,-0.411053,-0.064868,-0.320311,-0.393889,-0.071696,-0.320311,-0.359561,-0.0,-0.29,-0.335,-0.0,-0.259689,-0.3525,-0.0,-0.259689,-0.3875,-0.0,-0.29,-0.405,-0.0,-0.320311,-0.3875,-0.0,-0.320311,-0.3525,0.07511,-0.29,-0.342398,0.071696,-0.259689,-0.359561,0.064868,-0.259689,-0.393889,0.061453,-0.29,-0.411053,0.064868,-0.320311,-0.393889,0.071696,-0.320311,-0.359561,0.147333,-0.29,-0.364306,0.140636,-0.259689,-0.380474,0.127242,-0.259689,-0.41281,0.120545,-0.29,-0.428978,0.127242,-0.320311,-0.41281,0.140636,-0.320311,-0.380474,0.213895,-0.29,-0.399884,0.204172,-0.259689,-0.414435,0.184727,-0.259689,-0.443536,0.175005,-0.29,-0.458087,0.184727,-0.320311,-0.443536,0.204172,-0.320311,-0.414435,0.272236,-0.29,-0.447764,0.259862,-0.259689,-0.460138,0.235113,-0.259689,-0.484887,0.222739,-0.29,-0.497261,0.235113,-0.320311,-0.484887,0.259862,-0.320311,-0.460138,0.320116,-0.29,-0.506105,0.305565,-0.259689,-0.515828,0.276464,-0.259689,-0.535273,0.261913,-0.29,-0.544995,0.276464,-0.320311,-0.535273,0.305565,-0.320311,-0.515828,0.355694,-0.29,-0.572667,0.339526,-0.259689,-0.579364,0.30719,-0.259689,-0.592758,0.291022,-0.29,-0.599455,0.30719,-0.320311,-0.592758,0.339526,-0.320311,-0.579364,0.377602,-0.29,-0.64489,0.360439,-0.259689,-0.648304,0.326111,-0.259689,-0.655132,0.308947,-0.29,-0.658547,0.326111,-0.320311,-0.655132,0.360439,-0.320311,-0.648304,0.1919,-0.1111,-0.8484,0.186518,-0.084044,-0.8484,0.171192,-0.061108,-0.8484,0.148256,-0.045782,-0.8484,-0.1212,-0.0404,-0.8484,-0.148256,-0.045782,-0.8484,-0.171192,-0.061108,-0.8484,-0.186518,-0.084044,-0.8484,-0.1919,-0.2727,-0.8484,-0.186518,-0.299756,-0.8484,-0.171192,-0.322692,-0.8484,-0.148256,-0.338018,-0.8484,0.1212,-0.3434,-0.8484,0.148256,-0.338018,-0.8484,0.171192,-0.322692,-0.8484,0.186518,-0.299756,-0.8484,0.2424,-0.27775,-1.1514,0.237403,-0.252627,-1.1514,0.223172,-0.231328,-1.1514,0.201873,-0.217097,-1.1514,-0.17675,-0.2121,-1.1514,-0.201873,-0.217097,-1.1514,-0.223172,-0.231328,-1.1514,-0.237403,-0.252627,-1.1514,-0.2424,-0.42925,-1.1514,-0.237403,-0.454373,-1.1514,-0.223172,-0.475672,-1.1514,-0.201873,-0.489903,-1.1514,0.17675,-0.4949,-1.1514,0.201873,-0.489903,-1.1514,0.223172,-0.475672,-1.1514,0.237403,-0.454373,-1.1514,0.43935,-0.3333,-1.5958,0.435122,-0.312042,-1.5958,0.42308,-0.29402,-1.5958,0.405058,-0.281978,-1.5958,-0.3838,-0.27775,-1.5958,-0.405058,-0.281978,-1.5958,-0.42308,-0.29402,-1.5958,-0.435122,-0.312042,-1.5958,-0.43935,-0.4747,-1.5958,-0.435122,-0.495958,-1.5958,-0.42308,-0.51398,-1.5958,-0.405058,-0.526022,-1.5958,0.3838,-0.53025,-1.5958,0.405058,-0.526022,-1.5958,0.42308,-0.51398,-1.5958,0.435122,-0.495958,-1.5958,0.43935,-0.3333,-1.6564,0.435122,-0.312042,-1.6564,0.42308,-0.29402,-1.6564,0.405058,-0.281978,-1.6564,-0.3838,-0.27775,-1.6564,-0.405058,-0.281978,-1.6564,-0.42308,-0.29402,-1.6564,-0.435122,-0.312042,-1.6564,-0.43935,-0.4747,-1.6564,-0.435122,-0.495958,-1.6564,-0.42308,-0.51398,-1.6564,-0.405058,-0.526022,-1.6564,0.3838,-0.53025,-1.6564,0.405058,-0.526022,-1.6564,0.42308,-0.51398,-1.6564,0.435122,-0.495958,-1.6564,0.38885,-0.3636,-1.6564,0.386159,-0.350072,-1.6564,0.378496,-0.338604,-1.6564,0.367028,-0.330941,-1.6564,-0.3535,-0.32825,-1.6564,-0.367028,-0.330941,-1.6564,-0.378496,-0.338604,-1.6564,-0.386159,-0.350072,-1.6564,-0.38885,-0.4444,-1.6564,-0.386159,-0.457928,-1.6564,-0.378496,-0.469396,-1.6564,-0.367028,-0.477059,-1.6564,0.3535,-0.47975,-1.6564,0.367028,-0.477059,-1.6564,0.378496,-0.469396,-1.6564,0.386159,-0.457928,-1.6564,0.1919,-0.303,-1.1514,0.188825,-0.28754,-1.1514,0.180067,-0.274433,-1.1514,0.16696,-0.265675,-1.1514,-0.1515,-0.2626,-1.1514,-0.16696,-0.265675,-1.1514,-0.180067,-0.274433,-1.1514,-0.188825,-0.28754,-1.1514,-0.1919,-0.404,-1.1514,-0.188825,-0.41946,-1.1514,-0.180067,-0.432567,-1.1514,-0.16696,-0.441325,-1.1514,0.1515,-0.4444,-1.1514,0.16696,-0.441325,-1.1514,0.180067,-0.432567,-1.1514,0.188825,-0.41946,-1.1514,0.1414,-0.1313,-0.8484,0.138325,-0.11584,-0.8484,0.129567,-0.102733,-0.8484,0.11646,-0.093975,-0.8484,-0.101,-0.0909,-0.8484,-0.11646,-0.093975,-0.8484,-0.129567,-0.102733,-0.8484,-0.138325,-0.11584,-0.8484,-0.1414,-0.2525,-0.8484,-0.138325,-0.26796,-0.8484,-0.129567,-0.281067,-0.8484,-0.11646,-0.289825,-0.8484,0.101,-0.2929,-0.8484,0.11646,-0.289825,-0.8484,0.129567,-0.281067,-0.8484,0.138325,-0.26796,-0.8484,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.0,0.63,0.6,0.09,0.63,0.6,0.089567,0.638822,0.6,0.088271,0.647558,0.6,0.086125,0.656126,0.6,0.083149,0.664442,0.6,0.079373,0.672426,0.6,0.074832,0.680001,0.6,0.069571,0.687095,0.6,0.06364,0.69364,0.6,0.057095,0.699571,0.6,0.050001,0.704832,0.6,0.042426,0.709373,0.6,0.034442,0.713149,0.6,0.026126,0.716125,0.6,0.017558,0.718271,0.6,0.008822,0.719567,0.6,0.0,0.72,0.6,-0.008822,0.719567,0.6,-0.017558,0.718271,0.6,-0.026126,0.716125,0.6,-0.034442,0.713149,0.6,-0.042426,0.709373,0.6,-0.050001,0.704832,0.6,-0.057095,0.699571,0.6,-0.06364,0.69364,0.6,-0.069571,0.687095,0.6,-0.074832,0.680001,0.6,-0.079373,0.672426,0.6,-0.083149,0.664442,0.6,-0.086125,0.656126,0.6,-0.088271,0.647558,0.6,-0.089567,0.638822,0.6,-0.09,0.63,0.6,-0.089567,0.621178,0.6,-0.088271,0.612442,0.6,-0.086125,0.603874,0.6,-0.083149,0.595558,0.6,-0.079373,0.587574,0.6,-0.074832,0.579999,0.6,-0.069571,0.572905,0.6,-0.06364,0.56636,0.6,-0.057095,0.560429,0.6,-0.050001,0.555168,0.6,-0.042426,0.550627,0.6,-0.034442,0.546851,0.6,-0.026126,0.543875,0.6,-0.017558,0.541729,0.6,-0.008822,0.540433,0.6,-0.0,0.54,0.6,0.008822,0.540433,0.6,0.017558,0.541729,0.6,0.026126,0.543875,0.6,0.034442,0.546851,0.6,0.042426,0.550627,0.6,0.050001,0.555168,0.6,0.057095,0.560429,0.6,0.06364,0.56636,0.6,0.069571,0.572905,0.6,0.074832,0.579999,0.6,0.079373,0.587574,0.6,0.083149,0.595558,0.6,0.086125,0.603874,0.6,0.088271,0.612442,0.6,0.089567,0.621178,0.6,0.09,0.63,0.64,0.089567,0.638822,0.64,0.088271,0.647558,0.64,0.086125,0.656126,0.64,0.083149,0.664442,0.64,0.079373,0.672426,0.64,0.074832,0.680001,0.64,0.069571,0.687095,0.64,0.06364,0.69364,0.64,0.057095,0.699571,0.64,0.050001,0.704832,0.64,0.042426,0.709373,0.64,0.034442,0.713149,0.64,0.026126,0.716125,0.64,0.017558,0.718271,0.64,0.008822,0.719567,0.64,0.0,0.72,0.64,-0.008822,0.719567,0.64,-0.017558,0.718271,0.64,-0.026126,0.716125,0.64,-0.034442,0.713149,0.64,-0.042426,0.709373,0.64,-0.050001,0.704832,0.64,-0.057095,0.699571,0.64,-0.06364,0.69364,0.64,-0.069571,0.687095,0.64,-0.074832,0.680001,0.64,-0.079373,0.672426,0.64,-0.083149,0.664442,0.64,-0.086125,0.656126,0.64,-0.088271,0.647558,0.64,-0.089567,0.638822,0.64,-0.09,0.63,0.64,-0.089567,0.621178,0.64,-0.088271,0.612442,0.64,-0.086125,0.603874,0.64,-0.083149,0.595558,0.64,-0.079373,0.587574,0.64,-0.074832,0.579999,0.64,-0.069571,0.572905,0.64,-0.06364,0.56636,0.64,-0.057095,0.560429,0.64,-0.050001,0.555168,0.64,-0.042426,0.550627,0.64,-0.034442,0.546851,0.64,-0.026126,0.543875,0.64,-0.017558,0.541729,0.64,-0.008822,0.540433,0.64,-0.0,0.54,0.64,0.008822,0.540433,0.64,0.017558,0.541729,0.64,0.026126,0.543875,0.64,0.034442,0.546851,0.64,0.042426,0.550627,0.64,0.050001,0.555168,0.64,0.057095,0.560429,0.64,0.06364,0.56636,0.64,0.069571,0.572905,0.64,0.074832,0.579999,0.64,0.079373,0.587574,0.64,0.083149,0.595558,0.64,0.086125,0.603874,0.64,0.088271,0.612442,0.64,0.089567,0.621178,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64,0.0,0.63,0.64},["normals"]={1.0,0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,-0.0,-1.0,0.0,-0.0,-0.475846,-0.879528,-0.0,0.522714,-0.852508,0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,-0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,-0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,-0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,-0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,-0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,-0.0,-0.0,-1.0,-0.0,0.852508,-0.522714,-0.0,0.879528,0.475846,-0.0,-0.0,1.0,0.0,-0.879528,0.475846,0.0,-0.852508,-0.522714,-0.19509,-0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,-0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,-0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,-0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,-0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,-0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,-0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,-0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,-0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,0.0,0.0,-0.522714,0.852508,0.0,0.475846,0.879528,-0.0,1.0,0.0,-0.0,0.475846,-0.879528,-0.0,-0.522714,-0.852508,0.0,-0.980785,-0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,-0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,-0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,-0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,-0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,-0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,-0.0,0.0,1.0,-0.0,0.852508,0.522714,0.0,0.879528,-0.475846,0.0,-0.0,-1.0,0.0,-0.879528,-0.475846,-0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,-0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,-0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,-0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,-0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,-0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,-0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,-0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,-0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,0.98787,0.119821,0.098775,0.893441,0.43917,-0.094304,0.638432,0.712622,-0.290818,0.227315,0.864393,-0.448501,-0.067346,0.87413,-0.481001,-0.314069,0.849186,-0.424552,-0.638432,0.712622,-0.290818,-0.919023,0.389259,-0.062238,-0.980669,-0.049792,0.189234,-0.893795,-0.320537,0.313666,-0.65738,-0.621285,0.426447,-0.261975,-0.843384,0.46912,0.072282,-0.885941,0.45813,0.340799,-0.814914,0.468797,0.65738,-0.621285,0.426447,0.936281,-0.223267,0.271165,0.959967,0.068541,0.271599,0.917516,0.363623,0.161068,0.710476,0.703342,-0.023101,0.278214,0.928317,-0.246625,-0.080739,0.948963,-0.304876,-0.368828,0.906933,-0.203566,-0.710476,0.703342,-0.023101,-0.939143,0.276229,0.204223,-0.943202,-0.092804,0.318994,-0.845855,-0.37648,0.377878,-0.632677,-0.669083,0.389933,-0.245829,-0.915154,0.319469,0.078062,-0.954779,0.286887,0.335676,-0.876529,0.344992,0.632677,-0.669083,0.389933,0.874259,-0.312825,0.37123,0.976642,0.078736,0.199927,0.915611,0.363326,0.172192,0.718071,0.686449,0.114722,0.332074,0.943113,0.016273,-0.109527,0.99299,-0.044443,-0.407532,0.912596,0.032958,-0.718071,0.686449,0.114722,-0.942655,0.280793,0.180435,-0.974619,-0.085046,0.207085,-0.906028,-0.370938,0.20376,-0.704638,-0.686565,0.179202,-0.321883,-0.939879,0.114103,0.108382,-0.991837,0.067182,0.398567,-0.908167,0.127971,0.704638,-0.686565,0.179202,0.934014,-0.293621,0.203479,0.7278,0.062144,-0.682968,0.689401,0.285559,-0.665719,0.527645,0.527645,-0.665719,0.223116,0.728479,-0.647717,-0.069454,0.7251,-0.685132,-0.285559,0.689401,-0.665719,-0.527645,0.527645,-0.665719,-0.724616,0.230134,-0.649593,-0.7278,-0.062144,-0.682968,-0.689401,-0.285559,-0.665719,-0.527645,-0.527645,-0.665719,-0.223116,-0.728479,-0.647717,0.069454,-0.7251,-0.685132,0.285559,-0.689401,-0.665719,0.527645,-0.527645,-0.665719,0.724616,-0.230134,-0.649593,-0.537596,-0.040023,-0.842252,-0.501858,-0.190993,-0.843599,-0.427372,-0.39319,-0.814097,-0.223547,-0.578495,-0.784456,0.085492,-0.70665,-0.70238,0.272357,-0.576704,-0.770217,0.427372,-0.39319,-0.814097,0.485708,-0.135917,-0.86349,0.531545,0.046392,-0.845758,0.474742,0.191891,-0.858951,0.385404,0.366693,-0.846759,0.191903,0.516693,-0.834387,-0.075839,0.634984,-0.768794,-0.238394,0.51854,-0.821148,-0.385404,0.366693,-0.846759,-0.463929,0.144466,-0.874013,-0.96625,-0.069634,-0.248015,-0.921379,-0.363152,-0.138496,-0.711997,-0.701086,0.039215,-0.278457,-0.928045,0.247376,0.082027,-0.950469,0.2998,0.371108,-0.905246,0.206903,0.711997,-0.701086,0.039215,0.944336,-0.274089,-0.181948,0.950797,0.094391,-0.295087,0.855361,0.379987,-0.352089,0.640347,0.674768,-0.366938,0.247545,0.918976,-0.306926,-0.079506,0.956953,-0.279142,-0.340003,0.880599,-0.330067,-0.640347,0.674768,-0.366938,-0.884176,0.31496,-0.345013,-0.987874,-0.122717,-0.095106,-0.892585,-0.439576,0.100329,-0.63731,-0.711168,0.296777,-0.224332,-0.862867,0.45292,0.06916,-0.872839,0.483082,0.31433,-0.847442,0.427829,0.63731,-0.711168,0.296777,0.918995,-0.388598,0.066636,0.980149,0.054523,-0.19062,0.894624,0.32179,-0.309999,0.659154,0.622906,-0.421312,0.260249,0.846055,-0.465253,-0.074346,0.88694,-0.455861,-0.342417,0.816288,-0.465214,-0.659154,0.622906,-0.421312,-0.937653,0.221534,-0.267824,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.717821,-0.0,-0.696228,0.714364,0.070359,-0.696228,0.704028,0.14004,-0.696228,0.686912,0.208372,-0.696228,0.66318,0.274698,-0.696228,0.633062,0.338378,-0.696228,0.596846,0.3988,-0.696228,0.554883,0.455381,-0.696228,0.507576,0.507576,-0.696228,0.455381,0.554883,-0.696228,0.3988,0.596846,-0.696228,0.338378,0.633062,-0.696228,0.274698,0.66318,-0.696228,0.208372,0.686912,-0.696228,0.14004,0.704028,-0.696228,0.070359,0.714364,-0.696228,0.0,0.717821,-0.696228,-0.070359,0.714364,-0.696228,-0.14004,0.704028,-0.696228,-0.208372,0.686912,-0.696228,-0.274698,0.66318,-0.696228,-0.338378,0.633062,-0.696228,-0.3988,0.596846,-0.696228,-0.455381,0.554883,-0.696228,-0.507576,0.507576,-0.696228,-0.554883,0.455381,-0.696228,-0.596846,0.3988,-0.696228,-0.633062,0.338378,-0.696228,-0.66318,0.274698,-0.696228,-0.686912,0.208372,-0.696228,-0.704028,0.14004,-0.696228,-0.714364,0.070359,-0.696228,-0.717821,-0.0,-0.696228,-0.714364,-0.070359,-0.696228,-0.704028,-0.14004,-0.696228,-0.686912,-0.208372,-0.696228,-0.66318,-0.274698,-0.696228,-0.633062,-0.338378,-0.696228,-0.596846,-0.3988,-0.696228,-0.554883,-0.455381,-0.696228,-0.507576,-0.507576,-0.696228,-0.455381,-0.554883,-0.696228,-0.3988,-0.596846,-0.696228,-0.338378,-0.633062,-0.696228,-0.274698,-0.66318,-0.696228,-0.208372,-0.686912,-0.696228,-0.14004,-0.704028,-0.696228,-0.070359,-0.714364,-0.696228,-0.0,-0.717821,-0.696228,0.070359,-0.714364,-0.696228,0.14004,-0.704028,-0.696228,0.208372,-0.686912,-0.696228,0.274698,-0.66318,-0.696228,0.338378,-0.633062,-0.696228,0.3988,-0.596846,-0.696228,0.455381,-0.554883,-0.696228,0.507576,-0.507576,-0.696228,0.554883,-0.455381,-0.696228,0.596846,-0.3988,-0.696228,0.633062,-0.338378,-0.696228,0.66318,-0.274698,-0.696228,0.686912,-0.208372,-0.696228,0.704028,-0.14004,-0.696228,0.714364,-0.070359,-0.696228,0.717821,-0.0,0.696228,0.714364,0.070359,0.696228,0.704028,0.14004,0.696228,0.686912,0.208372,0.696228,0.66318,0.274698,0.696228,0.633062,0.338378,0.696228,0.596846,0.3988,0.696228,0.554883,0.455381,0.696228,0.507576,0.507576,0.696228,0.455381,0.554883,0.696228,0.3988,0.596846,0.696228,0.338378,0.633062,0.696228,0.274698,0.66318,0.696228,0.208372,0.686912,0.696228,0.14004,0.704028,0.696228,0.070359,0.714364,0.696228,0.0,0.717821,0.696228,-0.070359,0.714364,0.696228,-0.14004,0.704028,0.696228,-0.208372,0.686912,0.696228,-0.274698,0.66318,0.696228,-0.338378,0.633062,0.696228,-0.3988,0.596846,0.696228,-0.455381,0.554883,0.696228,-0.507576,0.507576,0.696228,-0.554883,0.455381,0.696228,-0.596846,0.3988,0.696228,-0.633062,0.338378,0.696228,-0.66318,0.274698,0.696228,-0.686912,0.208372,0.696228,-0.704028,0.14004,0.696228,-0.714364,0.070359,0.696228,-0.717821,0.0,0.696228,-0.714364,-0.070359,0.696228,-0.704028,-0.14004,0.696228,-0.686912,-0.208372,0.696228,-0.66318,-0.274698,0.696228,-0.633062,-0.338378,0.696228,-0.596846,-0.3988,0.696228,-0.554883,-0.455381,0.696228,-0.507576,-0.507576,0.696228,-0.455381,-0.554883,0.696228,-0.3988,-0.596846,0.696228,-0.338378,-0.633062,0.696228,-0.274698,-0.66318,0.696228,-0.208372,-0.686912,0.696228,-0.14004,-0.704028,0.696228,-0.070359,-0.714364,0.696228,0.0,-0.717821,0.696228,0.070359,-0.714364,0.696228,0.14004,-0.704028,0.696228,0.208372,-0.686912,0.696228,0.274698,-0.66318,0.696228,0.338378,-0.633062,0.696228,0.3988,-0.596846,0.696228,0.455381,-0.554883,0.696228,0.507576,-0.507576,0.696228,0.554883,-0.455381,0.696228,0.596846,-0.3988,0.696228,0.633062,-0.338378,0.696228,0.66318,-0.274698,0.696228,0.686912,-0.208372,0.696228,0.704028,-0.14004,0.696228,0.714364,-0.070359,0.696228,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0},["faces"]={1,7,2,7,8,2,2,8,3,8,9,3,3,9,4,9,10,4,4,10,5,10,11,5,5,11,6,11,12,6,6,12,1,12,7,1,7,13,8,13,14,8,8,14,9,14,15,9,9,15,10,15,16,10,10,16,11,16,17,11,11,17,12,17,18,12,12,18,7,18,13,7,13,19,14,19,20,14,14,20,15,20,21,15,15,21,16,21,22,16,16,22,17,22,23,17,17,23,18,23,24,18,18,24,13,24,19,13,19,25,20,25,26,20,20,26,21,26,27,21,21,27,22,27,28,22,22,28,23,28,29,23,23,29,24,29,30,24,24,30,19,30,25,19,25,31,26,31,32,26,26,32,27,32,33,27,27,33,28,33,34,28,28,34,29,34,35,29,29,35,30,35,36,30,30,36,25,36,31,25,31,37,32,37,38,32,32,38,33,38,39,33,33,39,34,39,40,34,34,40,35,40,41,35,35,41,36,41,42,36,36,42,31,42,37,31,37,43,38,43,44,38,38,44,39,44,45,39,39,45,40,45,46,40,40,46,41,46,47,41,41,47,42,47,48,42,42,48,37,48,43,37,43,49,44,49,50,44,44,50,45,50,51,45,45,51,46,51,52,46,46,52,47,52,53,47,47,53,48,53,54,48,48,54,43,54,49,43,49,55,50,55,56,50,50,56,51,56,57,51,51,57,52,57,58,52,52,58,53,58,59,53,53,59,54,59,60,54,54,60,49,60,55,49,55,61,56,61,62,56,56,62,57,62,63,57,57,63,58,63,64,58,58,64,59,64,65,59,59,65,60,65,66,60,60,66,55,66,61,55,61,67,62,67,68,62,62,68,63,68,69,63,63,69,64,69,70,64,64,70,65,70,71,65,65,71,66,71,72,66,66,72,61,72,67,61,67,73,68,73,74,68,68,74,69,74,75,69,69,75,70,75,76,70,70,76,71,76,77,71,71,77,72,77,78,72,72,78,67,78,73,67,73,79,74,79,80,74,74,80,75,80,81,75,75,81,76,81,82,76,76,82,77,82,83,77,77,83,78,83,84,78,78,84,73,84,79,73,79,85,80,85,86,80,80,86,81,86,87,81,81,87,82,87,88,82,82,88,83,88,89,83,83,89,84,89,90,84,84,90,79,90,85,79,85,91,86,91,92,86,86,92,87,92,93,87,87,93,88,93,94,88,88,94,89,94,95,89,89,95,90,95,96,90,90,96,85,96,91,85,91,97,92,97,98,92,92,98,93,98,99,93,93,99,94,99,100,94,94,100,95,100,101,95,95,101,96,101,102,96,96,102,91,102,97,91,97,103,98,103,104,98,98,104,99,104,105,99,99,105,100,105,106,100,100,106,101,106,107,101,101,107,102,107,108,102,102,108,97,108,103,97,103,109,104,109,110,104,104,110,105,110,111,105,105,111,106,111,112,106,106,112,107,112,113,107,107,113,108,113,114,108,108,114,103,114,109,103,109,115,110,115,116,110,110,116,111,116,117,111,111,117,112,117,118,112,112,118,113,118,119,113,113,119,114,119,120,114,114,120,109,120,115,109,115,121,116,121,122,116,116,122,117,122,123,117,117,123,118,123,124,118,118,124,119,124,125,119,119,125,120,125,126,120,120,126,115,126,121,115,121,127,122,127,128,122,122,128,123,128,129,123,123,129,124,129,130,124,124,130,125,130,131,125,125,131,126,131,132,126,126,132,121,132,127,121,127,133,128,133,134,128,128,134,129,134,135,129,129,135,130,135,136,130,130,136,131,136,137,131,131,137,132,137,138,132,132,138,127,138,133,127,133,139,134,139,140,134,134,140,135,140,141,135,135,141,136,141,142,136,136,142,137,142,143,137,137,143,138,143,144,138,138,144,133,144,139,133,139,145,140,145,146,140,140,146,141,146,147,141,141,147,142,147,148,142,142,148,143,148,149,143,143,149,144,149,150,144,144,150,139,150,145,139,145,151,146,151,152,146,146,152,147,152,153,147,147,153,148,153,154,148,148,154,149,154,155,149,149,155,150,155,156,150,150,156,145,156,151,145,151,157,152,157,158,152,152,158,153,158,159,153,153,159,154,159,160,154,154,160,155,160,161,155,155,161,156,161,162,156,156,162,151,162,157,151,157,163,158,163,164,158,158,164,159,164,165,159,159,165,160,165,166,160,160,166,161,166,167,161,161,167,162,167,168,162,162,168,157,168,163,157,163,169,164,169,170,164,164,170,165,170,171,165,165,171,166,171,172,166,166,172,167,172,173,167,167,173,168,173,174,168,168,174,163,174,169,163,169,175,170,175,176,170,170,176,171,176,177,171,171,177,172,177,178,172,172,178,173,178,179,173,173,179,174,179,180,174,174,180,169,180,175,169,175,181,176,181,182,176,176,182,177,182,183,177,177,183,178,183,184,178,178,184,179,184,185,179,179,185,180,185,186,180,180,186,175,186,181,175,181,187,182,187,188,182,182,188,183,188,189,183,183,189,184,189,190,184,184,190,185,190,191,185,185,191,186,191,192,186,186,192,181,192,187,181,187,1,188,1,2,188,188,2,189,2,3,189,189,3,190,3,4,190,190,4,191,4,5,191,191,5,192,5,6,192,192,6,187,6,1,187,209,194,193,209,210,194,210,195,194,210,211,195,211,196,195,211,212,196,212,197,196,212,213,197,213,198,197,213,214,198,214,199,198,214,215,199,215,200,199,215,216,200,216,201,200,216,217,201,217,202,201,217,218,202,218,203,202,218,219,203,219,204,203,219,220,204,220,205,204,220,221,205,221,206,205,221,222,206,222,207,206,222,223,207,223,208,207,223,224,208,224,193,208,224,209,193,225,210,209,225,226,210,226,211,210,226,227,211,227,212,211,227,228,212,228,213,212,228,229,213,229,214,213,229,230,214,230,215,214,230,231,215,231,216,215,231,232,216,232,217,216,232,233,217,233,218,217,233,234,218,234,219,218,234,235,219,235,220,219,235,236,220,236,221,220,236,237,221,237,222,221,237,238,222,238,223,222,238,239,223,239,224,223,239,240,224,240,209,224,240,225,209,241,226,225,241,242,226,242,227,226,242,243,227,243,228,227,243,244,228,244,229,228,244,245,229,245,230,229,245,246,230,246,231,230,246,247,231,247,232,231,247,248,232,248,233,232,248,249,233,249,234,233,249,250,234,250,235,234,250,251,235,251,236,235,251,252,236,252,237,236,252,253,237,253,238,237,253,254,238,254,239,238,254,255,239,255,240,239,255,256,240,256,225,240,256,241,225,257,242,241,257,258,242,258,243,242,258,259,243,259,244,243,259,260,244,260,245,244,260,261,245,261,246,245,261,262,246,262,247,246,262,263,247,263,248,247,263,264,248,264,249,248,264,265,249,265,250,249,265,266,250,266,251,250,266,267,251,267,252,251,267,268,252,268,253,252,268,269,253,269,254,253,269,270,254,270,255,254,270,271,255,271,256,255,271,272,256,272,241,256,272,257,241,273,258,257,273,274,258,274,259,258,274,275,259,275,260,259,275,276,260,276,261,260,276,277,261,277,262,261,277,278,262,278,263,262,278,279,263,279,264,263,279,280,264,280,265,264,280,281,265,281,266,265,281,282,266,282,267,266,282,283,267,283,268,267,283,284,268,284,269,268,284,285,269,285,270,269,285,286,270,286,271,270,286,287,271,287,272,271,287,288,272,288,257,272,288,273,257,289,274,273,289,290,274,290,275,274,290,291,275,291,276,275,291,292,276,292,277,276,292,293,277,293,278,277,293,294,278,294,279,278,294,295,279,295,280,279,295,296,280,296,281,280,296,297,281,297,282,281,297,298,282,298,283,282,298,299,283,299,284,283,299,300,284,300,285,284,300,301,285,301,286,285,301,302,286,302,287,286,302,303,287,303,288,287,303,304,288,304,273,288,304,289,273,306,370,369,307,371,370,308,372,371,309,373,372,310,374,373,311,375,374,312,376,375,313,377,376,314,378,377,315,379,378,316,380,379,317,381,380,318,382,381,319,383,382,320,384,383,321,385,384,322,386,385,323,387,386,324,388,387,325,389,388,326,390,389,327,391,390,328,392,391,329,393,392,330,394,393,331,395,394,332,396,395,333,397,396,334,398,397,335,399,398,336,400,399,337,401,400,338,402,401,339,403,402,340,404,403,341,405,404,342,406,405,343,407,406,344,408,407,345,409,408,346,410,409,347,411,410,348,412,411,349,413,412,350,414,413,351,415,414,352,416,415,353,417,416,354,418,417,355,419,418,356,420,419,357,421,420,358,422,421,359,423,422,360,424,423,361,425,424,362,426,425,363,427,426,364,428,427,365,429,428,366,430,429,367,431,430,368,432,431,305,369,432,369,370,433,370,434,433,370,371,434,371,435,434,371,372,435,372,436,435,372,373,436,373,437,436,373,374,437,374,438,437,374,375,438,375,439,438,375,376,439,376,440,439,376,377,440,377,441,440,377,378,441,378,442,441,378,379,442,379,443,442,379,380,443,380,444,443,380,381,444,381,445,444,381,382,445,382,446,445,382,383,446,383,447,446,383,384,447,384,448,447,384,385,448,385,449,448,385,386,449,386,450,449,386,387,450,387,451,450,387,388,451,388,452,451,388,389,452,389,453,452,389,390,453,390,454,453,390,391,454,391,455,454,391,392,455,392,456,455,392,393,456,393,457,456,393,394,457,394,458,457,394,395,458,395,459,458,395,396,459,396,460,459,396,397,460,397,461,460,397,398,461,398,462,461,398,399,462,399,463,462,399,400,463,400,464,463,400,401,464,401,465,464,401,402,465,402,466,465,402,403,466,403,467,466,403,404,467,404,468,467,404,405,468,405,469,468,405,406,469,406,470,469,406,407,470,407,471,470,407,408,471,408,472,471,408,409,472,409,473,472,409,410,473,410,474,473,410,411,474,411,475,474,411,412,475,412,476,475,412,413,476,413,477,476,413,414,477,414,478,477,414,415,478,415,479,478,415,416,479,416,480,479,416,417,480,417,481,480,417,418,481,418,482,481,418,419,482,419,483,482,419,420,483,420,484,483,420,421,484,421,485,484,421,422,485,422,486,485,422,423,486,423,487,486,423,424,487,424,488,487,424,425,488,425,489,488,425,426,489,426,490,489,426,427,490,427,491,490,427,428,491,428,492,491,428,429,492,429,493,492,429,430,493,430,494,493,430,431,494,431,495,494,431,432,495,432,496,495,432,369,496,369,433,496,433,434,497,434,435,498,435,436,499,436,437,500,437,438,501,438,439,502,439,440,503,440,441,504,441,442,505,442,443,506,443,444,507,444,445,508,445,446,509,446,447,510,447,448,511,448,449,512,449,450,513,450,451,514,451,452,515,452,453,516,453,454,517,454,455,518,455,456,519,456,457,520,457,458,521,458,459,522,459,460,523,460,461,524,461,462,525,462,463,526,463,464,527,464,465,528,465,466,529,466,467,530,467,468,531,468,469,532,469,470,533,470,471,534,471,472,535,472,473,536,473,474,537,474,475,538,475,476,539,476,477,540,477,478,541,478,479,542,479,480,543,480,481,544,481,482,545,482,483,546,483,484,547,484,485,548,485,486,549,486,487,550,487,488,551,488,489,552,489,490,553,490,491,554,491,492,555,492,493,556,493,494,557,494,495,558,495,496,559,496,433,560},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_StatusLights",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="StatusLights",["color"]={93,212,208,255},["center"]={0.0,0.8812500000000001,0.039999999999999994},["size"]={0.968,0.4674999999999999,0.22},["vertices"]={-0.484,0.6475,-0.07,-0.484,0.6475,0.15,-0.484,0.6925,-0.07,-0.484,0.6925,0.15,-0.466,0.6475,-0.07,-0.466,0.6475,0.15,-0.466,0.6925,-0.07,-0.466,0.6925,0.15,0.466,0.6475,-0.07,0.466,0.6475,0.15,0.466,0.6925,-0.07,0.466,0.6925,0.15,0.484,0.6475,-0.07,0.484,0.6475,0.15,0.484,0.6925,-0.07,0.484,0.6925,0.15,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.0,1.095,0.06,0.075,1.095,0.06,0.074639,1.095,0.052649,0.073559,1.095,0.045368,0.071771,1.095,0.038229,0.069291,1.095,0.031299,0.066144,1.095,0.024645,0.06236,1.095,0.018332,0.057976,1.095,0.012421,0.053033,1.095,0.006967,0.047579,1.095,0.002024,0.041668,1.095,-0.00236,0.035355,1.095,-0.006144,0.028701,1.095,-0.009291,0.021771,1.095,-0.011771,0.014632,1.095,-0.013559,0.007351,1.095,-0.014639,0.0,1.095,-0.015,-0.007351,1.095,-0.014639,-0.014632,1.095,-0.013559,-0.021771,1.095,-0.011771,-0.028701,1.095,-0.009291,-0.035355,1.095,-0.006144,-0.041668,1.095,-0.00236,-0.047579,1.095,0.002024,-0.053033,1.095,0.006967,-0.057976,1.095,0.012421,-0.06236,1.095,0.018332,-0.066144,1.095,0.024645,-0.069291,1.095,0.031299,-0.071771,1.095,0.038229,-0.073559,1.095,0.045368,-0.074639,1.095,0.052649,-0.075,1.095,0.06,-0.074639,1.095,0.067351,-0.073559,1.095,0.074632,-0.071771,1.095,0.081771,-0.069291,1.095,0.088701,-0.066144,1.095,0.095355,-0.06236,1.095,0.101668,-0.057976,1.095,0.107579,-0.053033,1.095,0.113033,-0.047579,1.095,0.117976,-0.041668,1.095,0.12236,-0.035355,1.095,0.126144,-0.028701,1.095,0.129291,-0.021771,1.095,0.131771,-0.014632,1.095,0.133559,-0.007351,1.095,0.134639,-0.0,1.095,0.135,0.007351,1.095,0.134639,0.014632,1.095,0.133559,0.021771,1.095,0.131771,0.028701,1.095,0.129291,0.035355,1.095,0.126144,0.041668,1.095,0.12236,0.047579,1.095,0.117976,0.053033,1.095,0.113033,0.057976,1.095,0.107579,0.06236,1.095,0.101668,0.066144,1.095,0.095355,0.069291,1.095,0.088701,0.071771,1.095,0.081771,0.073559,1.095,0.074632,0.074639,1.095,0.067351,0.075,1.115,0.06,0.074639,1.115,0.052649,0.073559,1.115,0.045368,0.071771,1.115,0.038229,0.069291,1.115,0.031299,0.066144,1.115,0.024645,0.06236,1.115,0.018332,0.057976,1.115,0.012421,0.053033,1.115,0.006967,0.047579,1.115,0.002024,0.041668,1.115,-0.00236,0.035355,1.115,-0.006144,0.028701,1.115,-0.009291,0.021771,1.115,-0.011771,0.014632,1.115,-0.013559,0.007351,1.115,-0.014639,0.0,1.115,-0.015,-0.007351,1.115,-0.014639,-0.014632,1.115,-0.013559,-0.021771,1.115,-0.011771,-0.028701,1.115,-0.009291,-0.035355,1.115,-0.006144,-0.041668,1.115,-0.00236,-0.047579,1.115,0.002024,-0.053033,1.115,0.006967,-0.057976,1.115,0.012421,-0.06236,1.115,0.018332,-0.066144,1.115,0.024645,-0.069291,1.115,0.031299,-0.071771,1.115,0.038229,-0.073559,1.115,0.045368,-0.074639,1.115,0.052649,-0.075,1.115,0.06,-0.074639,1.115,0.067351,-0.073559,1.115,0.074632,-0.071771,1.115,0.081771,-0.069291,1.115,0.088701,-0.066144,1.115,0.095355,-0.06236,1.115,0.101668,-0.057976,1.115,0.107579,-0.053033,1.115,0.113033,-0.047579,1.115,0.117976,-0.041668,1.115,0.12236,-0.035355,1.115,0.126144,-0.028701,1.115,0.129291,-0.021771,1.115,0.131771,-0.014632,1.115,0.133559,-0.007351,1.115,0.134639,-0.0,1.115,0.135,0.007351,1.115,0.134639,0.014632,1.115,0.133559,0.021771,1.115,0.131771,0.028701,1.115,0.129291,0.035355,1.115,0.126144,0.041668,1.115,0.12236,0.047579,1.115,0.117976,0.053033,1.115,0.113033,0.057976,1.115,0.107579,0.06236,1.115,0.101668,0.066144,1.115,0.095355,0.069291,1.115,0.088701,0.071771,1.115,0.081771,0.073559,1.115,0.074632,0.074639,1.115,0.067351,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06,0.0,1.115,0.06},["normals"]={-0.57735,-0.57735,-0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,-0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.717821,-0.696228,0.0,0.714364,-0.696228,-0.070359,0.704028,-0.696228,-0.14004,0.686912,-0.696228,-0.208372,0.66318,-0.696228,-0.274698,0.633062,-0.696228,-0.338378,0.596846,-0.696228,-0.3988,0.554883,-0.696228,-0.455381,0.507576,-0.696228,-0.507576,0.455381,-0.696228,-0.554883,0.3988,-0.696228,-0.596846,0.338378,-0.696228,-0.633062,0.274698,-0.696228,-0.66318,0.208372,-0.696228,-0.686912,0.14004,-0.696228,-0.704028,0.070359,-0.696228,-0.714364,0.0,-0.696228,-0.717821,-0.070359,-0.696228,-0.714364,-0.14004,-0.696228,-0.704028,-0.208372,-0.696228,-0.686912,-0.274698,-0.696228,-0.66318,-0.338378,-0.696228,-0.633062,-0.3988,-0.696228,-0.596846,-0.455381,-0.696228,-0.554883,-0.507576,-0.696228,-0.507576,-0.554883,-0.696228,-0.455381,-0.596846,-0.696228,-0.3988,-0.633062,-0.696228,-0.338378,-0.66318,-0.696228,-0.274698,-0.686912,-0.696228,-0.208372,-0.704028,-0.696228,-0.14004,-0.714364,-0.696228,-0.070359,-0.717821,-0.696228,-0.0,-0.714364,-0.696228,0.070359,-0.704028,-0.696228,0.14004,-0.686912,-0.696228,0.208372,-0.66318,-0.696228,0.274698,-0.633062,-0.696228,0.338378,-0.596846,-0.696228,0.3988,-0.554883,-0.696228,0.455381,-0.507576,-0.696228,0.507576,-0.455381,-0.696228,0.554883,-0.3988,-0.696228,0.596846,-0.338378,-0.696228,0.633062,-0.274698,-0.696228,0.66318,-0.208372,-0.696228,0.686912,-0.14004,-0.696228,0.704028,-0.070359,-0.696228,0.714364,-0.0,-0.696228,0.717821,0.070359,-0.696228,0.714364,0.14004,-0.696228,0.704028,0.208372,-0.696228,0.686912,0.274698,-0.696228,0.66318,0.338378,-0.696228,0.633062,0.3988,-0.696228,0.596846,0.455381,-0.696228,0.554883,0.507576,-0.696228,0.507576,0.554883,-0.696228,0.455381,0.596846,-0.696228,0.3988,0.633062,-0.696228,0.338378,0.66318,-0.696228,0.274698,0.686912,-0.696228,0.208372,0.704028,-0.696228,0.14004,0.714364,-0.696228,0.070359,0.717821,0.696228,0.0,0.714364,0.696228,-0.070359,0.704028,0.696228,-0.14004,0.686912,0.696228,-0.208372,0.66318,0.696228,-0.274698,0.633062,0.696228,-0.338378,0.596846,0.696228,-0.3988,0.554883,0.696228,-0.455381,0.507576,0.696228,-0.507576,0.455381,0.696228,-0.554883,0.3988,0.696228,-0.596846,0.338378,0.696228,-0.633062,0.274698,0.696228,-0.66318,0.208372,0.696228,-0.686912,0.14004,0.696228,-0.704028,0.070359,0.696228,-0.714364,0.0,0.696228,-0.717821,-0.070359,0.696228,-0.714364,-0.14004,0.696228,-0.704028,-0.208372,0.696228,-0.686912,-0.274698,0.696228,-0.66318,-0.338378,0.696228,-0.633062,-0.3988,0.696228,-0.596846,-0.455381,0.696228,-0.554883,-0.507576,0.696228,-0.507576,-0.554883,0.696228,-0.455381,-0.596846,0.696228,-0.3988,-0.633062,0.696228,-0.338378,-0.66318,0.696228,-0.274698,-0.686912,0.696228,-0.208372,-0.704028,0.696228,-0.14004,-0.714364,0.696228,-0.070359,-0.717821,0.696228,-0.0,-0.714364,0.696228,0.070359,-0.704028,0.696228,0.14004,-0.686912,0.696228,0.208372,-0.66318,0.696228,0.274698,-0.633062,0.696228,0.338378,-0.596846,0.696228,0.3988,-0.554883,0.696228,0.455381,-0.507576,0.696228,0.507576,-0.455381,0.696228,0.554883,-0.3988,0.696228,0.596846,-0.338378,0.696228,0.633062,-0.274698,0.696228,0.66318,-0.208372,0.696228,0.686912,-0.14004,0.696228,0.704028,-0.070359,0.696228,0.714364,0.0,0.696228,0.717821,0.070359,0.696228,0.714364,0.14004,0.696228,0.704028,0.208372,0.696228,0.686912,0.274698,0.696228,0.66318,0.338378,0.696228,0.633062,0.3988,0.696228,0.596846,0.455381,0.696228,0.554883,0.507576,0.696228,0.507576,0.554883,0.696228,0.455381,0.596846,0.696228,0.3988,0.633062,0.696228,0.338378,0.66318,0.696228,0.274698,0.686912,0.696228,0.208372,0.704028,0.696228,0.14004,0.714364,0.696228,0.070359,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0},["faces"]={2,4,1,5,2,1,1,4,3,3,5,1,2,8,4,6,2,5,6,8,2,4,8,3,7,5,3,3,8,7,7,6,5,8,6,7,10,12,9,13,10,9,9,12,11,11,13,9,10,16,12,14,10,13,14,16,10,12,16,11,15,13,11,11,16,15,15,14,13,16,14,15,18,82,81,19,83,82,20,84,83,21,85,84,22,86,85,23,87,86,24,88,87,25,89,88,26,90,89,27,91,90,28,92,91,29,93,92,30,94,93,31,95,94,32,96,95,33,97,96,34,98,97,35,99,98,36,100,99,37,101,100,38,102,101,39,103,102,40,104,103,41,105,104,42,106,105,43,107,106,44,108,107,45,109,108,46,110,109,47,111,110,48,112,111,49,113,112,50,114,113,51,115,114,52,116,115,53,117,116,54,118,117,55,119,118,56,120,119,57,121,120,58,122,121,59,123,122,60,124,123,61,125,124,62,126,125,63,127,126,64,128,127,65,129,128,66,130,129,67,131,130,68,132,131,69,133,132,70,134,133,71,135,134,72,136,135,73,137,136,74,138,137,75,139,138,76,140,139,77,141,140,78,142,141,79,143,142,80,144,143,17,81,144,81,82,145,82,146,145,82,83,146,83,147,146,83,84,147,84,148,147,84,85,148,85,149,148,85,86,149,86,150,149,86,87,150,87,151,150,87,88,151,88,152,151,88,89,152,89,153,152,89,90,153,90,154,153,90,91,154,91,155,154,91,92,155,92,156,155,92,93,156,93,157,156,93,94,157,94,158,157,94,95,158,95,159,158,95,96,159,96,160,159,96,97,160,97,161,160,97,98,161,98,162,161,98,99,162,99,163,162,99,100,163,100,164,163,100,101,164,101,165,164,101,102,165,102,166,165,102,103,166,103,167,166,103,104,167,104,168,167,104,105,168,105,169,168,105,106,169,106,170,169,106,107,170,107,171,170,107,108,171,108,172,171,108,109,172,109,173,172,109,110,173,110,174,173,110,111,174,111,175,174,111,112,175,112,176,175,112,113,176,113,177,176,113,114,177,114,178,177,114,115,178,115,179,178,115,116,179,116,180,179,116,117,180,117,181,180,117,118,181,118,182,181,118,119,182,119,183,182,119,120,183,120,184,183,120,121,184,121,185,184,121,122,185,122,186,185,122,123,186,123,187,186,123,124,187,124,188,187,124,125,188,125,189,188,125,126,189,126,190,189,126,127,190,127,191,190,127,128,191,128,192,191,128,129,192,129,193,192,129,130,193,130,194,193,130,131,194,131,195,194,131,132,195,132,196,195,132,133,196,133,197,196,133,134,197,134,198,197,134,135,198,135,199,198,135,136,199,136,200,199,136,137,200,137,201,200,137,138,201,138,202,201,138,139,202,139,203,202,139,140,203,140,204,203,140,141,204,141,205,204,141,142,205,142,206,205,142,143,206,143,207,206,143,144,207,144,208,207,144,81,208,81,145,208,145,146,209,146,147,210,147,148,211,148,149,212,149,150,213,150,151,214,151,152,215,152,153,216,153,154,217,154,155,218,155,156,219,156,157,220,157,158,221,158,159,222,159,160,223,160,161,224,161,162,225,162,163,226,163,164,227,164,165,228,165,166,229,166,167,230,167,168,231,168,169,232,169,170,233,170,171,234,171,172,235,172,173,236,173,174,237,174,175,238,175,176,239,176,177,240,177,178,241,178,179,242,179,180,243,180,181,244,181,182,245,182,183,246,183,184,247,184,185,248,185,186,249,186,187,250,187,188,251,188,189,252,189,190,253,190,191,254,191,192,255,192,193,256,193,194,257,194,195,258,195,196,259,196,197,260,197,198,261,198,199,262,199,200,263,200,201,264,201,202,265,202,203,266,203,204,267,204,205,268,205,206,269,206,207,270,207,208,271,208,145,272},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_Trigger",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="Trigger",["color"]={246,184,93,255},["center"]={0.0,-0.04749999999999999,-0.09875},["size"]={0.1085,0.28,0.16449999999999998},["vertices"]={0.0455,-0.1875,-0.1145,0.032173,-0.1875,-0.067477,0.0,-0.1875,-0.048,-0.032173,-0.1875,-0.067477,-0.0455,-0.1875,-0.1145,-0.032173,-0.1875,-0.161523,-0.0,-0.1875,-0.181,0.032173,-0.1875,-0.161523,0.05425,-0.0475,-0.083,0.038361,-0.0475,-0.035977,0.0,-0.0475,-0.0165,-0.038361,-0.0475,-0.035977,-0.05425,-0.0475,-0.083,-0.038361,-0.0475,-0.130023,-0.0,-0.0475,-0.1495,0.038361,-0.0475,-0.130023,0.0455,0.0925,-0.1145,0.032173,0.0925,-0.067477,0.0,0.0925,-0.048,-0.032173,0.0925,-0.067477,-0.0455,0.0925,-0.1145,-0.032173,0.0925,-0.161523,-0.0,0.0925,-0.181,0.032173,0.0925,-0.161523,-0.0,-0.1875,-0.1145,-0.0,0.0925,-0.1145},["normals"]={0.744489,-0.666813,-0.03311,0.58372,-0.696737,0.416927,-0.005605,-0.692434,0.72146,-0.587707,-0.690971,0.420903,-0.743219,-0.668571,-0.025277,-0.614966,-0.593123,-0.519636,0.005323,-0.526695,-0.850038,0.617649,-0.586579,-0.523864,0.999034,0.002149,0.043883,0.738829,0.007674,0.673849,-0.0,0.0,1.0,-0.738829,-0.007674,0.673849,-0.999034,-0.002149,0.043883,-0.790689,0.008273,-0.612162,0.0,0.0,-1.0,0.790689,-0.008273,-0.612162,0.743219,0.668571,-0.025277,0.587707,0.690971,0.420903,0.005605,0.692434,0.72146,-0.58372,0.696737,0.416927,-0.744489,0.666813,-0.03311,-0.617649,0.586579,-0.523864,-0.005323,0.526695,-0.850038,0.614966,0.593123,-0.519636,0.0,-1.0,0.0,0.0,1.0,-0.0},["faces"]={1,9,2,2,9,10,2,10,3,3,10,11,3,11,4,4,11,12,4,12,5,5,12,13,5,13,6,6,13,14,6,14,7,7,14,15,7,15,8,8,15,16,8,16,1,1,16,9,9,17,10,10,17,18,10,18,11,11,18,19,11,19,12,12,19,20,12,20,13,13,20,21,13,21,14,14,21,22,14,22,15,15,22,23,15,23,16,16,23,24,16,24,9,9,24,17,25,1,2,25,2,3,25,3,4,25,4,5,25,5,6,25,6,7,25,7,8,25,8,1,26,18,17,26,19,18,26,20,19,26,21,20,26,22,21,26,23,22,26,24,23,26,17,24},["pivot"]={0,0.12,-0.08},["axis"]={1,0,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_Turbine",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="Turbine",["color"]={135,156,169,255},["center"]={0.0,0.46,-0.72},["size"]={0.5899010100407452,0.050000000000000044,0.5809020891745048},["vertices"]={0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.0,0.435,-0.72,0.085,0.435,-0.72,0.084591,0.435,-0.728331,0.083367,0.435,-0.736583,0.08134,0.435,-0.744674,0.07853,0.435,-0.752528,0.074963,0.435,-0.760069,0.070675,0.435,-0.767223,0.065706,0.435,-0.773923,0.060104,0.435,-0.780104,0.053923,0.435,-0.785706,0.047223,0.435,-0.790675,0.040069,0.435,-0.794963,0.032528,0.435,-0.79853,0.024674,0.435,-0.80134,0.016583,0.435,-0.803367,0.008331,0.435,-0.804591,0.0,0.435,-0.805,-0.008331,0.435,-0.804591,-0.016583,0.435,-0.803367,-0.024674,0.435,-0.80134,-0.032528,0.435,-0.79853,-0.040069,0.435,-0.794963,-0.047223,0.435,-0.790675,-0.053923,0.435,-0.785706,-0.060104,0.435,-0.780104,-0.065706,0.435,-0.773923,-0.070675,0.435,-0.767223,-0.074963,0.435,-0.760069,-0.07853,0.435,-0.752528,-0.08134,0.435,-0.744674,-0.083367,0.435,-0.736583,-0.084591,0.435,-0.728331,-0.085,0.435,-0.72,-0.084591,0.435,-0.711669,-0.083367,0.435,-0.703417,-0.08134,0.435,-0.695326,-0.07853,0.435,-0.687472,-0.074963,0.435,-0.679931,-0.070675,0.435,-0.672777,-0.065706,0.435,-0.666077,-0.060104,0.435,-0.659896,-0.053923,0.435,-0.654294,-0.047223,0.435,-0.649325,-0.040069,0.435,-0.645037,-0.032528,0.435,-0.64147,-0.024674,0.435,-0.63866,-0.016583,0.435,-0.636633,-0.008331,0.435,-0.635409,-0.0,0.435,-0.635,0.008331,0.435,-0.635409,0.016583,0.435,-0.636633,0.024674,0.435,-0.63866,0.032528,0.435,-0.64147,0.040069,0.435,-0.645037,0.047223,0.435,-0.649325,0.053923,0.435,-0.654294,0.060104,0.435,-0.659896,0.065706,0.435,-0.666077,0.070675,0.435,-0.672777,0.074963,0.435,-0.679931,0.07853,0.435,-0.687472,0.08134,0.435,-0.695326,0.083367,0.435,-0.703417,0.084591,0.435,-0.711669,0.085,0.485,-0.72,0.084591,0.485,-0.728331,0.083367,0.485,-0.736583,0.08134,0.485,-0.744674,0.07853,0.485,-0.752528,0.074963,0.485,-0.760069,0.070675,0.485,-0.767223,0.065706,0.485,-0.773923,0.060104,0.485,-0.780104,0.053923,0.485,-0.785706,0.047223,0.485,-0.790675,0.040069,0.485,-0.794963,0.032528,0.485,-0.79853,0.024674,0.485,-0.80134,0.016583,0.485,-0.803367,0.008331,0.485,-0.804591,0.0,0.485,-0.805,-0.008331,0.485,-0.804591,-0.016583,0.485,-0.803367,-0.024674,0.485,-0.80134,-0.032528,0.485,-0.79853,-0.040069,0.485,-0.794963,-0.047223,0.485,-0.790675,-0.053923,0.485,-0.785706,-0.060104,0.485,-0.780104,-0.065706,0.485,-0.773923,-0.070675,0.485,-0.767223,-0.074963,0.485,-0.760069,-0.07853,0.485,-0.752528,-0.08134,0.485,-0.744674,-0.083367,0.485,-0.736583,-0.084591,0.485,-0.728331,-0.085,0.485,-0.72,-0.084591,0.485,-0.711669,-0.083367,0.485,-0.703417,-0.08134,0.485,-0.695326,-0.07853,0.485,-0.687472,-0.074963,0.485,-0.679931,-0.070675,0.485,-0.672777,-0.065706,0.485,-0.666077,-0.060104,0.485,-0.659896,-0.053923,0.485,-0.654294,-0.047223,0.485,-0.649325,-0.040069,0.485,-0.645037,-0.032528,0.485,-0.64147,-0.024674,0.485,-0.63866,-0.016583,0.485,-0.636633,-0.008331,0.485,-0.635409,-0.0,0.485,-0.635,0.008331,0.485,-0.635409,0.016583,0.485,-0.636633,0.024674,0.485,-0.63866,0.032528,0.485,-0.64147,0.040069,0.485,-0.645037,0.047223,0.485,-0.649325,0.053923,0.485,-0.654294,0.060104,0.485,-0.659896,0.065706,0.485,-0.666077,0.070675,0.485,-0.672777,0.074963,0.485,-0.679931,0.07853,0.485,-0.687472,0.08134,0.485,-0.695326,0.083367,0.485,-0.703417,0.084591,0.485,-0.711669,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.0,0.485,-0.72,0.084847,0.448,-0.725097,0.084847,0.448,-0.714903,0.084847,0.472,-0.725097,0.084847,0.472,-0.714903,0.153823,0.448,-0.700932,0.150434,0.448,-0.682654,0.153823,0.472,-0.700932,0.150434,0.472,-0.682654,0.214503,0.448,-0.652076,0.204829,0.448,-0.626886,0.214503,0.472,-0.652076,0.204829,0.472,-0.626886,0.260288,0.448,-0.581165,0.241796,0.448,-0.551004,0.260288,0.472,-0.581165,0.241796,0.472,-0.551004,0.071639,0.448,-0.674252,0.065647,0.448,-0.666005,0.071639,0.472,-0.674252,0.065647,0.472,-0.666005,0.113237,0.448,-0.614159,0.099752,0.448,-0.601364,0.113237,0.472,-0.614159,0.099752,0.472,-0.601364,0.133612,0.448,-0.538967,0.110979,0.448,-0.524274,0.133612,0.472,-0.538967,0.110979,0.472,-0.524274,0.128973,0.448,-0.454687,0.096284,0.448,-0.441155,0.128973,0.472,-0.454687,0.096284,0.472,-0.441155,0.031067,0.448,-0.640881,0.021372,0.448,-0.637731,0.031067,0.472,-0.640881,0.021372,0.472,-0.637731,0.029399,0.448,-0.567814,0.010969,0.448,-0.565389,0.029399,0.472,-0.567814,0.010969,0.472,-0.565389,0.001686,0.448,-0.495006,-0.025261,0.448,-0.496423,0.001686,0.472,-0.495006,-0.025261,0.472,-0.496423,-0.051606,0.448,-0.429549,-0.086006,0.448,-0.437816,-0.051606,0.472,-0.429549,-0.086006,0.472,-0.437816,-0.021372,0.448,-0.637731,-0.031067,0.448,-0.640881,-0.021372,0.472,-0.637731,-0.031067,0.472,-0.640881,-0.065669,0.448,-0.579598,-0.082004,0.448,-0.588469,-0.065669,0.472,-0.579598,-0.082004,0.472,-0.588469,-0.130884,0.448,-0.536985,-0.151852,0.448,-0.55397,-0.130884,0.472,-0.536985,-0.151852,0.472,-0.55397,-0.212473,0.448,-0.515353,-0.235444,0.448,-0.542261,-0.212473,0.472,-0.515353,-0.235444,0.472,-0.542261,-0.065647,0.448,-0.666005,-0.071639,0.448,-0.674252,-0.065647,0.472,-0.666005,-0.071639,0.472,-0.674252,-0.135653,0.448,-0.645012,-0.143655,0.448,-0.66179,-0.135653,0.472,-0.645012,-0.143655,0.472,-0.66179,-0.213461,0.448,-0.64887,-0.220441,0.448,-0.674935,-0.213461,0.472,-0.64887,-0.220441,0.472,-0.674935,-0.292183,0.448,-0.679326,-0.294951,0.448,-0.714596,-0.292183,0.472,-0.679326,-0.294951,0.472,-0.714596,-0.084847,0.448,-0.714903,-0.084847,0.448,-0.725097,-0.084847,0.472,-0.714903,-0.084847,0.472,-0.725097,-0.153823,0.448,-0.739068,-0.150434,0.448,-0.757346,-0.153823,0.472,-0.739068,-0.150434,0.472,-0.757346,-0.214503,0.448,-0.787924,-0.204829,0.448,-0.813114,-0.214503,0.472,-0.787924,-0.204829,0.472,-0.813114,-0.260288,0.448,-0.858835,-0.241796,0.448,-0.888996,-0.260288,0.472,-0.858835,-0.241796,0.472,-0.888996,-0.071639,0.448,-0.765748,-0.065647,0.448,-0.773995,-0.071639,0.472,-0.765748,-0.065647,0.472,-0.773995,-0.113237,0.448,-0.825841,-0.099752,0.448,-0.838636,-0.113237,0.472,-0.825841,-0.099752,0.472,-0.838636,-0.133612,0.448,-0.901033,-0.110979,0.448,-0.915726,-0.133612,0.472,-0.901033,-0.110979,0.472,-0.915726,-0.128973,0.448,-0.985313,-0.096284,0.448,-0.998845,-0.128973,0.472,-0.985313,-0.096284,0.472,-0.998845,-0.031067,0.448,-0.799119,-0.021372,0.448,-0.802269,-0.031067,0.472,-0.799119,-0.021372,0.472,-0.802269,-0.029399,0.448,-0.872186,-0.010969,0.448,-0.874611,-0.029399,0.472,-0.872186,-0.010969,0.472,-0.874611,-0.001686,0.448,-0.944994,0.025261,0.448,-0.943577,-0.001686,0.472,-0.944994,0.025261,0.472,-0.943577,0.051606,0.448,-1.010451,0.086006,0.448,-1.002184,0.051606,0.472,-1.010451,0.086006,0.472,-1.002184,0.021372,0.448,-0.802269,0.031067,0.448,-0.799119,0.021372,0.472,-0.802269,0.031067,0.472,-0.799119,0.065669,0.448,-0.860402,0.082004,0.448,-0.851531,0.065669,0.472,-0.860402,0.082004,0.472,-0.851531,0.130884,0.448,-0.903015,0.151852,0.448,-0.88603,0.130884,0.472,-0.903015,0.151852,0.472,-0.88603,0.212473,0.448,-0.924647,0.235444,0.448,-0.897739,0.212473,0.472,-0.924647,0.235444,0.472,-0.897739,0.065647,0.448,-0.773995,0.071639,0.448,-0.765748,0.065647,0.472,-0.773995,0.071639,0.472,-0.765748,0.135653,0.448,-0.794988,0.143655,0.448,-0.77821,0.135653,0.472,-0.794988,0.143655,0.472,-0.77821,0.213461,0.448,-0.79113,0.220441,0.448,-0.765065,0.213461,0.472,-0.79113,0.220441,0.472,-0.765065,0.292183,0.448,-0.760674,0.294951,0.448,-0.725404,0.292183,0.472,-0.760674,0.294951,0.472,-0.725404},["normals"]={0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.0,-1.0,0.0,0.717821,-0.696228,-0.0,0.714364,-0.696228,-0.070359,0.704028,-0.696228,-0.14004,0.686912,-0.696228,-0.208372,0.66318,-0.696228,-0.274698,0.633062,-0.696228,-0.338378,0.596846,-0.696228,-0.3988,0.554883,-0.696228,-0.455381,0.507576,-0.696228,-0.507576,0.455381,-0.696228,-0.554883,0.3988,-0.696228,-0.596846,0.338378,-0.696228,-0.633062,0.274698,-0.696228,-0.66318,0.208372,-0.696228,-0.686912,0.14004,-0.696228,-0.704028,0.070359,-0.696228,-0.714364,-0.0,-0.696228,-0.717821,-0.070359,-0.696228,-0.714364,-0.14004,-0.696228,-0.704028,-0.208372,-0.696228,-0.686912,-0.274698,-0.696228,-0.66318,-0.338378,-0.696228,-0.633062,-0.3988,-0.696228,-0.596846,-0.455381,-0.696228,-0.554883,-0.507576,-0.696228,-0.507576,-0.554883,-0.696228,-0.455381,-0.596846,-0.696228,-0.3988,-0.633062,-0.696228,-0.338378,-0.66318,-0.696228,-0.274698,-0.686912,-0.696228,-0.208372,-0.704028,-0.696228,-0.14004,-0.714364,-0.696228,-0.070359,-0.717821,-0.696228,-0.0,-0.714364,-0.696228,0.070359,-0.704028,-0.696228,0.14004,-0.686912,-0.696228,0.208372,-0.66318,-0.696228,0.274698,-0.633062,-0.696228,0.338378,-0.596846,-0.696228,0.3988,-0.554883,-0.696228,0.455381,-0.507576,-0.696228,0.507576,-0.455381,-0.696228,0.554883,-0.3988,-0.696228,0.596846,-0.338378,-0.696228,0.633062,-0.274698,-0.696228,0.66318,-0.208372,-0.696228,0.686912,-0.14004,-0.696228,0.704028,-0.070359,-0.696228,0.714364,-0.0,-0.696228,0.717821,0.070359,-0.696228,0.714364,0.14004,-0.696228,0.704028,0.208372,-0.696228,0.686912,0.274698,-0.696228,0.66318,0.338378,-0.696228,0.633062,0.3988,-0.696228,0.596846,0.455381,-0.696228,0.554883,0.507576,-0.696228,0.507576,0.554883,-0.696228,0.455381,0.596846,-0.696228,0.3988,0.633062,-0.696228,0.338378,0.66318,-0.696228,0.274698,0.686912,-0.696228,0.208372,0.704028,-0.696228,0.14004,0.714364,-0.696228,0.070359,0.717821,0.696228,-0.0,0.714364,0.696228,-0.070359,0.704028,0.696228,-0.14004,0.686912,0.696228,-0.208372,0.66318,0.696228,-0.274698,0.633062,0.696228,-0.338378,0.596846,0.696228,-0.3988,0.554883,0.696228,-0.455381,0.507576,0.696228,-0.507576,0.455381,0.696228,-0.554883,0.3988,0.696228,-0.596846,0.338378,0.696228,-0.633062,0.274698,0.696228,-0.66318,0.208372,0.696228,-0.686912,0.14004,0.696228,-0.704028,0.070359,0.696228,-0.714364,0.0,0.696228,-0.717821,-0.070359,0.696228,-0.714364,-0.14004,0.696228,-0.704028,-0.208372,0.696228,-0.686912,-0.274698,0.696228,-0.66318,-0.338378,0.696228,-0.633062,-0.3988,0.696228,-0.596846,-0.455381,0.696228,-0.554883,-0.507576,0.696228,-0.507576,-0.554883,0.696228,-0.455381,-0.596846,0.696228,-0.3988,-0.633062,0.696228,-0.338378,-0.66318,0.696228,-0.274698,-0.686912,0.696228,-0.208372,-0.704028,0.696228,-0.14004,-0.714364,0.696228,-0.070359,-0.717821,0.696228,-0.0,-0.714364,0.696228,0.070359,-0.704028,0.696228,0.14004,-0.686912,0.696228,0.208372,-0.66318,0.696228,0.274698,-0.633062,0.696228,0.338378,-0.596846,0.696228,0.3988,-0.554883,0.696228,0.455381,-0.507576,0.696228,0.507576,-0.455381,0.696228,0.554883,-0.3988,0.696228,0.596846,-0.338378,0.696228,0.633062,-0.274698,0.696228,0.66318,-0.208372,0.696228,0.686912,-0.14004,0.696228,0.704028,-0.070359,0.696228,0.714364,-0.0,0.696228,0.717821,0.070359,0.696228,0.714364,0.14004,0.696228,0.704028,0.208372,0.696228,0.686912,0.274698,0.696228,0.66318,0.338378,0.696228,0.633062,0.3988,0.696228,0.596846,0.455381,0.696228,0.554883,0.507576,0.696228,0.507576,0.554883,0.696228,0.455381,0.596846,0.696228,0.3988,0.633062,0.696228,0.338378,0.66318,0.696228,0.274698,0.686912,0.696228,0.208372,0.704028,0.696228,0.14004,0.714364,0.696228,0.070359,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.0,1.0,0.0,0.260019,-0.617703,-0.742181,-0.270213,-0.790553,0.549555,0.260019,0.617703,-0.742181,-0.270213,0.790553,0.549555,0.360359,-0.670848,-0.648154,-0.390059,-0.747352,0.537884,0.360359,0.670848,-0.648154,-0.390059,0.747352,0.537884,0.549626,-0.672984,-0.494979,-0.545797,-0.744738,0.384018,0.549626,0.672984,-0.494979,-0.545797,0.744738,0.384018,0.515983,-0.789156,-0.333158,-0.75763,-0.5383,0.369093,0.515983,0.789156,-0.333158,-0.75763,0.5383,0.369093,0.646603,-0.617703,-0.447602,-0.541627,-0.790553,0.285772,0.646603,0.617703,-0.447602,-0.541627,0.790553,0.285772,0.672512,-0.670848,-0.312554,-0.631725,-0.747352,0.205887,0.672512,0.670848,-0.312554,-0.631725,0.747352,0.205887,0.735598,-0.672984,-0.077384,-0.66728,-0.744738,-0.010134,0.735598,0.672984,-0.077384,-0.66728,0.744738,-0.010134,0.613265,-0.789156,0.033757,-0.829883,-0.5383,-0.146721,0.613265,0.789156,0.033757,-0.829883,0.5383,-0.146721,0.786206,-0.617703,0.017946,-0.606158,-0.790553,-0.087166,0.786206,0.617703,0.017946,-0.606158,0.790553,-0.087166,0.727788,-0.670848,0.142432,-0.632093,-0.747352,-0.204753,0.727788,0.670848,0.142432,-0.632093,0.747352,-0.204753,0.640597,-0.672984,0.369769,-0.533884,-0.744738,-0.400416,0.640597,0.672984,0.369769,-0.533884,0.744738,-0.400416,0.4763,-0.789156,0.387778,-0.585149,-0.5383,-0.606493,0.4763,0.789156,0.387778,-0.585149,0.5383,-0.606493,0.625506,-0.617703,0.476639,-0.439157,-0.790553,-0.42681,0.625506,0.617703,0.476639,-0.439157,0.790553,-0.42681,0.505074,-0.670848,0.543013,-0.391023,-0.747352,-0.537183,0.505074,0.670848,0.543013,-0.391023,0.747352,-0.537183,0.300909,-0.672984,0.675682,-0.196562,-0.744738,-0.637752,0.300909,0.672984,0.675682,-0.196562,0.744738,-0.637752,0.157404,-0.789156,0.593681,-0.116908,-0.5383,-0.834605,0.157404,0.789156,0.593681,-0.116908,0.5383,-0.834605,0.225884,-0.617703,0.753272,-0.104413,-0.790553,-0.603427,0.225884,0.617703,0.753272,-0.104413,0.790553,-0.603427,0.089439,-0.670848,0.736182,-0.000596,-0.747352,-0.664428,0.089439,0.670848,0.736182,-0.000596,0.747352,-0.664428,-0.153716,-0.672984,0.723508,0.215839,-0.744738,-0.631489,-0.153716,0.672984,0.723508,0.215839,0.744738,-0.631489,-0.221614,-0.789156,0.572818,0.395988,-0.5383,-0.743926,-0.221614,0.789156,0.572818,0.395988,0.5383,-0.743926,-0.260019,-0.617703,0.742181,0.270213,-0.790553,-0.549555,-0.260019,0.617703,0.742181,0.270213,0.790553,-0.549555,-0.360359,-0.670848,0.648154,0.390059,-0.747352,-0.537884,-0.360359,0.670848,0.648154,0.390059,0.747352,-0.537884,-0.549626,-0.672984,0.494979,0.545797,-0.744738,-0.384018,-0.549626,0.672984,0.494979,0.545797,0.744738,-0.384018,-0.515983,-0.789156,0.333158,0.75763,-0.5383,-0.369093,-0.515983,0.789156,0.333158,0.75763,0.5383,-0.369093,-0.646603,-0.617703,0.447602,0.541627,-0.790553,-0.285772,-0.646603,0.617703,0.447602,0.541627,0.790553,-0.285772,-0.672512,-0.670848,0.312554,0.631725,-0.747352,-0.205887,-0.672512,0.670848,0.312554,0.631725,0.747352,-0.205887,-0.735598,-0.672984,0.077384,0.66728,-0.744738,0.010134,-0.735598,0.672984,0.077384,0.66728,0.744738,0.010134,-0.613265,-0.789156,-0.033757,0.829883,-0.5383,0.146721,-0.613265,0.789156,-0.033757,0.829883,0.5383,0.146721,-0.786206,-0.617703,-0.017946,0.606158,-0.790553,0.087166,-0.786206,0.617703,-0.017946,0.606158,0.790553,0.087166,-0.727788,-0.670848,-0.142432,0.632093,-0.747352,0.204753,-0.727788,0.670848,-0.142432,0.632093,0.747352,0.204753,-0.640597,-0.672984,-0.369769,0.533884,-0.744738,0.400416,-0.640597,0.672984,-0.369769,0.533884,0.744738,0.400416,-0.4763,-0.789156,-0.387778,0.585149,-0.5383,0.606493,-0.4763,0.789156,-0.387778,0.585149,0.5383,0.606493,-0.625506,-0.617703,-0.476639,0.439157,-0.790553,0.42681,-0.625506,0.617703,-0.476639,0.439157,0.790553,0.42681,-0.505074,-0.670848,-0.543013,0.391023,-0.747352,0.537183,-0.505074,0.670848,-0.543013,0.391023,0.747352,0.537183,-0.300909,-0.672984,-0.675682,0.196562,-0.744738,0.637752,-0.300909,0.672984,-0.675682,0.196562,0.744738,0.637752,-0.157404,-0.789156,-0.593681,0.116908,-0.5383,0.834605,-0.157404,0.789156,-0.593681,0.116908,0.5383,0.834605,-0.225884,-0.617703,-0.753272,0.104413,-0.790553,0.603427,-0.225884,0.617703,-0.753272,0.104413,0.790553,0.603427,-0.089439,-0.670848,-0.736182,0.000596,-0.747352,0.664428,-0.089439,0.670848,-0.736182,0.000596,0.747352,0.664428,0.153716,-0.672984,-0.723508,-0.215839,-0.744738,0.631489,0.153716,0.672984,-0.723508,-0.215839,0.744738,0.631489,0.221614,-0.789156,-0.572818,-0.395988,-0.5383,0.743926,0.221614,0.789156,-0.572818,-0.395988,0.5383,0.743926},["faces"]={2,66,65,3,67,66,4,68,67,5,69,68,6,70,69,7,71,70,8,72,71,9,73,72,10,74,73,11,75,74,12,76,75,13,77,76,14,78,77,15,79,78,16,80,79,17,81,80,18,82,81,19,83,82,20,84,83,21,85,84,22,86,85,23,87,86,24,88,87,25,89,88,26,90,89,27,91,90,28,92,91,29,93,92,30,94,93,31,95,94,32,96,95,33,97,96,34,98,97,35,99,98,36,100,99,37,101,100,38,102,101,39,103,102,40,104,103,41,105,104,42,106,105,43,107,106,44,108,107,45,109,108,46,110,109,47,111,110,48,112,111,49,113,112,50,114,113,51,115,114,52,116,115,53,117,116,54,118,117,55,119,118,56,120,119,57,121,120,58,122,121,59,123,122,60,124,123,61,125,124,62,126,125,63,127,126,64,128,127,1,65,128,65,66,129,66,130,129,66,67,130,67,131,130,67,68,131,68,132,131,68,69,132,69,133,132,69,70,133,70,134,133,70,71,134,71,135,134,71,72,135,72,136,135,72,73,136,73,137,136,73,74,137,74,138,137,74,75,138,75,139,138,75,76,139,76,140,139,76,77,140,77,141,140,77,78,141,78,142,141,78,79,142,79,143,142,79,80,143,80,144,143,80,81,144,81,145,144,81,82,145,82,146,145,82,83,146,83,147,146,83,84,147,84,148,147,84,85,148,85,149,148,85,86,149,86,150,149,86,87,150,87,151,150,87,88,151,88,152,151,88,89,152,89,153,152,89,90,153,90,154,153,90,91,154,91,155,154,91,92,155,92,156,155,92,93,156,93,157,156,93,94,157,94,158,157,94,95,158,95,159,158,95,96,159,96,160,159,96,97,160,97,161,160,97,98,161,98,162,161,98,99,162,99,163,162,99,100,163,100,164,163,100,101,164,101,165,164,101,102,165,102,166,165,102,103,166,103,167,166,103,104,167,104,168,167,104,105,168,105,169,168,105,106,169,106,170,169,106,107,170,107,171,170,107,108,171,108,172,171,108,109,172,109,173,172,109,110,173,110,174,173,110,111,174,111,175,174,111,112,175,112,176,175,112,113,176,113,177,176,113,114,177,114,178,177,114,115,178,115,179,178,115,116,179,116,180,179,116,117,180,117,181,180,117,118,181,118,182,181,118,119,182,119,183,182,119,120,183,120,184,183,120,121,184,121,185,184,121,122,185,122,186,185,122,123,186,123,187,186,123,124,187,124,188,187,124,125,188,125,189,188,125,126,189,126,190,189,126,127,190,127,191,190,127,128,191,128,192,191,128,65,192,65,129,192,129,130,193,130,131,194,131,132,195,132,133,196,133,134,197,134,135,198,135,136,199,136,137,200,137,138,201,138,139,202,139,140,203,140,141,204,141,142,205,142,143,206,143,144,207,144,145,208,145,146,209,146,147,210,147,148,211,148,149,212,149,150,213,150,151,214,151,152,215,152,153,216,153,154,217,154,155,218,155,156,219,156,157,220,157,158,221,158,159,222,159,160,223,160,161,224,161,162,225,162,163,226,163,164,227,164,165,228,165,166,229,166,167,230,167,168,231,168,169,232,169,170,233,170,171,234,171,172,235,172,173,236,173,174,237,174,175,238,175,176,239,176,177,240,177,178,241,178,179,242,179,180,243,180,181,244,181,182,245,182,183,246,183,184,247,184,185,248,185,186,249,186,187,250,187,188,251,188,189,252,189,190,253,190,191,254,191,192,255,192,129,256,257,261,258,258,261,262,258,262,260,260,262,264,260,264,259,259,264,263,259,263,257,257,263,261,261,265,262,262,265,266,262,266,264,264,266,268,264,268,263,263,268,267,263,267,261,261,267,265,265,269,266,266,269,270,266,270,268,268,270,272,268,272,267,267,272,271,267,271,265,265,271,269,273,277,274,274,277,278,274,278,276,276,278,280,276,280,275,275,280,279,275,279,273,273,279,277,277,281,278,278,281,282,278,282,280,280,282,284,280,284,279,279,284,283,279,283,277,277,283,281,281,285,282,282,285,286,282,286,284,284,286,288,284,288,283,283,288,287,283,287,281,281,287,285,289,293,290,290,293,294,290,294,292,292,294,296,292,296,291,291,296,295,291,295,289,289,295,293,293,297,294,294,297,298,294,298,296,296,298,300,296,300,295,295,300,299,295,299,293,293,299,297,297,301,298,298,301,302,298,302,300,300,302,304,300,304,299,299,304,303,299,303,297,297,303,301,305,309,306,306,309,310,306,310,308,308,310,312,308,312,307,307,312,311,307,311,305,305,311,309,309,313,310,310,313,314,310,314,312,312,314,316,312,316,311,311,316,315,311,315,309,309,315,313,313,317,314,314,317,318,314,318,316,316,318,320,316,320,315,315,320,319,315,319,313,313,319,317,321,325,322,322,325,326,322,326,324,324,326,328,324,328,323,323,328,327,323,327,321,321,327,325,325,329,326,326,329,330,326,330,328,328,330,332,328,332,327,327,332,331,327,331,325,325,331,329,329,333,330,330,333,334,330,334,332,332,334,336,332,336,331,331,336,335,331,335,329,329,335,333,337,341,338,338,341,342,338,342,340,340,342,344,340,344,339,339,344,343,339,343,337,337,343,341,341,345,342,342,345,346,342,346,344,344,346,348,344,348,343,343,348,347,343,347,341,341,347,345,345,349,346,346,349,350,346,350,348,348,350,352,348,352,347,347,352,351,347,351,345,345,351,349,353,357,354,354,357,358,354,358,356,356,358,360,356,360,355,355,360,359,355,359,353,353,359,357,357,361,358,358,361,362,358,362,360,360,362,364,360,364,359,359,364,363,359,363,357,357,363,361,361,365,362,362,365,366,362,366,364,364,366,368,364,368,363,363,368,367,363,367,361,361,367,365,369,373,370,370,373,374,370,374,372,372,374,376,372,376,371,371,376,375,371,375,369,369,375,373,373,377,374,374,377,378,374,378,376,376,378,380,376,380,375,375,380,379,375,379,373,373,379,377,377,381,378,378,381,382,378,382,380,380,382,384,380,384,379,379,384,383,379,383,377,377,383,381,385,389,386,386,389,390,386,390,388,388,390,392,388,392,387,387,392,391,387,391,385,385,391,389,389,393,390,390,393,394,390,394,392,392,394,396,392,396,391,391,396,395,391,395,389,389,395,393,393,397,394,394,397,398,394,398,396,396,398,400,396,400,395,395,400,399,395,399,393,393,399,397,401,405,402,402,405,406,402,406,404,404,406,408,404,408,403,403,408,407,403,407,401,401,407,405,405,409,406,406,409,410,406,410,408,408,410,412,408,412,407,407,412,411,407,411,405,405,411,409,409,413,410,410,413,414,410,414,412,412,414,416,412,416,411,411,416,415,411,415,409,409,415,413},["pivot"]={0,0.46,-0.72},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","MK1Geometry_WhiteShell",[=[-- Generated mesh component; rebuild with tools/build_vacuum.py.
return {["name"]="WhiteShell",["color"]={232,237,240,255},["center"]={0.038500000000000006,0.43000000000000005,-0.375},["size"]={0.897,1.22,1.46},["vertices"]={0.24,0.63,-0.36,0.238844,0.653524,-0.36,0.235388,0.676822,-0.36,0.229666,0.699668,-0.36,0.221731,0.721844,-0.36,0.211661,0.743135,-0.36,0.199553,0.763337,-0.36,0.185523,0.782254,-0.36,0.169706,0.799706,-0.36,0.152254,0.815523,-0.36,0.133337,0.829553,-0.36,0.113135,0.841661,-0.36,0.091844,0.851731,-0.36,0.069668,0.859666,-0.36,0.046822,0.865388,-0.36,0.023524,0.868844,-0.36,0.0,0.87,-0.36,-0.023524,0.868844,-0.36,-0.046822,0.865388,-0.36,-0.069668,0.859666,-0.36,-0.091844,0.851731,-0.36,-0.113135,0.841661,-0.36,-0.133337,0.829553,-0.36,-0.152254,0.815523,-0.36,-0.169706,0.799706,-0.36,-0.185523,0.782254,-0.36,-0.199553,0.763337,-0.36,-0.211661,0.743135,-0.36,-0.221731,0.721844,-0.36,-0.229666,0.699668,-0.36,-0.235388,0.676822,-0.36,-0.238844,0.653524,-0.36,-0.24,0.63,-0.36,-0.238844,0.606476,-0.36,-0.235388,0.583178,-0.36,-0.229666,0.560332,-0.36,-0.221731,0.538156,-0.36,-0.211661,0.516865,-0.36,-0.199553,0.496663,-0.36,-0.185523,0.477746,-0.36,-0.169706,0.460294,-0.36,-0.152254,0.444477,-0.36,-0.133337,0.430447,-0.36,-0.113135,0.418339,-0.36,-0.091844,0.408269,-0.36,-0.069668,0.400334,-0.36,-0.046822,0.394612,-0.36,-0.023524,0.391156,-0.36,-0.0,0.39,-0.36,0.023524,0.391156,-0.36,0.046822,0.394612,-0.36,0.069668,0.400334,-0.36,0.091844,0.408269,-0.36,0.113135,0.418339,-0.36,0.133337,0.430447,-0.36,0.152254,0.444477,-0.36,0.169706,0.460294,-0.36,0.185523,0.477746,-0.36,0.199553,0.496663,-0.36,0.211661,0.516865,-0.36,0.221731,0.538156,-0.36,0.229666,0.560332,-0.36,0.235388,0.583178,-0.36,0.238844,0.606476,-0.36,0.32,0.63,-0.34,0.318459,0.661365,-0.34,0.313851,0.692429,-0.34,0.306221,0.722891,-0.34,0.295641,0.752459,-0.34,0.282215,0.780847,-0.34,0.26607,0.807782,-0.34,0.247363,0.833006,-0.34,0.226274,0.856274,-0.34,0.203006,0.877363,-0.34,0.177782,0.89607,-0.34,0.150847,0.912215,-0.34,0.122459,0.925641,-0.34,0.092891,0.936221,-0.34,0.062429,0.943851,-0.34,0.031365,0.948459,-0.34,0.0,0.95,-0.34,-0.031365,0.948459,-0.34,-0.062429,0.943851,-0.34,-0.092891,0.936221,-0.34,-0.122459,0.925641,-0.34,-0.150847,0.912215,-0.34,-0.177782,0.89607,-0.34,-0.203006,0.877363,-0.34,-0.226274,0.856274,-0.34,-0.247363,0.833006,-0.34,-0.26607,0.807782,-0.34,-0.282215,0.780847,-0.34,-0.295641,0.752459,-0.34,-0.306221,0.722891,-0.34,-0.313851,0.692429,-0.34,-0.318459,0.661365,-0.34,-0.32,0.63,-0.34,-0.318459,0.598635,-0.34,-0.313851,0.567571,-0.34,-0.306221,0.537109,-0.34,-0.295641,0.507541,-0.34,-0.282215,0.479153,-0.34,-0.26607,0.452218,-0.34,-0.247363,0.426994,-0.34,-0.226274,0.403726,-0.34,-0.203006,0.382637,-0.34,-0.177782,0.36393,-0.34,-0.150847,0.347785,-0.34,-0.122459,0.334359,-0.34,-0.092891,0.323779,-0.34,-0.062429,0.316149,-0.34,-0.031365,0.311541,-0.34,-0.0,0.31,-0.34,0.031365,0.311541,-0.34,0.062429,0.316149,-0.34,0.092891,0.323779,-0.34,0.122459,0.334359,-0.34,0.150847,0.347785,-0.34,0.177782,0.36393,-0.34,0.203006,0.382637,-0.34,0.226274,0.403726,-0.34,0.247363,0.426994,-0.34,0.26607,0.452218,-0.34,0.282215,0.479153,-0.34,0.295641,0.507541,-0.34,0.306221,0.537109,-0.34,0.313851,0.567571,-0.34,0.318459,0.598635,-0.34,0.38,0.63,-0.31,0.37817,0.667247,-0.31,0.372698,0.704134,-0.31,0.363637,0.740308,-0.31,0.351074,0.77542,-0.31,0.33513,0.809131,-0.31,0.315958,0.841117,-0.31,0.293744,0.871069,-0.31,0.268701,0.898701,-0.31,0.241069,0.923744,-0.31,0.211117,0.945958,-0.31,0.179131,0.96513,-0.31,0.14542,0.981074,-0.31,0.110308,0.993637,-0.31,0.074134,1.002698,-0.31,0.037247,1.00817,-0.31,0.0,1.01,-0.31,-0.037247,1.00817,-0.31,-0.074134,1.002698,-0.31,-0.110308,0.993637,-0.31,-0.14542,0.981074,-0.31,-0.179131,0.96513,-0.31,-0.211117,0.945958,-0.31,-0.241069,0.923744,-0.31,-0.268701,0.898701,-0.31,-0.293744,0.871069,-0.31,-0.315958,0.841117,-0.31,-0.33513,0.809131,-0.31,-0.351074,0.77542,-0.31,-0.363637,0.740308,-0.31,-0.372698,0.704134,-0.31,-0.37817,0.667247,-0.31,-0.38,0.63,-0.31,-0.37817,0.592753,-0.31,-0.372698,0.555866,-0.31,-0.363637,0.519692,-0.31,-0.351074,0.48458,-0.31,-0.33513,0.450869,-0.31,-0.315958,0.418883,-0.31,-0.293744,0.388931,-0.31,-0.268701,0.361299,-0.31,-0.241069,0.336256,-0.31,-0.211117,0.314042,-0.31,-0.179131,0.29487,-0.31,-0.14542,0.278926,-0.31,-0.110308,0.266363,-0.31,-0.074134,0.257302,-0.31,-0.037247,0.25183,-0.31,-0.0,0.25,-0.31,0.037247,0.25183,-0.31,0.074134,0.257302,-0.31,0.110308,0.266363,-0.31,0.14542,0.278926,-0.31,0.179131,0.29487,-0.31,0.211117,0.314042,-0.31,0.241069,0.336256,-0.31,0.268701,0.361299,-0.31,0.293744,0.388931,-0.31,0.315958,0.418883,-0.31,0.33513,0.450869,-0.31,0.351074,0.48458,-0.31,0.363637,0.519692,-0.31,0.372698,0.555866,-0.31,0.37817,0.592753,-0.31,0.4,0.63,-0.28,0.398074,0.669207,-0.28,0.392314,0.708036,-0.28,0.382776,0.746114,-0.28,0.369552,0.783073,-0.28,0.352769,0.818559,-0.28,0.332588,0.852228,-0.28,0.309204,0.883757,-0.28,0.282843,0.912843,-0.28,0.253757,0.939204,-0.28,0.222228,0.962588,-0.28,0.188559,0.982769,-0.28,0.153073,0.999552,-0.28,0.116114,1.012776,-0.28,0.078036,1.022314,-0.28,0.039207,1.028074,-0.28,0.0,1.03,-0.28,-0.039207,1.028074,-0.28,-0.078036,1.022314,-0.28,-0.116114,1.012776,-0.28,-0.153073,0.999552,-0.28,-0.188559,0.982769,-0.28,-0.222228,0.962588,-0.28,-0.253757,0.939204,-0.28,-0.282843,0.912843,-0.28,-0.309204,0.883757,-0.28,-0.332588,0.852228,-0.28,-0.352769,0.818559,-0.28,-0.369552,0.783073,-0.28,-0.382776,0.746114,-0.28,-0.392314,0.708036,-0.28,-0.398074,0.669207,-0.28,-0.4,0.63,-0.28,-0.398074,0.590793,-0.28,-0.392314,0.551964,-0.28,-0.382776,0.513886,-0.28,-0.369552,0.476927,-0.28,-0.352769,0.441441,-0.28,-0.332588,0.407772,-0.28,-0.309204,0.376243,-0.28,-0.282843,0.347157,-0.28,-0.253757,0.320796,-0.28,-0.222228,0.297412,-0.28,-0.188559,0.277231,-0.28,-0.153073,0.260448,-0.28,-0.116114,0.247224,-0.28,-0.078036,0.237686,-0.28,-0.039207,0.231926,-0.28,-0.0,0.23,-0.28,0.039207,0.231926,-0.28,0.078036,0.237686,-0.28,0.116114,0.247224,-0.28,0.153073,0.260448,-0.28,0.188559,0.277231,-0.28,0.222228,0.297412,-0.28,0.253757,0.320796,-0.28,0.282843,0.347157,-0.28,0.309204,0.376243,-0.28,0.332588,0.407772,-0.28,0.352769,0.441441,-0.28,0.369552,0.476927,-0.28,0.382776,0.513886,-0.28,0.392314,0.551964,-0.28,0.398074,0.590793,-0.28,0.41,0.63,-0.23,0.408026,0.670187,-0.23,0.402122,0.709987,-0.23,0.392346,0.749017,-0.23,0.378791,0.7869,-0.23,0.361588,0.823273,-0.23,0.340903,0.857784,-0.23,0.316934,0.890101,-0.23,0.289914,0.919914,-0.23,0.260101,0.946934,-0.23,0.227784,0.970903,-0.23,0.193273,0.991588,-0.23,0.1569,1.008791,-0.23,0.119017,1.022346,-0.23,0.079987,1.032122,-0.23,0.040187,1.038026,-0.23,0.0,1.04,-0.23,-0.040187,1.038026,-0.23,-0.079987,1.032122,-0.23,-0.119017,1.022346,-0.23,-0.1569,1.008791,-0.23,-0.193273,0.991588,-0.23,-0.227784,0.970903,-0.23,-0.260101,0.946934,-0.23,-0.289914,0.919914,-0.23,-0.316934,0.890101,-0.23,-0.340903,0.857784,-0.23,-0.361588,0.823273,-0.23,-0.378791,0.7869,-0.23,-0.392346,0.749017,-0.23,-0.402122,0.709987,-0.23,-0.408026,0.670187,-0.23,-0.41,0.63,-0.23,-0.408026,0.589813,-0.23,-0.402122,0.550013,-0.23,-0.392346,0.510983,-0.23,-0.378791,0.4731,-0.23,-0.361588,0.436727,-0.23,-0.340903,0.402216,-0.23,-0.316934,0.369899,-0.23,-0.289914,0.340086,-0.23,-0.260101,0.313066,-0.23,-0.227784,0.289097,-0.23,-0.193273,0.268412,-0.23,-0.1569,0.251209,-0.23,-0.119017,0.237654,-0.23,-0.079987,0.227878,-0.23,-0.040187,0.221974,-0.23,-0.0,0.22,-0.23,0.040187,0.221974,-0.23,0.079987,0.227878,-0.23,0.119017,0.237654,-0.23,0.1569,0.251209,-0.23,0.193273,0.268412,-0.23,0.227784,0.289097,-0.23,0.260101,0.313066,-0.23,0.289914,0.340086,-0.23,0.316934,0.369899,-0.23,0.340903,0.402216,-0.23,0.361588,0.436727,-0.23,0.378791,0.4731,-0.23,0.392346,0.510983,-0.23,0.402122,0.550013,-0.23,0.408026,0.589813,-0.23,0.225,0.15,0.13,0.1975,0.197631,0.13,0.1425,0.197631,0.13,0.115,0.15,0.13,0.1425,0.102369,0.13,0.1975,0.102369,0.13,0.220677,0.15,0.086105,0.193705,0.197631,0.09147,0.139762,0.197631,0.1022,0.11279,0.15,0.107565,0.139762,0.102369,0.1022,0.193705,0.102369,0.09147,0.207873,0.15,0.043896,0.182466,0.197631,0.05442,0.131653,0.197631,0.075468,0.106246,0.15,0.085991,0.131653,0.102369,0.075468,0.182466,0.102369,0.05442,0.187081,0.15,0.004997,0.164215,0.197631,0.020275,0.118484,0.197631,0.050831,0.095619,0.15,0.066109,0.118484,0.102369,0.050831,0.164215,0.102369,0.020275,0.159099,0.15,-0.029099,0.139654,0.197631,-0.009654,0.100763,0.197631,0.029237,0.081317,0.15,0.048683,0.100763,0.102369,0.029237,0.139654,0.102369,-0.009654,0.125003,0.15,-0.057081,0.109725,0.197631,-0.034215,0.079169,0.197631,0.011516,0.063891,0.15,0.034381,0.079169,0.102369,0.011516,0.109725,0.102369,-0.034215,0.086104,0.15,-0.077873,0.07558,0.197631,-0.052466,0.054532,0.197631,-0.001653,0.044009,0.15,0.023754,0.054532,0.102369,-0.001653,0.07558,0.102369,-0.052466,0.043895,0.15,-0.090677,0.03853,0.197631,-0.063705,0.0278,0.197631,-0.009762,0.022435,0.15,0.01721,0.0278,0.102369,-0.009762,0.03853,0.102369,-0.063705,0.0,0.15,-0.095,0.0,0.197631,-0.0675,0.0,0.197631,-0.0125,0.0,0.15,0.015,0.0,0.102369,-0.0125,0.0,0.102369,-0.0675,-0.043895,0.15,-0.090677,-0.03853,0.197631,-0.063705,-0.0278,0.197631,-0.009762,-0.022435,0.15,0.01721,-0.0278,0.102369,-0.009762,-0.03853,0.102369,-0.063705,-0.086104,0.15,-0.077873,-0.07558,0.197631,-0.052466,-0.054532,0.197631,-0.001653,-0.044009,0.15,0.023754,-0.054532,0.102369,-0.001653,-0.07558,0.102369,-0.052466,-0.125003,0.15,-0.057081,-0.109725,0.197631,-0.034215,-0.079169,0.197631,0.011516,-0.063891,0.15,0.034381,-0.079169,0.102369,0.011516,-0.109725,0.102369,-0.034215,-0.159099,0.15,-0.029099,-0.139654,0.197631,-0.009654,-0.100763,0.197631,0.029237,-0.081317,0.15,0.048683,-0.100763,0.102369,0.029237,-0.139654,0.102369,-0.009654,-0.187081,0.15,0.004997,-0.164215,0.197631,0.020275,-0.118484,0.197631,0.050831,-0.095619,0.15,0.066109,-0.118484,0.102369,0.050831,-0.164215,0.102369,0.020275,-0.207873,0.15,0.043896,-0.182466,0.197631,0.05442,-0.131653,0.197631,0.075468,-0.106246,0.15,0.085991,-0.131653,0.102369,0.075468,-0.182466,0.102369,0.05442,-0.220677,0.15,0.086105,-0.193705,0.197631,0.09147,-0.139762,0.197631,0.1022,-0.11279,0.15,0.107565,-0.139762,0.102369,0.1022,-0.193705,0.102369,0.09147,-0.225,0.15,0.13,-0.1975,0.197631,0.13,-0.1425,0.197631,0.13,-0.115,0.15,0.13,-0.1425,0.102369,0.13,-0.1975,0.102369,0.13,-0.220677,0.15,0.173895,-0.193705,0.197631,0.16853,-0.139762,0.197631,0.1578,-0.11279,0.15,0.152435,-0.139762,0.102369,0.1578,-0.193705,0.102369,0.16853,-0.207873,0.15,0.216104,-0.182466,0.197631,0.20558,-0.131653,0.197631,0.184532,-0.106246,0.15,0.174009,-0.131653,0.102369,0.184532,-0.182466,0.102369,0.20558,-0.187081,0.15,0.255003,-0.164215,0.197631,0.239725,-0.118484,0.197631,0.209169,-0.095619,0.15,0.193891,-0.118484,0.102369,0.209169,-0.164215,0.102369,0.239725,-0.159099,0.15,0.289099,-0.139654,0.197631,0.269654,-0.100763,0.197631,0.230763,-0.081317,0.15,0.211317,-0.100763,0.102369,0.230763,-0.139654,0.102369,0.269654,-0.125003,0.15,0.317081,-0.109725,0.197631,0.294215,-0.079169,0.197631,0.248484,-0.063891,0.15,0.225619,-0.079169,0.102369,0.248484,-0.109725,0.102369,0.294215,-0.086104,0.15,0.337873,-0.07558,0.197631,0.312466,-0.054532,0.197631,0.261653,-0.044009,0.15,0.236246,-0.054532,0.102369,0.261653,-0.07558,0.102369,0.312466,-0.043895,0.15,0.350677,-0.03853,0.197631,0.323705,-0.0278,0.197631,0.269762,-0.022435,0.15,0.24279,-0.0278,0.102369,0.269762,-0.03853,0.102369,0.323705,-0.0,0.15,0.355,-0.0,0.197631,0.3275,-0.0,0.197631,0.2725,-0.0,0.15,0.245,-0.0,0.102369,0.2725,-0.0,0.102369,0.3275,0.043895,0.15,0.350677,0.03853,0.197631,0.323705,0.0278,0.197631,0.269762,0.022435,0.15,0.24279,0.0278,0.102369,0.269762,0.03853,0.102369,0.323705,0.086104,0.15,0.337873,0.07558,0.197631,0.312466,0.054532,0.197631,0.261653,0.044009,0.15,0.236246,0.054532,0.102369,0.261653,0.07558,0.102369,0.312466,0.125003,0.15,0.317081,0.109725,0.197631,0.294215,0.079169,0.197631,0.248484,0.063891,0.15,0.225619,0.079169,0.102369,0.248484,0.109725,0.102369,0.294215,0.159099,0.15,0.289099,0.139654,0.197631,0.269654,0.100763,0.197631,0.230763,0.081317,0.15,0.211317,0.100763,0.102369,0.230763,0.139654,0.102369,0.269654,0.187081,0.15,0.255003,0.164215,0.197631,0.239725,0.118484,0.197631,0.209169,0.095619,0.15,0.193891,0.118484,0.102369,0.209169,0.164215,0.102369,0.239725,0.207873,0.15,0.216104,0.182466,0.197631,0.20558,0.131653,0.197631,0.184532,0.106246,0.15,0.174009,0.131653,0.102369,0.184532,0.182466,0.102369,0.20558,0.220677,0.15,0.173895,0.193705,0.197631,0.16853,0.139762,0.197631,0.1578,0.11279,0.15,0.152435,0.139762,0.102369,0.1578,0.193705,0.102369,0.16853,0.385,0.55,-0.72,0.3675,0.580311,-0.72,0.3325,0.580311,-0.72,0.315,0.55,-0.72,0.3325,0.519689,-0.72,0.3675,0.519689,-0.72,0.377602,0.55,-0.79511,0.360439,0.580311,-0.791696,0.326111,0.580311,-0.784868,0.308947,0.55,-0.781453,0.326111,0.519689,-0.784868,0.360439,0.519689,-0.791696,0.355694,0.55,-0.867333,0.339526,0.580311,-0.860636,0.30719,0.580311,-0.847242,0.291022,0.55,-0.840545,0.30719,0.519689,-0.847242,0.339526,0.519689,-0.860636,0.320116,0.55,-0.933895,0.305565,0.580311,-0.924172,0.276464,0.580311,-0.904727,0.261913,0.55,-0.895005,0.276464,0.519689,-0.904727,0.305565,0.519689,-0.924172,0.272236,0.55,-0.992236,0.259862,0.580311,-0.979862,0.235113,0.580311,-0.955113,0.222739,0.55,-0.942739,0.235113,0.519689,-0.955113,0.259862,0.519689,-0.979862,0.213895,0.55,-1.040116,0.204172,0.580311,-1.025565,0.184727,0.580311,-0.996464,0.175005,0.55,-0.981913,0.184727,0.519689,-0.996464,0.204172,0.519689,-1.025565,0.147333,0.55,-1.075694,0.140636,0.580311,-1.059526,0.127242,0.580311,-1.02719,0.120545,0.55,-1.011022,0.127242,0.519689,-1.02719,0.140636,0.519689,-1.059526,0.07511,0.55,-1.097602,0.071696,0.580311,-1.080439,0.064868,0.580311,-1.046111,0.061453,0.55,-1.028947,0.064868,0.519689,-1.046111,0.071696,0.519689,-1.080439,0.0,0.55,-1.105,0.0,0.580311,-1.0875,0.0,0.580311,-1.0525,0.0,0.55,-1.035,0.0,0.519689,-1.0525,0.0,0.519689,-1.0875,-0.07511,0.55,-1.097602,-0.071696,0.580311,-1.080439,-0.064868,0.580311,-1.046111,-0.061453,0.55,-1.028947,-0.064868,0.519689,-1.046111,-0.071696,0.519689,-1.080439,-0.147333,0.55,-1.075694,-0.140636,0.580311,-1.059526,-0.127242,0.580311,-1.02719,-0.120545,0.55,-1.011022,-0.127242,0.519689,-1.02719,-0.140636,0.519689,-1.059526,-0.213895,0.55,-1.040116,-0.204172,0.580311,-1.025565,-0.184727,0.580311,-0.996464,-0.175005,0.55,-0.981913,-0.184727,0.519689,-0.996464,-0.204172,0.519689,-1.025565,-0.272236,0.55,-0.992236,-0.259862,0.580311,-0.979862,-0.235113,0.580311,-0.955113,-0.222739,0.55,-0.942739,-0.235113,0.519689,-0.955113,-0.259862,0.519689,-0.979862,-0.320116,0.55,-0.933895,-0.305565,0.580311,-0.924172,-0.276464,0.580311,-0.904727,-0.261913,0.55,-0.895005,-0.276464,0.519689,-0.904727,-0.305565,0.519689,-0.924172,-0.355694,0.55,-0.867333,-0.339526,0.580311,-0.860636,-0.30719,0.580311,-0.847242,-0.291022,0.55,-0.840545,-0.30719,0.519689,-0.847242,-0.339526,0.519689,-0.860636,-0.377602,0.55,-0.79511,-0.360439,0.580311,-0.791696,-0.326111,0.580311,-0.784868,-0.308947,0.55,-0.781453,-0.326111,0.519689,-0.784868,-0.360439,0.519689,-0.791696,-0.385,0.55,-0.72,-0.3675,0.580311,-0.72,-0.3325,0.580311,-0.72,-0.315,0.55,-0.72,-0.3325,0.519689,-0.72,-0.3675,0.519689,-0.72,-0.377602,0.55,-0.64489,-0.360439,0.580311,-0.648304,-0.326111,0.580311,-0.655132,-0.308947,0.55,-0.658547,-0.326111,0.519689,-0.655132,-0.360439,0.519689,-0.648304,-0.355694,0.55,-0.572667,-0.339526,0.580311,-0.579364,-0.30719,0.580311,-0.592758,-0.291022,0.55,-0.599455,-0.30719,0.519689,-0.592758,-0.339526,0.519689,-0.579364,-0.320116,0.55,-0.506105,-0.305565,0.580311,-0.515828,-0.276464,0.580311,-0.535273,-0.261913,0.55,-0.544995,-0.276464,0.519689,-0.535273,-0.305565,0.519689,-0.515828,-0.272236,0.55,-0.447764,-0.259862,0.580311,-0.460138,-0.235113,0.580311,-0.484887,-0.222739,0.55,-0.497261,-0.235113,0.519689,-0.484887,-0.259862,0.519689,-0.460138,-0.213895,0.55,-0.399884,-0.204172,0.580311,-0.414435,-0.184727,0.580311,-0.443536,-0.175005,0.55,-0.458087,-0.184727,0.519689,-0.443536,-0.204172,0.519689,-0.414435,-0.147333,0.55,-0.364306,-0.140636,0.580311,-0.380474,-0.127242,0.580311,-0.41281,-0.120545,0.55,-0.428978,-0.127242,0.519689,-0.41281,-0.140636,0.519689,-0.380474,-0.07511,0.55,-0.342398,-0.071696,0.580311,-0.359561,-0.064868,0.580311,-0.393889,-0.061453,0.55,-0.411053,-0.064868,0.519689,-0.393889,-0.071696,0.519689,-0.359561,-0.0,0.55,-0.335,-0.0,0.580311,-0.3525,-0.0,0.580311,-0.3875,-0.0,0.55,-0.405,-0.0,0.519689,-0.3875,-0.0,0.519689,-0.3525,0.07511,0.55,-0.342398,0.071696,0.580311,-0.359561,0.064868,0.580311,-0.393889,0.061453,0.55,-0.411053,0.064868,0.519689,-0.393889,0.071696,0.519689,-0.359561,0.147333,0.55,-0.364306,0.140636,0.580311,-0.380474,0.127242,0.580311,-0.41281,0.120545,0.55,-0.428978,0.127242,0.519689,-0.41281,0.140636,0.519689,-0.380474,0.213895,0.55,-0.399884,0.204172,0.580311,-0.414435,0.184727,0.580311,-0.443536,0.175005,0.55,-0.458087,0.184727,0.519689,-0.443536,0.204172,0.519689,-0.414435,0.272236,0.55,-0.447764,0.259862,0.580311,-0.460138,0.235113,0.580311,-0.484887,0.222739,0.55,-0.497261,0.235113,0.519689,-0.484887,0.259862,0.519689,-0.460138,0.320116,0.55,-0.506105,0.305565,0.580311,-0.515828,0.276464,0.580311,-0.535273,0.261913,0.55,-0.544995,0.276464,0.519689,-0.535273,0.305565,0.519689,-0.515828,0.355694,0.55,-0.572667,0.339526,0.580311,-0.579364,0.30719,0.580311,-0.592758,0.291022,0.55,-0.599455,0.30719,0.519689,-0.592758,0.339526,0.519689,-0.579364,0.377602,0.55,-0.64489,0.360439,0.580311,-0.648304,0.326111,0.580311,-0.655132,0.308947,0.55,-0.658547,0.326111,0.519689,-0.655132,0.360439,0.519689,-0.648304,0.13,-0.18,-0.72,0.1507,-0.18,-0.70016,0.12557,-0.18,-0.686354,0.14043,-0.18,-0.661832,0.112583,-0.18,-0.655,0.12059,-0.18,-0.627468,0.091924,-0.18,-0.628076,0.092532,-0.18,-0.59941,0.065,-0.18,-0.607417,0.058168,-0.18,-0.57957,0.033646,-0.18,-0.59443,0.01984,-0.18,-0.5693,0.0,-0.18,-0.59,-0.01984,-0.18,-0.5693,-0.033646,-0.18,-0.59443,-0.058168,-0.18,-0.57957,-0.065,-0.18,-0.607417,-0.092532,-0.18,-0.59941,-0.091924,-0.18,-0.628076,-0.12059,-0.18,-0.627468,-0.112583,-0.18,-0.655,-0.14043,-0.18,-0.661832,-0.12557,-0.18,-0.686354,-0.1507,-0.18,-0.70016,-0.13,-0.18,-0.72,-0.1507,-0.18,-0.73984,-0.12557,-0.18,-0.753646,-0.14043,-0.18,-0.778168,-0.112583,-0.18,-0.785,-0.12059,-0.18,-0.812532,-0.091924,-0.18,-0.811924,-0.092532,-0.18,-0.84059,-0.065,-0.18,-0.832583,-0.058168,-0.18,-0.86043,-0.033646,-0.18,-0.84557,-0.01984,-0.18,-0.8707,-0.0,-0.18,-0.85,0.01984,-0.18,-0.8707,0.033646,-0.18,-0.84557,0.058168,-0.18,-0.86043,0.065,-0.18,-0.832583,0.092532,-0.18,-0.84059,0.091924,-0.18,-0.811924,0.12059,-0.18,-0.812532,0.112583,-0.18,-0.785,0.14043,-0.18,-0.778168,0.12557,-0.18,-0.753646,0.1507,-0.18,-0.73984,0.13,0.115,-0.72,0.1507,0.115,-0.70016,0.12557,0.115,-0.686354,0.14043,0.115,-0.661832,0.112583,0.115,-0.655,0.12059,0.115,-0.627468,0.091924,0.115,-0.628076,0.092532,0.115,-0.59941,0.065,0.115,-0.607417,0.058168,0.115,-0.57957,0.033646,0.115,-0.59443,0.01984,0.115,-0.5693,0.0,0.115,-0.59,-0.01984,0.115,-0.5693,-0.033646,0.115,-0.59443,-0.058168,0.115,-0.57957,-0.065,0.115,-0.607417,-0.092532,0.115,-0.59941,-0.091924,0.115,-0.628076,-0.12059,0.115,-0.627468,-0.112583,0.115,-0.655,-0.14043,0.115,-0.661832,-0.12557,0.115,-0.686354,-0.1507,0.115,-0.70016,-0.13,0.115,-0.72,-0.1507,0.115,-0.73984,-0.12557,0.115,-0.753646,-0.14043,0.115,-0.778168,-0.112583,0.115,-0.785,-0.12059,0.115,-0.812532,-0.091924,0.115,-0.811924,-0.092532,0.115,-0.84059,-0.065,0.115,-0.832583,-0.058168,0.115,-0.86043,-0.033646,0.115,-0.84557,-0.01984,0.115,-0.8707,-0.0,0.115,-0.85,0.01984,0.115,-0.8707,0.033646,0.115,-0.84557,0.058168,0.115,-0.86043,0.065,0.115,-0.832583,0.092532,0.115,-0.84059,0.091924,0.115,-0.811924,0.12059,0.115,-0.812532,0.112583,0.115,-0.785,0.14043,0.115,-0.778168,0.12557,0.115,-0.753646,0.1507,0.115,-0.73984,0.13,0.41,-0.72,0.1507,0.41,-0.70016,0.12557,0.41,-0.686354,0.14043,0.41,-0.661832,0.112583,0.41,-0.655,0.12059,0.41,-0.627468,0.091924,0.41,-0.628076,0.092532,0.41,-0.59941,0.065,0.41,-0.607417,0.058168,0.41,-0.57957,0.033646,0.41,-0.59443,0.01984,0.41,-0.5693,0.0,0.41,-0.59,-0.01984,0.41,-0.5693,-0.033646,0.41,-0.59443,-0.058168,0.41,-0.57957,-0.065,0.41,-0.607417,-0.092532,0.41,-0.59941,-0.091924,0.41,-0.628076,-0.12059,0.41,-0.627468,-0.112583,0.41,-0.655,-0.14043,0.41,-0.661832,-0.12557,0.41,-0.686354,-0.1507,0.41,-0.70016,-0.13,0.41,-0.72,-0.1507,0.41,-0.73984,-0.12557,0.41,-0.753646,-0.14043,0.41,-0.778168,-0.112583,0.41,-0.785,-0.12059,0.41,-0.812532,-0.091924,0.41,-0.811924,-0.092532,0.41,-0.84059,-0.065,0.41,-0.832583,-0.058168,0.41,-0.86043,-0.033646,0.41,-0.84557,-0.01984,0.41,-0.8707,-0.0,0.41,-0.85,0.01984,0.41,-0.8707,0.033646,0.41,-0.84557,0.058168,0.41,-0.86043,0.065,0.41,-0.832583,0.092532,0.41,-0.84059,0.091924,0.41,-0.811924,0.12059,0.41,-0.812532,0.112583,0.41,-0.785,0.14043,0.41,-0.778168,0.12557,0.41,-0.753646,0.1507,0.41,-0.73984,0.469,0.41,-0.19,0.469,0.41,0.15,0.469,0.55,-0.19,0.469,0.55,0.15,0.487,0.41,-0.19,0.487,0.41,0.15,0.487,0.55,-0.19,0.487,0.55,0.15},["normals"]={0.242536,-0.0,-0.970143,0.241368,0.023773,-0.970143,0.237875,0.047316,-0.970143,0.232092,0.070404,-0.970143,0.224074,0.092814,-0.970143,0.213897,0.114331,-0.970143,0.201661,0.134746,-0.970143,0.187483,0.153863,-0.970143,0.171499,0.171499,-0.970143,0.153863,0.187483,-0.970143,0.134746,0.201661,-0.970143,0.114331,0.213897,-0.970143,0.092814,0.224074,-0.970143,0.070404,0.232092,-0.970143,0.047316,0.237875,-0.970143,0.023773,0.241368,-0.970143,-0.0,0.242536,-0.970143,-0.023773,0.241368,-0.970143,-0.047316,0.237875,-0.970143,-0.070404,0.232092,-0.970143,-0.092814,0.224074,-0.970143,-0.114331,0.213897,-0.970143,-0.134746,0.201661,-0.970143,-0.153863,0.187483,-0.970143,-0.171499,0.171499,-0.970143,-0.187483,0.153863,-0.970143,-0.201661,0.134746,-0.970143,-0.213897,0.114331,-0.970143,-0.224074,0.092814,-0.970143,-0.232092,0.070404,-0.970143,-0.237875,0.047316,-0.970143,-0.241368,0.023773,-0.970143,-0.242536,0.0,-0.970143,-0.241368,-0.023773,-0.970143,-0.237875,-0.047316,-0.970143,-0.232092,-0.070404,-0.970143,-0.224074,-0.092814,-0.970143,-0.213897,-0.114331,-0.970143,-0.201661,-0.134746,-0.970143,-0.187483,-0.153863,-0.970143,-0.171499,-0.171499,-0.970143,-0.153863,-0.187483,-0.970143,-0.134746,-0.201661,-0.970143,-0.114331,-0.213897,-0.970143,-0.092814,-0.224074,-0.970143,-0.070404,-0.232092,-0.970143,-0.047316,-0.237875,-0.970143,-0.023773,-0.241368,-0.970143,-0.0,-0.242536,-0.970143,0.023773,-0.241368,-0.970143,0.047316,-0.237875,-0.970143,0.070404,-0.232092,-0.970143,0.092814,-0.224074,-0.970143,0.114331,-0.213897,-0.970143,0.134746,-0.201661,-0.970143,0.153863,-0.187483,-0.970143,0.171499,-0.171499,-0.970143,0.187483,-0.153863,-0.970143,0.201661,-0.134746,-0.970143,0.213897,-0.114331,-0.970143,0.224074,-0.092814,-0.970143,0.232092,-0.070404,-0.970143,0.237875,-0.047316,-0.970143,0.241368,-0.023773,-0.970143,0.349939,0.0,-0.936773,0.348254,0.0343,-0.936773,0.343215,0.06827,-0.936773,0.33487,0.101582,-0.936773,0.323301,0.133916,-0.936773,0.308618,0.16496,-0.936773,0.290963,0.194415,-0.936773,0.270506,0.221999,-0.936773,0.247444,0.247444,-0.936773,0.221999,0.270506,-0.936773,0.194415,0.290963,-0.936773,0.16496,0.308618,-0.936773,0.133916,0.323301,-0.936773,0.101582,0.33487,-0.936773,0.06827,0.343215,-0.936773,0.0343,0.348254,-0.936773,0.0,0.349939,-0.936773,-0.0343,0.348254,-0.936773,-0.06827,0.343215,-0.936773,-0.101582,0.33487,-0.936773,-0.133916,0.323301,-0.936773,-0.16496,0.308618,-0.936773,-0.194415,0.290963,-0.936773,-0.221999,0.270506,-0.936773,-0.247444,0.247444,-0.936773,-0.270506,0.221999,-0.936773,-0.290963,0.194415,-0.936773,-0.308618,0.16496,-0.936773,-0.323301,0.133916,-0.936773,-0.33487,0.101582,-0.936773,-0.343215,0.06827,-0.936773,-0.348254,0.0343,-0.936773,-0.349939,0.0,-0.936773,-0.348254,-0.0343,-0.936773,-0.343215,-0.06827,-0.936773,-0.33487,-0.101582,-0.936773,-0.323301,-0.133916,-0.936773,-0.308618,-0.16496,-0.936773,-0.290963,-0.194415,-0.936773,-0.270506,-0.221999,-0.936773,-0.247444,-0.247444,-0.936773,-0.221999,-0.270506,-0.936773,-0.194415,-0.290963,-0.936773,-0.16496,-0.308618,-0.936773,-0.133916,-0.323301,-0.936773,-0.101582,-0.33487,-0.936773,-0.06827,-0.343215,-0.936773,-0.0343,-0.348254,-0.936773,0.0,-0.349939,-0.936773,0.0343,-0.348254,-0.936773,0.06827,-0.343215,-0.936773,0.101582,-0.33487,-0.936773,0.133916,-0.323301,-0.936773,0.16496,-0.308618,-0.936773,0.194415,-0.290963,-0.936773,0.221999,-0.270506,-0.936773,0.247444,-0.247444,-0.936773,0.270506,-0.221999,-0.936773,0.290963,-0.194415,-0.936773,0.308618,-0.16496,-0.936773,0.323301,-0.133916,-0.936773,0.33487,-0.101582,-0.936773,0.343215,-0.06827,-0.936773,0.348254,-0.0343,-0.936773,0.666263,-0.0,-0.745717,0.663055,0.065305,-0.745717,0.653461,0.129981,-0.745717,0.637574,0.193406,-0.745717,0.615547,0.254968,-0.745717,0.587591,0.314074,-0.745717,0.553977,0.370156,-0.745717,0.515028,0.422673,-0.745717,0.471119,0.471119,-0.745717,0.422673,0.515028,-0.745717,0.370156,0.553977,-0.745717,0.314074,0.587591,-0.745717,0.254968,0.615547,-0.745717,0.193406,0.637574,-0.745717,0.129981,0.653461,-0.745717,0.065305,0.663055,-0.745717,0.0,0.666263,-0.745717,-0.065305,0.663055,-0.745717,-0.129981,0.653461,-0.745717,-0.193406,0.637574,-0.745717,-0.254968,0.615547,-0.745717,-0.314074,0.587591,-0.745717,-0.370156,0.553977,-0.745717,-0.422673,0.515028,-0.745717,-0.471119,0.471119,-0.745717,-0.515028,0.422673,-0.745717,-0.553977,0.370156,-0.745717,-0.587591,0.314074,-0.745717,-0.615547,0.254968,-0.745717,-0.637574,0.193406,-0.745717,-0.653461,0.129981,-0.745717,-0.663055,0.065305,-0.745717,-0.666263,0.0,-0.745717,-0.663055,-0.065305,-0.745717,-0.653461,-0.129981,-0.745717,-0.637574,-0.193406,-0.745717,-0.615547,-0.254968,-0.745717,-0.587591,-0.314074,-0.745717,-0.553977,-0.370156,-0.745717,-0.515028,-0.422673,-0.745717,-0.471119,-0.471119,-0.745717,-0.422673,-0.515028,-0.745717,-0.370156,-0.553977,-0.745717,-0.314074,-0.587591,-0.745717,-0.254968,-0.615547,-0.745717,-0.193406,-0.637574,-0.745717,-0.129981,-0.653461,-0.745717,-0.065305,-0.663055,-0.745717,-0.0,-0.666263,-0.745717,0.065305,-0.663055,-0.745717,0.129981,-0.653461,-0.745717,0.193406,-0.637574,-0.745717,0.254968,-0.615547,-0.745717,0.314074,-0.587591,-0.745717,0.370156,-0.553977,-0.745717,0.422673,-0.515028,-0.745717,0.471119,-0.471119,-0.745717,0.515028,-0.422673,-0.745717,0.553977,-0.370156,-0.745717,0.587591,-0.314074,-0.745717,0.615547,-0.254968,-0.745717,0.637574,-0.193406,-0.745717,0.653461,-0.129981,-0.745717,0.663055,-0.065305,-0.745717,0.924758,-0.0,-0.380557,0.920305,0.090642,-0.380557,0.906989,0.180411,-0.380557,0.884938,0.268443,-0.380557,0.854365,0.353889,-0.380557,0.815563,0.435928,-0.380557,0.768908,0.513768,-0.380557,0.714847,0.58666,-0.380557,0.653902,0.653902,-0.380557,0.58666,0.714847,-0.380557,0.513768,0.768908,-0.380557,0.435928,0.815563,-0.380557,0.353889,0.854365,-0.380557,0.268443,0.884938,-0.380557,0.180411,0.906989,-0.380557,0.090642,0.920305,-0.380557,0.0,0.924758,-0.380557,-0.090642,0.920305,-0.380557,-0.180411,0.906989,-0.380557,-0.268443,0.884938,-0.380557,-0.353889,0.854365,-0.380557,-0.435928,0.815563,-0.380557,-0.513768,0.768908,-0.380557,-0.58666,0.714847,-0.380557,-0.653902,0.653902,-0.380557,-0.714847,0.58666,-0.380557,-0.768908,0.513768,-0.380557,-0.815563,0.435928,-0.380557,-0.854365,0.353889,-0.380557,-0.884938,0.268443,-0.380557,-0.906989,0.180411,-0.380557,-0.920305,0.090642,-0.380557,-0.924758,0.0,-0.380557,-0.920305,-0.090642,-0.380557,-0.906989,-0.180411,-0.380557,-0.884938,-0.268443,-0.380557,-0.854365,-0.353889,-0.380557,-0.815563,-0.435928,-0.380557,-0.768908,-0.513768,-0.380557,-0.714847,-0.58666,-0.380557,-0.653902,-0.653902,-0.380557,-0.58666,-0.714847,-0.380557,-0.513768,-0.768908,-0.380557,-0.435928,-0.815563,-0.380557,-0.353889,-0.854365,-0.380557,-0.268443,-0.884938,-0.380557,-0.180411,-0.906989,-0.380557,-0.090642,-0.920305,-0.380557,-0.0,-0.924758,-0.380557,0.090642,-0.920305,-0.380557,0.180411,-0.906989,-0.380557,0.268443,-0.884938,-0.380557,0.353889,-0.854365,-0.380557,0.435928,-0.815563,-0.380557,0.513768,-0.768908,-0.380557,0.58666,-0.714847,-0.380557,0.653902,-0.653902,-0.380557,0.714847,-0.58666,-0.380557,0.768908,-0.513768,-0.380557,0.815563,-0.435928,-0.380557,0.854365,-0.353889,-0.380557,0.884938,-0.268443,-0.380557,0.906989,-0.180411,-0.380557,0.920305,-0.090642,-0.380557,0.980581,0.0,-0.196116,0.975859,0.096114,-0.196116,0.961739,0.191302,-0.196116,0.938357,0.284648,-0.196116,0.905938,0.375252,-0.196116,0.864795,0.462243,-0.196116,0.815323,0.544781,-0.196116,0.757999,0.622074,-0.196116,0.693375,0.693375,-0.196116,0.622074,0.757999,-0.196116,0.544781,0.815323,-0.196116,0.462243,0.864795,-0.196116,0.375252,0.905938,-0.196116,0.284648,0.938357,-0.196116,0.191302,0.961739,-0.196116,0.096114,0.975859,-0.196116,0.0,0.980581,-0.196116,-0.096114,0.975859,-0.196116,-0.191302,0.961739,-0.196116,-0.284648,0.938357,-0.196116,-0.375252,0.905938,-0.196116,-0.462243,0.864795,-0.196116,-0.544781,0.815323,-0.196116,-0.622074,0.757999,-0.196116,-0.693375,0.693375,-0.196116,-0.757999,0.622074,-0.196116,-0.815323,0.544781,-0.196116,-0.864795,0.462243,-0.196116,-0.905938,0.375252,-0.196116,-0.938357,0.284648,-0.196116,-0.961739,0.191302,-0.196116,-0.975859,0.096114,-0.196116,-0.980581,0.0,-0.196116,-0.975859,-0.096114,-0.196116,-0.961739,-0.191302,-0.196116,-0.938357,-0.284648,-0.196116,-0.905938,-0.375252,-0.196116,-0.864795,-0.462243,-0.196116,-0.815323,-0.544781,-0.196116,-0.757999,-0.622074,-0.196116,-0.693375,-0.693375,-0.196116,-0.622074,-0.757999,-0.196116,-0.544781,-0.815323,-0.196116,-0.462243,-0.864795,-0.196116,-0.375252,-0.905938,-0.196116,-0.284648,-0.938357,-0.196116,-0.191302,-0.961739,-0.196116,-0.096114,-0.975859,-0.196116,0.0,-0.980581,-0.196116,0.096114,-0.975859,-0.196116,0.191302,-0.961739,-0.196116,0.284648,-0.938357,-0.196116,0.375252,-0.905938,-0.196116,0.462243,-0.864795,-0.196116,0.544781,-0.815323,-0.196116,0.622074,-0.757999,-0.196116,0.693375,-0.693375,-0.196116,0.757999,-0.622074,-0.196116,0.815323,-0.544781,-0.196116,0.864795,-0.462243,-0.196116,0.905938,-0.375252,-0.196116,0.938357,-0.284648,-0.196116,0.961739,-0.191302,-0.196116,0.975859,-0.096114,-0.196116,1.0,-0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,0.0,-1.0,0.0,-0.0,-0.475846,-0.879528,0.0,0.522714,-0.852508,0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,-0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,-0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,-0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,-0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,0.0,-0.0,-1.0,-0.0,0.852508,-0.522714,0.0,0.879528,0.475846,0.0,0.0,1.0,-0.0,-0.879528,0.475846,0.0,-0.852508,-0.522714,-0.19509,0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,-0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,-0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,-0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,-0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,-0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,0.0,-0.0,-0.522714,0.852508,0.0,0.475846,0.879528,0.0,1.0,0.0,0.0,0.475846,-0.879528,0.0,-0.522714,-0.852508,-0.0,-0.980785,-0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,-0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,-0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,-0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,-0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,-0.0,-0.0,1.0,-0.0,0.852508,0.522714,0.0,0.879528,-0.475846,-0.0,0.0,-1.0,-0.0,-0.879528,-0.475846,0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,-0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,-0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,1.0,0.0,0.0,0.522714,0.852508,0.0,-0.475846,0.879528,-0.0,-1.0,-0.0,-0.0,-0.475846,-0.879528,-0.0,0.522714,-0.852508,0.0,0.980785,0.0,-0.19509,0.51267,0.852508,-0.101976,-0.466703,0.879528,0.092833,-0.980785,-0.0,0.19509,-0.466703,-0.879528,0.092833,0.51267,-0.852508,-0.101976,0.92388,-0.0,-0.382683,0.482924,0.852508,-0.200034,-0.439625,0.879528,0.182099,-0.92388,0.0,0.382683,-0.439625,-0.879528,0.182099,0.482924,-0.852508,-0.200034,0.83147,0.0,-0.55557,0.43462,0.852508,-0.290404,-0.395652,0.879528,0.264366,-0.83147,-0.0,0.55557,-0.395652,-0.879528,0.264366,0.43462,-0.852508,-0.290404,0.707107,-0.0,-0.707107,0.369614,0.852508,-0.369614,-0.336474,0.879528,0.336474,-0.707107,0.0,0.707107,-0.336474,-0.879528,0.336474,0.369614,-0.852508,-0.369614,0.55557,-0.0,-0.83147,0.290404,0.852508,-0.43462,-0.264366,0.879528,0.395652,-0.55557,0.0,0.83147,-0.264366,-0.879528,0.395652,0.290404,-0.852508,-0.43462,0.382683,0.0,-0.92388,0.200034,0.852508,-0.482924,-0.182099,0.879528,0.439625,-0.382683,0.0,0.92388,-0.182099,-0.879528,0.439625,0.200034,-0.852508,-0.482924,0.19509,0.0,-0.980785,0.101976,0.852508,-0.51267,-0.092833,0.879528,0.466703,-0.19509,-0.0,0.980785,-0.092833,-0.879528,0.466703,0.101976,-0.852508,-0.51267,0.0,0.0,-1.0,-0.0,0.852508,-0.522714,-0.0,0.879528,0.475846,0.0,-0.0,1.0,0.0,-0.879528,0.475846,0.0,-0.852508,-0.522714,-0.19509,-0.0,-0.980785,-0.101976,0.852508,-0.51267,0.092833,0.879528,0.466703,0.19509,0.0,0.980785,0.092833,-0.879528,0.466703,-0.101976,-0.852508,-0.51267,-0.382683,-0.0,-0.92388,-0.200034,0.852508,-0.482924,0.182099,0.879528,0.439625,0.382683,-0.0,0.92388,0.182099,-0.879528,0.439625,-0.200034,-0.852508,-0.482924,-0.55557,0.0,-0.83147,-0.290404,0.852508,-0.43462,0.264366,0.879528,0.395652,0.55557,-0.0,0.83147,0.264366,-0.879528,0.395652,-0.290404,-0.852508,-0.43462,-0.707107,-0.0,-0.707107,-0.369614,0.852508,-0.369614,0.336474,0.879528,0.336474,0.707107,0.0,0.707107,0.336474,-0.879528,0.336474,-0.369614,-0.852508,-0.369614,-0.83147,0.0,-0.55557,-0.43462,0.852508,-0.290404,0.395652,0.879528,0.264366,0.83147,-0.0,0.55557,0.395652,-0.879528,0.264366,-0.43462,-0.852508,-0.290404,-0.92388,0.0,-0.382683,-0.482924,0.852508,-0.200034,0.439625,0.879528,0.182099,0.92388,-0.0,0.382683,0.439625,-0.879528,0.182099,-0.482924,-0.852508,-0.200034,-0.980785,-0.0,-0.19509,-0.51267,0.852508,-0.101976,0.466703,0.879528,0.092833,0.980785,-0.0,0.19509,0.466703,-0.879528,0.092833,-0.51267,-0.852508,-0.101976,-1.0,0.0,0.0,-0.522714,0.852508,0.0,0.475846,0.879528,-0.0,1.0,-0.0,-0.0,0.475846,-0.879528,-0.0,-0.522714,-0.852508,0.0,-0.980785,0.0,0.19509,-0.51267,0.852508,0.101976,0.466703,0.879528,-0.092833,0.980785,0.0,-0.19509,0.466703,-0.879528,-0.092833,-0.51267,-0.852508,0.101976,-0.92388,0.0,0.382683,-0.482924,0.852508,0.200034,0.439625,0.879528,-0.182099,0.92388,-0.0,-0.382683,0.439625,-0.879528,-0.182099,-0.482924,-0.852508,0.200034,-0.83147,0.0,0.55557,-0.43462,0.852508,0.290404,0.395652,0.879528,-0.264366,0.83147,-0.0,-0.55557,0.395652,-0.879528,-0.264366,-0.43462,-0.852508,0.290404,-0.707107,0.0,0.707107,-0.369614,0.852508,0.369614,0.336474,0.879528,-0.336474,0.707107,0.0,-0.707107,0.336474,-0.879528,-0.336474,-0.369614,-0.852508,0.369614,-0.55557,0.0,0.83147,-0.290404,0.852508,0.43462,0.264366,0.879528,-0.395652,0.55557,0.0,-0.83147,0.264366,-0.879528,-0.395652,-0.290404,-0.852508,0.43462,-0.382683,0.0,0.92388,-0.200034,0.852508,0.482924,0.182099,0.879528,-0.439625,0.382683,-0.0,-0.92388,0.182099,-0.879528,-0.439625,-0.200034,-0.852508,0.482924,-0.19509,-0.0,0.980785,-0.101976,0.852508,0.51267,0.092833,0.879528,-0.466703,0.19509,-0.0,-0.980785,0.092833,-0.879528,-0.466703,-0.101976,-0.852508,0.51267,-0.0,0.0,1.0,-0.0,0.852508,0.522714,0.0,0.879528,-0.475846,0.0,0.0,-1.0,0.0,-0.879528,-0.475846,-0.0,-0.852508,0.522714,0.19509,0.0,0.980785,0.101976,0.852508,0.51267,-0.092833,0.879528,-0.466703,-0.19509,-0.0,-0.980785,-0.092833,-0.879528,-0.466703,0.101976,-0.852508,0.51267,0.382683,0.0,0.92388,0.200034,0.852508,0.482924,-0.182099,0.879528,-0.439625,-0.382683,-0.0,-0.92388,-0.182099,-0.879528,-0.439625,0.200034,-0.852508,0.482924,0.55557,0.0,0.83147,0.290404,0.852508,0.43462,-0.264366,0.879528,-0.395652,-0.55557,-0.0,-0.83147,-0.264366,-0.879528,-0.395652,0.290404,-0.852508,0.43462,0.707107,-0.0,0.707107,0.369614,0.852508,0.369614,-0.336474,0.879528,-0.336474,-0.707107,0.0,-0.707107,-0.336474,-0.879528,-0.336474,0.369614,-0.852508,0.369614,0.83147,0.0,0.55557,0.43462,0.852508,0.290404,-0.395652,0.879528,-0.264366,-0.83147,0.0,-0.55557,-0.395652,-0.879528,-0.264366,0.43462,-0.852508,0.290404,0.92388,-0.0,0.382683,0.482924,0.852508,0.200034,-0.439625,0.879528,-0.182099,-0.92388,-0.0,-0.382683,-0.439625,-0.879528,-0.182099,0.482924,-0.852508,0.200034,0.980785,0.0,0.19509,0.51267,0.852508,0.101976,-0.466703,0.879528,-0.092833,-0.980785,-0.0,-0.19509,-0.466703,-0.879528,-0.092833,0.51267,-0.852508,0.101976,-1.0,0.0,0.0,-0.991445,0.0,-0.130526,-0.965926,0.0,-0.258819,-0.92388,0.0,-0.382683,-0.866025,0.0,-0.5,-0.793353,0.0,-0.608761,-0.707107,0.0,-0.707107,-0.608761,0.0,-0.793353,-0.5,0.0,-0.866025,-0.382683,0.0,-0.92388,-0.258819,0.0,-0.965926,-0.130526,0.0,-0.991445,-0.0,0.0,-1.0,0.130526,0.0,-0.991445,0.258819,0.0,-0.965926,0.382683,0.0,-0.92388,0.5,0.0,-0.866025,0.608761,0.0,-0.793353,0.707107,0.0,-0.707107,0.793353,0.0,-0.608761,0.866025,0.0,-0.5,0.92388,0.0,-0.382683,0.965926,0.0,-0.258819,0.991445,0.0,-0.130526,1.0,0.0,0.0,0.991445,0.0,0.130526,0.965926,0.0,0.258819,0.92388,0.0,0.382683,0.866025,0.0,0.5,0.793353,0.0,0.608761,0.707107,0.0,0.707107,0.608761,0.0,0.793353,0.5,0.0,0.866025,0.382683,0.0,0.92388,0.258819,0.0,0.965926,0.130526,0.0,0.991445,-0.0,0.0,1.0,-0.130526,0.0,0.991445,-0.258819,0.0,0.965926,-0.382683,0.0,0.92388,-0.5,0.0,0.866025,-0.608761,0.0,0.793353,-0.707107,0.0,0.707107,-0.793353,0.0,0.608761,-0.866025,0.0,0.5,-0.92388,0.0,0.382683,-0.965926,0.0,0.258819,-0.991445,0.0,0.130526,-1.0,0.0,0.0,-0.991445,0.0,-0.130526,-0.965926,0.0,-0.258819,-0.92388,0.0,-0.382683,-0.866025,0.0,-0.5,-0.793353,0.0,-0.608761,-0.707107,0.0,-0.707107,-0.608761,0.0,-0.793353,-0.5,0.0,-0.866025,-0.382683,0.0,-0.92388,-0.258819,0.0,-0.965926,-0.130526,0.0,-0.991445,-0.0,0.0,-1.0,0.130526,0.0,-0.991445,0.258819,0.0,-0.965926,0.382683,0.0,-0.92388,0.5,0.0,-0.866025,0.608761,0.0,-0.793353,0.707107,0.0,-0.707107,0.793353,0.0,-0.608761,0.866025,0.0,-0.5,0.92388,0.0,-0.382683,0.965926,0.0,-0.258819,0.991445,0.0,-0.130526,1.0,0.0,0.0,0.991445,0.0,0.130526,0.965926,0.0,0.258819,0.92388,0.0,0.382683,0.866025,0.0,0.5,0.793353,0.0,0.608761,0.707107,0.0,0.707107,0.608761,0.0,0.793353,0.5,0.0,0.866025,0.382683,0.0,0.92388,0.258819,0.0,0.965926,0.130526,0.0,0.991445,-0.0,0.0,1.0,-0.130526,0.0,0.991445,-0.258819,0.0,0.965926,-0.382683,0.0,0.92388,-0.5,0.0,0.866025,-0.608761,0.0,0.793353,-0.707107,0.0,0.707107,-0.793353,0.0,0.608761,-0.866025,0.0,0.5,-0.92388,0.0,0.382683,-0.965926,0.0,0.258819,-0.991445,0.0,0.130526,-1.0,0.0,0.0,-0.991445,0.0,-0.130526,-0.965926,0.0,-0.258819,-0.92388,0.0,-0.382683,-0.866025,0.0,-0.5,-0.793353,0.0,-0.608761,-0.707107,0.0,-0.707107,-0.608761,0.0,-0.793353,-0.5,0.0,-0.866025,-0.382683,0.0,-0.92388,-0.258819,0.0,-0.965926,-0.130526,0.0,-0.991445,-0.0,0.0,-1.0,0.130526,0.0,-0.991445,0.258819,0.0,-0.965926,0.382683,0.0,-0.92388,0.5,0.0,-0.866025,0.608761,0.0,-0.793353,0.707107,0.0,-0.707107,0.793353,0.0,-0.608761,0.866025,0.0,-0.5,0.92388,0.0,-0.382683,0.965926,0.0,-0.258819,0.991445,0.0,-0.130526,1.0,0.0,0.0,0.991445,0.0,0.130526,0.965926,0.0,0.258819,0.92388,0.0,0.382683,0.866025,0.0,0.5,0.793353,0.0,0.608761,0.707107,0.0,0.707107,0.608761,0.0,0.793353,0.5,0.0,0.866025,0.382683,0.0,0.92388,0.258819,0.0,0.965926,0.130526,0.0,0.991445,0.0,0.0,1.0,-0.130526,0.0,0.991445,-0.258819,0.0,0.965926,-0.382683,0.0,0.92388,-0.5,0.0,0.866025,-0.608761,0.0,0.793353,-0.707107,0.0,0.707107,-0.793353,0.0,0.608761,-0.866025,0.0,0.5,-0.92388,0.0,0.382683,-0.965926,0.0,0.258819,-0.991445,0.0,0.130526,-0.57735,-0.57735,-0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,-0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,-0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735,-0.57735,0.57735,0.57735,0.57735},["faces"]={1,2,65,2,66,65,2,3,66,3,67,66,3,4,67,4,68,67,4,5,68,5,69,68,5,6,69,6,70,69,6,7,70,7,71,70,7,8,71,8,72,71,8,9,72,9,73,72,9,10,73,10,74,73,10,11,74,11,75,74,11,12,75,12,76,75,12,13,76,13,77,76,13,14,77,14,78,77,14,15,78,15,79,78,15,16,79,16,80,79,16,17,80,17,81,80,17,18,81,18,82,81,18,19,82,19,83,82,19,20,83,20,84,83,20,21,84,21,85,84,21,22,85,22,86,85,22,23,86,23,87,86,23,24,87,24,88,87,24,25,88,25,89,88,25,26,89,26,90,89,26,27,90,27,91,90,27,28,91,28,92,91,28,29,92,29,93,92,29,30,93,30,94,93,30,31,94,31,95,94,31,32,95,32,96,95,32,33,96,33,97,96,33,34,97,34,98,97,34,35,98,35,99,98,35,36,99,36,100,99,36,37,100,37,101,100,37,38,101,38,102,101,38,39,102,39,103,102,39,40,103,40,104,103,40,41,104,41,105,104,41,42,105,42,106,105,42,43,106,43,107,106,43,44,107,44,108,107,44,45,108,45,109,108,45,46,109,46,110,109,46,47,110,47,111,110,47,48,111,48,112,111,48,49,112,49,113,112,49,50,113,50,114,113,50,51,114,51,115,114,51,52,115,52,116,115,52,53,116,53,117,116,53,54,117,54,118,117,54,55,118,55,119,118,55,56,119,56,120,119,56,57,120,57,121,120,57,58,121,58,122,121,58,59,122,59,123,122,59,60,123,60,124,123,60,61,124,61,125,124,61,62,125,62,126,125,62,63,126,63,127,126,63,64,127,64,128,127,64,1,128,1,65,128,65,66,129,66,130,129,66,67,130,67,131,130,67,68,131,68,132,131,68,69,132,69,133,132,69,70,133,70,134,133,70,71,134,71,135,134,71,72,135,72,136,135,72,73,136,73,137,136,73,74,137,74,138,137,74,75,138,75,139,138,75,76,139,76,140,139,76,77,140,77,141,140,77,78,141,78,142,141,78,79,142,79,143,142,79,80,143,80,144,143,80,81,144,81,145,144,81,82,145,82,146,145,82,83,146,83,147,146,83,84,147,84,148,147,84,85,148,85,149,148,85,86,149,86,150,149,86,87,150,87,151,150,87,88,151,88,152,151,88,89,152,89,153,152,89,90,153,90,154,153,90,91,154,91,155,154,91,92,155,92,156,155,92,93,156,93,157,156,93,94,157,94,158,157,94,95,158,95,159,158,95,96,159,96,160,159,96,97,160,97,161,160,97,98,161,98,162,161,98,99,162,99,163,162,99,100,163,100,164,163,100,101,164,101,165,164,101,102,165,102,166,165,102,103,166,103,167,166,103,104,167,104,168,167,104,105,168,105,169,168,105,106,169,106,170,169,106,107,170,107,171,170,107,108,171,108,172,171,108,109,172,109,173,172,109,110,173,110,174,173,110,111,174,111,175,174,111,112,175,112,176,175,112,113,176,113,177,176,113,114,177,114,178,177,114,115,178,115,179,178,115,116,179,116,180,179,116,117,180,117,181,180,117,118,181,118,182,181,118,119,182,119,183,182,119,120,183,120,184,183,120,121,184,121,185,184,121,122,185,122,186,185,122,123,186,123,187,186,123,124,187,124,188,187,124,125,188,125,189,188,125,126,189,126,190,189,126,127,190,127,191,190,127,128,191,128,192,191,128,65,192,65,129,192,129,130,193,130,194,193,130,131,194,131,195,194,131,132,195,132,196,195,132,133,196,133,197,196,133,134,197,134,198,197,134,135,198,135,199,198,135,136,199,136,200,199,136,137,200,137,201,200,137,138,201,138,202,201,138,139,202,139,203,202,139,140,203,140,204,203,140,141,204,141,205,204,141,142,205,142,206,205,142,143,206,143,207,206,143,144,207,144,208,207,144,145,208,145,209,208,145,146,209,146,210,209,146,147,210,147,211,210,147,148,211,148,212,211,148,149,212,149,213,212,149,150,213,150,214,213,150,151,214,151,215,214,151,152,215,152,216,215,152,153,216,153,217,216,153,154,217,154,218,217,154,155,218,155,219,218,155,156,219,156,220,219,156,157,220,157,221,220,157,158,221,158,222,221,158,159,222,159,223,222,159,160,223,160,224,223,160,161,224,161,225,224,161,162,225,162,226,225,162,163,226,163,227,226,163,164,227,164,228,227,164,165,228,165,229,228,165,166,229,166,230,229,166,167,230,167,231,230,167,168,231,168,232,231,168,169,232,169,233,232,169,170,233,170,234,233,170,171,234,171,235,234,171,172,235,172,236,235,172,173,236,173,237,236,173,174,237,174,238,237,174,175,238,175,239,238,175,176,239,176,240,239,176,177,240,177,241,240,177,178,241,178,242,241,178,179,242,179,243,242,179,180,243,180,244,243,180,181,244,181,245,244,181,182,245,182,246,245,182,183,246,183,247,246,183,184,247,184,248,247,184,185,248,185,249,248,185,186,249,186,250,249,186,187,250,187,251,250,187,188,251,188,252,251,188,189,252,189,253,252,189,190,253,190,254,253,190,191,254,191,255,254,191,192,255,192,256,255,192,129,256,129,193,256,193,194,257,194,258,257,194,195,258,195,259,258,195,196,259,196,260,259,196,197,260,197,261,260,197,198,261,198,262,261,198,199,262,199,263,262,199,200,263,200,264,263,200,201,264,201,265,264,201,202,265,202,266,265,202,203,266,203,267,266,203,204,267,204,268,267,204,205,268,205,269,268,205,206,269,206,270,269,206,207,270,207,271,270,207,208,271,208,272,271,208,209,272,209,273,272,209,210,273,210,274,273,210,211,274,211,275,274,211,212,275,212,276,275,212,213,276,213,277,276,213,214,277,214,278,277,214,215,278,215,279,278,215,216,279,216,280,279,216,217,280,217,281,280,217,218,281,218,282,281,218,219,282,219,283,282,219,220,283,220,284,283,220,221,284,221,285,284,221,222,285,222,286,285,222,223,286,223,287,286,223,224,287,224,288,287,224,225,288,225,289,288,225,226,289,226,290,289,226,227,290,227,291,290,227,228,291,228,292,291,228,229,292,229,293,292,229,230,293,230,294,293,230,231,294,231,295,294,231,232,295,232,296,295,232,233,296,233,297,296,233,234,297,234,298,297,234,235,298,235,299,298,235,236,299,236,300,299,236,237,300,237,301,300,237,238,301,238,302,301,238,239,302,239,303,302,239,240,303,240,304,303,240,241,304,241,305,304,241,242,305,242,306,305,242,243,306,243,307,306,243,244,307,244,308,307,244,245,308,245,309,308,245,246,309,246,310,309,246,247,310,247,311,310,247,248,311,248,312,311,248,249,312,249,313,312,249,250,313,250,314,313,250,251,314,251,315,314,251,252,315,252,316,315,252,253,316,253,317,316,253,254,317,254,318,317,254,255,318,255,319,318,255,256,319,256,320,319,256,193,320,193,257,320,321,327,322,327,328,322,322,328,323,328,329,323,323,329,324,329,330,324,324,330,325,330,331,325,325,331,326,331,332,326,326,332,321,332,327,321,327,333,328,333,334,328,328,334,329,334,335,329,329,335,330,335,336,330,330,336,331,336,337,331,331,337,332,337,338,332,332,338,327,338,333,327,333,339,334,339,340,334,334,340,335,340,341,335,335,341,336,341,342,336,336,342,337,342,343,337,337,343,338,343,344,338,338,344,333,344,339,333,339,345,340,345,346,340,340,346,341,346,347,341,341,347,342,347,348,342,342,348,343,348,349,343,343,349,344,349,350,344,344,350,339,350,345,339,345,351,346,351,352,346,346,352,347,352,353,347,347,353,348,353,354,348,348,354,349,354,355,349,349,355,350,355,356,350,350,356,345,356,351,345,351,357,352,357,358,352,352,358,353,358,359,353,353,359,354,359,360,354,354,360,355,360,361,355,355,361,356,361,362,356,356,362,351,362,357,351,357,363,358,363,364,358,358,364,359,364,365,359,359,365,360,365,366,360,360,366,361,366,367,361,361,367,362,367,368,362,362,368,357,368,363,357,363,369,364,369,370,364,364,370,365,370,371,365,365,371,366,371,372,366,366,372,367,372,373,367,367,373,368,373,374,368,368,374,363,374,369,363,369,375,370,375,376,370,370,376,371,376,377,371,371,377,372,377,378,372,372,378,373,378,379,373,373,379,374,379,380,374,374,380,369,380,375,369,375,381,376,381,382,376,376,382,377,382,383,377,377,383,378,383,384,378,378,384,379,384,385,379,379,385,380,385,386,380,380,386,375,386,381,375,381,387,382,387,388,382,382,388,383,388,389,383,383,389,384,389,390,384,384,390,385,390,391,385,385,391,386,391,392,386,386,392,381,392,387,381,387,393,388,393,394,388,388,394,389,394,395,389,389,395,390,395,396,390,390,396,391,396,397,391,391,397,392,397,398,392,392,398,387,398,393,387,393,399,394,399,400,394,394,400,395,400,401,395,395,401,396,401,402,396,396,402,397,402,403,397,397,403,398,403,404,398,398,404,393,404,399,393,399,405,400,405,406,400,400,406,401,406,407,401,401,407,402,407,408,402,402,408,403,408,409,403,403,409,404,409,410,404,404,410,399,410,405,399,405,411,406,411,412,406,406,412,407,412,413,407,407,413,408,413,414,408,408,414,409,414,415,409,409,415,410,415,416,410,410,416,405,416,411,405,411,417,412,417,418,412,412,418,413,418,419,413,413,419,414,419,420,414,414,420,415,420,421,415,415,421,416,421,422,416,416,422,411,422,417,411,417,423,418,423,424,418,418,424,419,424,425,419,419,425,420,425,426,420,420,426,421,426,427,421,421,427,422,427,428,422,422,428,417,428,423,417,423,429,424,429,430,424,424,430,425,430,431,425,425,431,426,431,432,426,426,432,427,432,433,427,427,433,428,433,434,428,428,434,423,434,429,423,429,435,430,435,436,430,430,436,431,436,437,431,431,437,432,437,438,432,432,438,433,438,439,433,433,439,434,439,440,434,434,440,429,440,435,429,435,441,436,441,442,436,436,442,437,442,443,437,437,443,438,443,444,438,438,444,439,444,445,439,439,445,440,445,446,440,440,446,435,446,441,435,441,447,442,447,448,442,442,448,443,448,449,443,443,449,444,449,450,444,444,450,445,450,451,445,445,451,446,451,452,446,446,452,441,452,447,441,447,453,448,453,454,448,448,454,449,454,455,449,449,455,450,455,456,450,450,456,451,456,457,451,451,457,452,457,458,452,452,458,447,458,453,447,453,459,454,459,460,454,454,460,455,460,461,455,455,461,456,461,462,456,456,462,457,462,463,457,457,463,458,463,464,458,458,464,453,464,459,453,459,465,460,465,466,460,460,466,461,466,467,461,461,467,462,467,468,462,462,468,463,468,469,463,463,469,464,469,470,464,464,470,459,470,465,459,465,471,466,471,472,466,466,472,467,472,473,467,467,473,468,473,474,468,468,474,469,474,475,469,469,475,470,475,476,470,470,476,465,476,471,465,471,477,472,477,478,472,472,478,473,478,479,473,473,479,474,479,480,474,474,480,475,480,481,475,475,481,476,481,482,476,476,482,471,482,477,471,477,483,478,483,484,478,478,484,479,484,485,479,479,485,480,485,486,480,480,486,481,486,487,481,481,487,482,487,488,482,482,488,477,488,483,477,483,489,484,489,490,484,484,490,485,490,491,485,485,491,486,491,492,486,486,492,487,492,493,487,487,493,488,493,494,488,488,494,483,494,489,483,489,495,490,495,496,490,490,496,491,496,497,491,491,497,492,497,498,492,492,498,493,498,499,493,493,499,494,499,500,494,494,500,489,500,495,489,495,501,496,501,502,496,496,502,497,502,503,497,497,503,498,503,504,498,498,504,499,504,505,499,499,505,500,505,506,500,500,506,495,506,501,495,501,507,502,507,508,502,502,508,503,508,509,503,503,509,504,509,510,504,504,510,505,510,511,505,505,511,506,511,512,506,506,512,501,512,507,501,507,321,508,321,322,508,508,322,509,322,323,509,509,323,510,323,324,510,510,324,511,324,325,511,511,325,512,325,326,512,512,326,507,326,321,507,513,519,514,519,520,514,514,520,515,520,521,515,515,521,516,521,522,516,516,522,517,522,523,517,517,523,518,523,524,518,518,524,513,524,519,513,519,525,520,525,526,520,520,526,521,526,527,521,521,527,522,527,528,522,522,528,523,528,529,523,523,529,524,529,530,524,524,530,519,530,525,519,525,531,526,531,532,526,526,532,527,532,533,527,527,533,528,533,534,528,528,534,529,534,535,529,529,535,530,535,536,530,530,536,525,536,531,525,531,537,532,537,538,532,532,538,533,538,539,533,533,539,534,539,540,534,534,540,535,540,541,535,535,541,536,541,542,536,536,542,531,542,537,531,537,543,538,543,544,538,538,544,539,544,545,539,539,545,540,545,546,540,540,546,541,546,547,541,541,547,542,547,548,542,542,548,537,548,543,537,543,549,544,549,550,544,544,550,545,550,551,545,545,551,546,551,552,546,546,552,547,552,553,547,547,553,548,553,554,548,548,554,543,554,549,543,549,555,550,555,556,550,550,556,551,556,557,551,551,557,552,557,558,552,552,558,553,558,559,553,553,559,554,559,560,554,554,560,549,560,555,549,555,561,556,561,562,556,556,562,557,562,563,557,557,563,558,563,564,558,558,564,559,564,565,559,559,565,560,565,566,560,560,566,555,566,561,555,561,567,562,567,568,562,562,568,563,568,569,563,563,569,564,569,570,564,564,570,565,570,571,565,565,571,566,571,572,566,566,572,561,572,567,561,567,573,568,573,574,568,568,574,569,574,575,569,569,575,570,575,576,570,570,576,571,576,577,571,571,577,572,577,578,572,572,578,567,578,573,567,573,579,574,579,580,574,574,580,575,580,581,575,575,581,576,581,582,576,576,582,577,582,583,577,577,583,578,583,584,578,578,584,573,584,579,573,579,585,580,585,586,580,580,586,581,586,587,581,581,587,582,587,588,582,582,588,583,588,589,583,583,589,584,589,590,584,584,590,579,590,585,579,585,591,586,591,592,586,586,592,587,592,593,587,587,593,588,593,594,588,588,594,589,594,595,589,589,595,590,595,596,590,590,596,585,596,591,585,591,597,592,597,598,592,592,598,593,598,599,593,593,599,594,599,600,594,594,600,595,600,601,595,595,601,596,601,602,596,596,602,591,602,597,591,597,603,598,603,604,598,598,604,599,604,605,599,599,605,600,605,606,600,600,606,601,606,607,601,601,607,602,607,608,602,602,608,597,608,603,597,603,609,604,609,610,604,604,610,605,610,611,605,605,611,606,611,612,606,606,612,607,612,613,607,607,613,608,613,614,608,608,614,603,614,609,603,609,615,610,615,616,610,610,616,611,616,617,611,611,617,612,617,618,612,612,618,613,618,619,613,613,619,614,619,620,614,614,620,609,620,615,609,615,621,616,621,622,616,616,622,617,622,623,617,617,623,618,623,624,618,618,624,619,624,625,619,619,625,620,625,626,620,620,626,615,626,621,615,621,627,622,627,628,622,622,628,623,628,629,623,623,629,624,629,630,624,624,630,625,630,631,625,625,631,626,631,632,626,626,632,621,632,627,621,627,633,628,633,634,628,628,634,629,634,635,629,629,635,630,635,636,630,630,636,631,636,637,631,631,637,632,637,638,632,632,638,627,638,633,627,633,639,634,639,640,634,634,640,635,640,641,635,635,641,636,641,642,636,636,642,637,642,643,637,637,643,638,643,644,638,638,644,633,644,639,633,639,645,640,645,646,640,640,646,641,646,647,641,641,647,642,647,648,642,642,648,643,648,649,643,643,649,644,649,650,644,644,650,639,650,645,639,645,651,646,651,652,646,646,652,647,652,653,647,647,653,648,653,654,648,648,654,649,654,655,649,649,655,650,655,656,650,650,656,645,656,651,645,651,657,652,657,658,652,652,658,653,658,659,653,653,659,654,659,660,654,654,660,655,660,661,655,655,661,656,661,662,656,656,662,651,662,657,651,657,663,658,663,664,658,658,664,659,664,665,659,659,665,660,665,666,660,660,666,661,666,667,661,661,667,662,667,668,662,662,668,657,668,663,657,663,669,664,669,670,664,664,670,665,670,671,665,665,671,666,671,672,666,666,672,667,672,673,667,667,673,668,673,674,668,668,674,663,674,669,663,669,675,670,675,676,670,670,676,671,676,677,671,671,677,672,677,678,672,672,678,673,678,679,673,673,679,674,679,680,674,674,680,669,680,675,669,675,681,676,681,682,676,676,682,677,682,683,677,677,683,678,683,684,678,678,684,679,684,685,679,679,685,680,685,686,680,680,686,675,686,681,675,681,687,682,687,688,682,682,688,683,688,689,683,683,689,684,689,690,684,684,690,685,690,691,685,685,691,686,691,692,686,686,692,681,692,687,681,687,693,688,693,694,688,688,694,689,694,695,689,689,695,690,695,696,690,690,696,691,696,697,691,691,697,692,697,698,692,692,698,687,698,693,687,693,699,694,699,700,694,694,700,695,700,701,695,695,701,696,701,702,696,696,702,697,702,703,697,697,703,698,703,704,698,698,704,693,704,699,693,699,513,700,513,514,700,700,514,701,514,515,701,701,515,702,515,516,702,702,516,703,516,517,703,703,517,704,517,518,704,704,518,699,518,513,699,705,706,753,706,754,753,706,707,754,707,755,754,707,708,755,708,756,755,708,709,756,709,757,756,709,710,757,710,758,757,710,711,758,711,759,758,711,712,759,712,760,759,712,713,760,713,761,760,713,714,761,714,762,761,714,715,762,715,763,762,715,716,763,716,764,763,716,717,764,717,765,764,717,718,765,718,766,765,718,719,766,719,767,766,719,720,767,720,768,767,720,721,768,721,769,768,721,722,769,722,770,769,722,723,770,723,771,770,723,724,771,724,772,771,724,725,772,725,773,772,725,726,773,726,774,773,726,727,774,727,775,774,727,728,775,728,776,775,728,729,776,729,777,776,729,730,777,730,778,777,730,731,778,731,779,778,731,732,779,732,780,779,732,733,780,733,781,780,733,734,781,734,782,781,734,735,782,735,783,782,735,736,783,736,784,783,736,737,784,737,785,784,737,738,785,738,786,785,738,739,786,739,787,786,739,740,787,740,788,787,740,741,788,741,789,788,741,742,789,742,790,789,742,743,790,743,791,790,743,744,791,744,792,791,744,745,792,745,793,792,745,746,793,746,794,793,746,747,794,747,795,794,747,748,795,748,796,795,748,749,796,749,797,796,749,750,797,750,798,797,750,751,798,751,799,798,751,752,799,752,800,799,752,705,800,705,753,800,753,754,801,754,802,801,754,755,802,755,803,802,755,756,803,756,804,803,756,757,804,757,805,804,757,758,805,758,806,805,758,759,806,759,807,806,759,760,807,760,808,807,760,761,808,761,809,808,761,762,809,762,810,809,762,763,810,763,811,810,763,764,811,764,812,811,764,765,812,765,813,812,765,766,813,766,814,813,766,767,814,767,815,814,767,768,815,768,816,815,768,769,816,769,817,816,769,770,817,770,818,817,770,771,818,771,819,818,771,772,819,772,820,819,772,773,820,773,821,820,773,774,821,774,822,821,774,775,822,775,823,822,775,776,823,776,824,823,776,777,824,777,825,824,777,778,825,778,826,825,778,779,826,779,827,826,779,780,827,780,828,827,780,781,828,781,829,828,781,782,829,782,830,829,782,783,830,783,831,830,783,784,831,784,832,831,784,785,832,785,833,832,785,786,833,786,834,833,786,787,834,787,835,834,787,788,835,788,836,835,788,789,836,789,837,836,789,790,837,790,838,837,790,791,838,791,839,838,791,792,839,792,840,839,792,793,840,793,841,840,793,794,841,794,842,841,794,795,842,795,843,842,795,796,843,796,844,843,796,797,844,797,845,844,797,798,845,798,846,845,798,799,846,799,847,846,799,800,847,800,848,847,800,753,848,753,801,848,850,852,849,853,850,849,849,852,851,851,853,849,850,856,852,854,850,853,854,856,850,852,856,851,855,853,851,851,856,855,855,854,853,856,854,855},["pivot"]={0,0,0},["axis"]={0,1,0}}
]=])
install(vacuumshared,"ModuleScript","VacuumConfig",[=[return {
	Name="Dustfall Handheld Lunar Vacuum MK1",
	Radius=2.5,Rate=5,Capacity=30,
	HoldTimeout=0.65,Tick=0.1,MaxNozzleDistance=5,
	ReferenceGroundOffset=3, -- Original unscaled rig; adjust grip with actual foot height.
	HoldOffset=CFrame.new(0.85,-0.45,-0.8)*CFrame.Angles(math.rad(-25),0,0),
	HandContact=CFrame.new(0,-0.30,0.17),
	NozzleOffset=CFrame.new(0,-0.40,-1.66),
	SuctionSoundId="", -- Set only an audio ID the experience is authorized to use.
	TurbineSpeed=32,
}
]=])
install(vacuumserver,"ModuleScript","CoinLedger",[=[-- Pure DataStore transformations. No callback mutates the input, yields,
-- assigns defaults to failed reads, or overwrites unknown future player fields.
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.EconomyConfig)
local Ledger={}
assert(Config.DUST_TO_COIN_RATE==1,"This economy requires exactly 1 Dust = 1 Coin")

local function integer(value)
	return type(value)=="number" and value==value and value>=0 and value%1==0 and value<=Config.MaxCoins
end

local function read(value)
	if value==nil then return {schemaVersion=1,Coins=0,saleSequence=0,saleAmount=0} end
	assert(type(value)=="table" and integer(value.Coins),"Invalid saved Coins data; refusing default overwrite")
	assert(value.schemaVersion==nil or value.schemaVersion==1,"Unsupported saved data schema")
	local record=table.clone(value)
	record.schemaVersion=1
	record.saleSequence=record.saleSequence or 0
	record.saleAmount=record.saleAmount or 0
	assert(integer(record.saleSequence) and integer(record.saleAmount),"Invalid transaction sequence")
	if record.sessionId~=nil then
		assert(type(record.sessionId)=="string" and integer(record.leaseUntil),"Invalid saved session lock")
	end
	return record
end

function Ledger.base(value,owner)
	local source=value.base
	if source==nil then return {version=1,ownerId=owner,purchased={},levels={},expansions={}} end
	assert(type(source)=="table" and source.version==1 and source.ownerId==owner,"Invalid base ownership/schema")
	assert(type(source.purchased)=="table" and type(source.levels)=="table" and type(source.expansions)=="table","Invalid saved base")
	for key,value in source.purchased do assert(type(key)=="string" and type(value)=="boolean","Invalid saved construction flag") end
	for key,value in source.levels do assert(type(key)=="string" and integer(value),"Invalid saved building level") end
	local base=table.clone(source)
	base.purchased,base.levels,base.expansions=table.clone(source.purchased),table.clone(source.levels),table.clone(source.expansions)
	return base
end

function Ledger.claim(value,session,now,owner)
	local record=read(value)
	if record.sessionId and record.sessionId~=session and record.leaseUntil>now then return nil,"SessionBusy" end
	if record.sessionId~=session then record.saleSequence,record.saleAmount=0,0 end
	record.sessionId,record.leaseUntil=session,now+Config.LeaseSeconds
	if owner then record.base=Ledger.base(record,owner) end
	return record
end

function Ledger.build(value,session,owner,definition,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local base=Ledger.base(record,owner)
	-- Purchase flag is the idempotency key, so unknown-outcome retries never charge twice.
	if base.purchased[definition.SaveKey]~=true then
		for _,key in definition.Prerequisites do if base.purchased[key]~=true then return nil,"Prerequisite" end end
		assert(integer(definition.Price),"Invalid server building price")
		if record.Coins<definition.Price then return nil,"InsufficientCoins" end
		record.Coins-=definition.Price
		base.purchased[definition.SaveKey]=true
		base.levels[definition.Id]=1
	end
	record.base=base
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.renew(value,session,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.sell(value,session,sequence,dust,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	assert(integer(sequence) and sequence>0 and integer(dust) and dust>0,"Invalid server sale")
	if sequence==record.saleSequence then
		assert(record.saleAmount==dust,"Sale retry amount changed")
	elseif sequence==record.saleSequence+1 then
		local amount=dust*Config.DUST_TO_COIN_RATE
		assert(record.Coins<=Config.MaxCoins-amount,"Coins overflow")
		record.Coins+=amount
		record.saleSequence,record.saleAmount=sequence,dust
	else return nil,"SequenceMismatch" end
	-- UpdateAsync rechecks ownership atomically, including after an expired lease.
	-- If a new server claimed first, the callback above rejects the old owner.
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.release(value,session)
	if value==nil then return nil end
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.sessionId,record.leaseUntil=nil,nil
	return record
end

return Ledger
]=])
install(vacuumserver,"ModuleScript","EconomyService",[=[local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local HttpService=game:GetService("HttpService")
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.EconomyConfig)
local Ledger=require(script.Parent.CoinLedger)
local BaseConfig=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local name=Config.StoreName..(if RunService:IsStudio() then Config.StudioSuffix else "")
local DataStores=game:GetService("DataStoreService")
local store
local Economy={}
local accounts={}
local shuttingDown=false

local function publish(player,account)
	if accounts[player]~=account or not player.Parent then return end
	player:SetAttribute("CoinsReady",account.ready and account.expires>os.time() and not account.closing)
	player:SetAttribute("EconomyStatus",account.status)
	if account.coins~=nil then player:SetAttribute("Coins",account.coins) end
end

local function update(player,account,transform)
	if account.busy then return nil,"Busy" end
	account.busy=true
	local outcome,reason
	for attempt=1,3 do
		local ok,result=pcall(function()
			-- An unpublished Studio place can reject GetDataStore itself. Keep
			-- that failure inside the retry boundary so the vacuum still loads.
			store=store or DataStores:GetDataStore(name)
			return store:UpdateAsync("player_"..player.UserId,function(old)
				local value,message=transform(old)
				reason=message
				return value
			end)
		end)
		if ok then outcome=result; if not outcome then reason=reason or "Unavailable" end; break end
		reason="Unavailable"
		warn("Dustfall Coins request failed for "..player.UserId..": "..tostring(result))
		if attempt<3 then task.wait(attempt*0.5) end
	end
	account.busy=false
	if accounts[player]~=account then return nil,"Closed" end
	return outcome,reason
end

function Economy.ready(player)
	local account=accounts[player]
	return account~=nil and account.ready and not account.closing and not shuttingDown and account.expires>os.time()
end

function Economy.open(player)
	if accounts[player] or shuttingDown then return end
	local account={session=HttpService:GenerateGUID(false),ready=false,busy=false,expires=0,status="Loading Coins"}
	accounts[player]=account
	player:SetAttribute("Coins",nil)
	publish(player,account)
	while accounts[player]==account and player.Parent==Players and not account.closing do
		local result,reason=update(player,account,function(old) return Ledger.claim(old,account.session,os.time(),player.UserId) end)
		if result then
			account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
			account.base=Ledger.base(result,player.UserId)
			account.ready,account.status=true,"Ready"
			publish(player,account)
			return
		end
		account.status=if reason=="SessionBusy" then "Waiting for previous session" else "Coins unavailable; retrying"
		publish(player,account)
		task.wait(Config.RetrySeconds)
	end
end

function Economy.base(player)
	local account=accounts[player]
	return if Economy.ready(player) then Ledger.base({base=account.base},player.UserId) else nil
end

function Economy.build(player,id)
	local account=accounts[player]
	if not account or account.closing then return nil,"Closed" end
	local definition
	for _,item in BaseConfig.Buildings do if item.Id==id then definition=item; break end end
	if not definition then return nil,"UnknownBuilding" end
	local result,reason=update(player,account,function(old)
		return Ledger.build(old,account.session,player.UserId,definition,os.time())
	end)
	if not result then
		if reason=="SessionLost" then account.ready=false; publish(player,account) end
		return nil,reason
	end
	account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
	account.base=Ledger.base(result,player.UserId)
	account.ready,account.status=true,"Ready"
	publish(player,account)
	return Ledger.base(result,player.UserId)
end

function Economy.transaction(player,dust)
	if not Economy.ready(player) then return nil end
	local account=accounts[player]
	return {session=account.session,sequence=account.sequence+1,dust=dust}
end

function Economy.commit(player,transaction)
	local account=accounts[player]
	if not account or account.closing or account.session~=transaction.session then return nil,"Closed" end
	local result,reason=update(player,account,function(old)
		return Ledger.sell(old,transaction.session,transaction.sequence,transaction.dust,os.time())
	end)
	if result then
		account.coins,account.sequence,account.expires=result.Coins,result.saleSequence,result.leaseUntil
		account.ready,account.status=true,"Ready"
		publish(player,account)
		return result.Coins
	end
	if reason=="SessionLost" or reason=="SequenceMismatch" then account.ready=false end
	account.status="Sale pending; retrying save"
	publish(player,account)
	return nil,reason
end

function Economy.close(player)
	local account=accounts[player]
	if not account or account.closing then return end
	account.closing=true
	account.ready=false
	publish(player,account)
	local deadline=os.clock()+20
	while account.busy and os.clock()<deadline do task.wait(0.1) end
	if not account.busy then update(player,account,function(old) return Ledger.release(old,account.session) end) end
	if accounts[player]==account then accounts[player]=nil end
end

task.spawn(function()
	while not shuttingDown do
		task.wait(Config.RefreshSeconds)
		for player,account in accounts do
			if account.ready and not account.closing and not account.busy then
				task.spawn(function()
					local result,reason=update(player,account,function(old) return Ledger.renew(old,account.session,os.time()) end)
					if result then account.expires=result.leaseUntil; account.status="Ready"
					elseif reason=="SessionLost" then account.ready=false; account.status="Coins session unavailable"
					else account.status="Coins connection interrupted" end
					publish(player,account)
				end)
			end
		end
	end
end)

game:BindToClose(function()
	shuttingDown=true
	for player in accounts do task.spawn(Economy.close,player) end
	local deadline=os.clock()+25
	while next(accounts) and os.clock()<deadline do task.wait(0.1) end
end)

return Economy
]=])
install(vacuumserver,"ModuleScript","SellService",[=[local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Config=require(Shared.EconomyConfig)
local Inventory=require(script.Parent.VacuumInventory)
local Economy=require(script.Parent.EconomyService)
local Sell={}
local jobs={}
local lastRequest={}
local request,result

function Sell.remove(player)
	if jobs[player] then jobs[player].cancelled=true end
	jobs[player],lastRequest[player]=nil,nil
	task.spawn(Economy.close,player)
end

function Sell.request(player)
		if not result then return end
		if jobs[player] then return end
		local now=os.clock()
		if now-(lastRequest[player] or -math.huge)<Config.RequestCooldown then result:FireClient(player,"RateLimited",0); return end
		lastRequest[player]=now
		if not Economy.ready(player) then result:FireClient(player,"Unavailable",0); return end
		local quantity=Inventory.beginSale(player)
		if not quantity then result:FireClient(player,"Empty",0); return end
		local transaction=Economy.transaction(player,quantity)
		if not transaction then
			Inventory.cancelSale(player)
			result:FireClient(player,"Unavailable",0)
			return
		end
		local job={quantity=quantity,transaction=transaction}
		jobs[player]=job
		task.spawn(function()
			while not job.cancelled and player.Parent==Players do
				local balance,reason=Economy.commit(player,transaction)
				if balance~=nil then
					if not job.cancelled then
						Inventory.finishSale(player,quantity)
						jobs[player]=nil
						result:FireClient(player,"Sold",quantity*Config.DUST_TO_COIN_RATE)
					end
					return
				end
				if reason=="Closed" then return end
				if reason=="SessionLost" or reason=="SequenceMismatch" then
					result:FireClient(player,"SessionLost",0)
					return -- Keep dust locked; never retry with a new sale ID.
				end
				result:FireClient(player,"Pending",0)
				task.wait(Config.RetrySeconds)
			end
		end)
end

function Sell.start()
	request=Instance.new("RemoteEvent")
	request.Name,request.Parent="SellDust",Shared
	result=Instance.new("RemoteEvent")
	result.Name,result.Parent="SaleResult",Shared
	request.OnServerEvent:Connect(function(player,...)
		if select("#",...)~=0 then return end
		Sell.request(player)
	end)
end

return Sell
]=])
install(vacuumserver,"Script","Vacuum",[=[local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated:WaitForChild("DustfallVacuum")
local Config=require(Shared.VacuumConfig)
local Budget=require(Shared.CollectionBudget)
local Inventory=require(script.Parent.VacuumInventory)
local Economy=require(script.Parent.EconomyService)
local Sell=require(script.Parent.SellService)
local Model=require(script.Parent.VacuumModel)
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
-- The existing dust service remains the single authoritative resource ledger.
Replicated:WaitForChild("DustfallDust"):WaitForChild("DustChanges")
local Dust=require(game:GetService("ServerScriptService").DustRuntime.DustService)
local intent=Instance.new("RemoteEvent")
intent.Name,intent.Parent="VacuumIntent",Shared
local states={}
local initialized={}
Sell.start()

local function stop(state)
	state.active,state.tokens=false,0
	if state.tool then state.tool:SetAttribute("SuctionActive",false) end
end

local function valid(player,state)
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	return character and root and humanoid and humanoid.Health>0 and state.tool and state.tool.Parent==character
		and state.nozzle and state.nozzle.Parent and (state.nozzle.WorldPosition-root.Position).Magnitude<=Config.MaxNozzleDistance
end

local function spawn(player,character)
	local backpack=player:WaitForChild("Backpack",10)
	if not backpack or player.Parent~=Players or player.Character~=character then return end
	local old=states[player]
	if old then stop(old); Model.releasePose(old); if old.tool then old.tool:Destroy() end end
	local tool,nozzle=Model.create()
	local state={tool=tool,nozzle=nozzle,active=false,tokens=0,lastIntent=0,lastPacket=-math.huge}
	states[player]=state
	tool.Unequipped:Connect(function() stop(state); Model.releasePose(state) end)
	tool.Parent=backpack
end

local function added(player)
	if initialized[player] or player.Parent~=Players then return end
	initialized[player]=true
	Inventory.add(player)
	task.spawn(Economy.open,player)
	player.CharacterAdded:Connect(function(character) task.spawn(spawn,player,character) end)
	if player.Character then task.spawn(spawn,player,player.Character) end
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player)
	local state=states[player]
	if state then Model.releasePose(state) end
	states[player]=nil
	initialized[player]=nil
	Sell.remove(player)
	Inventory.remove(player)
end)
for _,player in Players:GetPlayers() do added(player) end

intent.OnServerEvent:Connect(function(player,action)
	local state=states[player]
	if not state then return end
	if action==false then stop(state); return end
	local now=os.clock()
	if not valid(player,state) then return end
	if action==true then
		if now-state.lastPacket<0.08 then return end
		state.lastPacket=now
		state.active,state.lastIntent=true,now
	end
end)

local accumulated=0
RunService.PreSimulation:Connect(function(dt)
	accumulated+=dt
	local collect=accumulated>=Config.Tick
	local elapsed=accumulated
	if collect then accumulated=0 end
	for player,state in states do
		local character=player.Character
		local root=character and character:FindFirstChild("HumanoidRootPart")
		if not valid(player,state) then stop(state); Model.releasePose(state); continue end
		Model.pose(character,state.tool,root,state)
		local active=state.active and os.clock()-state.lastIntent<=Config.HoldTimeout and Inventory.room(player)>0
		state.tool:SetAttribute("SuctionActive",active)
		if not collect then continue end
		state.tokens=Budget.advance(state.tokens,elapsed,Config.Rate,active)
		if state.tokens<1 then continue end
		local up=(root.Position-Planet.Center).Unit
		local origin=state.nozzle.WorldPosition
		local ray=RaycastParams.new()
		ray.FilterType=Enum.RaycastFilterType.Include
		ray.FilterDescendantsInstances={workspace.Terrain}
		local bases=workspace:FindFirstChild("DustfallBases")
		if bases then ray.FilterDescendantsInstances={workspace.Terrain,bases} end
		ray.RespectCanCollide=true
		-- A short nozzle-forward probe angled down in the local planetary frame.
		local direction=state.nozzle.WorldCFrame.LookVector*1.1-up*2
		local hit=workspace:Raycast(origin,direction.Unit*Config.Radius,ray)
		if not hit or hit.Instance~=workspace.Terrain or (hit.Position-origin).Magnitude>Config.Radius then continue end
		local removed=Dust.cleanAt(hit.Position,Config.Radius,math.min(1,Inventory.room(player)),function(point)
			local delta=point-origin
			if delta.Magnitude>Config.Radius or delta:Dot(state.nozzle.WorldCFrame.LookVector)<-0.25 then return false end
			local obstruction=workspace:Raycast(origin,delta,ray)
			return not obstruction or (obstruction.Position-point).Magnitude<0.5
		end)
		if #removed>0 then
			state.tokens-=#removed
			Inventory.collect(player,#removed)
		end
	end
end)
]=])
install(vacuumserver,"ModuleScript","VacuumInventory",[=[local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.VacuumConfig)
local Inventory={}
local records={}
local locked={}

local function sync(player)
	player:SetAttribute("Dust",records[player])
	player:SetAttribute("DustCapacity",Config.Capacity)
end
function Inventory.add(player)
	if records[player]==nil then records[player]=0 end
	sync(player)
end
function Inventory.room(player)
	return if locked[player] then 0 else Config.Capacity-(records[player] or Config.Capacity)
end
function Inventory.collect(player,units)
	assert(units>=0 and units%1==0 and units<=Inventory.room(player),"Invalid server dust transaction")
	records[player]+=units
	sync(player)
end
function Inventory.beginSale(player)
	if locked[player] or not records[player] or records[player]<=0 then return nil end
	locked[player]=true
	player:SetAttribute("SellingDust",true)
	return records[player]
end
function Inventory.finishSale(player,quantity)
	if records[player]==nil then return false end
	assert(locked[player] and records[player]==quantity,"Inventory changed during a sale")
	records[player]=0
	locked[player]=nil
	player:SetAttribute("SellingDust",false)
	sync(player)
	return true
end
function Inventory.cancelSale(player)
	-- Only for preflight rejection before any persistent transaction is started.
	locked[player]=nil
	player:SetAttribute("SellingDust",false)
end
function Inventory.remove(player) records[player]=nil; locked[player]=nil end
return Inventory
]=])
install(vacuumserver,"ModuleScript","VacuumModel",[=[local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Config=require(Shared.VacuumConfig)
local Geometry=require(Shared.MK1Geometry)
local Surface=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetSurfaceUtilities)
local Model={}

local function vector(array) return Vector3.new(array[1],array[2],array[3]) end
local function configure(part)
	part.Anchored=false
	part.Massless=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
end

function Model.create()
	local tool=Instance.new("Tool")
	tool.Name=Config.Name
	tool.ToolTip="Hold to vacuum • 30 dust capacity • Sell Dust in the HUD"
	tool.CanBeDropped=false
	tool.RequiresHandle=true
	tool.Grip=CFrame.identity
	tool:SetAttribute("DustfallVacuumMK1",true)
	tool:SetAttribute("SuctionActive",false)
	local handle=Instance.new("Part")
	handle.Name="Handle"
	handle.Size=Vector3.new(0.22,0.65,0.28)
	handle.Transparency=1
	configure(handle)
	handle.Parent=tool
	local nozzle=Instance.new("Attachment")
	nozzle.Name="VacuumNozzle"
	nozzle.CFrame=Config.NozzleOffset
	nozzle.Parent=handle
	local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallAssets")
	local template=assets and assets:FindFirstChild("VacuumMK1")
	local imported={}
	if template then
		for _,record in Geometry.parts do
			local source=template:FindFirstChild(record.name,true)
			if not source or not source:IsA("MeshPart") then imported={}; break end
			table.insert(imported,{source,record})
		end
	end
	if #imported==#Geometry.parts then
		for _,item in imported do
			local part,record=item[1]:Clone(),item[2]
			for _,child in part:GetDescendants() do
				if child:IsA("JointInstance") or child:IsA("WeldConstraint") then child:Destroy() end
			end
			configure(part)
			part.Name=record.name
			local size=vector(record.size)
			part.Size=Vector3.new(math.max(.05,size.X),math.max(.05,size.Y),math.max(.05,size.Z))
			part.CFrame=CFrame.new(vector(record.center))
			if record.name=="ChamberGlass" then part.Transparency=.65 end
			if record.name=="DustFill" then part.Transparency=1 end
			part.Parent=tool
			if record.name=="Turbine" or record.name=="Trigger" or record.name=="DustFill" then
				local joint=Instance.new("Motor6D")
				joint.Name="VacuumJoint_"..record.name
				joint.Part0,joint.Part1=handle,part
				joint.C0=CFrame.new(vector(record.pivot))
				joint.C1=CFrame.new(vector(record.pivot)-vector(record.center))
				joint.Parent=handle
			else
				local weld=Instance.new("WeldConstraint")
				weld.Part0,weld.Part1,weld.Parent=handle,part,part
			end
		end
	end
	tool:SetAttribute("ImportedVacuumVisual",#imported==#Geometry.parts)
	return tool,nozzle
end

function Model.pose(character,tool,root,state)
	local hand=character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then return end
	local humanoid=character:FindFirstChildOfClass("Humanoid")
	local groundOffset=if humanoid then Surface.characterOffset(character,root,humanoid) else Config.ReferenceGroundOffset
	local hold=CFrame.new(0,Config.ReferenceGroundOffset-groundOffset,0)*Config.HoldOffset
	local grip=hand:FindFirstChild("RightGrip")
	if grip and grip:IsA("JointInstance") and grip.Part1==tool.Handle then
		-- Root-relative, not world-Y-relative. Both nozzle pose and hand target
		-- therefore work on the sides and underside of the spherical Moon.
		grip.C0=hand.CFrame:ToObjectSpace(root.CFrame*hold)
		grip.C1=CFrame.identity
	end
	if not state.poseCreated then
		state.poseCreated=true
		local upper=character:FindFirstChild("RightUpperArm")
		if upper and humanoid then
			local target=Instance.new("Attachment")
			target.Name="VacuumHandTarget"
			target.CFrame=hold*Config.HandContact
			target.Parent=root
			local control=Instance.new("IKControl")
			control.Name="VacuumHandPose"
			control.Type=Enum.IKControlType.Transform
			control.ChainRoot,control.EndEffector,control.Target=upper,hand,target
			control.Weight,control.SmoothTime=1,0.1
			control.Parent=humanoid
			state.ik,state.target=control,target
		else
			local torso=character:FindFirstChild("Torso")
			local shoulder=torso and torso:FindFirstChild("Right Shoulder")
			if shoulder and shoulder:IsA("Motor6D") then
				state.shoulder,state.originalShoulder=shoulder,shoulder.C0
				shoulder.C0=shoulder.C0*CFrame.Angles(0,0,math.rad(65))
			end
		end
	end
	if state.target then state.target.CFrame=hold*Config.HandContact end
end

function Model.releasePose(state)
	if state.ik then state.ik:Destroy(); state.ik=nil end
	if state.target then state.target:Destroy(); state.target=nil end
	if state.shoulder and state.shoulder.Parent then state.shoulder.C0=state.originalShoulder end
	state.shoulder,state.originalShoulder,state.poseCreated=nil,nil,false
end

return Model
]=])
install(vacuumclient,"LocalScript","Vacuum",[=[local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Config=require(Shared.VacuumConfig)
local Visuals=require(script.Parent.VacuumVisuals)
local player=Players.LocalPlayer
local intent=Shared:WaitForChild("VacuumIntent")
local models={}
local generations={}
local retryAt={}
local held=false
local boundTool
local inputConnections={}

local function stopEffects(model)
	model.spin=0
	if model.emitter then model.emitter.Enabled=false end
	if model.sound then model.sound:Stop() end
end
local function dispose(tool)
	local record=models[tool]
	if not record then return end
	stopEffects(record.model)
	Visuals.destroy(record.model)
	if record.model.emitter then record.model.emitter:Destroy() end
	if record.model.sound then record.model.sound:Destroy() end
	models[tool]=nil
end

local function equipped(owner,tool)
	local character=owner.Character
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	return character and humanoid and humanoid.Health>0 and tool.Parent==character and tool:FindFirstChild("Handle")
end

local function stop()
	held=false
	local record=boundTool and models[boundTool]
	if record then stopEffects(record.model) end
	intent:FireServer(false)
end
local function bind(tool)
	if boundTool==tool then return end
	stop()
	for _,connection in inputConnections do connection:Disconnect() end
	inputConnections={}
	boundTool=tool
	if not tool then return end
	table.insert(inputConnections,tool.Activated:Connect(function()
		if Input:GetFocusedTextBox() then return end
		held=true
		intent:FireServer(true)
	end))
	table.insert(inputConnections,tool.Deactivated:Connect(stop))
	table.insert(inputConnections,tool.Unequipped:Connect(stop))
	table.insert(inputConnections,tool.Destroying:Connect(stop))
end

Input.WindowFocusReleased:Connect(stop)
local characterConnections={}
local function watchCharacter(character)
	bind(nil)
	for _,connection in characterConnections do connection:Disconnect() end
	characterConnections={
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and child:GetAttribute("DustfallVacuumMK1") then bind(child) end
		end),
		character.ChildRemoved:Connect(function(child) if child==boundTool then bind(nil) end end),
	}
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then watchCharacter(player.Character) end

local function effects(tool)
	local nozzle=tool.Handle:FindFirstChild("VacuumNozzle")
	if not nozzle then return end
	local emitter=Instance.new("ParticleEmitter")
	emitter.Name="MK1Suction"
	emitter.Texture="rbxasset://textures/particles/smoke_main.dds"
	emitter.Color=ColorSequence.new(Color3.fromRGB(93,212,208))
	emitter.Transparency=NumberSequence.new(.7)
	emitter.Size=NumberSequence.new(.08)
	emitter.Speed=NumberRange.new(.3,.7)
	emitter.Lifetime=NumberRange.new(.1,.2)
	emitter.Rate=12
	emitter.Enabled=false
	emitter.Parent=nozzle
	local sound
	if Config.SuctionSoundId~="" then
		sound=Instance.new("Sound")
		sound.SoundId,sound.Looped,sound.Volume=Config.SuctionSoundId,true,.12
		sound.RollOffMaxDistance=30
		sound.Parent=nozzle
	end
	return emitter,sound
end

local elapsed=0
RunService.Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.2 then return end
	elapsed=0
	local mine=player.Character and player.Character:FindFirstChildOfClass("Tool")
	if mine and not mine:GetAttribute("DustfallVacuumMK1") then mine=nil end
	bind(mine)
	if held and mine then intent:FireServer(true) end
	local seen={}
	for _,owner in Players:GetPlayers() do
		local character=owner.Character
		local tool=character and character:FindFirstChildOfClass("Tool")
		if not tool or not tool:GetAttribute("DustfallVacuumMK1") or not equipped(owner,tool) then continue end
		seen[tool]=true
		if not models[tool] and not generations[tool] and os.clock()>=(retryAt[tool] or 0) then
			local token={}
			generations[tool]=token
			if not tool:GetAttribute("ImportedVacuumVisual") then models[tool]={model=Visuals.loading(tool),owner=owner} end
			task.spawn(function()
				local ok,model=pcall(Visuals.create,tool)
				if not ok then
					if generations[tool]==token then
						warn("MK1 visual initialization failed: "..tostring(model))
						generations[tool]=nil
						dispose(tool)
						retryAt[tool]=os.clock()+1
					end
					return
				end
				if generations[tool]~=token or not equipped(owner,tool) then Visuals.destroy(model); return end
				local previous=models[tool]
				if previous then Visuals.destroy(previous.model) end
				models[tool]={model=model,owner=owner}
				model.emitter,model.sound=effects(tool)
				generations[tool]=nil
			end)
		end
	end
	for tool in generations do if not seen[tool] then generations[tool]=nil end end
	for tool in retryAt do if not seen[tool] then retryAt[tool]=nil end end
	for tool in models do if not seen[tool] then dispose(tool) end end
end)

RunService.PreSimulation:Connect(function(dt)
	for tool,record in models do
		if not equipped(record.owner,tool) then dispose(tool); continue end
		local capacity=record.owner:GetAttribute("DustCapacity") or Config.Capacity
		local ratio=(record.owner:GetAttribute("Dust") or 0)/math.max(1,capacity)
		local active=tool:GetAttribute("SuctionActive")==true
		if record.owner==player then active=active and held and ratio<1 and not player:GetAttribute("SellingDust") end
		Visuals.update(record.model,dt,ratio,active)
		if record.model.emitter then record.model.emitter.Enabled=active end
		local sound=record.model.sound
		if sound then if active and not sound.IsPlaying then sound:Play() elseif not active then sound:Stop() end end
	end
end)
]=])
install(vacuumclient,"ModuleScript","VacuumVisuals",[=[local Replicated=game:GetService("ReplicatedStorage")
local AssetService=game:GetService("AssetService")
local Config=require(Replicated.DustfallVacuum.VacuumConfig)
local Geometry=require(Replicated.DustfallVacuum.MK1Geometry)
local Visuals={}
local sources={}
local unavailable=false

local function discardUnused()
	if not unavailable then return end
	for name,entry in sources do
		if entry.refs==0 then entry.mesh:Destroy(); sources[name]=nil end
	end
end

local function vector(value) return Vector3.new(value[1],value[2],value[3]) end
local function configure(part)
	part.Anchored=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	part.CastShadow=false
	part.Material=Enum.Material.SmoothPlastic
end

local function wordmark(part)
	local gui=Instance.new("SurfaceGui")
	gui.Name="OriginalDustfallMark"
	gui.Face=Enum.NormalId.Right
	gui.CanvasSize=Vector2.new(512,256)
	gui.Parent=part
	local label=Instance.new("TextLabel")
	label.Size=UDim2.fromScale(1,1)
	label.BackgroundTransparency=1
	label.Text="DUSTFALL\nLUNAR / MK1"
	label.TextColor3=Color3.fromRGB(50,78,100)
	label.Font=Enum.Font.GothamBold
	label.TextScaled=true
	label.Parent=gui
end

local function source(record)
	if sources[record.name] then return sources[record.name] end
	local editable=AssetService:CreateEditableMesh()
	assert(editable,"EditableMesh allocation denied or budget exhausted")
	local ok,message=pcall(function()
		local center=vector(record.center)
		local ids={}
		local normals={}
		for i=1,#record.vertices,3 do
			ids[(i+2)/3]=editable:AddVertex(Vector3.new(record.vertices[i],record.vertices[i+1],record.vertices[i+2])-center)
			normals[(i+2)/3]=editable:AddNormal(Vector3.new(record.normals[i],record.normals[i+1],record.normals[i+2]))
		end
		for i=1,#record.faces,3 do
			local face=editable:AddTriangle(ids[record.faces[i]],ids[record.faces[i+1]],ids[record.faces[i+2]])
			editable:SetFaceNormals(face,{normals[record.faces[i]],normals[record.faces[i+1]],normals[record.faces[i+2]]})
		end
	end)
	if not ok then editable:Destroy(); error(message) end
	local entry={mesh=editable,refs=0}
	sources[record.name]=entry
	return entry
end

local function runtimeModel(tool)
	assert(not unavailable,"Runtime mesh API disabled after an earlier allocation failure")
	local folder=Instance.new("Folder")
	folder.Name="ActualMK1MeshVisuals"
	local records={}
	local acquired={}
	local ok,message=pcall(function()
		for _,record in Geometry.parts do
			local entry=source(record)
			entry.refs+=1
			table.insert(acquired,entry)
			local editable=entry.mesh
			local part=AssetService:CreateMeshPartAsync(Content.fromObject(editable))
			configure(part)
			part.Name=record.name
			local color=record.color
			part.Color=Color3.fromRGB(color[1],color[2],color[3])
			part.Transparency=if record.name=="ChamberGlass" then .65 else 0
			part.Size=editable:GetSize()
			part.Parent=folder
			if record.name=="LogoPlate" then wordmark(part) end
			table.insert(records,{part=part,data=record,size=part.Size})
		end
	end)
	if not ok then
		folder:Destroy()
		unavailable=true
		for _,entry in acquired do entry.refs-=1 end
		-- Retain sources used by other Tools, release orphaned partial builds.
		discardUnused()
		error(message)
	end
	return {folder=folder,records=records,tool=tool,angle=0,leases=acquired}
end

local function fallback(tool)
	local folder=Instance.new("Folder")
	folder.Name="MK1PrimitiveFallback_NotMasterAsset"
	local records={}
	local function add(name,kind,size,center,color,shape,rotation,pivot)
		local part=Instance.new("Part")
		configure(part)
		part.Name,part.Size,part.Color=name,size,color
		if shape then part.Shape=shape end
		part.Parent=folder
		table.insert(records,{part=part,size=size,rotation=rotation or CFrame.identity,
			data={name=kind,center={center.X,center.Y,center.Z},pivot=pivot or {0,0,0},axis={0,1,0}}})
		return part
	end
	local white,blue,dark,orange=Color3.fromRGB(232,237,240),Color3.fromRGB(50,78,100),Color3.fromRGB(37,44,56),Color3.fromRGB(246,184,93)
	add("Motor","MotorHousing",Vector3.new(.9,.96,.96),Vector3.new(0,.63,.12),blue,Enum.PartType.Cylinder,CFrame.Angles(0,math.pi/2,0))
	add("Grip","Mechanicals",Vector3.new(.28,1.12,.32),Vector3.new(0,-.35,.15),dark)
	local chamber=add("Chamber","ChamberGlass",Vector3.new(.83,.72,.72),Vector3.new(0,.13,-.72),Color3.fromRGB(170,193,207),Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2))
	chamber.Transparency=.7
	add("Filter","WhiteShell",Vector3.new(.59,.28,.28),Vector3.new(0,.12,-.72),white,Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2))
	add("Fill","DustFill",Vector3.new(.6,.6,.6),Vector3.new(0,.02,-.72),Color3.fromRGB(153,152,154),Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2),{0,-.28,-.72})
	add("Trigger","Trigger",Vector3.new(.1,.3,.1),Vector3.new(0,0,-.16),orange,nil,nil,{0,.12,-.08})
	for i=0,7 do
		local angle=i*math.pi/4
		add("Blade"..i,"Turbine",Vector3.new(.2,.025,.05),Vector3.new(.18*math.cos(angle),.46,-.72+.18*math.sin(angle)),white,nil,CFrame.Angles(0,-angle,0),{0,.46,-.72})
	end
	for _,item in {{0,-.54,.85,.05},{0,-.26,.85,.05},{-.4,-.4,.05,.28},{.4,-.4,.05,.28}} do
		add("MouthRail","MotorHousing",Vector3.new(item[3],item[4],.3),Vector3.new(item[1],item[2],-1.5),blue)
	end
	local logo=add("Logo","LogoPlate",Vector3.new(.05,.14,.34),Vector3.new(.49,.48,-.02),white)
	wordmark(logo)
	local light=add("PowerIndicator","StatusLights",Vector3.one*.08,Vector3.new(0,1.11,.06),Color3.fromRGB(93,212,208),Enum.PartType.Ball)
	light.Material=Enum.Material.Neon
	return {folder=folder,records=records,tool=tool,angle=0,fallback=true}
end

function Visuals.create(tool)
	if tool:GetAttribute("ImportedVacuumVisual") then
		local records={}
		for _,record in Geometry.parts do
			local part=tool:WaitForChild(record.name,5)
			assert(part,"Imported MK1 component has not replicated: "..record.name)
			-- DustFill.Size is already animated locally. Capturing that shrunk
			-- size on re-equip compounds the scale and eventually empties the model.
			local original=vector(record.size)
			local size=Vector3.new(math.max(.05,original.X),math.max(.05,original.Y),math.max(.05,original.Z))
			table.insert(records,{part=part,data=record,size=size,joint=tool.Handle:FindFirstChild("VacuumJoint_"..record.name)})
		end
		return {records=records,tool=tool,angle=0,imported=true}
	end
	local ok,model=pcall(runtimeModel,tool)
	if not ok then
		warn("Dustfall MK1: actual runtime meshes unavailable. Import GameReady GLB for premium visuals. Using functional primitive fallback. "..tostring(model))
		model=fallback(tool)
	end
	return model
end

function Visuals.loading(tool) return fallback(tool) end

function Visuals.update(model,dt,ratio,suction)
	local tool=model.tool
	local handle=tool:FindFirstChild("Handle")
	if not handle then return end
	local active=if suction~=nil then suction else tool:GetAttribute("SuctionActive")==true
	local smoothing=1-math.exp(-dt*12)
	model.spin=(model.spin or 0)+((if active then Config.TurbineSpeed else 0)-(model.spin or 0))*smoothing
	model.fill=(model.fill or ratio)+(ratio-(model.fill or ratio))*smoothing
	model.trigger=(model.trigger or 0)+((if active then -.16 else 0)-(model.trigger or 0))*smoothing
	model.angle=(model.angle+dt*model.spin)%(math.pi*2)
	for _,record in model.records do
		local part,data=record.part,record.data
		local center,pivot,axis=vector(data.center),vector(data.pivot),vector(data.axis)
		local transform=CFrame.identity
		if data.name=="Turbine" then transform=CFrame.fromAxisAngle(axis,model.angle)
		elseif data.name=="Trigger" then transform=CFrame.Angles(model.trigger,0,0)
		elseif data.name=="DustFill" then
			part.Material=Enum.Material.Sand
			local fill=math.clamp(model.fill,0,1)
			local height=record.size.Y
			if model.fallback then
				part.Size=Vector3.new(math.max(.01,record.size.X*fill),record.size.Y,record.size.Z)
				height=record.size.X
			else part.Size=Vector3.new(record.size.X,math.max(.01,record.size.Y*fill),record.size.Z) end
			part.Transparency=if fill<.001 then 1 else .05
			transform=CFrame.new(0,-height*.5*(1-fill),0)
		end
		if data.name=="StatusLights" then part.Material=Enum.Material.Neon end
		if record.joint then record.joint.Transform=transform
		elseif not model.imported then
			part.CFrame=handle.CFrame*CFrame.new(pivot)*transform*CFrame.new(center-pivot)*(record.rotation or CFrame.identity)
		end
	end
	if model.folder and not model.folder.Parent then model.folder.Parent=tool end
end

function Visuals.destroy(model)
	if model.released then return end
	model.released=true
	if model.folder then model.folder:Destroy() end
	for _,entry in model.leases or {} do entry.refs-=1 end
	discardUnused()
end

return Visuals
]=])
local baseshared=folder(game:GetService("ReplicatedStorage"),"DustfallBase")
local baseserver=folder(game:GetService("ServerScriptService"),"BaseRuntime")
local baseclient=folder(game:GetService("StarterPlayer").StarterPlayerScripts,"BaseRuntime")
install(baseshared,"ModuleScript","BaseConfig",[=[-- All prices, dependencies, placement and animation timings are server definitions.
return {
	MaxPlots=4,
	PlotOffsets={{-40,-35},{40,-35},{-40,35},{40,35}},
	FloorSize=Vector3.new(30,1,26),
	FoundationClearance=1.4,
	PadOffset=Vector3.new(-10,0,-20),
	PadRadius=2.35,
	PollSeconds=.05,
	ConstructionSeconds=2,
	ConstructionSoundId="", -- Insert your owned/licensed sound; no invented IDs.
	Colors={White=Color3.fromRGB(232,237,240),Navy=Color3.fromRGB(50,78,100),
		Dark=Color3.fromRGB(37,44,56),Cyan=Color3.fromRGB(93,212,208),Orange=Color3.fromRGB(246,184,93),
		Green=Color3.fromRGB(116,216,153),Red=Color3.fromRGB(219,108,108),Grey=Color3.fromRGB(122,139,151)},
	Buildings={
		{Id="Floor",Name="FLOOR",Price=0,Prerequisites={},Model="Floor",SaveKey="FloorBuilt",Position=Vector3.zero,Animation="Rise",Message="FLOOR CONSTRUCTED"},
		{Id="Walls",Name="WALLS",Price=0,Prerequisites={"FloorBuilt"},Model="Walls",SaveKey="WallsBuilt",Position=Vector3.zero,Animation="Slide",Message="WALLS CONSTRUCTED"},
		{Id="Roof",Name="ROOF",Price=0,Prerequisites={"WallsBuilt"},Model="Roof",SaveKey="RoofBuilt",Position=Vector3.zero,Animation="Lower",Message="ROOF COMPLETE"},
		{Id="Collector",Name="DUST COLLECTOR",Price=0,Prerequisites={"RoofBuilt"},Model="Collector",SaveKey="DustCollectorBuilt",Position=Vector3.new(8,0,5),Animation="Rise",Message="DUST COLLECTOR ONLINE"},
	},
	-- Deliberately not live pads: add models/functions before enabling paid content.
	FutureBuildings={
		{Id="Storage",Price=250,Prerequisites={"DustCollectorBuilt"}},
		{Id="Solar",Price=500,Prerequisites={"DustCollectorBuilt"}},
		{Id="Workshop",Price=1000,Prerequisites={"DustCollectorBuilt"}},
		{Id="Garage",Price=3000,Prerequisites={"DustCollectorBuilt"}},
		{Id="Factory",Price=5000,Prerequisites={"DustCollectorBuilt"}},
	},
}
]=])
install(baseshared,"ModuleScript","BaseRecipes",[=[-- Generated by tools/build_base.py. Native geometry fallback + import bounds.
return {["components"]={["FloorPlate"]={{["shape"]="Panel",["size"]={7.35,0.55,6.35},["position"]={0,0,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.95,0.22,5.95},["position"]={0,0.35,0},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.055,0.025,5.5},["position"]={-2.7,0.48,0},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={5.6,0.025,0.06},["position"]={0,0.48,2.5},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0}},["EdgeTrim"]={{["shape"]="Panel",["size"]={7.5,0.6,0.75},["position"]={0,0,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.7,0.08,0.12},["position"]={0,0.36,0},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.7,0.05,0.42},["position"]={-2.7,0.34,0},["color"]="Orange",["rotation"]={0,25,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.7,0.05,0.42},["position"]={2.7,0.34,0},["color"]="Orange",["rotation"]={0,25,0},["alpha"]=0}},["Support"]={{["shape"]="Cylinder",["size"]={1.16,1.6,1.16},["position"]={0,-0.6,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={1.7,0.22,1.7},["position"]={0,-1.5,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={1.1,0.12,1.1},["position"]={0,-0.1,0},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.6,0.25,1.6},["position"]={0,0.1,0},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0}},["Column"]={{["shape"]="Panel",["size"]={0.9,10.8,0.9},["position"]={0,5.4,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.45,0.55,1.45},["position"]={0,0.3,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.35,0.5,1.35},["position"]={0,10.55,0},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.22,6.9,0.12},["position"]={0,5.4,-0.5},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0}},["WallPanel"]={{["shape"]="Panel",["size"]={7.15,10.6,0.65},["position"]={0,5.5,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.65,7.1,0.3},["position"]={0,6.7,-0.42},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.65,2.4,0.35},["position"]={0,1.8,-0.43},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={5.8,0.09,0.06},["position"]={0,3.15,-0.64},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2,0.09,0.08},["position"]={1.2,1.1,-0.66},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2,0.09,0.08},["position"]={1.2,1.35,-0.66},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2,0.09,0.08},["position"]={1.2,1.6,-0.66},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0}},["Window"]={{["shape"]="Panel",["size"]={7.15,3.1,0.7},["position"]={0,1.8,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.6,2.5,0.3},["position"]={0,1.8,-0.4},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={7.15,0.6,0.7},["position"]={0,10.5,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.45,7,0.7},["position"]={-3.3,6.6,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.45,7,0.7},["position"]={3.3,6.6,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.2,6.5,0.18},["position"]={0,6.6,0},["color"]="Glass",["rotation"]={0,0,0},["alpha"]=0.42},{["shape"]="Panel",["size"]={6,0.075,0.08},["position"]={0,3.45,-0.4},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0}},["Corner"]={{["shape"]="Cylinder",["size"]={1.44,10.8,1.44},["position"]={0,5.4,0},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={1.6,0.55,1.6},["position"]={0,0.35,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={1.6,0.5,1.6},["position"]={0,10.5,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.12,6,0.12},["position"]={0.57,6,-0.57},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0}},["DoorFrame"]={{["shape"]="Panel",["size"]={1,10.5,1.3},["position"]={-4,5.25,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1,10.5,1.3},["position"]={4,5.25,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={9,1.2,1.4},["position"]={0,10.1,0},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={7,0.16,0.14},["position"]={0,9.3,-0.8},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.3,1.5,0.14},["position"]={-4,5,-0.75},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.3,1.5,0.14},["position"]={4,5,-0.75},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0}},["EntranceJamb"]={{["shape"]="Panel",["size"]={2.8,10.6,0.65},["position"]={0,5.5,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2.4,9,0.3},["position"]={0,5.5,-0.4},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.8,0.08,0.1},["position"]={0,2,-0.6},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.08,5,0.08},["position"]={0,6,-0.6},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0}},["SlidingDoor"]={{["shape"]="Panel",["size"]={3.45,8.5,0.38},["position"]={0,4.5,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2.95,6.9,0.2},["position"]={0,4.7,-0.28},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.08,6.1,0.06},["position"]={1.3,4.7,-0.42},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.3,1.2,0.12},["position"]={0,6,-0.42},["color"]="Glass",["rotation"]={0,0,0},["alpha"]=0.42}},["RoofPanel"]={{["shape"]="Panel",["size"]={7.6,0.55,6.6},["position"]={0,0,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={7.15,0.3,6.1},["position"]={0,0.4,0},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.4,0.035,0.09},["position"]={0,0.59,2.6},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0}},["RoofBeam"]={{["shape"]="Panel",["size"]={7.6,0.7,0.8},["position"]={0,0,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={6.7,0.09,0.14},["position"]={0,-0.4,0},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0}},["RoofGable"]={{["shape"]="Arch",["size"]={30,2.4,0.55},["position"]={0,0,0},["color"]="White",["rotation"]={0,0,0},["alpha"]=0}},["RoofVent"]={{["shape"]="Panel",["size"]={4,1.1,3},["position"]={0,0.5,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={3.5,0.3,2.5},["position"]={0,1.15,0},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={-1.4,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={-1.0,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={-0.6,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={-0.19999999999999996,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={0.19999999999999996,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={0.5999999999999999,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={1.0,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.13,0.2,2.1},["position"]={1.4,1.4,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0}},["Antenna"]={{["shape"]="Panel",["size"]={2.2,0.5,2.2},["position"]={0,0.25,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={0.28,3.5,0.28},["position"]={0,2,0},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={0.56,0.35,0.56},["position"]={0,3.9,0},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={2.1,0.1,2.1},["position"]={0,2.5,0},["color"]="White",["rotation"]={0,0,25},["alpha"]=0},{["shape"]="Cylinder",["size"]={1.6,0.12,1.6},["position"]={0,2.5,0},["color"]="Navy",["rotation"]={0,0,25},["alpha"]=0}},["ExteriorLight"]={{["shape"]="Panel",["size"]={0.5,1.2,0.5},["position"]={0,0,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.3,0.8,0.12},["position"]={0,0,-0.32},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0}},["Pipe"]={{["shape"]="Cylinder",["size"]={0.32,3,0.32},["position"]={0,1.5,0},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={0.32,1.6,0.32},["position"]={0.8,3,0},["color"]="Metal",["rotation"]={0,0,90},["alpha"]=0},{["shape"]="Cylinder",["size"]={0.5,0.3,0.5},["position"]={0,0.3,0},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={0.46,0.08,0.46},["position"]={1.5,3,0},["color"]="Navy",["rotation"]={0,0,90},["alpha"]=0}},["Mechanical"]={{["shape"]="Panel",["size"]={1.6,1.8,0.12},["position"]={0,0,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.2,0.08,0.04},["position"]={0,0.5,-0.09},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0}},["Collector"]={{["shape"]="Panel",["size"]={6,0.65,4.2},["position"]={0,0.35,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2.9,6.7,3.2},["position"]={-1.25,4,0},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2.6,6.7,1},["position"]={1.4,4,0.9},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={5,1.2,3.5},["position"]={0,7.6,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={2.5,0.2,2.5},["position"]={-1.3,3.2,-1.95},["color"]="Orange",["rotation"]={90,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={2.1,0.3,2.1},["position"]={-1.3,3.2,-1.8},["color"]="Dark",["rotation"]={90,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={1.66,4.6,1.66},["position"]={1.5,4.3,-1.2},["color"]="Glass",["rotation"]={0,0,0},["alpha"]=0.52},{["shape"]="Cylinder",["size"]={0.72,4,0.72},["position"]={1.5,4.3,-1.2},["color"]="Metal",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={1.72,0.14,1.72},["position"]={1.5,2,-1.2},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={1.72,0.14,1.72},["position"]={1.5,6.6,-1.2},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={2.2,1.3,0.2},["position"]={-1.3,5.8,-1.75},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={1.8,0.08,0.05},["position"]={-1.3,5.9,-1.89},["color"]="Cyan",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={4.4,0.18,0.1},["position"]={0,1.1,-2.17},["color"]="Orange",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={-1.8,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={-1.2000000000000002,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={-0.6000000000000001,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={-2.220446049250313e-16,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={0.5999999999999999,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={1.2,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.16,0.55,0.2},["position"]={1.8,7.6,-1.85},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0}},["PurchasePad"]={{["shape"]="Cylinder",["size"]={4.7,0.24,4.7},["position"]={0,0.12,0},["color"]="Navy",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={4.1,0.12,4.1},["position"]={0,0.3,0},["color"]="Dark",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Cylinder",["size"]={3.7,0.08,3.7},["position"]={0,0.41,0},["color"]="Green",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Ring",["size"]={4.34,0.09,4.34},["position"]={0,0.32,0},["color"]="Green",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.15,0.035,0.7},["position"]={0.0,0.46,1.7},["color"]="White",["rotation"]={0,0,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.15,0.035,0.7},["position"]={1.7,0.46,1.0409497792752501e-16},["color"]="White",["rotation"]={0,90,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.15,0.035,0.7},["position"]={2.0818995585505003e-16,0.46,-1.7},["color"]="White",["rotation"]={0,180,0},["alpha"]=0},{["shape"]="Panel",["size"]={0.15,0.035,0.7},["position"]={-1.7,0.46,-3.1228493378257504e-16},["color"]="White",["rotation"]={0,270,0},["alpha"]=0}}},["assemblies"]={["Floor"]={{["component"]="FloorPlate",["position"]={-11.25,0,-9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={-11.25,0,-3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={-11.25,0,3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={-11.25,0,9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="EdgeTrim",["position"]={-11.25,0.1,-13},["rotation"]={0,0,0},["order"]=3},{["component"]="EdgeTrim",["position"]={-11.25,0.1,13},["rotation"]={0,0,0},["order"]=3},{["component"]="FloorPlate",["position"]={-3.75,0,-9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={-3.75,0,-3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={-3.75,0,3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={-3.75,0,9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="EdgeTrim",["position"]={-3.75,0.1,-13},["rotation"]={0,0,0},["order"]=3},{["component"]="EdgeTrim",["position"]={-3.75,0.1,13},["rotation"]={0,0,0},["order"]=3},{["component"]="FloorPlate",["position"]={3.75,0,-9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={3.75,0,-3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={3.75,0,3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={3.75,0,9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="EdgeTrim",["position"]={3.75,0.1,-13},["rotation"]={0,0,0},["order"]=3},{["component"]="EdgeTrim",["position"]={3.75,0.1,13},["rotation"]={0,0,0},["order"]=3},{["component"]="FloorPlate",["position"]={11.25,0,-9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={11.25,0,-3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={11.25,0,3.25},["rotation"]={0,0,0},["order"]=2},{["component"]="FloorPlate",["position"]={11.25,0,9.75},["rotation"]={0,0,0},["order"]=2},{["component"]="EdgeTrim",["position"]={11.25,0.1,-13},["rotation"]={0,0,0},["order"]=3},{["component"]="EdgeTrim",["position"]={11.25,0.1,13},["rotation"]={0,0,0},["order"]=3},{["component"]="EdgeTrim",["position"]={-15,0.1,-9.75},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={-15,0.1,-3.25},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={-15,0.1,3.25},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={-15,0.1,9.75},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={15,0.1,-9.75},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={15,0.1,-3.25},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={15,0.1,3.25},["rotation"]={0,90,0},["order"]=3},{["component"]="EdgeTrim",["position"]={15,0.1,9.75},["rotation"]={0,90,0},["order"]=3},{["component"]="Support",["position"]={-14,-0.4,-12},["rotation"]={0,0,0},["order"]=0},{["component"]="Support",["position"]={-14,-0.4,0},["rotation"]={0,0,0},["order"]=0},{["component"]="Support",["position"]={-14,-0.4,12},["rotation"]={0,0,0},["order"]=0},{["component"]="Support",["position"]={14,-0.4,-12},["rotation"]={0,0,0},["order"]=0},{["component"]="Support",["position"]={14,-0.4,0},["rotation"]={0,0,0},["order"]=0},{["component"]="Support",["position"]={14,-0.4,12},["rotation"]={0,0,0},["order"]=0}},["Walls"]={{["component"]="Corner",["position"]={-15,0.5,-13},["rotation"]={0,0,0},["order"]=0},{["component"]="Corner",["position"]={-15,0.5,13},["rotation"]={0,0,0},["order"]=0},{["component"]="WallPanel",["position"]={-15,0.5,-9.75},["rotation"]={0,90,0},["order"]=2},{["component"]="Window",["position"]={-15,0.5,-3.25},["rotation"]={0,90,0},["order"]=2},{["component"]="Window",["position"]={-15,0.5,3.25},["rotation"]={0,90,0},["order"]=2},{["component"]="WallPanel",["position"]={-15,0.5,9.75},["rotation"]={0,90,0},["order"]=2},{["component"]="Column",["position"]={-15,0.5,-6.5},["rotation"]={0,0,0},["order"]=1},{["component"]="Column",["position"]={-15,0.5,6.5},["rotation"]={0,0,0},["order"]=1},{["component"]="Corner",["position"]={15,0.5,-13},["rotation"]={0,0,0},["order"]=0},{["component"]="Corner",["position"]={15,0.5,13},["rotation"]={0,0,0},["order"]=0},{["component"]="WallPanel",["position"]={15,0.5,-9.75},["rotation"]={0,-90,0},["order"]=2},{["component"]="Window",["position"]={15,0.5,-3.25},["rotation"]={0,-90,0},["order"]=2},{["component"]="Window",["position"]={15,0.5,3.25},["rotation"]={0,-90,0},["order"]=2},{["component"]="WallPanel",["position"]={15,0.5,9.75},["rotation"]={0,-90,0},["order"]=2},{["component"]="Column",["position"]={15,0.5,-6.5},["rotation"]={0,0,0},["order"]=1},{["component"]="Column",["position"]={15,0.5,6.5},["rotation"]={0,0,0},["order"]=1},{["component"]="Window",["position"]={-11.25,0.5,13},["rotation"]={0,180,0},["order"]=2},{["component"]="Window",["position"]={-3.75,0.5,13},["rotation"]={0,180,0},["order"]=2},{["component"]="Window",["position"]={3.75,0.5,13},["rotation"]={0,180,0},["order"]=2},{["component"]="Window",["position"]={11.25,0.5,13},["rotation"]={0,180,0},["order"]=2},{["component"]="WallPanel",["position"]={-11,0.5,-13},["rotation"]={0,0,0},["order"]=2},{["component"]="WallPanel",["position"]={11,0.5,-13},["rotation"]={0,0,0},["order"]=2},{["component"]="EntranceJamb",["position"]={-6,0.5,-13},["rotation"]={0,0,0},["order"]=2},{["component"]="EntranceJamb",["position"]={6,0.5,-13},["rotation"]={0,0,0},["order"]=2},{["component"]="DoorFrame",["position"]={0,0.5,-13},["rotation"]={0,0,0},["order"]=4},{["component"]="SlidingDoor",["position"]={-1.75,0.5,-13},["rotation"]={0,0,0},["order"]=4},{["component"]="SlidingDoor",["position"]={1.75,0.5,-13},["rotation"]={0,0,0},["order"]=4},{["component"]="ExteriorLight",["position"]={-5,8,-13.9},["rotation"]={0,0,0},["order"]=5},{["component"]="ExteriorLight",["position"]={5,8,-13.9},["rotation"]={0,0,0},["order"]=5}},["Roof"]={{["component"]="RoofPanel",["position"]={-11.25,12.375,-9.75},["rotation"]={0,0,11.309932474020215},["order"]=2},{["component"]="RoofPanel",["position"]={-11.25,12.375,-3.25},["rotation"]={0,0,11.309932474020215},["order"]=2},{["component"]="RoofPanel",["position"]={-11.25,12.375,3.25},["rotation"]={0,0,11.309932474020215},["order"]=2},{["component"]="RoofPanel",["position"]={-11.25,12.375,9.75},["rotation"]={0,0,11.309932474020215},["order"]=2},{["component"]="RoofBeam",["position"]={-11.25,12.075,-13},["rotation"]={0,0,11.309932474020215},["order"]=1},{["component"]="RoofBeam",["position"]={-11.25,12.075,0},["rotation"]={0,0,11.309932474020215},["order"]=1},{["component"]="RoofBeam",["position"]={-11.25,12.075,13},["rotation"]={0,0,11.309932474020215},["order"]=1},{["component"]="RoofPanel",["position"]={-3.75,13.375,-9.75},["rotation"]={0,0,3.8140748342903543},["order"]=2},{["component"]="RoofPanel",["position"]={-3.75,13.375,-3.25},["rotation"]={0,0,3.8140748342903543},["order"]=2},{["component"]="RoofPanel",["position"]={-3.75,13.375,3.25},["rotation"]={0,0,3.8140748342903543},["order"]=2},{["component"]="RoofPanel",["position"]={-3.75,13.375,9.75},["rotation"]={0,0,3.8140748342903543},["order"]=2},{["component"]="RoofBeam",["position"]={-3.75,13.075,-13},["rotation"]={0,0,3.8140748342903543},["order"]=1},{["component"]="RoofBeam",["position"]={-3.75,13.075,0},["rotation"]={0,0,3.8140748342903543},["order"]=1},{["component"]="RoofBeam",["position"]={-3.75,13.075,13},["rotation"]={0,0,3.8140748342903543},["order"]=1},{["component"]="RoofPanel",["position"]={3.75,13.375,-9.75},["rotation"]={0,0,-3.8140748342903543},["order"]=2},{["component"]="RoofPanel",["position"]={3.75,13.375,-3.25},["rotation"]={0,0,-3.8140748342903543},["order"]=2},{["component"]="RoofPanel",["position"]={3.75,13.375,3.25},["rotation"]={0,0,-3.8140748342903543},["order"]=2},{["component"]="RoofPanel",["position"]={3.75,13.375,9.75},["rotation"]={0,0,-3.8140748342903543},["order"]=2},{["component"]="RoofBeam",["position"]={3.75,13.075,-13},["rotation"]={0,0,-3.8140748342903543},["order"]=1},{["component"]="RoofBeam",["position"]={3.75,13.075,0},["rotation"]={0,0,-3.8140748342903543},["order"]=1},{["component"]="RoofBeam",["position"]={3.75,13.075,13},["rotation"]={0,0,-3.8140748342903543},["order"]=1},{["component"]="RoofPanel",["position"]={11.25,12.375,-9.75},["rotation"]={0,0,-11.309932474020215},["order"]=2},{["component"]="RoofPanel",["position"]={11.25,12.375,-3.25},["rotation"]={0,0,-11.309932474020215},["order"]=2},{["component"]="RoofPanel",["position"]={11.25,12.375,3.25},["rotation"]={0,0,-11.309932474020215},["order"]=2},{["component"]="RoofPanel",["position"]={11.25,12.375,9.75},["rotation"]={0,0,-11.309932474020215},["order"]=2},{["component"]="RoofBeam",["position"]={11.25,12.075,-13},["rotation"]={0,0,-11.309932474020215},["order"]=1},{["component"]="RoofBeam",["position"]={11.25,12.075,0},["rotation"]={0,0,-11.309932474020215},["order"]=1},{["component"]="RoofBeam",["position"]={11.25,12.075,13},["rotation"]={0,0,-11.309932474020215},["order"]=1},{["component"]="RoofVent",["position"]={-6,14,2},["rotation"]={0,0,0},["order"]=3},{["component"]="RoofVent",["position"]={6,14,2},["rotation"]={0,0,0},["order"]=3},{["component"]="Antenna",["position"]={0,14,8},["rotation"]={0,0,0},["order"]=4},{["component"]="RoofGable",["position"]={0,11.2,-13},["rotation"]={0,0,0},["order"]=2},{["component"]="RoofGable",["position"]={0,11.2,13},["rotation"]={0,0,0},["order"]=2}},["Collector"]={{["component"]="Collector",["position"]={0,0.5,0},["rotation"]={0,0,0},["order"]=2},{["component"]="Pipe",["position"]={-3.3,0.5,0.5},["rotation"]={0,0,0},["order"]=3}}},["colors"]={["White"]={232,237,240},["Navy"]={50,78,100},["Dark"]={37,44,56},["Cyan"]={93,212,208},["Orange"]={246,184,93},["Glass"]={151,199,214},["Metal"]={143,159,173},["Green"]={116,216,153}},["bounds"]={["FloorPlate__Navy"]={["center"]={0.0,0.0,0.0},["size"]={7.35,0.55,6.35},["alpha"]=0,["color"]="Navy"},["FloorPlate__White"]={["center"]={0.0,0.35,0.0},["size"]={6.95,0.22,5.95},["alpha"]=0,["color"]="White"},["FloorPlate__Cyan"]={["center"]={-2.7,0.48,0.0},["size"]={0.054999999999999716,0.025000000000000022,5.5},["alpha"]=0,["color"]="Cyan"},["FloorPlate__Metal"]={["center"]={0.0,0.48,2.5},["size"]={5.6,0.025000000000000022,0.05999999999999961},["alpha"]=0,["color"]="Metal"},["EdgeTrim__Navy"]={["center"]={0.0,0.0,0.0},["size"]={7.5,0.6,0.75},["alpha"]=0,["color"]="Navy"},["EdgeTrim__Cyan"]={["center"]={0.0,0.36,0.0},["size"]={6.7,0.07999999999999996,0.12},["alpha"]=0,["color"]="Cyan"},["EdgeTrim__Orange"]={["center"]={0.0,0.34,0.0},["size"]={6.211915120856749,0.050000000000000044,0.6764820537738825},["alpha"]=0,["color"]="Orange"},["Support__Navy"]={["center"]={0.0,-0.5999999999999999,0.0},["size"]={1.16,1.6,1.16},["alpha"]=0,["color"]="Navy"},["Support__Dark"]={["center"]={0.0,-1.5,0.0},["size"]={1.7,0.2200000000000002,1.7},["alpha"]=0,["color"]="Dark"},["Support__Orange"]={["center"]={0.0,-0.09999999999999999,0.0},["size"]={1.34,0.20784609690826525,1.34},["alpha"]=0,["color"]="Orange"},["Support__Metal"]={["center"]={0.0,0.1,0.0},["size"]={1.6,0.25,1.6},["alpha"]=0,["color"]="Metal"},["Column__Navy"]={["center"]={0.0,5.4,0.0},["size"]={0.9,10.8,0.9},["alpha"]=0,["color"]="Navy"},["Column__Dark"]={["center"]={0.0,0.29999999999999993,0.0},["size"]={1.45,0.55,1.45},["alpha"]=0,["color"]="Dark"},["Column__Metal"]={["center"]={0.0,10.55,0.0},["size"]={1.35,0.5,1.35},["alpha"]=0,["color"]="Metal"},["Column__Cyan"]={["center"]={0.0,5.4,-0.5},["size"]={0.22000000000000003,6.900000000000001,0.12000000000000005},["alpha"]=0,["color"]="Cyan"},["WallPanel__Navy"]={["center"]={0.0,5.5,0.0},["size"]={7.15,10.600000000000001,0.65},["alpha"]=0,["color"]="Navy"},["WallPanel__White"]={["center"]={0.0,6.7,-0.42},["size"]={6.65,7.1,0.29999999999999993},["alpha"]=0,["color"]="White"},["WallPanel__Metal"]={["center"]={0.0,1.8,-0.43},["size"]={6.65,2.4,0.35},["alpha"]=0,["color"]="Metal"},["WallPanel__Orange"]={["center"]={0.0,3.15,-0.64},["size"]={5.8,0.08999999999999986,0.06000000000000005},["alpha"]=0,["color"]="Orange"},["WallPanel__Dark"]={["center"]={1.2000000000000002,1.35,-0.66},["size"]={2.0,0.5899999999999999,0.08000000000000007},["alpha"]=0,["color"]="Dark"},["Window__Navy"]={["center"]={0.0,5.525,0.0},["size"]={7.15,10.55,0.7},["alpha"]=0,["color"]="Navy"},["Window__White"]={["center"]={0.0,1.7999999999999998,-0.4},["size"]={6.6,2.5,0.30000000000000004},["alpha"]=0,["color"]="White"},["Window__Glass"]={["center"]={0.0,6.6,0.0},["size"]={6.2,6.5,0.18},["alpha"]=0.42,["color"]="Glass"},["Window__Cyan"]={["center"]={0.0,3.45,-0.4},["size"]={6.0,0.07500000000000018,0.07999999999999996},["alpha"]=0,["color"]="Cyan"},["Corner__White"]={["center"]={0.0,5.4,0.0},["size"]={1.44,10.8,1.4400000000000006},["alpha"]=0,["color"]="White"},["Corner__Navy"]={["center"]={0.0,5.4125,0.0},["size"]={1.6,10.675,1.6},["alpha"]=0,["color"]="Navy"},["Corner__Orange"]={["center"]={0.57,6.0,-0.57},["size"]={0.11999999999999988,6.0,0.11999999999999988},["alpha"]=0,["color"]="Orange"},["DoorFrame__Navy"]={["center"]={0.0,5.25,0.0},["size"]={9.0,10.5,1.3},["alpha"]=0,["color"]="Navy"},["DoorFrame__White"]={["center"]={0.0,10.1,0.0},["size"]={9.0,1.1999999999999993,1.4},["alpha"]=0,["color"]="White"},["DoorFrame__Cyan"]={["center"]={0.0,9.3,-0.8},["size"]={7.0,0.16000000000000014,0.14000000000000012},["alpha"]=0,["color"]="Cyan"},["DoorFrame__Orange"]={["center"]={0.0,5.0,-0.75},["size"]={8.3,1.5,0.14000000000000012},["alpha"]=0,["color"]="Orange"},["EntranceJamb__Navy"]={["center"]={0.0,5.5,0.0},["size"]={2.8,10.600000000000001,0.65},["alpha"]=0,["color"]="Navy"},["EntranceJamb__White"]={["center"]={0.0,5.5,-0.4},["size"]={2.4,9.0,0.30000000000000004},["alpha"]=0,["color"]="White"},["EntranceJamb__Orange"]={["center"]={0.0,2.0,-0.6},["size"]={1.8,0.08000000000000007,0.10000000000000009},["alpha"]=0,["color"]="Orange"},["EntranceJamb__Cyan"]={["center"]={0.0,6.0,-0.6},["size"]={0.08,5.0,0.08000000000000007},["alpha"]=0,["color"]="Cyan"},["SlidingDoor__Navy"]={["center"]={0.0,4.5,0.0},["size"]={3.45,8.5,0.38},["alpha"]=0,["color"]="Navy"},["SlidingDoor__White"]={["center"]={0.0,4.7,-0.28},["size"]={2.95,6.9,0.19999999999999998},["alpha"]=0,["color"]="White"},["SlidingDoor__Cyan"]={["center"]={1.3,4.7,-0.42},["size"]={0.08000000000000007,6.1,0.05999999999999994},["alpha"]=0,["color"]="Cyan"},["SlidingDoor__Glass"]={["center"]={0.0,6.0,-0.42},["size"]={1.3,1.1999999999999993,0.12},["alpha"]=0.42,["color"]="Glass"},["RoofPanel__Navy"]={["center"]={0.0,0.0,0.0},["size"]={7.6,0.55,6.6},["alpha"]=0,["color"]="Navy"},["RoofPanel__White"]={["center"]={0.0,0.4,0.0},["size"]={7.15,0.30000000000000004,6.1},["alpha"]=0,["color"]="White"},["RoofPanel__Metal"]={["center"]={0.0,0.59,2.6},["size"]={6.4,0.03499999999999992,0.08999999999999986},["alpha"]=0,["color"]="Metal"},["RoofBeam__Navy"]={["center"]={0.0,0.0,0.0},["size"]={7.6,0.7,0.8},["alpha"]=0,["color"]="Navy"},["RoofBeam__Cyan"]={["center"]={0.0,-0.4,0.0},["size"]={6.7,0.08999999999999997,0.14},["alpha"]=0,["color"]="Cyan"},["RoofGable__White"]={["center"]={0.0,1.2,0.0},["size"]={30.0,2.4,0.55},["alpha"]=0,["color"]="White"},["RoofVent__Navy"]={["center"]={0.0,0.5,0.0},["size"]={4.0,1.1,3.0},["alpha"]=0,["color"]="Navy"},["RoofVent__Metal"]={["center"]={0.0,1.15,0.0},["size"]={3.5,0.29999999999999993,2.5},["alpha"]=0,["color"]="Metal"},["RoofVent__Dark"]={["center"]={0.0,1.4,0.0},["size"]={2.9299999999999997,0.20000000000000018,2.1},["alpha"]=0,["color"]="Dark"},["Antenna__Navy"]={["center"]={0.0,1.4462365383073794,0.0},["size"]={2.2,2.892473076614759,2.2},["alpha"]=0,["color"]="Navy"},["Antenna__Metal"]={["center"]={0.0,2.0,0.0},["size"]={0.28,3.5,0.28000000000000025},["alpha"]=0,["color"]="Metal"},["Antenna__Cyan"]={["center"]={0.0,3.9000000000000004,0.0},["size"]={0.56,0.3500000000000001,0.56},["alpha"]=0,["color"]="Cyan"},["Antenna__White"]={["center"]={0.0,2.5,0.0},["size"]={2.084507910184295,1.0867372892738183,2.3000000000000003},["alpha"]=0,["color"]="White"},["ExteriorLight__Navy"]={["center"]={0.0,0.0,0.0},["size"]={0.5,1.2,0.5},["alpha"]=0,["color"]="Navy"},["ExteriorLight__Cyan"]={["center"]={0.0,0.0,-0.32},["size"]={0.3,0.8,0.12},["alpha"]=0,["color"]="Cyan"},["Pipe__Metal"]={["center"]={0.7200000000000001,1.58,0.0},["size"]={1.76,3.16,0.3200000000000002},["alpha"]=0,["color"]="Metal"},["Pipe__Orange"]={["center"]={0.0,0.3,0.0},["size"]={0.5,0.30000000000000004,0.5},["alpha"]=0,["color"]="Orange"},["Pipe__Navy"]={["center"]={1.5,3.0,0.0},["size"]={0.1385640646055104,0.6200000000000001,0.62},["alpha"]=0,["color"]="Navy"},["Mechanical__Navy"]={["center"]={0.0,0.0,0.0},["size"]={1.6,1.8,0.12},["alpha"]=0,["color"]="Navy"},["Mechanical__Cyan"]={["center"]={0.0,0.5,-0.09},["size"]={1.2,0.08000000000000002,0.04000000000000001},["alpha"]=0,["color"]="Cyan"},["Collector__Navy"]={["center"]={0.0,4.1125,-0.050000000000000044},["size"]={6.0,8.174999999999999,4.300000000000001},["alpha"]=0,["color"]="Navy"},["Collector__White"]={["center"]={-1.25,4.0,0.0},["size"]={2.9000000000000004,6.699999999999999,3.2},["alpha"]=0,["color"]="White"},["Collector__Orange"]={["center"]={-0.2749999999999999,2.83,-1.998397459621556},["size"]={4.95,3.6400000000000006,0.4432050807568877},["alpha"]=0,["color"]="Orange"},["Collector__Dark"]={["center"]={-0.2600000000000001,5.0125,-1.8},["size"]={4.28,5.725,0.30000000000000027},["alpha"]=0,["color"]="Dark"},["Collector__Glass"]={["center"]={1.5,4.3,-1.2000000000000002},["size"]={1.6600000000000001,4.6,1.6600000000000004},["alpha"]=0.52,["color"]="Glass"},["Collector__Metal"]={["center"]={1.5,4.3,-1.2},["size"]={0.7199999999999998,4.0,0.7200000000000002},["alpha"]=0,["color"]="Metal"},["Collector__Cyan"]={["center"]={0.1499999999999999,6.29062177826491,-1.2000000000000002},["size"]={4.7,0.8612435565298204,2.0},["alpha"]=0,["color"]="Cyan"},["PurchasePad__Navy"]={["center"]={0.0,0.12,0.0},["size"]={4.7,0.24000000000000027,4.7},["alpha"]=0,["color"]="Navy"},["PurchasePad__Dark"]={["center"]={0.0,0.3,0.0},["size"]={4.1,0.12000000000000022,4.1},["alpha"]=0,["color"]="Dark"},["PurchasePad__Green"]={["center"]={0.0,0.3460288568297003,0.0},["size"]={4.52,0.20794228634059952,4.52},["alpha"]=0,["color"]="Green"},["PurchasePad__White"]={["center"]={0.0,0.46,0.0},["size"]={4.1,0.03500000000000003,4.1},["alpha"]=0,["color"]="White"}}}
]=])
install(baseshared,"ModuleScript","BaseRules",[=[local Rules={}
function Rules.available(definition,purchased)
	for _,key in definition.Prerequisites do if purchased[key]~=true then return false end end
	return purchased[definition.SaveKey]~=true
end
function Rules.color(definition,purchased,coins,allowed,ready)
	if not allowed or not ready or not Rules.available(definition,purchased) then return "Grey" end
	return if definition.Price<=coins then "Green" else "Red"
end
-- Edge-triggered purchase: a newly enabled pad must see the owner outside first.
function Rules.entry(state,inside,eligible)
	if not inside then state.armed=true; return false end
	if state.armed then state.armed=false; return eligible end
	return false
end
return Rules
]=])
install(baseserver,"Script","Base",[=[local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallBase")
local folder=workspace:FindFirstChild("DustfallBases") or Instance.new("Folder")
folder.Name,folder.Parent="DustfallBases",workspace
local notices=Instance.new("RemoteEvent")
notices.Name,notices.Parent="BaseNotice",Shared
local world=workspace:WaitForChild("DustfallMoonWorld")
while not world:GetAttribute("Ready") do world:GetAttributeChangedSignal("Ready"):Wait() end
game:GetService("ReplicatedStorage"):WaitForChild("DustfallDust"):WaitForChild("DustChanges")
game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum"):WaitForChild("VacuumIntent")
local Service=require(script.Parent.BaseConstructionService)
Service.start(folder,notices)
Players.PlayerAdded:Connect(Service.add)
Players.PlayerRemoving:Connect(Service.remove)
for _,player in Players:GetPlayers() do Service.add(player) end
local elapsed=0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.05 then return end
	Service.step(elapsed)
	elapsed=0
end)
]=])
install(baseserver,"ModuleScript","BaseConstructionService",[=[local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage").DustfallBase
local Config=require(Shared.BaseConfig)
local Rules=require(Shared.BaseRules)
local Placement=require(script.Parent.BasePlacementUtils)
local Factory=require(script.Parent.BaseModelFactory)
local Animation=require(script.Parent.ConstructionAnimationController)
local Pads=require(script.Parent.PurchasePadController)
local Vacuum=game:GetService("ServerScriptService").VacuumRuntime
local Economy=require(Vacuum.EconomyService)
local Sell=require(Vacuum.SellService)
local Dust=require(game:GetService("ServerScriptService").DustRuntime.DustService)
local Tween=game:GetService("TweenService")
local Service={plots={}}
local slots={}
local container,notices

local function notify(plot,message)
	if plot.owner.Parent==Players then notices:FireClient(plot.owner,message) end
end

local function foundation(plot,model)
	local endFrame=Placement.ground(plot.frame,Vector3.new(0,0,-23))
	local bottom=plot.frame:PointToObjectSpace(endFrame.Position).Y+.15
	local rise=.4-bottom
	local ramp=Factory.collider(model,Vector3.new(7,.3,math.sqrt(100+rise^2)),plot.frame*CFrame.new(0,(.4+bottom)/2,-18)*CFrame.Angles(-math.atan(rise/10),0,0),"EntranceRamp")
	ramp.Transparency,ramp.Color=0,Config.Colors.Navy
	for _,x in {-14,14} do for _,z in {-12,0,12} do
		local ground=Placement.ground(plot.frame,Vector3.new(x,0,z))
		local height=math.max(.3,-plot.frame:PointToObjectSpace(ground.Position).Y)
		local leg=Factory.collider(model,Vector3.new(height,1,1),plot.frame*CFrame.new(x,-height/2,z)*CFrame.Angles(0,0,math.pi/2),"FoundationPiston")
		leg.Shape,leg.Transparency,leg.Color=Enum.PartType.Cylinder,0,Config.Colors.Dark
		leg.CanCollide,leg.CanQuery=false,false
	end end
end

local function collector(plot,model,cf)
	local anchor=Instance.new("Part")
	anchor.Name,anchor.Size,anchor.CFrame="CollectorControl",Vector3.one*.2,cf*CFrame.new(0,5,-2.2)
	anchor.Anchored,anchor.CanCollide,anchor.CanTouch,anchor.CanQuery=true,false,false,false
	anchor.Transparency=1
	anchor.Parent=model
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="SellDust","Sell Dust · 1 = 1 Coin","DUSTFALL / COLLECTION"
	prompt.HoldDuration,prompt.MaxActivationDistance,prompt.RequiresLineOfSight=0,9,false
	prompt.KeyboardKeyCode=Enum.KeyCode.E
	prompt:SetAttribute("OwnerUserId",plot.owner.UserId)
	prompt.Parent=anchor
	prompt.Triggered:Connect(function(player)
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if player~=plot.owner or plot.cancelled or not plot.purchased.DustCollectorBuilt or not root or not humanoid or humanoid.Health<=0 then return end
		if not prompt.Enabled or (root.Position-anchor.Position).Magnitude>prompt.MaxActivationDistance then return end
		Sell.request(player)
	end)
	local face=Instance.new("Part")
	face.Name,face.Size,face.CFrame="CollectorDisplay",Vector3.new(2.1,1.05,.02),cf*CFrame.new(-1.3,6.25,-1.91)
	face.Anchored,face.CanCollide,face.CanTouch,face.CanQuery=true,false,false,false
	face.Transparency=1
	face.Parent=model
	local screen=Instance.new("SurfaceGui")
	screen.Name,screen.CanvasSize,screen.Face="CollectorBranding",Vector2.new(420,210),Enum.NormalId.Front
	screen.LightInfluence=0
	screen.Parent=face
	local label=Instance.new("TextLabel")
	label.Size,label.BackgroundTransparency=UDim2.fromScale(1,1),1
	label.Font,label.TextSize,label.TextColor3=Enum.Font.GothamBold,38,Config.Colors.Cyan
	label.Text="DUSTFALL\n1 DUST = 1 COIN"
	label.Parent=screen
end

local function construct(plot,definition,animate)
	local cf=plot.frame*CFrame.new(definition.Position)
	local model=Factory.stage(plot.model,definition,cf)
	if animate then Animation.play(model,plot.frame,definition.Animation) end
	if plot.cancelled then return end
	if definition.Id=="Floor" then foundation(plot,model) end
	if definition.Id=="Collector" then collector(plot,model,cf) end
	if definition.Id=="Walls" then
		plot.doors={}
		for _,door in model:GetChildren() do
			local side=door:GetAttribute("DoorSide")
			if side then
				Factory.collider(door,Vector3.new(3.45,8.5,.5),door:GetPivot()*CFrame.new(0,4.5,0),"DoorCollision")
				for _,p in door:GetDescendants() do
					if p:IsA("BasePart") then table.insert(plot.doors,{part=p,closed=p.CFrame,side=side,collision=p.CanCollide}) end
				end
			end
		end
	end
	plot.model:SetAttribute(definition.SaveKey,true)
	plot.owner:SetAttribute(definition.SaveKey,true)
end

local function nextPad(plot)
	if plot.pad then plot.pad:Destroy(); plot.pad=nil end
	plot.definition=nil
	for _,definition in Config.Buildings do
		if Rules.available(definition,plot.purchased) then
			plot.definition=definition
			plot.pad,plot.surface=Factory.pad(plot.model,plot.padFrame,plot.owner,definition)
			plot.entry={armed=false}
			return
		end
	end
end

function Service.buy(plot)
	local definition=plot.definition
	if plot.busy or plot.cancelled or not definition or not Rules.available(definition,plot.purchased) or not Economy.ready(plot.owner) then return end
	if definition.Price>(plot.owner:GetAttribute("Coins") or 0) then return end
	plot.busy=true
	plot.pad:SetAttribute("Busy",true)
	task.spawn(function()
		while not plot.cancelled do
			local base,reason=Economy.build(plot.owner,definition.Id)
			if plot.cancelled then return end
			if base then
				plot.purchased=base.purchased
				plot.pad:Destroy(); plot.pad=nil
				if definition.Id=="Floor" then Dust.clearFootprint(plot.frame*CFrame.new(0,0,-5),34,42) end
				local ok,message=pcall(construct,plot,definition,true)
				if not ok then warn("Dustfall base assembly: "..tostring(message)); notify(plot,"Construction saved · rejoin to restore"); return end
				if plot.cancelled then return end
				notify(plot,definition.Message)
				plot.busy=false
				nextPad(plot)
				return
			end
			if reason=="SessionLost" or reason=="Closed" then notify(plot,"Base session unavailable · rejoin"); return end
			if reason=="InsufficientCoins" or reason=="Prerequisite" then
				plot.busy=false
				plot.pad:SetAttribute("Busy",false)
				notify(plot,"Construction unavailable")
				return
			end
			notify(plot,"Saving construction…")
			task.wait(5) -- Same stage ID, including a write whose response was lost.
		end
	end)
end

function Service.add(player)
	if Service.plots[player] then return end
	local slot
	for index=1,Config.MaxPlots do if not slots[index] then slot=index; break end end
	if not slot then notices:FireClient(player,"All lunar base plots are occupied"); return end
	local plot={owner=player,slot=slot,purchased={},cancelled=false}
	Service.plots[player],slots[slot]=plot,plot
	task.spawn(function()
		while player.Parent==Players and not Economy.ready(player) do task.wait(.25) end
		if plot.cancelled or player.Parent~=Players then return end
		local base=Economy.base(player)
		if not base then return end
		plot.purchased=base.purchased
		plot.frame=Placement.frame(slot)
		plot.padFrame=Placement.ground(plot.frame,Config.PadOffset)
		plot.model=Instance.new("Model")
		plot.model.Name="Base_"..player.UserId
		plot.model:SetAttribute("OwnerUserId",player.UserId)
		plot.model:SetAttribute("OwnerName",player.DisplayName)
		plot.model:SetAttribute("PlotSlot",slot)
		plot.model.Parent=container
		player:SetAttribute("BasePlotSlot",slot)
		Dust.clearFootprint(plot.padFrame,7,7)
		if base.purchased.FloorBuilt then Dust.clearFootprint(plot.frame*CFrame.new(0,0,-5),34,42) end
		for _,definition in Config.Buildings do
			if base.purchased[definition.SaveKey]==true then construct(plot,definition,false) end
		end
		nextPad(plot)
	end)
end
function Service.remove(player)
	local plot=Service.plots[player]
	if not plot then return end
	plot.cancelled=true
	if plot.model then plot.model:Destroy() end
	slots[plot.slot],Service.plots[player]=nil,nil
end
local doorClock=0
function Service.step(dt)
	doorClock+=dt
	local updateDoors=doorClock>=.2
	if updateDoors then doorClock=0 end
	for _,plot in Service.plots do
		if not plot.model then continue end
		if plot.pad and not plot.busy then
			local eligible=Economy.ready(plot.owner)
			if Pads.step(plot,eligible) then Service.buy(plot) end
		end
		if not updateDoors or not plot.doors then continue end
		local center=plot.frame:PointToWorldSpace(Vector3.new(0,4,-13))
		local open=false
		for _,player in Players:GetPlayers() do
			local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position-center).Magnitude<11 then open=true; break end
		end
		if open==plot.doorOpen then continue end
		plot.doorOpen=open
		plot.doorTransition=(plot.doorTransition or 0)+1
		local transition=plot.doorTransition
		for _,door in plot.doors do
			local target=door.closed+plot.frame.RightVector*(if open then door.side*3.6 else 0)
			door.part.CanCollide,door.part.CanQuery=false,false
			Tween:Create(door.part,TweenInfo.new(.4),{CFrame=target}):Play()
			if not open and door.collision then task.delay(.4,function()
				if door.part.Parent and not plot.doorOpen and plot.doorTransition==transition then door.part.CanCollide,door.part.CanQuery=true,true end
			end) end
		end
	end
end
function Service.start(folder,remote) container,notices=folder,remote end
return Service
]=])
install(baseserver,"ModuleScript","BaseModelFactory",[=[local Shared=game:GetService("ReplicatedStorage").DustfallBase
local Recipes=require(Shared.BaseRecipes)
local Factory={}
local function frame(position,rotation)
	return CFrame.new(table.unpack(position))*CFrame.fromEulerAnglesXYZ(math.rad(rotation[1]),math.rad(rotation[2]),math.rad(rotation[3]))
end
local function part(parent,name,size,cf,color,alpha,shape)
	local p=Instance.new("Part")
	p.Name,p.Size,p.CFrame=name,size,cf
	p.Color,p.Transparency=color,alpha or 0
	p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
	p.Material=if name:find("Cyan") or name:find("Green") then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if shape then p.Shape=shape end
	p:SetAttribute("AssemblyOrder",0)
	p.Parent=parent
	return p
end
function Factory.collider(parent,size,cf,name)
	local p=part(parent,name or "Collision",size,cf,Color3.new(),1)
	p.CanCollide,p.CanQuery=true,true
	return p
end
function Factory.component(parent,name,cf,order)
	local model=Instance.new("Model")
	model.Name=name
	local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallBaseAssets")
	local template=assets and assets:FindFirstChild(name)
	if template then
		model:Destroy()
		model=template:Clone()
		model:PivotTo(cf)
	else
		for i,record in Recipes.components[name] do
			local color=Color3.fromRGB(table.unpack(Recipes.colors[record.color]))
			local localFrame=cf*frame(record.position,record.rotation)
			local size=Vector3.new(table.unpack(record.size))
			local label=record.color.."_"..i
			if record.shape=="Cylinder" then
				part(model,label,Vector3.new(size.Y,size.X,size.Z),localFrame*CFrame.Angles(0,0,math.pi/2),color,record.alpha,Enum.PartType.Cylinder)
			elseif record.shape=="Ring" then
				for segment=1,12 do
					local angle=segment*math.pi/6
					part(model,label,Vector3.new(size.X*math.pi/12,size.Y*2,size.Y*2),localFrame*CFrame.Angles(0,angle,0)*CFrame.new(0,0,size.X/2),color,record.alpha)
				end
			elseif record.shape=="Arch" then
				for segment=1,12 do
					local x=-size.X/2+(segment-.5)*size.X/12
					local height=size.Y-2*(x/(size.X/2))^2
					part(model,label,Vector3.new(size.X/12,height,size.Z),localFrame*CFrame.new(x,height/2,0),color,record.alpha)
				end
			else
				part(model,label,size,localFrame,color,record.alpha)
			end
		end
		model:SetAttribute("NativeGeometryFallback",true)
	end
	for _,p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
			p:SetAttribute("AssemblyOrder",order or 0)
		end
	end
	model.WorldPivot=cf
	model.Parent=parent
	return model
end
function Factory.stage(parent,definition,cf)
	local model=Instance.new("Model")
	model.Name=definition.Id
	for _,entry in Recipes.assemblies[definition.Model] do
		local component=Factory.component(model,entry.component,cf*frame(entry.position,entry.rotation),entry.order)
		if entry.component=="SlidingDoor" then component:SetAttribute("DoorSide",if entry.position[1]<0 then -1 else 1) end
	end
	if definition.Id=="Floor" then
		Factory.collider(model,Vector3.new(30,.7,26),cf*CFrame.new(0,.05,0),"FloorCollision")
	elseif definition.Id=="Walls" then
		for _,x in {-15,15} do Factory.collider(model,Vector3.new(.9,11,26),cf*CFrame.new(x,6,0)) end
		Factory.collider(model,Vector3.new(30,11,.9),cf*CFrame.new(0,6,13))
		for _,x in {-10.25,10.25} do Factory.collider(model,Vector3.new(9.5,11,.9),cf*CFrame.new(x,6,-13)) end
		Factory.collider(model,Vector3.new(11,1,.9),cf*CFrame.new(0,11,-13))
	elseif definition.Id=="Roof" then
		for _,x in {-11.25,-3.75,3.75,11.25} do
			local y=13.5-2*(x/15)^2
			Factory.collider(model,Vector3.new(7.6,.65,26),cf*CFrame.new(x,y,0)*CFrame.Angles(0,0,math.atan(-4*x/225)))
		end
	elseif definition.Id=="Collector" then Factory.collider(model,Vector3.new(6,8,4),cf*CFrame.new(0,4.5,0)) end
	model.Parent=parent
	return model
end
function Factory.pad(parent,cf,owner,definition)
	local model=Factory.component(parent,"PurchasePad",cf,0)
	model:SetAttribute("OwnerUserId",owner.UserId)
	model:SetAttribute("BuildingId",definition.Id)
	model:SetAttribute("Price",definition.Price)
	local surface=Factory.collider(model,Vector3.new(.16,3.7,3.7),cf*CFrame.new(0,.38,0)*CFrame.Angles(0,0,math.pi/2),"PressureSurface")
	surface.Shape=Enum.PartType.Cylinder
	surface.Transparency=1
	local anchor=part(model,"LabelAnchor",Vector3.one*.1,cf*CFrame.new(0,3.8,0),Color3.new(),1)
	local gui=Instance.new("BillboardGui")
	gui.Name,gui.Size,gui.MaxDistance="PurchaseLabel",UDim2.fromOffset(180,58),65
	gui.AlwaysOnTop=false
	gui.Parent=anchor
	local text=Instance.new("TextLabel")
	text.Name,text.BackgroundTransparency,text.Size="PriceLabel",1,UDim2.fromScale(1,1)
	text.Font,text.TextSize=Enum.Font.GothamBold,14
	text.TextColor3,text.TextStrokeTransparency=Color3.new(1,1,1),.3
	text.Text="BUILD "..definition.Name.."\n"..(if definition.Price==0 then "FREE" else definition.Price.." COINS")
	text.Parent=gui
	return model,surface
end
return Factory
]=])
install(baseserver,"ModuleScript","BasePlacementUtils",[=[local Shared=game:GetService("ReplicatedStorage")
local Planet=require(Shared.DustfallMoon.PlanetConfig)
local Surface=require(Shared.DustfallMoon.PlanetSurfaceUtilities)
local Config=require(Shared.DustfallBase.BaseConfig)
local Placement={}
function Placement.frame(slot)
	local offset=Config.PlotOffsets[slot]
	local spawnFrame=Surface.frame(Planet.Center,Planet.SpawnDirection)
	local direction=(Planet.SpawnDirection*Planet.Radius+spawnFrame.RightVector*offset[1]+spawnFrame.LookVector*offset[2]).Unit
	local hit=Surface.raycast(direction)
	assert(hit,"Base placement requires generated lunar terrain")
	local frame=Surface.frame(hit.Position,direction,spawnFrame.LookVector)
	-- A tangent plane above the highest sampled point keeps plates out of terrain.
	local highest=0
	for _,x in {-15,-7.5,0,7.5,15} do for _,z in {-13,-6.5,0,6.5,13} do
		local sample=Surface.raycast((frame:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit)
		if sample then highest=math.max(highest,frame:PointToObjectSpace(sample.Position).Y) end
	end end
	return frame*CFrame.new(0,highest+Config.FoundationClearance,0)
end
function Placement.ground(frame,offset)
	local position=frame:PointToWorldSpace(offset)
	local up=(position-Planet.Center).Unit
	local hit=Surface.raycast(up)
	assert(hit,"Missing ground under a base pad")
	return Surface.frame(hit.Position,up,frame.LookVector)
end
return Placement
]=])
install(baseserver,"ModuleScript","ConstructionAnimationController",[=[local Tween=game:GetService("TweenService")
local Config=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local Animation={}
function Animation.play(model,frame,mode)
	local parts={}
	for _,part in model:GetDescendants() do if part:IsA("BasePart") then table.insert(parts,part) end end
	table.sort(parts,function(a,b) return a:GetAttribute("AssemblyOrder")<b:GetAttribute("AssemblyOrder") end)
	local finishes={}
	for index,part in parts do
		local target,alpha,collision,query=part.CFrame,part.Transparency,part.CanCollide,part.CanQuery
		finishes[part]={target,alpha,collision,query}
		local offset=if mode=="Lower" then Vector3.new(0,5,0) elseif mode=="Slide" then Vector3.new(0,-3,-2) else Vector3.new(0,-2,0)
		part.CFrame=target+frame:VectorToWorldSpace(offset)
		part.Transparency=1
		part.CanCollide,part.CanQuery=false,false
		-- A bounded stagger keeps even detailed assemblies near two seconds.
		task.delay((index-1)/math.max(1,#parts)*.9,function()
			if not part.Parent then return end
			Tween:Create(part,TweenInfo.new(.8,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),{CFrame=target,Transparency=alpha}):Play()
		end)
	end
	if Config.ConstructionSoundId~="" then
		local source=model:FindFirstChildWhichIsA("BasePart",true)
		if source then local sound=Instance.new("Sound"); sound.SoundId=Config.ConstructionSoundId; sound.Volume=.3; sound.Parent=source; sound:Play(); game:GetService("Debris"):AddItem(sound,6) end
	end
	task.wait(Config.ConstructionSeconds)
	if not model.Parent then return end
	for part,finish in finishes do
		if part.Parent then part.CFrame,part.Transparency,part.CanCollide,part.CanQuery=finish[1],finish[2],finish[3],finish[4] end
	end
end
return Animation
]=])
install(baseserver,"ModuleScript","PurchasePadController",[=[local Rules=require(game:GetService("ReplicatedStorage").DustfallBase.BaseRules)
local Controller={}
function Controller.step(plot,canPurchase)
	local root=plot.owner.Character and plot.owner.Character:FindFirstChild("HumanoidRootPart")
	local humanoid=plot.owner.Character and plot.owner.Character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health<=0 then plot.entry.armed=false; return false end
	local offset=plot.padFrame:PointToObjectSpace(root.Position)
	local radius=Vector2.new(offset.X,offset.Z).Magnitude
	local over=radius<1.9 and offset.Y>0 and offset.Y<7.5
	-- Standing on the actual plate is required, not jumping/flying above its label.
	local params=RaycastParams.new()
	params.FilterType=Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances={workspace.Terrain,plot.model}
	local hit=if over then workspace:Raycast(root.Position,-plot.padFrame.UpVector*8,params) else nil
	local inside=over and root:GetAttribute("Grounded")==true and hit~=nil and hit.Instance==plot.surface
	if radius<2.8 and not inside then return false end -- Hysteresis; airborne doesn't re-arm.
	return Rules.entry(plot.entry,inside,canPurchase)
end
return Controller
]=])
install(baseclient,"LocalScript","Base",[=[local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallBase")
local Config=require(Shared.BaseConfig)
local Rules=require(Shared.BaseRules)
local player=Players.LocalPlayer
local notice=Shared:WaitForChild("BaseNotice")
local hud=require(player.PlayerScripts:WaitForChild("MoonRuntime"):WaitForChild("LiquidGlassHUD")).get()
notice.OnClientEvent:Connect(function(text) hud:notifyBase(text) end)
local bases=workspace:WaitForChild("DustfallBases")
local definitions={}
for _,definition in Config.Buildings do definitions[definition.Id]=definition end
local function refresh()
	for _,base in bases:GetChildren() do
		local mine=base:GetAttribute("OwnerUserId")==player.UserId
		local purchased={}
		for _,definition in Config.Buildings do purchased[definition.SaveKey]=base:GetAttribute(definition.SaveKey)==true end
		for _,pad in base:GetChildren() do
			local definition=definitions[pad:GetAttribute("BuildingId")]
			if definition then
				local state=Rules.color(definition,purchased,player:GetAttribute("Coins") or 0,mine,player:GetAttribute("CoinsReady")==true and not pad:GetAttribute("Busy"))
				local color=Config.Colors[state]
				for _,part in pad:GetDescendants() do
					if part:IsA("BasePart") and part.Name:find("Green") then
						part.Color=color
						part.LocalTransparencyModifier=if state=="Green" then .035+.025*math.sin(os.clock()*3) else 0
					elseif part:IsA("TextLabel") and part.Name=="PriceLabel" then
						part.TextColor3=color
						part.Text=if not mine then "PRIVATE BASE\n"..(base:GetAttribute("OwnerName") or "Visitor") elseif pad:GetAttribute("Busy") then "SAVING CONSTRUCTION…" else "BUILD "..definition.Name.."\n"..(if definition.Price==0 then "FREE" else definition.Price.." COINS")
					end
				end
			end
		end
		for _,descendant in base:GetDescendants() do
			if descendant:IsA("ProximityPrompt") then descendant.Enabled=mine end
		end
	end
end
player:GetAttributeChangedSignal("Coins"):Connect(refresh)
player:GetAttributeChangedSignal("CoinsReady"):Connect(refresh)
local elapsed=0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.1 then return end
	elapsed=0
	refresh()
end)
]=])
print("Moon, dust, MK1, Coins and base source installed. BakeMoon is optional; Play generates missing terrain.")
