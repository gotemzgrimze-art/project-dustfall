local Shared = game:GetService("ReplicatedStorage").DustfallDust
local Moon = game:GetService("ReplicatedStorage").DustfallMoon
local Planet = require(Moon.PlanetConfig)
local Grid = require(Shared.DustGrid)
local Surface = require(Shared.DustSurface)
local State = require(Shared.DustState)
local Service = {state=State.new()}
local listeners={}
local confirmations={}
local constructions={}
local queuedConstruction=setmetatable({},{__mode="k"})
function Service.subscribeConstruction(callback)
 constructions[callback]=true
 for player,lists in queuedConstruction do for _,cells in lists do callback(player,cells) end;queuedConstruction[player]=nil end
end
local pending=setmetatable({},{__mode="k"})
local authorize
function Service.setAuthority(callback) authorize=callback end
function Service.subscribeConfirmed(callback) confirmations[callback]=true;return function() confirmations[callback]=nil end end
function Service.confirm(player,cells,kind)
 local proof=pending[cells]
 if not proof or proof.player~=player or proof.kind~=kind then return false end
 pending[cells]=nil
 for callback in confirmations do
  local ok,message=pcall(callback,player,cells,kind)
  if not ok then warn("Dustfall confirmed cleaning observer: "..tostring(message)) end
 end
 return true
end

function Service.subscribe(callback)
	listeners[callback]=true
	return function() listeners[callback]=nil end
end

local function publish(removed,silent,restoring)
	local version=Service.state.version
	for callback in listeners do
		-- A failed observer must not abort an already-committed removal before
		-- VacuumInventory receives the units. Observers must not yield.
		local ok,message=pcall(callback,version,removed,silent,restoring)
		if not ok then warn("Dustfall dust observer failed: "..tostring(message)) end
	end
end

-- Server-internal API for future vacuums. Callers supply a validated position;
-- clients never supply cell IDs, amounts or rewards.
function Service.cleanAt(position,radius,limit,eligible,actor)
	if actor and (actor.kind~="Manual" and actor.kind~="Robot" or authorize and not authorize(actor.player)) then return {} end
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
		if actor then pending[removed]={player=actor.player,kind=actor.kind} end
		publish(removed,false)
	end
	return removed
end

-- Construction removes surface cells without touching inventory or issuing rewards.
function Service.clearFootprint(frame,width,depth,owner)
	assert(width>0 and width<=50 and depth>0 and depth<=60,"Unbounded construction footprint")
	local removed,seen,footprint={},{},{}
	for x=-width/2,width/2,1 do for z=-depth/2,depth/2,1 do
		local direction=(frame:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit
		local face,xx,yy=Grid.cell(direction)
		local key=face..":"..xx..":"..yy
		if seen[key] then continue end
		seen[key]=true
		local _,point=Surface.sample(Grid.direction(face,xx+.5,yy+.5))
		local localPoint=frame:PointToObjectSpace(point)
		if math.abs(localPoint.X)<=width/2+1.5 and math.abs(localPoint.Z)<=depth/2+1.5 then
   local cell={face,xx,yy,0,point}
   table.insert(footprint,cell)
   if Service.state:remove(face,xx,yy) then table.insert(removed,cell) end
  end
	end end
	if #removed>0 then publish(removed,true) end
 if owner then
  if next(constructions) then for callback in constructions do callback(owner,footprint) end
  else queuedConstruction[owner]=queuedConstruction[owner] or {};table.insert(queuedConstruction[owner],footprint) end
 end
 return #removed
end
-- Bulk profile restoration uses compact snapshots rather than millions of visual deltas.
function Service.restore(surface,each,progress,batchSize)
 local batch={}
 local visited=0
 each(surface,function(face,x,y)
  visited+=1
  if Service.state:remove(face,x,y) then table.insert(batch,{face,x,y}) end
  if visited%(batchSize or 8192)==0 then
   if #batch>0 then publish(batch,true,true);batch={} end
   if progress then progress(visited) end
   task.wait()
  end
 end)
 if #batch>0 then publish(batch,true,true) end
end
return Service
