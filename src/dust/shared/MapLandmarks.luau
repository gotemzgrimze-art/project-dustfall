-- Shared read-only enumeration. Server summaries include structures outside client streaming.
local Landmarks={}
function Landmarks.list(player)
	local result={}
	local bases=workspace:FindFirstChild("DustfallBases")
	if bases then for _,base in bases:GetChildren() do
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
	end
	local eventWorld=workspace:FindFirstChild("DustfallEventWorld")
	if eventWorld then for _,event in eventWorld:GetChildren() do
		if event:GetAttribute("OwnerUserId")==player.UserId then
			for _,site in event:GetChildren() do
				local core=site:FindFirstChild("EventCore")
				local objective=event:GetAttribute("Objective")
				local pending=(site:GetAttribute("Remaining") or 0)>0 or objective=="Recover" or objective=="Interact" and site:GetAttribute("SiteIndex")==1
				if core and core:IsA("BasePart") and pending and not site:GetAttribute("Recovered") then
					table.insert(result,{Id=site.Name..event.Name,Kind="Event",Name=(event:GetAttribute("EventName") or "Lunar Event").." · "..site.Name,
						Position=core.Position,Mine=true,Rarity=event:GetAttribute("Rarity")})
				end
			end
		end
	end end
	table.sort(result,function(a,b)
		if a.Mine~=b.Mine then return a.Mine end
		return a.Id<b.Id
	end)
	return result
end
return Landmarks
