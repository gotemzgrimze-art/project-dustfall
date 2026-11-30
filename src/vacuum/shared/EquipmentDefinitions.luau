-- The only source of equipment prices, performance, models and effect tuning.
local Unlocks=require(game:GetService("ReplicatedStorage").DustfallVacuum.ProgressionUnlocks)
local ordered={
	{Id="MK1",Name="Dustfall Handheld Lunar Vacuum MK1",Price=0,Capacity=30,Rate=5,Radius=2.5,NozzleZ=-1.66,TurbineSpeed=32,Pitch=1.1},
	{Id="MK2",Name="Lunar Cyclone MK2",Price=75,Capacity=75,Rate=8,Radius=3,NozzleZ=-1.95,TurbineSpeed=37,Pitch=1.02},
	{Id="MK3",Name="Advanced Cyclone MK3",Price=300,Capacity=150,Rate=12,Radius=3.5,NozzleZ=-2.10,TurbineSpeed=42,Pitch=.94},
	{Id="MK4",Name="Industrial Extractor MK4",Price=1000,Capacity=300,Rate=20,Radius=4,NozzleZ=-2.15,TurbineSpeed=46,Pitch=.86},
	{Id="MK5",Name="Heavy Lunar Extractor MK5",Price=4000,Capacity=650,Rate=35,Radius=5,NozzleZ=-2.25,TurbineSpeed=52,Pitch=.78},
}
local definitions={Ordered=ordered,ById={},Starter="MK1",RequestCooldown=.35,InteractionRange=12}
for index,item in ordered do
	item.MinLevel=Unlocks.required("Vacuums",item.Id)
	item.Tier=index
	item.Model="Vacuum"..item.Id
	item.Geometry=item.Id.."Geometry"
	item.NozzleOffset=CFrame.new(0,-.40,item.NozzleZ)
	-- Import the generated WAVs and assign authorized IDs here. Empty is silent.
	item.Sound={StartId="",LoopId="",StopId="",Pitch=item.Pitch,Volume=.12}
	item.Effects={ParticleRate=10+index*2,TurbineSpeed=item.TurbineSpeed}
	definitions.ById[item.Id]=item
end
-- Premium equipment deliberately stays OUT of the ordinary Coins shop.
definitions.ById.PRISMATIC={Id="PRISMATIC",Name="PRISMATIC CYCLONE X",Premium=true,Tier=6,MinLevel=1,
	Capacity=1200,Rate=65,Radius=6,NozzleZ=-2.35,NozzleOffset=CFrame.new(0,-.40,-2.35),
	Model="VacuumPRISMATIC",Geometry="PrismaticGeometry",
	Sound={StartId="",LoopId="",StopId="",Pitch=.92,Volume=.14},
	Effects={ParticleRate=24,TurbineSpeed=62,RGB=true}}
return definitions
