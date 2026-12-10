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
-- The kill plane is authored in default.project.json, below the entire Moon.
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

local lifecycles = {}
local studio = RunService:IsStudio()
local maxLoads,rigTimeout,retryDelay = 3,10,2
local function current(player,state,character)
	return lifecycles[player]==state and player.Parent==Players and state.character==character
		and (player.Character==character or player.Character==nil)
end

local function stage(player,state,label,beginTrace)
	if not studio then return end
	local now = workspace:GetServerTimeNow()
	if beginTrace then
		state.traceStart,state.traceLast,state.traceRequest = now,now,nil
	end
	print(string.format("[Dustfall respawn %d] %s +%.3fs (stage %.3fs)",player.UserId,label,now-state.traceStart,now-state.traceLast))
	state.traceLast = now
	return now
end

local function cancelWatchdog(state)
	local watchdog = state.watchdog
	state.watchdog = nil
	if watchdog and coroutine.status(watchdog)~="dead" then task.cancel(watchdog) end
end

local observeCharacter
local function startAttachment(state)
	local attach = state.attachQueued
	state.attachQueued = nil
	if attach then task.spawn(attach) end
end

local function queueLoad(player,state,character,delay)
	if not current(player,state,character) or state.queued or state.loading then return end
	local request = {}
	state.queued = request
	task.delay(delay,function()
		if state.queued~=request or not current(player,state,character) then return end
		state.queued = nil
		if state.loads>=maxLoads then
			stage(player,state,"Avatar recovery exhausted")
			player:SetAttribute("AvatarStartupStatus","Failed")
			return
		end
		state.loads+=1
		state.loading = request
		state.traceRequest = stage(player,state,if character then "Respawn requested" else "Avatar load requested")
		-- Keep a single engine call even when it stalls. It can still finish after the warning.
		state.watchdog = task.delay(30,function()
			if lifecycles[player]~=state or player.Parent~=Players or state.loading~=request then return end
			stage(player,state,"Engine load still pending")
			player:SetAttribute("AvatarStartupStatus","Failed")
		end)
		local ok,message = pcall(player.LoadCharacterAsync,player)
		cancelWatchdog(state)
		state.loading = nil
		if lifecycles[player]~=state or player.Parent~=Players then return end
		stage(player,state,if ok then "Engine load returned" else "Engine load failed")
		if player.Character and player.Character~=character then
			-- Handle deferred CharacterAdded dispatch after the engine call returns.
			observeCharacter(player,state,player.Character)
			startAttachment(state)
		elseif current(player,state,character) then
			if not ok then warn("Dustfall character load failed: "..tostring(message)) end
			player:SetAttribute("AvatarStartupStatus","Recovering")
			queueLoad(player,state,character,retryDelay)
		else
			startAttachment(state)
		end
	end)
end

local function disconnectDeath(state)
	if state.died then state.died:Disconnect(); state.died=nil end
	if state.health then state.health:Disconnect(); state.health=nil end
end

observeCharacter = function(player,state,character,fromEvent)
	if lifecycles[player]~=state or player.Parent~=Players or player.Character~=character
		or state.character==character then return end
	state.character,state.queued = character,nil
	disconnectDeath(state)
	Controller.remove(player)
	if studio then
		character:SetAttribute("StudioAvatarStartedAt",state.traceStart)
		character:SetAttribute("StudioAvatarRequestedAt",state.traceRequest)
		character:SetAttribute("StudioAvatarAddedAt",stage(player,state,if fromEvent then "CharacterAdded fired" else "Current character observed"))
	end
	-- Roblox fires CharacterAdded before it scales and places the rig. Do final
	-- radial placement after our engine load has returned.
	state.attachQueued = function()
		local deadline = os.clock()+rigTimeout
		local attempts = 0
		while current(player,state,character) and player.Character==character do
			local root = character:FindFirstChild("HumanoidRootPart")
			local rigHumanoid = character:FindFirstChildOfClass("Humanoid")
			if character.Parent and root and root:IsA("BasePart") and rigHumanoid then
				if studio and attempts==0 then
					character:SetAttribute("StudioAvatarRigAt",stage(player,state,"Humanoid and root ready for placement"))
				end
				attempts+=1
				local ok,humanoid = pcall(Controller.attach,player,character)
				if not current(player,state,character) or player.Character~=character then return end
				if ok and humanoid and root:GetAttribute("PlanetControllerReady")==true then
					state.loads = 0
					if studio then
						character:SetAttribute("StudioAvatarControllerAt",stage(player,state,"Planet movement controller attached"))
					end
					player:SetAttribute("AvatarStartupStatus",nil)
					local diedHandled = false
					local function died()
						if diedHandled or not current(player,state,character) then return end
						diedHandled = true
						disconnectDeath(state)
						Controller.remove(player)
						stage(player,state,"Death/reset detected",true)
						queueLoad(player,state,character,0)
					end
					state.died = humanoid.Died:Once(died)
					state.health = humanoid.HealthChanged:Connect(function(health) if health<=0 then died() end end)
					if humanoid.Health<=0 then died() end
					return
				end
				Controller.remove(player)
				if not ok then warn("Dustfall controller attachment failed: "..tostring(humanoid)) end
				player:SetAttribute("AvatarStartupStatus","Recovering")
				if attempts>=2 then break end
			end
			if os.clock()>=deadline then break end
			task.wait(if attempts>0 then .5 else .1)
		end
		if not current(player,state,character) then return end
		stage(player,state,"Rig missing or controller setup failed")
		player:SetAttribute("AvatarStartupStatus","Recovering")
		queueLoad(player,state,character,retryDelay)
	end
	if not state.loading then startAttachment(state) end
end

local function added(player)
	if lifecycles[player] or player.Parent~=Players then return end
	local state = {loads=0}
	lifecycles[player] = state
	stage(player,state,"Initial avatar startup",true)
	state.added = player.CharacterAdded:Connect(function(character) observeCharacter(player,state,character,true) end)
	if player.Character then observeCharacter(player,state,player.Character) else queueLoad(player,state,nil,0) end
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player)
	local state = lifecycles[player]
	lifecycles[player] = nil
	if state then
		state.added:Disconnect()
		disconnectDeath(state)
		cancelWatchdog(state)
	end
	Controller.remove(player)
end)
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
