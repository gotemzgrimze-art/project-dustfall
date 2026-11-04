local Config=require(script.Parent.DustConfig)
local Planner={}

-- Returns a complete partition, never a partially built face. The cell state
-- drives subdivision even at a distance, so narrow cleaned paths stay holes.
function Planner.face(face,state,focus,sample,settings)
	local quads={}
	local failed=false
	local function visit(x,y,size,level)
		if failed then return end
		local removed=state:count(face,x,y,size)
		if removed==size*size then return end
		local a=sample(face,x,y)
		local b=sample(face,x+size,y)
		local c=sample(face,x+size,y+size)
		local d=sample(face,x,y+size)
		local mid=sample(face,x+size/2,y+size/2)
		local near=focus and (mid.position-focus).Magnitude<settings.near+(a.position-c.position).Magnitude/2
		local error=(mid.position-(a.position+b.position+c.position+d.position)/4).Magnitude
		local split=removed>0 or level<Config.FarLevel or (near and level<Config.MaxLevel)
			or (level<settings.farLevel and error>Config.SurfaceError)
		if size>1 and split then
			local half=size/2
			visit(x,y,half,level+1); visit(x+half,y,half,level+1)
			visit(x+half,y+half,half,level+1); visit(x,y+half,half,level+1)
		else
			table.insert(quads,{a,b,c,d,face=face,x=x,y=y,size=size})
			if #quads>settings.budget then failed=true end
		end
	end
	visit(0,0,Config.CellsPerFace,0)
	return if failed then nil else quads
end

return Planner
