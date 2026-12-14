local Controller = modules.PlanetMovementController
local Spawn = modules.PlanetSpawnService
local config = modules.PlanetConfig
local originalPlace = Spawn.place
local originalAttach = Controller.attach
local nextId = 7600

local function humanoid(character)
	local component = Instance.new("Humanoid")
	component.EvaluateStateMachine = true
	component.AutoRotate = true
	component.Parent = character
	return component
end

local function rootPart(character)
	local component = Instance.new("Part")
	component.Name = "HumanoidRootPart"
	component.Size = vec(2,2,1)
	component.Anchored = false
	component.Parent = character
	return component
end

local function rig(withHumanoid,withRoot)
	local character = Instance.new("Model")
	character.Name = "Character"
	character.Parent = workspace
	if withHumanoid then humanoid(character) end
	if withRoot then rootPart(character) end
	return character
end

local function present(player,character)
	player.Character = character
	player.CharacterAdded:Fire(character)
end

local function playerWithLoader(load)
	nextId += 1
	local player = newPlayer(nextId,0)
	player.Character:Destroy()
	player.Character = nil
	local counters = {calls=0,active=0,maxActive=0,times={}}
	function player:LoadCharacterAsync()
		counters.calls += 1
		counters.active += 1
		counters.maxActive = math.max(counters.maxActive,counters.active)
		table.insert(counters.times,os.clock())
		local ok,message = pcall(load,self,counters.calls)
		counters.active -= 1
		if not ok then error(message) end
	end
	Players.PlayerAdded:Fire(player)
	return player,counters
end

local function matchingChildren(parent,name)
	local count=0
	for _,child in parent:GetChildren() do
		if child.Name==name then count+=1 end
	end
	return count
end

local function assertReady(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	assert(root and root:GetAttribute("PlanetControllerReady")==true,"Expected usable radial controller")
	assert(player:GetAttribute("AvatarStartupStatus")==nil)
	assert(matchingChildren(character,"PlanetLocomotion")==1)
	assert(matchingChildren(root,"PlanetGroundSensor")==1)
	assert(matchingChildren(root,"RadialGravity")==1)
	assert(matchingChildren(root,"RadialGravityAttachment")==1)
	assert(matchingChildren(character.Humanoid,"Animator")==1)
	assert((root.Position-config.Center).Unit:Dot(root.CFrame.UpVector)>.99,"Misaligned respawn")
	local manager=character.PlanetLocomotion
	local sensor=root.PlanetGroundSensor
	local clearance=(root.Position-config.Center).Magnitude-config.Radius-manager.PlanetGround.GroundOffset
	assert(clearance>0 and clearance<config.Movement.GroundMargin,"Spawn starts outside ground acquisition range")
	assert(root.CanCollide and not root.Anchored and manager.ActiveController==manager.PlanetGround)
	assert(sensor.SensedPart==workspace.Terrain and sensor.SensedMaterial==Enum.Material.Rock)
	assert((sensor.HitFrame.Position-config.Center-config.SpawnDirection.Unit*config.Radius).Magnitude<1e-5)
	assert(root:GetAttribute("Grounded") and root:GetAttribute("PlanetMotion")=="Running")
	return character,root
end

local function assertDetached(character)
	assert(not character:FindFirstChild("PlanetLocomotion"))
	local root=character:FindFirstChild("HumanoidRootPart")
	if root then
		assert(not root:GetAttribute("PlanetControllerReady"))
		assert(not root:FindFirstChild("PlanetGroundSensor"))
		assert(not root:FindFirstChild("RadialGravity"))
		assert(not root:FindFirstChild("RadialGravityAttachment"))
	end
end

local function leave(player)
	Players.PlayerRemoving:Fire(player)
	player.Parent = nil
end

if studioTest then
	local measured,counts = playerWithLoader(function(player)
		task.wait(.05)
		local character=rig(false,true)
		present(player,character)
		task.delay(.3,function() humanoid(character) end)
	end)
	advance(.6)
	local previous=assertReady(measured)
	previous.Humanoid.Health=0
	advance(.6)
	local replacement=assertReady(measured)
	assert(counts.calls==2 and replacement~=previous)
	local started=replacement:GetAttribute("StudioAvatarStartedAt")
	local requested=replacement:GetAttribute("StudioAvatarRequestedAt")
	local added=replacement:GetAttribute("StudioAvatarAddedAt")
	local rigReady=replacement:GetAttribute("StudioAvatarRigAt")
	local attached=replacement:GetAttribute("StudioAvatarControllerAt")
	assert(started<=requested and requested-started<=1 and requested<added and added<rigReady and rigReady<=attached)
	assert(math.abs(added-requested-.05)<1e-6 and rigReady-added>=.29)
	local serverTrace=table.concat(studioTrace,"\n")
	assert(serverTrace:find("Death/reset detected",1,true) and serverTrace:find("Respawn requested",1,true)
		and serverTrace:find("CharacterAdded fired",1,true) and serverTrace:find("Humanoid and root ready",1,true)
		and serverTrace:find("Planet movement controller attached",1,true))
	leave(measured)
	print("PASS: Studio traces report stage and total timings for the replacement rig")
	return
end

for _,lateHumanoid in {true,false} do
	local player,counters = playerWithLoader(function(player)
		local character=rig(not lateHumanoid,lateHumanoid)
		present(player,character)
		task.delay(.7,function()
			if lateHumanoid then humanoid(character) else rootPart(character) end
		end)
	end)
	advance(.5)
	assertDetached(player.Character)
	advance(.5)
	assertReady(player)
	assert(counters.calls==1,"Late rig component incorrectly reloaded the whole avatar")
	leave(player)
end
print("PASS: delayed Humanoid and delayed root each attach on the original avatar")

local partialPlayer,partialCounters = playerWithLoader(function(player)
	local character=rig(true,true)
	character.HumanoidRootPart.CanCollide=false
	local torso=Instance.new("Part")
	torso.Name,torso.CanCollide,torso.Parent="Torso",true,character
	present(player,character)
end)
local failedAttempts=0
Spawn.place=function(character,...)
	if character==partialPlayer.Character and failedAttempts==0 then
		failedAttempts+=1
		assert(character.HumanoidRootPart:FindFirstChild("RadialGravity"),"Fixture must fail after force allocation")
		error("Injected surface placement failure")
	end
	return originalPlace(character,...)
end
advance(.1)
local partialCharacter=partialPlayer.Character
assertDetached(partialCharacter)
assert(failedAttempts==1 and partialPlayer:GetAttribute("AvatarStartupStatus")=="Recovering")
assert(not partialCharacter.HumanoidRootPart.Anchored and partialCharacter.Humanoid.EvaluateStateMachine and partialCharacter.Humanoid.AutoRotate)
assert(partialCharacter.Torso.CanCollide and not partialCharacter.HumanoidRootPart.CanCollide)
assert(partialCharacter.HumanoidRootPart.CustomPhysicalProperties==nil)
advance(.65)
assertReady(partialPlayer)
assert(not partialCharacter.Torso.CanCollide)
assert(partialCounters.calls==1 and partialPlayer.Character==partialCharacter)
leave(partialPlayer)
Spawn.place=originalPlace
print("PASS: real partial controller setup failure rolls back gravity, anchoring, input state and connection before retrying")

local replacedPlayer,replacedCounters = playerWithLoader(function(player) present(player,rig(true,true)) end)
local replacedAttempts=0
Controller.attach=function(player,character)
	if player==replacedPlayer then
		replacedAttempts+=1
		if replacedAttempts==1 then return nil end
	end
	return originalAttach(player,character)
end
advance(.1)
local superseded=replacedPlayer.Character
assert(replacedAttempts==1 and replacedPlayer:GetAttribute("AvatarStartupStatus")=="Recovering")
local replacement=rig(true,true)
present(replacedPlayer,replacement)
advance(.9)
assertReady(replacedPlayer)
assert(replacedPlayer.Character==replacement and replacedCounters.calls==1 and replacedAttempts==2)
assertDetached(superseded)
superseded.Humanoid.Health=0
advance(2.5)
assert(replacedCounters.calls==1,"Superseded character queued a respawn")
leave(replacedPlayer)
Controller.attach=originalAttach
print("PASS: nil attachment is detected and replacement cancels the prior rig retry")

local missingPlayer,missingCounters = playerWithLoader(function(player,index)
	present(player,rig(true,index>1))
end)
advance(.1)
local missingRig=missingPlayer.Character
assertDetached(missingRig)
advance(9)
assert(missingCounters.calls==1,"Missing rig was replaced before the component grace period")
advance(5)
assertReady(missingPlayer)
assert(missingCounters.calls==2 and missingPlayer.Character~=missingRig)
assertDetached(missingRig)
leave(missingPlayer)
print("PASS: missing root causes a bounded avatar reload and the next model recovers")

local exhaustedPlayer,exhaustedCounters = playerWithLoader(function(player) present(player,rig(false,false)) end)
advance(50)
assert(exhaustedCounters.calls==3 and exhaustedPlayer:GetAttribute("AvatarStartupStatus")=="Failed")
assertDetached(exhaustedPlayer.Character)
advance(60)
assert(exhaustedCounters.calls==3 and exhaustedPlayer:GetAttribute("AvatarStartupStatus")=="Failed")
leave(exhaustedPlayer)
print("PASS: three incomplete avatars exhaust recovery with a rejoin state and no infinite retries")

local departedPlayer,departedCounters = playerWithLoader(function(player) present(player,rig(false,true)) end)
advance(.1)
local departedCharacter=departedPlayer.Character
leave(departedPlayer)
humanoid(departedCharacter)
departedPlayer.CharacterAdded:Fire(departedCharacter)
advance(40)
assert(departedCounters.calls==1 and departedPlayer:GetAttribute("AvatarStartupStatus")~="Failed")
assertDetached(departedCharacter)
print("PASS: departure cancels an incomplete rig and its future watchdog or retry")

local noOverlap,noOverlapCounters = playerWithLoader(function(player,index)
	local character=rig(true,true)
	character.Parent=nil
	present(player,character) -- Roblox can signal before assigning a parent.
	if index==1 then task.wait(.6) end
	character.Parent=workspace
	player.CharacterAdded:Fire(character)
end)
advance(.1)
local prePlacement=noOverlap.Character
assertDetached(prePlacement)
advance(.6)
assertReady(noOverlap)
assert(noOverlap.Character==prePlacement and noOverlapCounters.calls==1 and noOverlapCounters.maxActive==1)
local previous=noOverlap.Character
previous.Humanoid.Health=0
previous.Humanoid.Died:Fire()
advance(1)
assertReady(noOverlap)
assertDetached(previous)
assert(noOverlapCounters.calls==2 and noOverlapCounters.maxActive==1)
leave(noOverlap)
print("PASS: early duplicate CharacterAdded waits for engine placement and produces one ready controller and one next load")

local stalled,stalledCounters=playerWithLoader(function(player)
	task.wait(35)
	present(player,rig(true,true))
end)
advance(31)
assert(stalledCounters.calls==1 and stalled:GetAttribute("AvatarStartupStatus")=="Failed")
advance(5)
assertReady(stalled)
assert(stalledCounters.calls==1 and stalledCounters.maxActive==1)
leave(stalled)
print("PASS: a stalled Roblox call shows the failure state, never overlaps, and accepts a late valid result")

local leavesInEngine,leavesInEngineCounters = playerWithLoader(function(player,index)
	if index>1 then task.wait(.8) end
	present(player,rig(true,true))
end)
advance(.1)
local lastReady=assertReady(leavesInEngine)
lastReady.Humanoid.Health=0
advance(.25)
assert(leavesInEngineCounters.active==1 and leavesInEngineCounters.calls==2)
leave(leavesInEngine)
advance(31)
assert(leavesInEngineCounters.active==0 and leavesInEngineCounters.calls==2)
assertDetached(lastReady)
assertDetached(leavesInEngine.Character)
assert(leavesInEngine:GetAttribute("AvatarStartupStatus")~="Failed")
print("PASS: an engine load returning after departure cannot attach a stale controller")

local respawning,respawnCounters = playerWithLoader(function(player)
	task.wait(.05) -- Model healthy Roblox loader time separately from the game delay.
	present(player,rig(true,true))
end)
advance(.1)
local previous=assertReady(respawning)
for _=1,3 do
	local start=os.clock()
	local calls=respawnCounters.calls
	Players.PlayerAdded:Fire(respawning)
	respawning.CharacterAdded:Fire(previous)
	previous.Humanoid.Health=0
	previous.Humanoid.Died:Fire()
	advance(1)
	local character=assertReady(respawning)
	assert(respawnCounters.calls==calls+1 and respawnCounters.times[#respawnCounters.times]-start<=1)
	assert(character~=previous and respawnCounters.maxActive==1)
	assertDetached(previous)
	previous=character
end
local callsBeforeLeave=respawnCounters.calls
previous.Humanoid.Health=0
leave(respawning) -- Cancel the queued normal respawn too.
advance(31)
assert(respawnCounters.calls==callsBeforeLeave)
assertDetached(previous)
assert(generationCount==1 and Players.CharacterAutoLoads==false)
assert(#studioTrace==0 and previous:GetAttribute("StudioAvatarStartedAt")==nil,"Studio diagnostics leaked into a published-mode run")
print("PASS: repeated deaths queue one fast manual respawn, keep one controller and never rebuild the world")
