local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Unlocks=require(Replicated.DustfallVacuum.ProgressionUnlocks)
local Economy=require(script.Parent.EconomyService)
local Service={}
local notices,last
function Service.start()
	if notices then return end
	last={}
	notices=Instance.new("RemoteEvent")
	notices.Name,notices.Parent="ProgressionNotice",Replicated.DustfallVacuum
	-- Outbound only: there is deliberately no client XP/level remote handler.
	Players.PlayerRemoving:Connect(function(player) last[player]=nil end)
end
function Service.collected(player,units) Economy.collectXP(player,units) end
function Service.rate(player,baseRate) return baseRate*Economy.progression(player).strength end
function Service.region(player,point)
	local first=Regions.sample((point-Planet.Center).Unit)
	local required=Unlocks.Regions[first]
	return Economy.progression(player).level>=required,first,required
end
function Service.locked(player,index,required)
	if notices and os.clock()-(last[player] or -math.huge)>=3 then
		last[player]=os.clock()
		notices:FireClient(player,string.upper(Unlocks.RegionNames[index]).." — LEVEL "..required.." REQUIRED")
	end
end
return Service
