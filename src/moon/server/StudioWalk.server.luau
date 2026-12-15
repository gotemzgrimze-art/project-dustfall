if not game:GetService("RunService"):IsStudio() then return end
local Players=game:GetService("Players")
local shared=game:GetService("ReplicatedStorage").DustfallMoon
local Config=require(shared.PlanetConfig)
local Tuning=require(shared.WalkTuning)
local defaults=Tuning.read(Config)
local remote=Instance.new("RemoteEvent")
remote.Name="StudioWalk"
local last=-math.huge
remote.OnServerEvent:Connect(function(player,key,step)
	if #Players:GetPlayers()~=1 or player.Parent~=Players or typeof(key)~="string" or #key>30 then return end
	if os.clock()-last<.04 then return end
	last=os.clock()
	local values=Tuning.change(Tuning.read(Config),defaults,key,step)
	if not values then return end
	local rig=player.Character
	local manager=rig and rig:FindFirstChild("PlanetLocomotion")
	local ground=manager and manager:FindFirstChild("PlanetGround")
	if not ground then return end
	Tuning.apply(Config,values,manager,ground)
	remote:FireClient(player,values)
end)
Players.PlayerRemoving:Connect(function()
	Tuning.apply(Config,defaults)
end)
remote.Parent=shared
