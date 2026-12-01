local Planet=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetConfig)
local Utilities=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetSurfaceUtilities)
local Coordinates={}
function Coordinates.direction(position) return Utilities.unit(position-Planet.Center,Planet.SpawnDirection.Unit) end
function Coordinates.map(position,radius) return (position-Planet.Center)*(radius/Planet.Radius) end
function Coordinates.bearing(from,to,forward)
	local up,target=Coordinates.direction(from),Coordinates.direction(to)
	local dot=math.clamp(up:Dot(target),-1,1)
	local angle=math.acos(dot)
	local tangent=target-up*dot
	local ambiguous=tangent.Magnitude<1e-6 and dot<0
	local heading=Utilities.forward(forward,up)
	local direction=if tangent.Magnitude>1e-6 then tangent.Unit else heading
	return {distance=angle*Planet.Radius,x=direction:Dot(heading:Cross(up)),y=-direction:Dot(heading),ambiguous=ambiguous}
end
function Coordinates.raySphere(origin,direction,radius)
	local d=direction.Unit
	local b=origin:Dot(d)
	local discriminant=b*b-origin:Dot(origin)+radius*radius
	if discriminant<0 then return nil end
	local distance=-b-math.sqrt(discriminant)
	if distance<0 then return nil end
	return (origin+d*distance).Unit
end
function Coordinates.pick(camera,x,y,width,height,fov,radius)
	if width<=0 or height<=0 then return nil end
	local scale=math.tan(math.rad(fov/2))
	local direction=Vector3.new((x/width*2-1)*width/height*scale,(1-y/height*2)*scale,-1).Unit
	return Coordinates.raySphere(camera.Position,camera:VectorToWorldSpace(direction),radius)
end
function Coordinates.project(camera,point,width,height,fov)
	local p=camera:PointToObjectSpace(point)
	if p.Z>=-.01 then return nil end
	local scale=math.tan(math.rad(fov/2))
	return Vector2.new(width*(.5+p.X/(-p.Z*scale*width/height)*.5),height*(.5-p.Y/(-p.Z*scale)*.5))
end
return Coordinates
