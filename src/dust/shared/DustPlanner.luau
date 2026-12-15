local Config=require(script.Parent.DustConfig)
local Planner={}

-- Returns a complete partition, never a partially built face. The cell state
-- drives subdivision even at a distance, so narrow cleaned paths stay holes.
function Planner.face(face,state,focus,sample,settings)
	local quads={}
	local overflow=false
	local visit
	local function subdivide(x,y,size,level)
		local half=size/2
		visit(x,y,half,level+1)
		visit(x+half,y,half,level+1)
		visit(x+half,y+half,half,level+1)
		visit(x,y+half,half,level+1)
	end
	visit=function(x,y,size,level)
		if overflow then return end
		if settings.visible and not settings.visible(x,y,size) then return end
		local removed=state:count(face,x,y,size)
		if removed==size*size then return end
		-- These branches must split independently of their sampled geometry.
		if size>1 and (removed>0 or level<Config.FarLevel) then
			subdivide(x,y,size,level)
			return
		end
		local a=sample(face,x,y)
		local b=sample(face,x+size,y)
		local c=sample(face,x+size,y+size)
		local d=sample(face,x,y+size)
		local checkError=#quads<settings.budget and level<settings.farLevel
		if size>1 and (focus or checkError) then
			local mid=sample(face,x+size/2,y+size/2)
			local near=focus and (mid.position-focus).Magnitude<settings.near+(a.position-c.position).Magnitude/2
			local split=(near and (level<Config.MaxLevel or state:hasPartial(face,x,y,size)))
				or (checkError and (mid.position-(a.position+b.position+c.position+d.position)/4).Magnitude>Config.SurfaceError)
			if split then
				subdivide(x,y,size,level)
				return
			end
		end
		if settings.limit and #quads>=settings.limit then overflow=true;return end
		table.insert(quads,{a,b,c,d,face=face,x=x,y=y,size=size})
	end
	visit(0,0,Config.CellsPerFace,0)
	-- Never return a partially traversed tree. Under exceptional fragmentation
	-- the renderer can request a complete local partition instead.
	if overflow then return nil end
	-- Budget is a target for optional distant detail, never permission to keep
	-- displaying stale dust over confirmed holes. Backends batch exact geometry.
	return quads
end

return Planner
