-- Shade the saved coverage inside a single cube-face cell. Round exposed
-- corners by retaining a small fillet of regolith inside approved coverage.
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

function Contour.draw(q,triangle)
	local points={}
	local function point(x,y)
		local key=x..":"..y
		if not points[key] then
			local function lerp(field)
				return q[1][field]:Lerp(q[2][field],x):Lerp(q[4][field]:Lerp(q[3][field],x),y)
			end
			points[key]={position=lerp("position"),ground=lerp("ground")}
		end
		return points[key]
	end
	local function surface(a,b,c) triangle(a.position,b.position,c.position) end
	local function wall(a,b)
		triangle(a.position,a.ground,b.position)
		triangle(a.ground,b.ground,b.position)
	end
	local function clear(x,y)
		if x>=0 and x<4 and y>=0 and y<4 then
			return bit32.band(q.mask,2^(y*4+x))~=0
		end
		return q.neighbor and q.neighbor(x,y) or false
	end
	-- Quads are CCW in the outward face basis. Face-local coordinates are
	-- shared at chunk edges, so partial cells never require overlap or gaps.
	for y=0,3 do for x=0,3 do
		local corners={{x,y},{x+1,y},{x+1,y+1},{x,y+1}}
		local adjacent={clear(x,y-1),clear(x+1,y),clear(x,y+1),clear(x-1,y)}
		if not clear(x,y) then
			local a,b,c,d=point(x/4,y/4),point((x+1)/4,y/4),point((x+1)/4,(y+1)/4),point(x/4,(y+1)/4)
			surface(a,b,c)
			surface(a,c,d)
			local vertices={a,b,c,d}
			for i=1,4 do if adjacent[i] then wall(vertices[i],vertices[i%4+1]) end end
		else
			for i,corner in corners do
				local prev=(i+2)%4+1
				local prevCell=corners[prev]
				local nextCell=corners[i%4+1]
				-- At a corner one of each axis' two samples is ours. The
				-- diagonally opposite sample helps distinguish the two arcs.
				local dx=if corner[1]==x then x-1 else x+1
				local dy=if corner[2]==y then y-1 else y+1
				local diagonal=clear(dx,dy)
				local roundHole=not adjacent[i] and not adjacent[prev]
				local roundDust=(if adjacent[i] then 1 else 0)+(if adjacent[prev] then 1 else 0)
					+(if diagonal then 1 else 0)==2
				-- A fully removed coarse leaf has no retained lip. Leave the
				-- junction square at that tiny seam instead of inventing a gap.
				if roundDust and q.fullNeighbor and (q.fullNeighbor(dx,y) or q.fullNeighbor(x,dy) or q.fullNeighbor(dx,dy)) then
					roundDust=false
				end
				if not roundHole and not roundDust then continue end
				local a,b=prevCell,nextCell
				local amount=if roundHole then 0.38+(q.x*7+q.y*11+x*13+y*3+i)%5*0.025 else 0.34
				local function fillet(t)
					local angle=t*math.pi/2
					local u,v
					if roundHole then u,v=amount*(1-math.sin(angle)),amount*(1-math.cos(angle))
					else u,v=amount*math.cos(angle),amount*math.sin(angle) end
					return point((corner[1]+(a[1]-corner[1])*u+(b[1]-corner[1])*v)/4,
						(corner[2]+(a[2]-corner[2])*u+(b[2]-corner[2])*v)/4)
				end
				local vertex=point(corner[1]/4,corner[2]/4)
				local first=fillet(0)
				for j=1,3 do
					local last=fillet(j/3)
					surface(vertex,last,first)
					wall(last,first)
					first=last
				end
			end
		end
	end end
end
return Contour
