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

local gui=Instance.new("ScreenGui")
gui.Name,gui.ResetOnSpawn="DustDebugHUD",false
gui.Parent=player:WaitForChild("PlayerGui")
local label=Instance.new("TextLabel")
label.Size,label.Position=UDim2.fromOffset(390,36),UDim2.new(0,16,1,-80)
label.BackgroundColor3=Color3.fromRGB(11,16,32)
label.BackgroundTransparency=0.2
label.TextColor3=Color3.fromRGB(232,237,240)
label.TextSize=14
label.Text="Building full-Moon dust…"
label.Parent=gui

local held=false
if Config.DebugEnabled and RunService:IsStudio() then
	Actions:BindAction("DustDebugClean",function(_,state)
		if state==Enum.UserInputState.Begin then held=true; intent:FireServer(true)
		elseif state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then held=false; intent:FireServer(false) end
		return Enum.ContextActionResult.Sink
	end,true,Enum.KeyCode.F)
	Actions:SetTitle("DustDebugClean","Clean dust")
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
	label.Text=string.format("Dust %d/6 faces • %s • F: debug clean (%d)",complete,if renderer.mesh then "mesh" else "coarse fallback",player:GetAttribute("DebugDustCollected") or 0)
	task.wait(if worked then 0.05 else Config.RefreshSeconds)
end
