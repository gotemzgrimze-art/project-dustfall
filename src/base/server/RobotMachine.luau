-- Deterministic state machine. All world/accounting operations are server adapters.
local Config=require(game:GetService("ReplicatedStorage").DustfallBase.RobotDefinitions).R1
local Machine={}
function Machine.new(io,frame)
	return {io=io,frame=frame,state="IDLE",battery=Config.Battery,deployed=false,tokens=0,clock=0,speed=0,retries=0}
end
local function state(robot,name)
	robot.state,robot.clock,robot.tokens=name,0,0
end
local function route(robot,goal,nextState)
	local path=robot.io.plan(robot.frame,goal)
	if not path then return false end
	robot.path,robot.pathIndex=path,1
	state(robot,nextState)
	return true
end
function Machine.recall(robot)
	robot.deployed=false
	if robot.state=="UNLOADING" or robot.state=="CHARGING" or robot.state=="IDLE" then return end
	state(robot,"RETURNING");robot.path=nil
end
function Machine.deploy(robot)
	robot.deployed=true
	if robot.state=="IDLE" then
		if robot.io.cargo()>0 then state(robot,"UNLOADING")
		elseif robot.battery<Config.Battery then state(robot,"CHARGING")
		else state(robot,"DEPLOYING") end
	end
end
local function travel(robot,dt)
	local goal=robot.path and robot.path[robot.pathIndex]
	if not goal then return true end
	local frame,distance,reached=robot.io.move(robot.frame,goal,dt)
	robot.frame,robot.speed=frame,distance/dt
	if distance>0 then
		robot.battery=math.max(0,robot.battery-distance/Config.Speed*Config.TravelDrain)
		robot.stall=0
	elseif not reached then robot.stall=(robot.stall or 0)+dt end
	if reached then robot.pathIndex+=1 end
	if (robot.stall or 0)>2 then
		robot.path=nil;robot.resume="RETURNING";state(robot,"RECOVERING")
		return false
	end
	return robot.path and robot.pathIndex>#robot.path
end
function Machine.step(robot,dt)
	dt=math.clamp(dt,0,Config.MaxElapsed)
	if dt<=0 then return end
	robot.clock+=dt;robot.speed=0
	if not robot.io.ready() then robot.io.publish(robot);return end
	local cargo=robot.io.cargo()
	local active=robot.state
	robot.io.door(active~="IDLE")
	if active=="IDLE" then
		if cargo>0 then state(robot,"UNLOADING") end
	elseif active=="DEPLOYING" then
		-- Allow the physical door to finish opening before route validation.
		if robot.clock<.8 then robot.io.publish(robot);return end
		if not robot.path and not route(robot,robot.io.exit,"DEPLOYING") then
			robot.resume="RETURNING";state(robot,"RECOVERING")
		elseif robot.path and travel(robot,dt) then robot.path=nil;state(robot,"SEARCHING") end
	elseif active=="SEARCHING" then
		if not robot.deployed or cargo>=Config.Capacity or robot.battery<=robot.io.returnThreshold(robot.frame) then
			robot.path=nil;state(robot,"RETURNING")
		elseif robot.clock>=.25 then
			local goal=robot.io.target(robot.frame)
			if not goal then robot.clock=-Config.SearchWait
			elseif route(robot,goal,"TRAVELING") then robot.target=goal
			else robot.resume="SEARCHING";state(robot,"RECOVERING") end
		end
	elseif active=="TRAVELING" then
		if not robot.deployed or robot.battery<=robot.io.returnThreshold(robot.frame) then robot.path=nil;state(robot,"RETURNING")
		elseif travel(robot,dt) then robot.path=nil;state(robot,"CLEANING") end
	elseif active=="CLEANING" then
		if not robot.deployed or cargo>=Config.Capacity or robot.battery<=robot.io.returnThreshold(robot.frame) then
			robot.path=nil;state(robot,"RETURNING")
		else
			robot.battery=math.max(0,robot.battery-Config.CleanDrain*dt)
			robot.tokens=math.min(Config.Rate*.25+1,robot.tokens+Config.Rate*dt)
			if robot.tokens>=1 then
				local removed=robot.io.clean(robot.frame,math.min(math.floor(robot.tokens),Config.Capacity-cargo))
				robot.tokens-=removed
				if removed==0 then state(robot,"SEARCHING") end
			end
		end
	elseif active=="RETURNING" then
		if not robot.path and not route(robot,robot.io.dock,"RETURNING") then
			robot.resume="RETURNING";state(robot,"RECOVERING")
		elseif robot.path and travel(robot,dt) then
			robot.path=nil
			state(robot,if cargo>0 then "UNLOADING" else "CHARGING")
		end
	elseif active=="UNLOADING" then
		if (robot.frame.Position-robot.io.dock.Position).Magnitude>.6 then state(robot,"RETURNING");robot.path=nil
		elseif robot.clock>=Config.UnloadSeconds and not robot.io.delivering() then
			if cargo==0 then state(robot,"CHARGING") else robot.io.deliver() end
		end
	elseif active=="CHARGING" then
		robot.battery=math.min(Config.Battery,robot.battery+Config.ChargeRate*dt)
		if robot.battery>=Config.Battery then state(robot,if robot.deployed then "DEPLOYING" else "IDLE") end
	elseif active=="RECOVERING" then
		-- No movement, cleaning or battery drain while waiting for safe replanning.
		if robot.clock>=Config.RecoverySeconds then
			robot.path=nil;robot.stall=0;robot.retries+=1
			if robot.retries>=3 and robot.resume=="RETURNING" then state(robot,"STUCK")
			elseif not robot.deployed or cargo>0 or robot.battery<=robot.io.returnThreshold(robot.frame) then state(robot,"RETURNING")
			elseif robot.resume=="RETURNING" then state(robot,"RETURNING")
			elseif robot.retries%3==0 then state(robot,"RETURNING")
			else state(robot,"SEARCHING") end
		end
 elseif active=="STUCK" then
  -- Stay visibly stuck while blocked. Retry a safe home route at a slow interval;
  -- no repeated state churn, teleport, resource grants or battery depletion.
  if robot.clock>=Config.SearchWait then
   robot.clock=0
   local path=robot.io.plan(robot.frame,robot.io.dock)
   if path then robot.path,robot.pathIndex,robot.retries=path,1,0;state(robot,"RETURNING") end
  end
 end
 robot.io.publish(robot)
end
return Machine
