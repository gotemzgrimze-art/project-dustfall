local Shared=game:GetService("ReplicatedStorage")
local Planet=require(Shared.DustfallMoon.PlanetConfig)
local Surface=require(Shared.DustfallMoon.PlanetSurfaceUtilities)
local Config=require(Shared.DustfallBase.BaseConfig)
local Placement={}
function Placement.frame(slot)
	local offset=Config.PlotOffsets[slot]
	local spawnFrame=Surface.frame(Planet.Center,Planet.SpawnDirection)
	local direction=(Planet.SpawnDirection*Planet.Radius+spawnFrame.RightVector*offset[1]+spawnFrame.LookVector*offset[2]).Unit
	local hit=Surface.raycast(direction)
	assert(hit,"Base placement requires generated lunar terrain")
	local frame=Surface.frame(hit.Position,direction,spawnFrame.LookVector)
	-- A tangent plane above the highest sampled point keeps plates out of terrain.
	local highest=0
	for _,x in {-15,-7.5,0,7.5,15} do for _,z in {-13,-6.5,0,6.5,13} do
		local sample=Surface.raycast((frame:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit)
		if sample then highest=math.max(highest,frame:PointToObjectSpace(sample.Position).Y) end
	end end
	return frame*CFrame.new(0,highest+Config.FoundationClearance,0)
end
function Placement.ground(frame,offset)
	local position=frame:PointToWorldSpace(offset)
	local up=(position-Planet.Center).Unit
	local hit=Surface.raycast(up)
	assert(hit,"Missing ground under a base pad")
	return Surface.frame(hit.Position,up,frame.LookVector)
end
return Placement
