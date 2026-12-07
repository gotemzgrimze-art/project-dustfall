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
	Service.feedback(player,"RegionLocked",index,required)
end
function Service.feedback(player,reason,index,required)
	if not notices or player.Parent~=Players then return false end
	local messages={
		StorageFull={"STORAGE FULL — SELL YOUR DUST",4},
		RegionLocked={string.format("REGION LOCKED — LEVEL %d REQUIRED",required or 1),5},
		AlreadyClean={"ALREADY CLEAN — MOVE TO DUSTY TERRAIN",2},
		AimAtDust={"AIM AT DUST — POINT THE NOZZLE TOWARD THE SURFACE",2},
		ProfileLoading={"PROFILE LOADING — CLEANING TEMPORARILY UNAVAILABLE",6},
	}
	local message=messages[reason]
	if not message then return false end
	local history=last[player]
	if not history then history={};last[player]=history end
	local now=os.clock()
	local priority=message[2]
	if now-(history._last or -math.huge)<3 and priority<=(history._priority or 0) then return false end
	history._last,history._priority=now,priority
	notices:FireClient(player,message[1],message[2])
	return true
end
return Service
