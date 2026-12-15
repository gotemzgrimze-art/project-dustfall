local Players=game:GetService("Players")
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
local renderer
-- The server advances one version per record, including silent construction.
-- Keep a bounded suffix indexed by the version *before* each batch. Never
-- forget the highest version seen, even when a batch cannot fit in memory.
local MAX_PENDING_RECORDS=1024
local pending,order={},{}
local head,tail=1,1
local pendingCount,highestSeen=0,0
local function needsSnapshot()
	return not renderer or renderer.state.version<highestSeen
end

local function queueBatch(version,cells)
	local count=#cells
	local base=version-count
	highestSeen=math.max(highestSeen,version)
	if count==0 or count>MAX_PENDING_RECORDS or pending[base] then return end
	-- Evict only the oldest batches. A full queue must still retain the
	-- complete tail received while a fresh snapshot is in flight.
	while pendingCount+count>MAX_PENDING_RECORDS do
		local oldest=order[head]
		pendingCount-=#pending[oldest]
		pending[oldest]=nil
		head=head%MAX_PENDING_RECORDS+1
	end
	order[tail]=base
	tail=tail%MAX_PENDING_RECORDS+1
	pending[base]=cells
	pendingCount+=count
end

local function quality()
	local moon=player:FindFirstChild("PlayerScripts")
	moon=moon and moon:FindFirstChild("MoonRuntime")
	local module=moon and moon:FindFirstChild("LiquidGlassTheme")
	if not module then return "Medium" end
	local ok,setting=pcall(function() local prefs=require(module).preferences();return if prefs.reducedMotion then "Low" else prefs.quality end)
	return if ok then setting else "Medium"
end

-- Aim at the live attachment. A fixed end point misses by almost four
-- studs at walking speed. Keep a single short-lived callback for all grains.
local flights={}
local follow
local function gather(part,nozzle,tool,origin)
	table.insert(flights,{part=part,nozzle=nozzle,tool=tool,origin=origin,age=0})
	if follow then return end
	follow=RunService.RenderStepped:Connect(function(dt)
		for i=#flights,1,-1 do
			local flight=flights[i]
			flight.age+=dt
			local t=flight.age/.18
			if t>=1 or not flight.part.Parent or not flight.nozzle.Parent or flight.tool.Parent~=player.Character
				or (flight.nozzle.WorldPosition-flight.origin).Magnitude>24 then
				flight.part:Destroy()
				table.remove(flights,i)
			else
				flight.part.Position=flight.origin:Lerp(flight.nozzle.WorldPosition,t*t)
				flight.part.Transparency=math.clamp((t-.72)/.28,0,1)
			end
		end
		if #flights==0 then follow:Disconnect();follow=nil end
	end)
end

local function changes(version,cells,silent)
	if renderer and version<=renderer.state.version then return end
	if needsSnapshot() then queueBatch(version,cells); return end
	local applied,changed=Renderer.changes(renderer,version,cells)
	if not applied then queueBatch(version,cells); return end
	if not changed or silent then return end
	local setting=quality()
	local limit=if setting=="Low" then 2 elseif setting=="High" then 8 else 4
	local emitted=0
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	for _,cell in cells do
		if emitted>=limit then break end
		if emitted<limit and not silent and root and (root.Position-cell[5]).Magnitude<60 then
			emitted+=1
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
			emitter:Emit(if setting=="Low" then 1 else 2)
			Debris:AddItem(puff,0.5)
			local tool=character and character:FindFirstChildOfClass("Tool")
			local handle=tool and tool:FindFirstChild("Handle")
			local nozzle=handle and handle:FindFirstChild("VacuumNozzle")
			if #flights<8 and nozzle and tool:GetAttribute("SuctionActive")==true and (nozzle.WorldPosition-cell[5]).Magnitude<18 and setting~="Low" then
				local fragment=Instance.new("Part")
				fragment.Name="ConfirmedDustFragment"
				fragment.Shape=Enum.PartType.Ball
				fragment.Size=Vector3.one*.12
				fragment.Color=Config.Color
				fragment.Material=Enum.Material.SmoothPlastic
				fragment.Anchored=true
				fragment.CanCollide,fragment.CanTouch,fragment.CanQuery=false,false,false
				fragment.Position=cell[5]
				fragment.Parent=workspace
				fragment.CastShadow=false
				gather(fragment,nozzle,tool,cell[5])
				Debris:AddItem(fragment,.27)
			end
		end
	end
end
events.OnClientEvent:Connect(changes)
-- Both the RPC and the profile restore can finish first. Install a snapshot
-- only if it covers every gap, including discarded batches. Merge the exact
-- contiguous tail before publishing the state, without replaying old effects.
local function installSnapshot(data)
	if type(data)~="table" then return end
	local version=data.version
	if type(version)~="number" or version<0 or version%1~=0 then return end
	if renderer and (version<renderer.state.version or (version==renderer.state.version and not needsSnapshot())) then return end
	while version<highestSeen do
		local cells=pending[version]
		if not cells then return end
		version+=#cells
	end
	local ok,state=pcall(State.fromSnapshot,data)
	if not ok then return end
	while state.version<highestSeen do
		local cells=pending[state.version]
		Grid.eachChange(cells,function(face,x,y,mask) state:cover(face,x,y,mask) end)
		state.version+=#cells
	end
	table.clear(pending)
	table.clear(order)
	head,tail,pendingCount=1,1,0
	if renderer then
		renderer.state=state
		table.clear(renderer.streamed)
		for face=1,6 do renderer.dirty[face]=true end
	else
		renderer=Renderer.new(state)
	end
end

local restored
task.spawn(function()
	restored=Shared:WaitForChild("DustRestored")
	restored.OnClientEvent:Connect(installSnapshot)
end)

local lastSnapshot=-math.huge
local requesting=false
local function requestSnapshot()
	if not needsSnapshot() or os.clock()-lastSnapshot<5.1 then return end
	-- An InvokeServer can remain suspended indefinitely. Keep just one RPC
	-- alive and use the existing restore push for subsequent retries.
	if requesting then
		if restored and os.clock()-lastSnapshot>=12 then
			lastSnapshot=os.clock()
			events:FireServer()
		end
		return
	end
	requesting=true
	lastSnapshot=os.clock()
	-- A slow RPC must not block a push restore or the existing render loop.
	task.spawn(function()
		local ok,data=pcall(function() return snapshot:InvokeServer() end)
		requesting=false
		if ok and data then installSnapshot(data) end
		if needsSnapshot() then warn("Dustfall: dust snapshot unavailable or behind, retrying") end
	end)
end
while not renderer do
	requestSnapshot()
	task.wait(.1)
end

local moonRuntime=player.PlayerScripts:WaitForChild("MoonRuntime")
local hud=require(moonRuntime:WaitForChild("LiquidGlassHUD")).get()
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
	if game:GetService("UserInputService").TouchEnabled then
		task.spawn(function()
			local button=Actions:GetButton("DustDebugClean")
			if button then require(moonRuntime.GlassComponents).touchButton(button) end
		end)
	end
	game:GetService("UserInputService").WindowFocusReleased:Connect(function() held=false; intent:FireServer(false) end)
	task.spawn(function()
		while gui.Parent do
			if held then intent:FireServer(true) end
			task.wait(0.25)
		end
	end)
end

local built={}
local lastFace=0
local priorNear={}
while gui.Parent do
	requestSnapshot()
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
		renderer.cached=0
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
		renderer.state.coverage/(6*Config.CellsPerFace^2))
	if RunService:IsStudio() and player:GetAttribute("StudioDustDiagnostics") and focus then
		local face,x,y=Grid.cell((focus-Planet.Center).Unit)
		local chunk=Grid.address(face,x,y)
		local detail=renderer.lastChange or {records=0,chunks=0,seconds=0}
		local tool=character:FindFirstChildOfClass("Tool")
		local equipment=game:GetService("ReplicatedStorage").DustfallVacuum:FindFirstChild("EquipmentDefinitions")
		local item=equipment and tool and require(equipment).ById[tool:GetAttribute("EquipmentId")]
		local size=Config.ChunkCells
		local localAmount=renderer.state.counts[chunk] or 0
		for _,mask in renderer.state.partial[chunk] or {} do localAmount+=Grid.pop(mask)/16 end
		local fullChunks=0
		for _ in renderer.state.chunks do fullChunks+=1 end
		player:SetAttribute("StudioDustReadout",string.format(
			"Chunk %d · brush %.1f studs · last batch %d units\n Changes across %d chunks · coverage here %.1f%%\n Delta redraw %.2f ms · mask payload ≈ %d bytes\n Renderer %s",
			chunk,item and item.Radius or 0,detail.records,detail.chunks,localAmount/size^2*100,detail.seconds*1000,
			fullChunks*64+renderer.state.partialTotal*6,if renderer.mesh then "EditableMesh" else "Wedges"))
	end
	task.wait(if worked or player:GetAttribute("StudioDustDiagnostics") then 0.05 else Config.RefreshSeconds)
end
