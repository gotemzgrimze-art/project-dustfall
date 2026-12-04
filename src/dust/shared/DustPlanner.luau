local Config=require(script.Parent.DustConfig)
local Planner={}

-- Returns a complete partition, never a partially built face. The cell state
-- drives subdivision even at a distance, so narrow cleaned paths stay holes.
function Planner.face(face,state,focus,sample,settings)
	local quads={}
	local function visit(x,y,size,level)
		local removed=state:count(face,x,y,size)
		if removed==size*size then return end
		local a=sample(face,x,y)
		local b=sample(face,x+size,y)
		local c=sample(face,x+size,y+size)
		local d=sample(face,x,y+size)
		local mid=sample(face,x+size/2,y+size/2)
		local near=focus and (mid.position-focus).Magnitude<settings.near+(a.position-c.position).Magnitude/2
		local error=(mid.position-(a.position+b.position+c.position+d.position)/4).Magnitude
		local split=removed>0 or (near and state:hasPartial(face,x,y,size)) or level<Config.FarLevel or (near and level<Config.MaxLevel)
			or (#quads<settings.budget and level<settings.farLevel and error>Config.SurfaceError)
		if size>1 and split then
			local half=size/2
			visit(x,y,half,level+1); visit(x+half,y,half,level+1)
			visit(x+half,y+half,half,level+1); visit(x,y+half,half,level+1)
		else
			table.insert(quads,{a,b,c,d,face=face,x=x,y=y,size=size})
		end
	end
	visit(0,0,Config.CellsPerFace,0)
	-- Budget is a target for optional distant detail, never permission to keep
	-- displaying stale dust over confirmed holes. Backends batch exact geometry.
	return quads
end

return Planner
