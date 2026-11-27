-- Payment handling starts independently of the potentially long Moon generation.
local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Receipt=require(script.Parent.ReceiptService)
Receipt.start()
local Economy=require(script.Parent.EconomyService)
local Entitlements=require(script.Parent.PassEntitlementService)
Entitlements.start()
local refresh=Instance.new("RemoteEvent")
refresh.Name,refresh.Parent="RefreshPremiumAccess",Shared
local last={}
refresh.OnServerEvent:Connect(function(player,...)
	if select("#",...)~=0 or os.clock()-(last[player] or -math.huge)<2 then return end
	last[player]=os.clock()
	task.spawn(Entitlements.check,player)
end)
local function added(player)
	task.spawn(Economy.open,player)
	task.spawn(Entitlements.check,player)
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player) last[player]=nil;task.spawn(Economy.close,player) end)
for _,player in Players:GetPlayers() do added(player) end
