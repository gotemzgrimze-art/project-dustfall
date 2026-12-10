-- Compact per-player restoration masks; no client-supplied counters are accepted.
local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Moon=game:GetService("ReplicatedStorage").DustfallMoon
local Config=require(Shared.DustConfig)
local Map=require(Shared.MapConfig)
local Index=require(Shared.CleaningSurfaceIndex)
local Grid=require(Shared.DustGrid)
local Regions=require(Moon.PlanetRegionGenerator)
local State={}
local digits="0123456789abcdef"
local chars=Config.ChunkCells^2/4
local empty=string.rep("0",chars)
local maxChunks=6*(Config.CellsPerFace/Config.ChunkCells)^2
local pop={}
for value=0,15 do local count=0;for bit=0,3 do if bit32.band(value,2^bit)~=0 then count+=1 end end;pop[value]=count end
local function units(value,max)
	return type(value)=="number" and value>=0 and value<=max and (value*16)%1==0
end
local function integer(value,max)
	return type(value)=="number" and value==value and value>=0 and value%1==0 and value<=(max or Map.MaxScore)
end
function State.region(face,x,y) return Regions.sample(Grid.direction(face,x+.5,y+.5)) end
function State.decode(id,bit)
	local width=Config.CellsPerFace/Config.ChunkCells
	local chunk=id-1
	return math.floor(chunk/(width*width))+1,(chunk%width)*Config.ChunkCells+bit%Config.ChunkCells,
		math.floor(chunk%(width*width)/width)*Config.ChunkCells+math.floor(bit/Config.ChunkCells)
end
function State.blank() return {masks={},regions={0,0,0,0,0},units=0,exempt=0,paid={}} end
function State.read(source,manual,automated,trusted)
	if source==nil then
		assert(integer(manual or 0) and integer(automated or 0),"Invalid historical cleaning")
		return {version=1,manual=manual or 0,automated=automated or 0,historical=(manual or 0)+(automated or 0),surfaces={[Index.Key]=State.blank()}}
	end
	assert(type(source)=="table" and (source.version==1 or source.version==2) and integer(source.manual) and integer(source.automated)
		and integer(source.historical) and source.manual+source.automated<=Map.MaxScore and type(source.surfaces)=="table","Invalid saved Clean Score; refusing reset")
	local state=table.clone(source)
	state.surfaces=table.clone(source.surfaces)
	local original=source.surfaces[Index.Key] or State.blank()
	assert(type(original)=="table" and type(original.masks)=="table" and type(original.regions)=="table"
		and type(original.paid)=="table" and units(original.units,Index.Total),"Invalid restoration state")
	local surface=table.clone(original)
	surface.exempt=original.exempt or 0
	surface.masks,surface.regions,surface.paid=table.clone(original.masks),table.clone(original.regions),table.clone(original.paid)
	assert(original.partial==nil or type(original.partial)=="table" and (source.version==2 or next(original.partial)==nil),"Invalid coverage format")
	surface.partial=if original.partial then table.clone(original.partial) else {}
	state.surfaces[Index.Key]=surface
	if not trusted then
		local counted,total=0,0
		for id,mask in surface.masks do
			assert(type(id)=="string" and integer(tonumber(id),maxChunks) and tonumber(id)>0 and id==tostring(tonumber(id))
				and type(mask)=="string" and #mask==chars and not mask:find("[^0-9a-f]"),"Invalid restoration bitmap")
			for at=1,#mask do counted+=pop[tonumber(mask:sub(at,at),16)] end
		end
		local partialCount=0
		for id,packed in surface.partial do
			assert(type(id)=="string" and integer(tonumber(id),maxChunks) and tonumber(id)>0 and id==tostring(tonumber(id)),
				"Invalid coverage chunk")
			local full=surface.masks[id]
			Grid.eachPartial(packed,true,function(bit,mask)
				if full then
					local at=math.floor(bit/4)+1
					assert(bit32.band(tonumber(full:sub(at,at),16),2^(bit%4))==0,"Coverage overlaps a completed cell")
				end
				counted+=Grid.pop(mask)/16
				partialCount+=1
			end)
		end
		assert(partialCount<=Grid.MaxPartial,"Dust coverage exceeds safe save budget")
		for region=1,5 do assert(units(surface.regions[region],Index.Totals[region]),"Invalid region count");total+=surface.regions[region] end
		assert(units(surface.exempt,surface.units),"Invalid construction exemption")
		assert(total==surface.units and counted==total and total<=state.manual+state.automated+surface.exempt,"Restoration totals disagree")
		for key,value in surface.paid do assert(type(key)=="string" and value==true,"Invalid milestone flag") end
	end
	return state
end
function State.surface(state) return state.surfaces[Index.Key] end
local function apply(surface,cache,face,x,y,delta)
	local id,bit=Grid.address(face,x,y)
	local key=tostring(id)
	local mask=surface.masks[key] or empty
	local at=math.floor(bit/4)+1
	local value=tonumber(mask:sub(at,at),16)
	local flag=2^(bit%4)
	if bit32.band(value,flag)~=0 then return 0 end
	local sub=cache[key]
	if not sub then
		sub=if surface.partial[key] then Grid.unpackPartial(surface.partial[key]) else {}
		cache[key]=sub
	end
	local before=sub[bit] or 0
	local after=bit32.bor(before,delta)
	if before==after then return 0 end
	if after==Grid.All then
		sub[bit]=nil
		value=bit32.bor(value,flag)
		surface.masks[key]=mask:sub(1,at-1)..digits:sub(value+1,value+1)..mask:sub(at+1)
	else
		sub[bit]=after
	end
	local added=(Grid.pop(after)-Grid.pop(before))/16
	local region=State.region(face,x,y)
	surface.regions[region]+=added
	surface.units+=added
	return added
end

local function pack(state,surface,cache)
	for key,chunk in cache do
		local packed=Grid.packPartial(chunk)
		surface.partial[key]=if packed~="" then packed else nil
	end
	if next(surface.partial) then state.version=2 end
end

function State.mark(source,cells,kind)
	assert(kind=="Manual" or kind=="Robot" or kind=="Construction","Not permanent attributed cleaning")
	local state=State.read(source,nil,nil,true)
	local surface=State.surface(state)
	local cache={}
	local added=0
	Grid.eachChange(cells,function(face,x,y,mask)
		assert(integer(face,6) and face>=1 and integer(x,Config.CellsPerFace-1) and integer(y,Config.CellsPerFace-1),"Invalid confirmed cell")
		added+=apply(surface,cache,face,x,y,mask)
	end)
	pack(state,surface,cache)
	if kind=="Manual" then state.manual+=added elseif kind=="Robot" then state.automated+=added else surface.exempt+=added end
	assert(state.manual%1==0 and state.automated%1==0 and state.manual+state.automated<=Map.MaxScore,"Invalid Clean Score")
	return state,added
end
function State.eachMask(surface: {masks: {[string]: string}},callback)
	for key,mask in surface.masks do
		for at=1,#mask do
			local value=tonumber(mask:sub(at,at),16)
			if value~=0 then for bit=0,3 do if bit32.band(value,2^bit)~=0 then callback(State.decode(tonumber(key),(at-1)*4+bit)) end end end
		end
	end
end
function State.eachCoverage(surface,callback)
	State.eachMask(surface,callback)
	for id,packed in surface.partial or {} do
		local chunkId=tonumber(id)
		Grid.eachPartial(packed,false,function(bit,mask)
			local face,x,y=State.decode(chunkId,bit)
			callback(face,x,y,mask)
		end)
	end
end
function State.merge(saved,snapshot)
	local state=State.read(saved)
	if not snapshot then return state end
	local incoming=State.read(snapshot,nil,nil,true)
	state.manual=math.max(state.manual,incoming.manual)
	state.automated=math.max(state.automated,incoming.automated)
	state.historical=math.max(state.historical,incoming.historical)
	local surface=State.surface(state)
	local cache={}
	surface.exempt=math.max(surface.exempt,State.surface(incoming).exempt)
	for key,mask in State.surface(incoming).masks do
		local previous=surface.masks[key] or empty
		if previous==mask then continue end
		for at=1,#mask do
			local delta=bit32.band(tonumber(mask:sub(at,at),16),bit32.bnot(tonumber(previous:sub(at,at),16)))
			if delta~=0 then for bit=0,3 do
				if bit32.band(delta,2^bit)~=0 then
					local face,x,y=State.decode(tonumber(key),(at-1)*4+bit)
					apply(surface,cache,face,x,y,Grid.All)
				end
			end end
		end
	end
	for id,packed in State.surface(incoming).partial do
		if surface.partial[id]==packed then continue end
		for bit,mask in Grid.unpackPartial(packed) do
			local face,x,y=State.decode(tonumber(id),bit)
			apply(surface,cache,face,x,y,mask)
		end
	end
	pack(state,surface,cache)
	return state
end
local function qualifies(surface,region,percent)
	return surface.regions[region]*100>=Index.Totals[region]*percent and not surface.paid[region.."_"..percent]
end

function State.hasPendingMilestones(source)
	local surface=State.surface(source)
	for region=1,5 do
		for _,milestone in Map.Milestones do
			if qualifies(surface,region,milestone.Percent) then return true end
		end
	end
	return false
end

function State.milestones(source)
	local state=State.read(source,nil,nil,true)
	local surface=State.surface(state)
	local awards={}
	for region=1,5 do for _,milestone in Map.Milestones do
		if qualifies(surface,region,milestone.Percent) then
			surface.paid[region.."_"..milestone.Percent]=true
			table.insert(awards,{Region=region,Percent=milestone.Percent,Coins=milestone.Coins})
		end
	end end
	return state,awards
end
return State
