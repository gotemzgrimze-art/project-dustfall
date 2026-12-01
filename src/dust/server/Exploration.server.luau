game:GetService("ReplicatedStorage"):WaitForChild("DustfallDust"):WaitForChild("DustChanges")
require(script.Parent.CleaningStatisticsService).start()
local shared=game:GetService("ReplicatedStorage").DustfallVacuum
local economy=require(game:GetService("ServerScriptService").VacuumRuntime.EconomyService)
local tutorial=Instance.new("RemoteEvent")
tutorial.Name,tutorial.Parent="TutorialAction",shared
local busy,last={},{}
tutorial.OnServerEvent:Connect(function(player,...)
 if select("#",...)~=1 then return end
 local action=...
 if action~="Skip" and action~="Complete" then return end
 if busy[player] or os.clock()-(last[player] or -math.huge)<1 then return end
 last[player]=os.clock();busy[player]=true
 task.spawn(function() economy.tutorialAction(player,action);busy[player]=nil end)
end)
game:GetService("Players").PlayerRemoving:Connect(function(player) busy[player],last[player]=nil,nil end)
