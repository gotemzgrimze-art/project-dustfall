-- All prices, dependencies, placement and animation timings are server definitions.
local Unlocks=require(game:GetService("ReplicatedStorage").DustfallVacuum.ProgressionUnlocks)
local Config={
	MaxPlots=4,
	PlotOffsets={{-40,-35},{40,-35},{-40,35},{40,35}},
	FloorSize=Vector3.new(30,1,26),
	FoundationClearance=1.4,
	PadOffset=Vector3.new(-10,0,-20),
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

for _,group in {Config.Buildings,Config.FutureBuildings} do
	for _,item in group do item.MinLevel=Unlocks.required("Buildings",item.Id) end
end
return Config
