local Players=game:GetService("Players")
local Actions=game:GetService("ContextActionService")
local RunService=game:GetService("RunService")
local Debris=game:GetService("Debris")
local Tween=game:GetService("TweenService")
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
local latestRestored,drain
local resync=false
local lastSnapshot=-math.huge
local function quality()
	local moon=player:FindFirstChild("PlayerScripts")
	moon=moon and moon:FindFirstChild("MoonRuntime")
	local module=moon and moon:FindFirstChild("LiquidGlassTheme")
	if not module then return "Medium" end
	local ok,setting=pcall(function() local prefs=require(module).preferences();return if prefs.reducedMotion then "Low" else prefs.quality end)
	return if ok then setting else "Medium"
end

local function changes(version,cells,silent)
	if not renderer or resync then table.insert(pending,{version,cells,silent}); return end
	local applied,changed=Renderer.changes(renderer,version,cells)
	if not applied then resync=true; table.insert(pending,{version,cells,silent}); return end
	if not changed then return end
	if silent then return end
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
			emitter:Emit(if setting=="Low" then 2 else 4)
			Debris:AddItem(puff,0.5)
			local tool=character and character:FindFirstChildOfClass("Tool")
			local handle=tool and tool:FindFirstChild("Handle")
			local nozzle=handle and handle:FindFirstChild("VacuumNozzle")
			if nozzle and tool:GetAttribute("SuctionActive")==true and (nozzle.WorldPosition-cell[5]).Magnitude<18 and setting~="Low" then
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
				Tween:Create(fragment,TweenInfo.new(.22,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{Position=nozzle.WorldPosition,Transparency=1}):Play()
				Debris:AddItem(fragment,.27)
			end
		end
	end
end
events.OnClientEvent:Connect(changes)
-- Compact restored masks replace the logical snapshot; never erase newer deltas.
task.spawn(function()
 local restored=Shared:WaitForChild("DustRestored")
 restored.OnClientEvent:Connect(function(snapshotData)
  if not renderer then
   if not latestRestored or snapshotData.version>latestRestored.version then latestRestored=snapshotData end
  elseif snapshotData.version>=renderer.state.version then
   renderer.state=State.fromSnapshot(snapshotData)
   for face=1,6 do renderer.dirty[face]=true end
   resync=false
   if drain then drain() end
  end
 end)
end)
local function getSnapshot()
	lastSnapshot=os.clock()
	local ok,data=pcall(function() return snapshot:InvokeServer() end)
	if ok and data then return data end
	warn("Dustfall: dust snapshot unavailable; retrying without resetting progress")
	return nil
end
local data=getSnapshot()
while not data do task.wait(5.1); data=getSnapshot() end
if latestRestored and latestRestored.version>data.version then data=latestRestored end
renderer=Renderer.new(State.fromSnapshot(data))
latestRestored,data=nil,nil
resync=false
drain=function()
	local queued=pending
	pending={}
	for _,event in queued do changes(event[1],event[2],event[3]) end
end
drain()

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
