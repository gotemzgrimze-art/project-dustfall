local Shared = game:GetService("ReplicatedStorage").DustfallDust
local Moon = game:GetService("ReplicatedStorage").DustfallMoon
local Planet = require(Moon.PlanetConfig)
local Config = require(Shared.DustConfig)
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
-- Attributed removal must wait for the restored surface and its accounting observer.
local authorize=function() return false end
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

-- Legacy whole-cell API. Attributed production cleaning uses sweepPath.
function Service.cleanAt(position,radius,limit,eligible,actor)
	if actor and (actor.kind~="Manual" and actor.kind~="Robot" or not authorize(actor.player)) then return {} end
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
		local face,x,y=cell[1],cell[2],cell[3]
		local before=Service.state:mask(face,x,y)
		-- Attributed legacy callers may pay only for a whole untouched cell.
		if actor and before~=0 then continue end
		if Service.state:remove(face,x,y) then
			if before~=0 then cell[6]={{face,x,y,bit32.bxor(before,Grid.All)}} end
			table.insert(removed,cell)
		end
	end
	if #removed>0 then
		if actor then pending[removed]={player=actor.player,kind=actor.kind} end
		publish(removed,false)
	end
	return removed
end

-- Rasterize a short swept capsule on the cube sphere. The mask samples are
-- accounting fractions, never client input. Sixteen new samples buy one Dust.
function Service.sweep(position,previous,radius,limit,eligible,actor)
	local path=if previous and (previous-position).Magnitude<=math.min(8,radius*2)
		then {previous,position} else {position}
	return Service.sweepPath(path,radius,limit,eligible,actor)
end

-- When partial slots run low, a fully covered footprint still fits the
-- existing full-cell bitmap. Keep brush order and validate every individual
-- sample, including its original swept position, before committing a unit.
local function finishWholeCells(candidates,eligible,removed,limit,group,approved)
	local buckets,ordered={},{}
	for _,sample in candidates do
		local id,bit=Grid.address(sample[1],sample[2],sample[3])
		local key=id*256+bit
		local bucket=buckets[key]
		if not bucket then
			bucket={}
			buckets[key]=bucket
			table.insert(ordered,bucket)
		end
		table.insert(bucket,sample)
	end
	-- An isolated partial may have fewer than 16 samples left. Promote it
	-- and spend a freed slot on one nearby cell in the SAME paid unit.
	-- Never add fragmentation at capacity or commit an incomplete group.
	if approved>0 then
		local freed=0
		for _,delta in group do
			local before=Service.state:mask(delta[1],delta[2],delta[3])
			if before==0 then freed-=1
			elseif bit32.bor(before,delta[4])==Grid.All then freed+=1 end
		end
		if freed>0 then
			for _,bucket in ordered do
				if #bucket<16-approved then continue end
				local first=bucket[1]
				local face,x,y=first[1],first[2],first[3]
				if Service.state:mask(face,x,y)~=0 then continue end
				local mask,point=0,nil
				for _,sample in bucket do
					point=Surface.ground(sample[6])
					if eligible and not eligible(point,sample[7],sample[8]) then continue end
					mask=bit32.bor(mask,sample[4])
					if Grid.pop(mask)==16-approved then break end
				end
				if Grid.pop(mask)~=16-approved then continue end
				table.insert(group,{face,x,y,mask})
				for _,delta in group do Service.state:cover(delta[1],delta[2],delta[3],delta[4]) end
				Service.state.version+=1
				table.insert(removed,{face,x,y,0,point,group})
				break
			end
		end
	end
	for _,bucket in ordered do
		if #removed>=limit then break end
		if #bucket~=16 then continue end
		local first=bucket[1]
		local face,x,y=first[1],first[2],first[3]
		if Service.state:mask(face,x,y)~=0 then continue end
		local approvedMask,point=0,nil
		for _,sample in bucket do
			point=Surface.ground(sample[6])
			if eligible and not eligible(point,sample[7],sample[8]) then break end
			approvedMask=bit32.bor(approvedMask,sample[4])
		end
		if approvedMask==Grid.All and Service.state:remove(face,x,y) then
			table.insert(removed,{face,x,y,0,point,{{face,x,y,approvedMask}}})
		end
	end
end

function Service.sweepPath(path,radius,limit,eligible,actor)
	if #path==0 or #path>6 or limit<1 or (actor.kind~="Manual" and actor.kind~="Robot")
		or not authorize(actor.player) then return {} end
	local directions,segments={},{}
	local length=0
	for index,position in path do
		local direction=(position-Planet.Center).Unit
		directions[index]=direction
		if index>1 then
			local step=(position-path[index-1]).Magnitude
			length+=step
			if step>math.min(8,radius*2) or length>8 then return {} end
			local start=directions[index-1]
			local span=direction-start
			table.insert(segments,{start,span,span:Dot(span),length-step,step})
		end
	end
	if #segments==0 then segments[1]={directions[1],Vector3.zero,0,0,0} end
	local distribute=actor.kind=="Manual" and length>=0.65
	local scale=Planet.Radius
	local nearby={}
	local max=Config.CellsPerFace
	for face,axes in Grid.Faces do
		local xmin,xmax,ymin,ymax=math.huge,-math.huge,math.huge,-math.huge
		for _,direction in directions do
			local dot=direction:Dot(axes[1])
			if dot<0.55 then continue end
			local x=(direction:Dot(axes[2])/dot+1)*max/2
			local y=(direction:Dot(axes[3])/dot+1)*max/2
			xmin,xmax=math.min(xmin,x),math.max(xmax,x)
			ymin,ymax=math.min(ymin,y),math.max(ymax,y)
		end
		if xmin==math.huge then continue end
		local pad=radius*1.17+0.5
		for y=math.max(0,math.floor(ymin-pad)),math.min(max-1,math.floor(ymax+pad)) do
			for x=math.max(0,math.floor(xmin-pad)),math.min(max-1,math.floor(xmax+pad)) do
				local mask=Service.state:mask(face,x,y)
				if mask==Grid.All then continue end
				for bit=0,15 do
					local flag=2^bit
					if bit32.band(mask,flag)~=0 then continue end
					local direction=Grid.direction(face,x+(bit%4+0.5)/4,y+(math.floor(bit/4)+0.5)/4)
					local best,t,segmentIndex=math.huge,1,1
					for index,segment in segments do
						local offset=direction-segment[1]
						local projected=if segment[3]>0 then math.clamp(offset:Dot(segment[2])/segment[3],0,1) else 1
						local residual=offset-segment[2]*projected
						local distance=residual:Dot(residual)*scale^2
						if distance<best then best,t,segmentIndex=distance,projected,index end
					end
					local edge=radius*(0.978+0.022*math.noise(direction.X*281,direction.Y*281,direction.Z*281))
					if best<edge^2 then
						local sample={face,x,y,flag,best+(1-t)*0.045,direction,t,segmentIndex}
						if distribute then
							local segment=segments[segmentIndex]
							sample[9]=math.floor(math.sqrt(best)/0.48)
							sample[10]=math.floor((segment[4]+segment[5]*t)/0.55)
						end
						table.insert(nearby,sample)
					end
				end
			end
		end
	end
	if #nearby==0 then
		local face,x,y=Grid.cell(directions[#directions])
		-- Only report a cleared target if the brush found no remaining samples
		-- and its center is on a cell that has actually been cleared.
		return {},if Service.state:mask(face,x,y)==Grid.All then "AlreadyClean" else nil
	end
	local function nearer(a,b)
		if a[5]~=b[5] then return a[5]<b[5] end
		if a[1]~=b[1] then return a[1]<b[1] end
		if a[2]~=b[2] then return a[2]<b[2] end
		if a[3]~=b[3] then return a[3]<b[3] end
		return a[4]<b[4]
	end
	table.sort(nearby,nearer)
	if distribute then
		-- Spend the center band along the path before widening it. Inside
		-- each band, give each arc bucket a turn before spending on its
		-- second sample. Sparse coverage still comes from authorized bits.
		local counts={}
		for _,sample in nearby do
			local key=sample[9]*32+sample[10]
			local ordinal=(counts[key] or 0)+1
			counts[key]=ordinal
			sample[11]=ordinal
		end
		table.sort(nearby,function(a,b)
			if a[9]~=b[9] then return a[9]<b[9] end
			if a[11]~=b[11] then return a[11]<b[11] end
			return nearer(a,b)
		end)
	end
	local removed,group,byKey={},{},{}
	local approved=0
	local deferred
	for _,sample in nearby do
		local face,x,y,flag=sample[1],sample[2],sample[3],sample[4]
		if Service.state.partialTotal>=Grid.MaxPartial-16 and Service.state:mask(face,x,y)==0 then
			deferred=deferred or {}
			table.insert(deferred,sample)
			continue
		end
		local point=Surface.ground(sample[6])
		if eligible and not eligible(point,sample[7],sample[8]) then continue end
		local id,bit=Grid.address(face,x,y)
		local key=id*256+bit
		local delta=byKey[key]
		if delta then delta[4]=bit32.bor(delta[4],flag)
		else
			delta={face,x,y,flag}
			byKey[key]=delta
			table.insert(group,delta)
		end
		approved+=1
		if approved==16 then
			for _,change in group do Service.state:cover(change[1],change[2],change[3],change[4]) end
			table.insert(removed,{face,x,y,0,point,group})
			Service.state.version+=1
			if #removed>=limit then break end
			group,byKey,approved={},{},0
		end
	end
	if deferred and #removed<limit then
		finishWholeCells(deferred,eligible,removed,limit,group,approved)
	end
	if #removed>0 then
		pending[removed]={player=actor.player,kind=actor.kind}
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
   local previous=Service.state:mask(face,xx,yy)
   if Service.state:remove(face,xx,yy) then
    if previous==0 then table.insert(removed,cell)
    else table.insert(removed,{face,xx,yy,0,point,{{face,xx,yy,bit32.bxor(previous,Grid.All)}}}) end
   end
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
 each(surface,function(face,x,y,mask)
  visited+=1
  local incoming=mask or Grid.All
  local added,previous=Service.state:cover(face,x,y,incoming)
  if added>0 then
   local delta=bit32.band(incoming,bit32.bnot(previous))
   Service.state.version+=1
   table.insert(batch,if delta==Grid.All then {face,x,y} else {face,x,y,nil,nil,{{face,x,y,delta}}})
  end
  if visited%(batchSize or 8192)==0 then
   if #batch>0 then publish(batch,true,true);batch={} end
   if progress then progress(visited) end
   task.wait()
  end
 end)
 if #batch>0 then publish(batch,true,true) end
end
return Service
