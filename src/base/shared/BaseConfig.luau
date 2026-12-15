-- All prices, dependencies, placement and animation timings are server definitions.
local Unlocks=require(game:GetService("ReplicatedStorage").DustfallVacuum.ProgressionUnlocks)
local Config={
	MaxPlots=4,
	PlotOffsets={{-40,-35},{40,-35},{-40,35},{40,35}},
	FloorSize=Vector3.new(30,1,26),
	FoundationClearance=1.4,
	PadOffset=Vector3.new(-10,0,-20),
	ExpansionPadOffset=Vector3.new(-28,0,-23),
	PadRadius=2.35,
	PollSeconds=.05,
	ConstructionSeconds=2,
	ConstructionSoundId="", -- Insert your owned/licensed sound; no invented IDs.
	Colors={White=Color3.fromRGB(232,237,240),Navy=Color3.fromRGB(50,78,100),
		Dark=Color3.fromRGB(37,44,56),Cyan=Color3.fromRGB(93,212,208),Orange=Color3.fromRGB(246,184,93),
		Green=Color3.fromRGB(116,216,153),Red=Color3.fromRGB(219,108,108),Grey=Color3.fromRGB(122,139,151)},
	Buildings={
		{Id="Floor",Name="FLOOR",Price=0,Prerequisites={},Model="Floor",SaveKey="FloorBuilt",Position=Vector3.zero,Animation="Rise",Message="FLOOR CONSTRUCTED"},
		{Id="Walls",Name="WALLS",Price=0,Prerequisites={"FloorBuilt"},Model="Walls",SaveKey="WallsBuilt",Position=Vector3.zero,Animation="Slide",Message="WALLS CONSTRUCTED"},
		{Id="Roof",Name="ROOF",Price=0,Prerequisites={"WallsBuilt"},Model="Roof",SaveKey="RoofBuilt",Position=Vector3.zero,Animation="Lower",Message="ROOF COMPLETE"},
		{Id="Collector",Name="DUST COLLECTOR",Price=0,Prerequisites={"RoofBuilt"},Model="Collector",SaveKey="DustCollectorBuilt",Position=Vector3.new(8,0,5),Animation="Rise",Message="DUST COLLECTOR ONLINE"},
		{Id="Solar",Name="SOLAR POWER STATION",Lane="Expansion",Price=500,Prerequisites={"FloorBuilt","WallsBuilt","RoofBuilt","DustCollectorBuilt"},Model="SolarPowerStation",SaveKey="SolarBuilt",Position=Vector3.new(0,0,48),Animation="SolarDeploy",Message="SOLAR POWER ONLINE"},
		{Id="DustSilo",Name="DUST STORAGE SILO",Lane="Expansion",Price=1500,Prerequisites={"SolarBuilt"},Model="DustStorageSilo",SaveKey="DustSiloBuilt",Position=Vector3.new(27,0,-35),Animation="SiloAssemble",Message="DUST STORAGE SILO ONLINE"},
		{Id="ResearchLab",Name="LUNAR RESEARCH LABORATORY",Lane="Expansion",Price=3000,Prerequisites={"SolarBuilt","DustSiloBuilt"},Model="ResearchLaboratory",SaveKey="ResearchLabBuilt",Position=Vector3.new(-34,0,30),Animation="LabAssemble",Message="RESEARCH LABORATORY ONLINE"},
		{Id="ProcessingFacility",Name="DUST PROCESSING FACILITY",Lane="Expansion",Price=6000,Prerequisites={"ResearchLabBuilt"},Model="DustProcessingFacility",SaveKey="ProcessingFacilityBuilt",Position=Vector3.new(34,0,30),Animation="ProcessingAssemble",Message="DUST PROCESSING ONLINE"},
		{Id="Garage",Name="ROBOT GARAGE",Price=3000,Prerequisites={"DustCollectorBuilt"},Model="Garage",SaveKey="GarageBuilt",Position=Vector3.zero,Animation="Garage",Message="ROBOT GARAGE ONLINE"},
	},
	-- Deliberately not live pads: add models/functions before enabling paid content.
	FutureBuildings={
		{Id="Storage",Price=250,Prerequisites={"DustCollectorBuilt"}},
		{Id="Solar",Price=500,Prerequisites={"DustCollectorBuilt"}},
		{Id="Workshop",Price=1000,Prerequisites={"DustCollectorBuilt"}},
		{Id="Factory",Price=5000,Prerequisites={"DustCollectorBuilt"}},
	},
}

Config.ProcessingContracts={
	{Id="Process250",Name="REGOLITH BATCH I",Required=250,Reward=100},
	{Id="Process600",Name="REGOLITH BATCH II",Required=600,Reward=250},
	{Id="Process1200",Name="REGOLITH BATCH III",Required=1200,Reward=500},
}
Config.ProcessingCooldownSeconds=600
Config.SiloCapacityBonus=1.30
Config.SiloCapacityRounding="Ceil"

function Config.handheldCapacity(baseCapacity,siloBuilt)
	return if siloBuilt then math.ceil(baseCapacity*Config.SiloCapacityBonus) else baseCapacity
end
Config.ExpansionTerminals={Research="DISCOVERY ARCHIVE",Processing="DUST PROCESSING CONTRACTS"}

for _,group in {Config.Buildings,Config.FutureBuildings} do
	for _,item in group do item.MinLevel=Unlocks.required("Buildings",item.Id) end
end
local benefits={
	Floor="Lay the foundation for your habitat", Walls="Enclose the habitat", Roof="Finish the shelter",
	Collector="Sell Dust at your base", Solar="Power the expansion buildings",
	DustSilo=string.format("+%d%% handheld storage",math.round((Config.SiloCapacityBonus-1)*100)),
	ResearchLab="View your discovery archive", ProcessingFacility="Take bonus Dust sale contracts",
	Garage="Buy and dock a cleaning robot",
}
for _,item in Config.Buildings do item.Benefit=benefits[item.Id] end

function Config.overview(player)
	local rows,goal={},nil
	local ready=player:GetAttribute("CoinsReady")
	local coins=player:GetAttribute("Coins") or 0
	local level=player:GetAttribute("PlayerLevel") or 1
	local names={}
	for _,item in Config.Buildings do names[item.SaveKey]=item.Name end
	for _,item in Config.Buildings do
		local owned=player:GetAttribute(item.SaveKey)==true
		local cost=if item.Price==0 then "Free" else item.Price.." Coins"
		local status="Built"
		if not owned then
			local missing={}
			for _,key in item.Prerequisites do
				if not player:GetAttribute(key) then table.insert(missing,names[key]) end
			end
			if #missing==0 and (not goal or item.MinLevel<goal.MinLevel) then goal=item end
			status=cost.." · Level "..item.MinLevel
			if #missing>0 then status..="\nBuild first · "..table.concat(missing,", ")
			elseif not ready then status..=" · Loading"
			elseif level>=item.MinLevel then
				status..=if coins<item.Price then " · Short by "..(item.Price-coins)..(if item.Price-coins==1 then " Coin" else " Coins") else " · Ready"
			end
		end
		table.insert(rows,item.Name.."\n"..status.."\n"..item.Benefit)
	end
	local nextStep=if not ready then "Loading your base…" elseif goal then "Next · "..goal.Name else "All buildings complete"
	return nextStep.."\n\n"..table.concat(rows,"\n\n")
end
return Config
