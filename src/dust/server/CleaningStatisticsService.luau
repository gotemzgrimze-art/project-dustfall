local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated.DustfallDust
local Config=require(Shared.DustConfig)
local Map=require(Shared.MapConfig)
local Cleaning=require(Shared.CleaningState)
local Index=require(Shared.CleaningSurfaceIndex)
local Grid=require(Shared.DustGrid)
local Coordinates=require(Shared.SurfaceCoordinates)
local Landmarks=require(Shared.MapLandmarks)
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Height=require(Replicated.DustfallMoon.PlanetHeight)
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Economy=require(game:GetService("ServerScriptService").VacuumRuntime.EconomyService)
local Dust=require(script.Parent.DustService)
local Service={world={removed=0,regions={0,0,0,0,0},heat={}}}
local loaded,records,last={},{},{}
local reset,notice,started
local function worldCells(cells)
	Grid.eachChange(cells,function(face,x,y,mask)
		local amount=Grid.pop(mask)/16
		local region=Cleaning.region(face,x,y)
		Service.world.regions[region]+=amount;Service.world.removed+=amount
		local size=Config.CellsPerFace/Map.HeatResolution
		local id=(face-1)*Map.HeatResolution^2+math.floor(y/size)*Map.HeatResolution+math.floor(x/size)+1
		Service.world.heat[id]=(Service.world.heat[id] or 0)+amount
	end)
end
local function restore(player)
	local record={}
	records[player]=record
	player:SetAttribute("CleaningReady",false)
	player:SetAttribute("CleaningRestoreFailed",nil)
	while player.Parent==Players and records[player]==record and not Economy.ready(player) do task.wait(.2) end
	if player.Parent~=Players or records[player]~=record then return end
	local state=Economy.cleaning(player)
	local surface=Cleaning.surface(state)
	local regions={0,0,0,0,0}
	local visited=0
	-- Verify stored region allocation once at load, not in every summary or frame.
	Cleaning.eachCoverage(surface,function(face,x,y,mask)
		regions[Cleaning.region(face,x,y)]+=Grid.pop(mask or Grid.All)/16;visited+=1
		if visited%Map.RestoreBatch==0 then task.wait() end
	end)
	for region=1,5 do assert(regions[region]==surface.regions[region],"Saved restoration region mismatch; progress not reset") end
	Dust.restore(surface,Cleaning.eachCoverage,nil,Map.RestoreBatch)
	reset:FireAllClients(Dust.state:snapshot())
	if player.Parent~=Players or records[player]~=record then return end
	loaded[player]=true
	record.announced=table.clone(surface.paid)
	player:SetAttribute("CleaningReady",true)
end
local function add(player)
	if records[player] then return end
	task.spawn(function()
		local ok,message=pcall(restore,player)
		if not ok then
			warn("Dustfall restoration unavailable: "..tostring(message))
			if player.Parent==Players then
				player:SetAttribute("CleaningReady",false)
				player:SetAttribute("CleaningRestoreFailed",true)
			end
		end
	end)
end
function Service.hotspots(position)
	local candidates={}
	local resolution=Map.HeatResolution
	local size=Config.CellsPerFace/resolution
	local up=Coordinates.direction(position)
	local minimum=math.cos(Map.RadarRange/Planet.Radius)
	for face=1,6 do for y=0,resolution-1 do for x=0,resolution-1 do
		local direction=Grid.direction(face,(x+.5)*size,(y+.5)*size)
		local dot=math.clamp(up:Dot(direction),-1,1)
		if dot<minimum then continue end
		local distance=math.acos(dot)*Planet.Radius
		local id=(face-1)*resolution^2+y*resolution+x+1
		local remaining=size^2-(Service.world.heat[id] or 0)
		if remaining<=0 then continue end
		table.insert(candidates,{Id=id,Direction=direction,Remaining=remaining,Original=size^2,Distance=distance})
	end end end
	table.sort(candidates,function(a,b)
		if a.Remaining==b.Remaining then return a.Distance<b.Distance end
		return a.Remaining>b.Remaining
	end)
	while #candidates>3 do table.remove(candidates) end
	for _,spot in candidates do
		local direction=spot.Direction
		spot.Position=Planet.Center+direction*Height.sample(direction)
		spot.Direction=nil
	end
	return candidates
end
function Service.summary(player,heat)
	if not loaded[player] or not Economy.ready(player) then return nil end
	local state=Economy.cleaning(player)
	local surface=Cleaning.surface(state)
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return {Key=Index.Key,Totals=Index.Totals,Original=Index.Total,World=Service.world.removed,
		Regions=table.clone(Service.world.regions),Heat=if heat then table.clone(Service.world.heat) else nil,
		Manual=state.manual,Automated=state.automated,Historical=state.historical,
		Personal=table.clone(surface.regions),Construction=surface.exempt,Paid=table.clone(surface.paid),
		Landmarks=Landmarks.list(player),Hotspots=if root then Service.hotspots(root.Position) else {}}
end
function Service.step()
	for _,player in Players:GetPlayers() do
		if not loaded[player] or not Economy.ready(player) then continue end
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		player:SetAttribute("MoonCleaningPercent",Service.world.removed/Index.Total*100)
		if root then
			local region=Regions.sample(Coordinates.direction(root.Position))
			player:SetAttribute("ZoneCleaningPercent",Service.world.regions[region]/Index.Totals[region]*100)
		end
		local record=records[player]
		if record.busy then continue end
		if not Cleaning.hasPendingMilestones(Economy.cleaning(player)) then continue end
		record.busy=true
		task.spawn(function()
			local paid=Economy.cleaningMilestones(player)
			if records[player]~=record then return end
			record.busy=false
			if not paid then return end
			for region=1,5 do for _,milestone in Map.Milestones do
				local key=region.."_"..milestone.Percent
				if paid[key] and not record.announced[key] then
					record.announced[key]=true
					notice:FireClient(player,region,milestone.Percent,milestone.Coins)
				end
			end end
		end)
	end
end
function Service.start()
	if started then return end
	started=true
	Dust.setAuthority(function() return false end)
	local key=string.format("moon:%d:%d:%d:%d:%d:%g:%g:%g",Planet.Radius,Planet.Seed,Planet.GenerationVersion,Config.CellsPerFace,Map.StatisticsVersion,Planet.SpawnDirection.X,Planet.SpawnDirection.Y,Planet.SpawnDirection.Z)
	assert(key==Index.Key,"Regenerate CleaningSurfaceIndex for this Moon before enabling restoration")
	reset=Instance.new("RemoteEvent");reset.Name,reset.Parent="DustRestored",Shared
	notice=Instance.new("RemoteEvent");notice.Name,notice.Parent="CleaningMilestone",Shared
	local remote=Instance.new("RemoteFunction");remote.Name,remote.Parent="MapSnapshot",Shared
	remote.OnServerInvoke=function(player,...)
		if select("#",...)~=1 then return nil end
		local mode=...
		if mode~="Map" and mode~="Radar" then return nil end
		if os.clock()-(last[player] or -math.huge)<Map.SummaryInterval then return nil end
		last[player]=os.clock()
		return Service.summary(player,mode=="Map")
	end
	-- Capture any existing construction clearing before this independent entry starts.
	for id,data in Dust.state.chunks do
		for offset=0,buffer.len(data)-1 do
			local value=buffer.readu8(data,offset)
			if value~=0 then for bit=0,7 do if bit32.band(value,2^bit)~=0 then worldCells({{Cleaning.decode(id,offset*8+bit)}}) end end end
		end
	end
	Dust.subscribe(function(_,cells) worldCells(cells) end)
	Dust.setAuthority(function(player) return loaded[player]==true and Economy.ready(player) end)
	Dust.subscribeConstruction(function(player,cells)
		if Economy.ready(player) then Economy.confirmCleaning(player,cells,"Construction") end
	end)
	Dust.subscribeConfirmed(function(player,cells,kind)
		if loaded[player] then Economy.confirmCleaning(player,cells,kind) end
	end)
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(player) loaded[player],records[player],last[player]=nil,nil,nil end)
	for _,player in Players:GetPlayers() do add(player) end
	local elapsed=0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		elapsed+=dt
		if elapsed<Map.SummaryInterval then return end
		elapsed=0;Service.step()
	end)
end
return Service
