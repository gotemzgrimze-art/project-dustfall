local Players=game:GetService("Players")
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
