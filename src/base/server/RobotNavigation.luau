-- A bounded lazy spherical lattice. No global flat-world pathfinding assumption.
local Replicated=game:GetService("ReplicatedStorage")
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Surface=require(Replicated.DustfallMoon.PlanetSurfaceUtilities)
local Config=require(Replicated.DustfallBase.RobotDefinitions).R1
local Navigation={}
Navigation.__index=Navigation
function Navigation.new(garage)
	return setmetatable({garage=garage,origin=garage.frame,n=math.floor(Config.OperatingRadius/Config.GridStep)},Navigation)
end
function Navigation:sample(position)
	local up=(position-Planet.Center).Unit
	local params=RaycastParams.new()
	params.FilterType=Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances={workspace.Terrain,table.unpack(self.garage.support)}
	params.RespectCanCollide=true
	local outer=Planet.Radius*(1+Planet.Terrain.HeightLimitFraction)+24
	local hit=workspace:Raycast(Planet.Center+up*outer,-up*outer,params)
	if not hit or hit.Normal:Dot(up)<math.cos(math.rad(Config.MaxSlope)) then return nil end
	return Surface.frame(hit.Position,hit.Normal,self.origin.LookVector)
end
function Navigation:obstacles()
	local result={workspace.Terrain}
	local bases=workspace:FindFirstChild("DustfallBases")
	local world=workspace:FindFirstChild("DustfallMoonWorld")
	if bases then table.insert(result,bases) end
	if world then table.insert(result,world) end
	return result
end
function Navigation:edge(a,b)
	local delta=b.Position-a.Position
	if delta.Magnitude<.05 then return true end
	local up=Surface.unit(a.UpVector+b.UpVector,a.UpVector)
	if math.abs(delta.Unit:Dot(up))>math.sin(math.rad(Config.MaxSlope)) then return false end
	local right=Surface.forward(delta,up):Cross(up).Unit
	local params=RaycastParams.new()
	params.FilterType=Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances=self:obstacles()
	params.RespectCanCollide=true
	for _,side in {-Config.Clearance,0,Config.Clearance} do
		for _,height in {.7,2.2} do
			local origin=a.Position+a.UpVector*height+right*side
			local target=b.Position+b.UpVector*height+right*side
			local hit=workspace:Raycast(origin,target-origin,params)
			if hit and (hit.Position-origin).Magnitude<(target-origin).Magnitude-.25 then return false end
		end
	end
	-- Intermediate samples prevent a clear straight ray from bridging a deep hole.
	for _,alpha in {.25,.5,.75} do
		local point=a.Position+delta*alpha
		local sample=self:sample(point)
		if not sample or math.abs((sample.Position-point):Dot(up))>1.8 then return false end
	end
	return true
end
function Navigation:inside(position)
	local point=self.origin:PointToObjectSpace(position)
	return Vector2.new(point.X,point.Z).Magnitude<=Config.OperatingRadius+Config.GridStep
end
function Navigation:plan(start,goal)
	if not self:inside(goal.Position) then return nil end
	if self:edge(start,goal) then return {goal} end
	local cache={}
	local function key(x,z) return x..":"..z end
	local function node(x,z)
		if x*x+z*z>self.n*self.n then return nil end
		local id=key(x,z)
		if cache[id]==nil then
			cache[id]=self:sample(self.origin:PointToWorldSpace(Vector3.new(x*Config.GridStep,0,z*Config.GridStep))) or false
		end
		return cache[id] or nil
	end
	local localStart=self.origin:PointToObjectSpace(start.Position)
	local sx,sz=math.round(localStart.X/Config.GridStep),math.round(localStart.Z/Config.GridStep)
	local open,closed,cost,parents={},{},{},{}
	-- A nearby lattice point must actually be reachable from the current rover.
	for dx=-1,1 do for dz=-1,1 do
		local x,z=sx+dx,sz+dz
		local frame=node(x,z)
		if frame and self:edge(start,frame) then
			local id=key(x,z)
			open[id]={x=x,z=z,frame=frame}
			cost[id]=(frame.Position-start.Position).Magnitude
		end
	end end
	local expanded=0
	while next(open) and expanded<450 do
		local best,score
		for id,item in open do
			local estimate=cost[id]+(item.frame.Position-goal.Position).Magnitude
			if not score or estimate<score then best,score=id,estimate end
		end
		local current=open[best]
		open[best],closed[best]=nil,true
		expanded+=1
		if (current.frame.Position-goal.Position).Magnitude<=Config.GridStep*1.8 and self:edge(current.frame,goal) then
			local path={goal,current.frame}
			local parent=parents[best]
			while parent do table.insert(path,cache[parent]);parent=parents[parent] end
			local ordered={}
			for index=#path,1,-1 do table.insert(ordered,path[index]) end
			return ordered
		end
		for _,offset in {{1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1}} do
			local x,z=current.x+offset[1],current.z+offset[2]
			local id=key(x,z)
			if closed[id] then continue end
			local frame=node(x,z)
			local proposed=frame and cost[best]+(frame.Position-current.frame.Position).Magnitude
			if frame and (not cost[id] or proposed<cost[id]) and self:edge(current.frame,frame) then
				cost[id],parents[id],open[id]=proposed,best,{x=x,z=z,frame=frame}
			end
		end
	end
	return nil
end
function Navigation:move(frame,goal,dt)
	local delta=goal.Position-frame.Position
	if delta.Magnitude<.25 then return Surface.frame(goal.Position,goal.UpVector,frame.LookVector),0,true end
	local distance=math.min(Config.Speed*dt,delta.Magnitude)
	local direction=Surface.forward(delta,frame.UpVector)
	local nextFrame=self:sample(frame.Position+direction*distance)
	if not nextFrame or not self:edge(frame,nextFrame) then return frame,0,false end
	return Surface.frame(nextFrame.Position,nextFrame.UpVector,direction),distance,(nextFrame.Position-goal.Position).Magnitude<.3
end
function Navigation.length(start,path)
	local distance=0
	for _,frame in path or {} do distance+=(frame.Position-start.Position).Magnitude;start=frame end
	return distance
end
return Navigation
