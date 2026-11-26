local Shared = game:GetService("ReplicatedStorage").DustfallDust
local Moon = game:GetService("ReplicatedStorage").DustfallMoon
local Planet = require(Moon.PlanetConfig)
local Grid = require(Shared.DustGrid)
local Surface = require(Shared.DustSurface)
local State = require(Shared.DustState)
local Service = {state=State.new()}
local listeners={}

function Service.subscribe(callback)
	listeners[callback]=true
	return function() listeners[callback]=nil end
end

local function publish(removed,silent)
	local version=Service.state.version
	for callback in listeners do
		-- A failed observer must not abort an already-committed removal before
		-- VacuumInventory receives the units. Observers must not yield.
		local ok,message=pcall(callback,version,removed,silent)
		if not ok then warn("Dustfall dust observer failed: "..tostring(message)) end
	end
end

-- Server-internal API for future vacuums. Callers supply a validated position;
-- clients never supply cell IDs, amounts or rewards.
function Service.cleanAt(position,radius,limit,eligible)
	local direction=(position-Planet.Center).Unit
	local candidates,seen = {},{}
	-- Sample a small tangent disk, including across cube-face boundaries.
	local tangent=direction:Cross(if math.abs(direction.Y)<0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	local other=direction:Cross(tangent)
	for y=-4,4 do for x=-4,4 do
		local sample=(direction+(tangent*x+other*y)*(radius/4/Planet.Radius)).Unit
		local face,xx,yy=Grid.cell(sample)
		local key=face..":"..xx..":"..yy
		if seen[key] then continue end
		seen[key]=true
		if Service.state:removed(face,xx,yy) then continue end
		local cellDirection=Grid.direction(face,xx+0.5,yy+0.5)
		local _,point=Surface.sample(cellDirection)
		local distance=(point-position).Magnitude
		if distance<=radius and (not eligible or eligible(point)) then table.insert(candidates,{face,xx,yy,distance,point}) end
	end end
	table.sort(candidates,function(a,b) return a[4]<b[4] end)
	local removed={}
	for _,cell in candidates do
		if #removed>=limit then break end
		if Service.state:remove(cell[1],cell[2],cell[3]) then table.insert(removed,cell) end
	end
	if #removed>0 then
		publish(removed,false)
	end
	return removed
end

-- Construction removes surface cells without touching inventory or issuing rewards.
function Service.clearFootprint(frame,width,depth)
	assert(width>0 and width<=50 and depth>0 and depth<=60,"Unbounded construction footprint")
	local removed,seen={},{}
	for x=-width/2,width/2,1 do for z=-depth/2,depth/2,1 do
		local direction=(frame:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit
		local face,xx,yy=Grid.cell(direction)
		local key=face..":"..xx..":"..yy
		if seen[key] then continue end
		seen[key]=true
		local _,point=Surface.sample(Grid.direction(face,xx+.5,yy+.5))
		local localPoint=frame:PointToObjectSpace(point)
		if math.abs(localPoint.X)<=width/2+1.5 and math.abs(localPoint.Z)<=depth/2+1.5 and Service.state:remove(face,xx,yy) then
			table.insert(removed,{face,xx,yy,0,point})
		end
	end end
	if #removed>0 then publish(removed,true) end
	return #removed
end
return Service
