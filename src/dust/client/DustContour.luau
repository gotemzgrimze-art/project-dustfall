-- Reconstruct a rounded dust shoulder inside the authorized coverage.
local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Grid=require(Shared.DustGrid)
local Contour={}

function Contour.prepare(state,q)
	q=table.clone(q)
	q.mask=state:mask(q.face,q.x,q.y)
	local function sample(x,y)
		local face,xx,yy,bit=Grid.microAddress(q.face,q.x+(x+0.5)/4,q.y+(y+0.5)/4)
		return state:mask(face,xx,yy),bit
	end
	q.neighbor=function(x,y)
		local mask,bit=sample(x,y)
		return bit32.band(mask,2^bit)~=0
	end
	q.fullNeighbor=function(x,y) return sample(x,y)==Grid.All end
	return q
end

function Contour.cutEdges(state,face,x,y)
	local edges
	for index,offset in {{0,-1},{1,0},{0,1},{-1,0}} do
		local f,xx,yy=Grid.microAddress(face,x+offset[1]+0.5,y+offset[2]+0.5)
		if state:removed(f,xx,yy) then
			edges=edges or {}
			edges[index]=true
		end
	end
	return edges
end

-- The shoulder extends less than half a sample into clear space, so even a
-- one-sample-wide trail has exposed ground. Dirty samples keep their full roof.
local radius=0.43
local resolution=2
local edgeOffsets={{0,-1},{1,0},{0,1},{-1,0}}

function Contour.draw(q,triangle)
	local points={}
	local function surfacePoint(x,y,height)
		local key=x..":"..y
		local p=points[key]
		if not p then
			local function lerp(field)
				return q[1][field]:Lerp(q[2][field],x/4):Lerp(q[4][field]:Lerp(q[3][field],x/4),y/4)
			end
			p={top=lerp("position"),ground=lerp("ground")}
			points[key]=p
		end
		return p.ground:Lerp(p.top,height),p.ground
	end
	local function clear(x,y)
		if x>=0 and x<4 and y>=0 and y<4 then
			return bit32.band(q.mask,2^(y*4+x))~=0
		end
		return q.neighbor and q.neighbor(x,y) or false
	end
	local function needsSkirt(x,y)
		-- A completely cleared coarse cell has no rendered shoulder.
		return q.fullNeighbor and q.fullNeighbor(x,y)
	end
	local function wall(a,b,groundA,groundB)
		if (a-groundA).Magnitude>0.00001 then triangle(a,groundA,b) end
		if (b-groundB).Magnitude>0.00001 then triangle(groundA,groundB,b) end
	end
	local function interpolate(a,b)
		local t=a.distance/(a.distance-b.distance)
		return {x=a.x+(b.x-a.x)*t,y=a.y+(b.y-a.y)*t,distance=0}
	end
	local function vertex(node)
		local t=math.clamp(node.distance/radius,0,1)
		return surfacePoint(node.x,node.y,t*t*(3-2*t))
	end
	local function roof(a,b,c)
		local loop={a,b,c}
		local polygon={}
		for i,v in loop do
			local nextNode=loop[i%3+1]
			if v.distance>0 then table.insert(polygon,(vertex(v))) end
			if (v.distance>0)~=(nextNode.distance>0) then
				table.insert(polygon,(vertex(interpolate(v,nextNode))))
			end
		end
		for i=2,#polygon-1 do
			local p,r,s=polygon[1],polygon[i],polygon[i+1]
			if (r-p):Cross(s-p).Magnitude>1e-8 then triangle(p,r,s) end
		end
	end
	local function skirt(a,b)
		if a.distance<=0 and b.distance<=0 then return end
		if a.distance<=0 then a=interpolate(a,b) end
		if b.distance<=0 then b=interpolate(a,b) end
		local p,groundP=vertex(a)
		local r,groundR=vertex(b)
		wall(p,r,groundP,groundR)
	end
	for y=0,3 do for x=0,3 do
		if not clear(x,y) then
			local a,ga=surfacePoint(x,y,1)
			local b,gb=surfacePoint(x+1,y,1)
			local c,gc=surfacePoint(x+1,y+1,1)
			local d,gd=surfacePoint(x,y+1,1)
			triangle(a,b,c)
			triangle(a,c,d)
			local tops,grounds={a,b,c,d},{ga,gb,gc,gd}
			for i,offset in edgeOffsets do
				if needsSkirt(x+offset[1],y+offset[2]) then
					local j=i%4+1
					wall(tops[i],tops[j],grounds[i],grounds[j])
				end
			end
			continue
		end
		local neighbors={}
		for yy=y-1,y+1 do for xx=x-1,x+1 do
			if not clear(xx,yy) then table.insert(neighbors,{xx,yy}) end
		end end
		if #neighbors==0 then continue end
		local nodes={}
		for iy=0,resolution do
			nodes[iy]={}
			for ix=0,resolution do
				local px,py=x+ix/resolution,y+iy/resolution
				local distance=math.huge
				for _,dust in neighbors do
					local dx=math.max(dust[1]-px,0,px-dust[1]-1)
					local dy=math.max(dust[2]-py,0,py-dust[2]-1)
					distance=math.min(distance,dx*dx+dy*dy)
				end
				nodes[iy][ix]={x=px,y=py,distance=radius-math.sqrt(distance)}
			end
		end
		for iy=0,resolution-1 do for ix=0,resolution-1 do
			local a,b,c,d=nodes[iy][ix],nodes[iy][ix+1],nodes[iy+1][ix+1],nodes[iy+1][ix]
			-- Join the two clear corners of an ambiguous square so a
			-- diagonal ridge does not split a fine trail.
			if a.distance>0 and c.distance>0 and b.distance<=0 and d.distance<=0 then
				roof(a,b,d);roof(b,c,d)
			else
				roof(a,b,c);roof(a,c,d)
			end
			if iy==0 and needsSkirt(x,y-1) then skirt(a,b) end
			if ix==resolution-1 and needsSkirt(x+1,y) then skirt(b,c) end
			if iy==resolution-1 and needsSkirt(x,y+1) then skirt(c,d) end
			if ix==0 and needsSkirt(x-1,y) then skirt(d,a) end
		end end
	end end
end
return Contour
