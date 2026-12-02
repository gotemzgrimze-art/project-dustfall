-- Event sites are server-owned temporary resources. Dust is per site, not permanent Moon cells.
local Events={Interval=600,Warning=60,Cooldown=180,PlacementAttempts=80,Weights={Common=55,Uncommon=30,Rare=12,Legendary=3}}
local ordered={
 {"DustSurge","Dust Surge",1,1,"Common",300,100,1,"Clean",100,50},
 {"SupplyPod","Supply Pod Landing",1,1,"Uncommon",420,150,1,"Interact",200,100,"SupplyPod"},
 {"GoldenMicrometeor","Golden Micrometeor",1,1,"Rare",360,200,1,"Interact",500,200,"GoldenImpact"},
 {"StaticDustDrift","Static Dust Drift",2,5,"Common",360,250,3,"Clean",250,125},
 {"ResearchProbe","Buried Research Probe",2,5,"Uncommon",480,300,3,"Interact",450,200,"ResearchProbe"},
 {"SilverVein","Silver Regolith Vein",2,5,"Rare",480,400,2,"Interact",900,350,"SilverVein"},
 {"CraterDustfall","Crater Dustfall",3,12,"Common",420,400,3,"Clean",450,225},
 {"LostRover","Lost Survey Rover",3,12,"Uncommon",600,450,3,"Interact",800,350,"LostRover"},
 {"FragmentShower","Meteor Fragment Shower",3,12,"Rare",480,500,5,"Recover",2000,750},
 {"MineralTremor","Mineral Tremor",4,22,"Common",420,500,4,"Clean",650,350},
 {"MiningSatellite","Fallen Mining Satellite",4,22,"Uncommon",600,600,4,"Interact",1200,500,"MiningSatellite"},
 {"AncientCore","Ancient Impact Core",4,22,"Rare",720,900,5,"Interact",2500,1000,"AncientCore"},
 {"ElectrostaticBloom","Electrostatic Bloom",5,35,"Common",480,700,5,"Clean",1000,500},
 {"GhostSignal","Ghost Signal",5,35,"Uncommon",720,800,3,"Recover",2000,900,"GhostSignal"},
 {"LunarAnomaly","Lunar Anomaly",5,35,"Rare",900,1200,4,"Recover",5000,2000,"AnomalyResearcher"},
 {"GreatMeteorStorm","Great Meteor Storm",3,12,"Legendary",900,1000,4,"Recover",7500,3000,"MeteorHunter"},
 {"EclipseAnomaly","Lunar Eclipse Anomaly",5,35,"Legendary",900,1250,6,"Recover",10000,4000,"EclipseDiscovery"},
}
Events.Unlocks={
 ResearchProbe={"ResearchProbeData"},SilverVein={"SilverVeinDecoration"},MiningSatellite={"SatelliteAntennaDecoration"},
 AncientCore={"AncientCoreBlueprint"},LunarAnomaly={"AnomalyResearcherTitle","AnomalyCosmetic"},
 GreatMeteorStorm={"MeteorHunterTitle"},EclipseAnomaly={"EclipseCosmetic"},
}
-- Optional imported prop templates. The runtime keeps its safe geometry when a
-- Studio import is absent; dust patches and prompts remain separate gameplay objects.
Events.Visuals={
 SupplyPod="SupplyPod",GoldenMicrometeor="GoldenMeteor",ResearchProbe="ResearchProbe",
 SilverVein="SilverVein",LostRover="LostRover",FragmentShower="MeteorFragment",
 MiningSatellite="MiningSatellite",AncientCore="AncientCore",GhostSignal="GhostTransmitter",
 LunarAnomaly="ScanStation",GreatMeteorStorm="MeteorFragment",EclipseAnomaly="ScanStation",
}
Events.Ordered={}
Events.ById={}
for _,row in ordered do
 local item={Id=row[1],Name=row[2],Region=row[3],MinLevel=row[4],Rarity=row[5],Duration=row[6],Dust=row[7],Sites=row[8],Objective=row[9],Coins=row[10],XP=row[11],Discovery=row[12]}
 assert(not Events.ById[item.Id] and item.Dust>=item.Sites and item.Sites<=6)
 table.insert(Events.Ordered,item);Events.ById[item.Id]=item
end
return Events
