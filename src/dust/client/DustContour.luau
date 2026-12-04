-- Shade the saved coverage inside a single cube-face cell. Round exposed
-- corners by retaining a small fillet of regolith inside approved coverage.
local Contour={}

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
				if adjacent[i] or adjacent[prev] then continue end
				local a,b=corners[prev],corners[i%4+1]
				local amount=0.38+(q.x*7+q.y*11+x*13+y*3+i)%5*0.025
				local function fillet(t)
					-- Quarter-circle approximation from one edge to the other.
					local angle=t*math.pi/2
					local u,v=amount*(1-math.sin(angle)),amount*(1-math.cos(angle))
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
