-- Remove the template floor before any dependency loading can yield or fail.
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

local ok,world = pcall(function() return require(script.Parent.PlanetGenerator).build() end)
if not ok then
 workspace:SetAttribute("DustfallBootError","Terrain initialization failed; progress has not been reset.")
 error(world)
end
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
