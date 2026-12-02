-- Cosmetic IDs never appear in equipment, cleaning, movement or economy stats.
local Catalog={Groups={"VacuumSkin","VacuumEffect","RobotSkin","BaseTheme","BaseDecor","Astronaut"},Items={},ById={}}
local function add(id,name,group,bundle,unlock,description)
	local item={Id=id,Name=name,Group=group,Bundle=bundle,Unlock=unlock,Description=description}
	assert(not Catalog.ById[id]);table.insert(Catalog.Items,item);Catalog.ById[id]=item
end
add("StarterMoon","Starter Moon","VacuumSkin",nil,"Starter","Classic white and navy Dustfall finish.")
add("SilverCleaner","Silver Cleaner","VacuumSkin",nil,"Clean1000","Brushed silver and cyan restoration finish.")
add("PrismaticCyclone","Prismatic Cyclone","VacuumSkin","VacuumStyle",nil,"White and black armor with restrained rainbow indicators.")
add("BlackTitanium","Black Titanium","VacuumSkin","VacuumStyle",nil,"Dark brushed titanium and cool cyan details.")
add("GoldenLunar","Golden Lunar","VacuumSkin","VacuumStyle",nil,"Ceramic white, gold trim and warm lights.")
add("FrozenCrystal","Frozen Crystal","VacuumSkin","VacuumStyle",nil,"Silver housing and frosted blue crystal facets.")
add("Meteorite","Meteorite","VacuumSkin","VacuumStyle",nil,"Dark impact armor with safety orange seams.")
add("CyanFlow","Cyan Particle Flow","VacuumEffect",nil,"Starter","Quiet cyan suction stream.")
add("RainbowCyclone","Rainbow Cyclone","VacuumEffect","VacuumStyle",nil,"Soft cycling spectral suction.")
add("GoldenStardust","Golden Stardust","VacuumEffect","VacuumStyle",nil,"Fine warm gold suction glints.")
add("MeteorSparks","Meteor Sparks","VacuumEffect","VacuumStyle",nil,"Sparse orange and metallic sparks.")
add("MeteorTrail","Meteor Trail","VacuumEffect",nil,"GoldenImpact","Earned from the Golden Impact discovery.")
add("CyberSweeper","Cyber Sweeper","RobotSkin","RoverAstronaut",nil,"Navy rover armor and cyan status lights.")
add("GoldenExplorer","Golden Explorer","RobotSkin","RoverAstronaut",nil,"White rover panels with gold accents.")
add("ArcticRover","Arctic Rover","RobotSkin","RoverAstronaut",nil,"Silver rover housing with pale blue details.")
add("LegendaryExplorer","Legendary Explorer","RobotSkin",nil,"LegendaryEvent","Earned from a legendary lunar event.")
add("LuxuryObservatory","Luxury Observatory","BaseTheme","Architecture",nil,"White station panels with gold observatory trim.")
add("IndustrialBlackout","Industrial Blackout","BaseTheme","Architecture",nil,"Dark industrial station cladding and orange accents.")
add("AdvancedResearchBlue","Advanced Research Blue","BaseTheme","Architecture",nil,"Navy research panels and cyan lighting.")
add("LunarCommander","Lunar Commander","Astronaut","RoverAstronaut",nil,"Commander helmet, shoulder armor and pack accents.")
add("DeepSpaceExplorer","Deep Space Explorer","Astronaut","RoverAstronaut",nil,"Exploration suit with navy equipment trim.")
add("PrismaticAstronaut","Prismatic Astronaut","Astronaut","RoverAstronaut",nil,"White suit armor with subtle spectral lights.")
add("ResearcherAccents","Researcher Accents","Astronaut",nil,"Level20","Earned at Level 20.")
add("SupporterAccent","Supporter Accent","VacuumSkin","Supporter",nil,"Exclusive orange and cyan supporter trim.")
add("SupporterFlag","Supporter Flag","BaseDecor","Supporter",nil,"A decorative Dustfall supporter standard.")
Catalog.Bundles={
	VacuumStyle={Name="Vacuum Style Collection",SuggestedRobux=199},
	Architecture={Name="Lunar Architecture Collection",SuggestedRobux=299},
	RoverAstronaut={Name="Rover & Astronaut Collection",SuggestedRobux=199},
	Supporter={Name="Dustfall Supporter Bundle",SuggestedRobux=199},
}
return Catalog
