-- One requirements table shared by authoritative purchases and UI projections.
local Unlocks={
	Regions={1,5,12,22,35},
	RegionNames={"Starter Grounds","Dust Plains","Crater Fields","Meteor Highlands","Dark Side"},
	Vacuums={MK1=1,MK2=3,MK3=10,MK4=20,MK5=32,PRISMATIC=1},
	Missions={FirstSweep=1,DustDelivery=1,LunarShift=5,BulkShipment=5},
	Buildings={Floor=1,Walls=1,Roof=1,Collector=1,Storage=15,Solar=5,DustSilo=10,ResearchLab=15,ProcessingFacility=20,Workshop=25,Garage=30,Factory=35},
	MissionTiers={{1,"Beginner"},{5,"Lunar Worker"},{12,"Specialist"},{22,"Industrial"},{35,"Elite"}},
}
function Unlocks.required(kind,id) return Unlocks[kind][id] or 1 end
function Unlocks.eligible(level,definition) return level>=(definition.MinLevel or 1) end
function Unlocks.milestones(level)
	local results={}
	for index,required in Unlocks.Regions do
		if required==level then table.insert(results,"NEW REGION UNLOCKED · "..string.upper(Unlocks.RegionNames[index])) end
	end
	for _,id in {"MK2","MK3","MK4","MK5"} do
		if Unlocks.Vacuums[id]==level then table.insert(results,id.." PURCHASE UNLOCKED") end
	end
	for _,tier in Unlocks.MissionTiers do
		if tier[1]==level and level>1 then table.insert(results,string.upper(tier[2]).." MISSION TIER"..(if level>5 then " · FUTURE CONTENT" else " UNLOCKED")) end
	end
	for _,id in {"Solar","DustSilo","ResearchLab","ProcessingFacility","Workshop","Garage","Factory"} do
		if Unlocks.Buildings[id]==level then table.insert(results,if id=="Garage" then "ROBOT GARAGE CONSTRUCTION UNLOCKED" else string.upper(id).." CONSTRUCTION UNLOCKED") end
	end
	return results
end
return Unlocks
