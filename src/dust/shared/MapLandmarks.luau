-- Shared read-only enumeration. Server summaries include structures outside client streaming.
local Landmarks={}
function Landmarks.list(player)
	local result={}
	local bases=workspace:FindFirstChild("DustfallBases")
	if not bases then return result end
	for _,base in bases:GetChildren() do
		local mine=base:GetAttribute("OwnerUserId")==player.UserId
		local owner=base:GetAttribute("OwnerName") or "Lunar"
		local function add(kind,title,name)
			local part=base:FindFirstChild(name,true)
			if part and part:IsA("BasePart") then table.insert(result,{Id=base.Name..kind,Kind=kind,Name=if mine then title else owner.." · "..title,Position=part.Position,Mine=mine}) end
		end
		if base:FindFirstChild("Floor") then add("Base","Base","FloorCollision")
		elseif mine then add("Site","Construction site","PressureSurface") end
		if mine then
			add("Collector","Dust Collector","CollectorControl")
			add("Shop","Vacuum Shop","ShopControl")
			add("Missions","Lunar Contracts","MissionControl")
			add("Garage","Robot Garage","RobotControl")
		end
	end
	table.sort(result,function(a,b)
		if a.Mine~=b.Mine then return a.Mine end
		return a.Id<b.Id
	end)
	return result
end
return Landmarks
