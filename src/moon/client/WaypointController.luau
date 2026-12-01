local Replicated=game:GetService("ReplicatedStorage")
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Height=require(Replicated.DustfallMoon.PlanetHeight)
local Coordinates=require(Replicated.DustfallDust.SurfaceCoordinates)
local Waypoint={}
Waypoint.__index=Waypoint
function Waypoint.new() return setmetatable({},Waypoint) end
function Waypoint:set(name,position)
	if typeof(position)~="Vector3" or position.Magnitude~=position.Magnitude or position.Magnitude==math.huge then return false end
	self.active={Name=name,Position=position}
	return true
end
function Waypoint:direction(name,direction)
	return self:set(name,Planet.Center+direction.Unit*Height.sample(direction.Unit))
end
function Waypoint:clear() self.active=nil end
function Waypoint:guidance(position,forward)
	if not self.active then return nil end
	local bearing=Coordinates.bearing(position,self.active.Position,forward)
	if bearing.ambiguous then return self.active.Name.." · OPPOSITE SIDE · "..math.floor(bearing.distance).." STUDS" end
	local angle=math.atan2(bearing.x,-bearing.y)
	local index=math.floor((angle+math.pi/8)/(math.pi/4))%8+1
	local arrow=({"↑","↗","→","↘","↓","↙","←","↖"})[index]
	return arrow.." "..self.active.Name.." · "..math.floor(bearing.distance).." STUDS"
end
return Waypoint
