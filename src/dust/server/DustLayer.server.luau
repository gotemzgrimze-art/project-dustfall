local Players=game:GetService("Players")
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
Service.subscribe(function(version,cells,silent,restoring) if not restoring then events:FireAllClients(version,cells,silent) end end)
local intent=Instance.new("RemoteEvent")
intent.Name,intent.Parent="DebugClean",Shared
local snapshot=Instance.new("RemoteFunction")
snapshot.Name,snapshot.Parent="DustSnapshot",Shared
local clients={}
Players.PlayerRemoving:Connect(function(player) clients[player]=nil end)
local function readSnapshot(player,...)
	if player.Parent~=Players or select("#",...)~=0 then return nil end
	local state=clients[player] or {time=0,tokens=0,last=0,snapshot=-math.huge}
	clients[player]=state
	if os.clock()-state.snapshot<5 then return nil end
	state.snapshot=os.clock()
	return Service.state:snapshot()
end
snapshot.OnServerInvoke=readSnapshot
events.OnServerEvent:Connect(function(player,...)
	local restored=Shared:FindFirstChild("DustRestored")
	if not restored then return end
	local data=readSnapshot(player,...)
	if data then restored:FireClient(player,data) end
end)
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
