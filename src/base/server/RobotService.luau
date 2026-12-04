local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated.DustfallBase
local Definitions=require(Shared.RobotDefinitions)
local Config=Definitions.R1
local Grid=require(Replicated.DustfallDust.DustGrid)
local DustSurface=require(Replicated.DustfallDust.DustSurface)
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Servers=game:GetService("ServerScriptService")
local Dust=require(Servers.DustRuntime.DustService)
local Economy=require(Servers.VacuumRuntime.EconomyService)
local Progression=require(Servers.VacuumRuntime.ProgressionService)
local Navigation=require(script.Parent.RobotNavigation)
local Machine=require(script.Parent.RobotMachine)
local Tween=game:GetService("TweenService")
local Service={records={}}
local result,container,started
local jobs,last={},{}
local function owned(player)
	local state=Economy.robots(player)
	return state and state.owned.R1
end
local function near(player,record)
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	return record and record.garage.model.Parent and root and humanoid and humanoid.Health>0
		and (root.Position-record.garage.anchor.Position).Magnitude<=Definitions.InteractionRange
end
local function door(record,open)
	local entry=record.garage.frame:PointToWorldSpace(Vector3.new(0,3,-9))
	if not open then for _,player in Players:GetPlayers() do
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and (root.Position-entry).Magnitude<10 then open=true;break end
	end end
	if record.doorOpen==open then return end
	record.doorOpen=open
	record.doorVersion=(record.doorVersion or 0)+1
	local version=record.doorVersion
	for _,item in record.doorParts do
		item.part.CanCollide,item.part.CanQuery=false,false
		local hinge=record.garage.frame*CFrame.new(0,4.6,-8.7)
  local tucked=record.garage.frame*CFrame.new(0,9,-4.2)*CFrame.Angles(math.pi/2,0,0)
  Tween:Create(item.part,TweenInfo.new(.6),{CFrame=if open then tucked*hinge:Inverse()*item.closed else item.closed}):Play()
		if not open and item.collision then task.delay(.65,function()
			if item.part.Parent and record.doorVersion==version and not record.doorOpen then item.part.CanCollide,item.part.CanQuery=true,true end
		end) end
	end
end
local function target(record,frame)
	local position=record.nav.origin:PointToObjectSpace(frame.Position)
	local candidates={}
	for x=-Config.OperatingRadius,Config.OperatingRadius,4 do for z=-Config.OperatingRadius,Config.OperatingRadius,4 do
		if x*x+z*z>Config.OperatingRadius^2 then continue end
		table.insert(candidates,{x=x,z=z,distance=(x-position.X)^2+(z-position.Z)^2})
	end end
	table.sort(candidates,function(a,b) return a.distance<b.distance end)
	local tried=0
	for _,candidate in candidates do
		local approximate=record.nav.origin:PointToWorldSpace(Vector3.new(candidate.x,0,candidate.z))
		local face,x,y=Grid.cell((approximate-Planet.Center).Unit)
		local key=face..":"..x..":"..y
		if Dust.state:removed(face,x,y) or (record.avoid[key] or 0)>os.clock() then continue end
		local _,point=DustSurface.sample(Grid.direction(face,x+.5,y+.5))
		if not Progression.region(record.owner,point) then continue end
		record.avoid[key]=os.clock()+30
		local sampled=record.nav:sample(point)
		tried+=1
		if sampled and record.nav:inside(sampled.Position) then return sampled end
		if tried>=12 then break end
	end
	return nil
end
local function create(record)
	if record.robot or not owned(record.owner) then return end
	local proxy=Instance.new("Model")
	proxy.Name="Robot_"..record.owner.UserId
	proxy:SetAttribute("OwnerUserId",record.owner.UserId)
	proxy:SetAttribute("CosmeticRobotSkin",record.owner:GetAttribute("CosmeticActiveRobotSkin"))
	record.skinConnection=record.owner:GetAttributeChangedSignal("CosmeticActiveRobotSkin"):Connect(function()
		if proxy.Parent then proxy:SetAttribute("CosmeticRobotSkin",record.owner:GetAttribute("CosmeticActiveRobotSkin")) end
	end)
	proxy:SetAttribute("RobotId","R1")
	proxy:SetAttribute("BaseName","Base_"..record.owner.UserId)
	proxy.Parent=container
	local root=Instance.new("Part")
	root.Name,root.Size,root.Transparency="RobotAnchor",Vector3.one*.1,1
	root.Anchored,root.CanCollide,root.CanTouch,root.CanQuery=true,false,false,false
	root.Parent=proxy
	record.proxy=proxy
	local io={dock=record.dock,exit=record.exit}
	function io.ready() return not record.cancelled and record.owner.Parent==Players and Economy.ready(record.owner) end
	function io.cargo() local robot=owned(record.owner);return if robot then robot.collected-robot.delivered else 0 end
	function io.plan(a,b) return record.nav:plan(a,b) end
	function io.move(a,b,dt) return record.nav:move(a,b,dt) end
	function io.door(open) door(record,open) end
	function io.returnThreshold(frame)
		if not record.returnCheck or os.clock()-record.returnCheck>1 then
			record.returnCheck=os.clock()
			local path=record.nav:plan(frame,record.dock)
			record.returnCost=if path then Config.ReturnReserve+Navigation.length(frame,path)/Config.Speed*Config.TravelDrain*1.5 else Config.Battery
		end
		return record.returnCost
	end
	function io.target(frame) return target(record,frame) end
	function io.clean(frame,limit)
		if not io.ready() or not record.robot or record.robot.state~="CLEANING"
   or (frame.Position-record.robot.frame.Position).Magnitude>.1 or not record.nav:inside(frame.Position) then return 0 end
		local robot=owned(record.owner)
		if not robot or robot.collected>=Config.MaxCounter then return 0 end
		local nozzle=frame.Position+frame.LookVector*2.55+frame.UpVector*.8
		local params=RaycastParams.new()
		params.FilterType=Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances=record.nav:obstacles()
		params.RespectCanCollide=true
		local hit=workspace:Raycast(nozzle,-frame.UpVector*2,params)
		if not hit or hit.Instance~=workspace.Terrain then return 0 end
		limit=math.min(limit,Config.Capacity-io.cargo(),Config.MaxCounter-robot.collected)
		local removed=Dust.sweep(hit.Position,nil,Config.Radius,limit,function(point)
			if not Progression.region(record.owner,point) then return false end
			local delta=point-nozzle
			if delta.Magnitude>Config.Radius or delta:Dot(frame.LookVector)<-1 then return false end
			local obstruction=workspace:Raycast(nozzle,delta,params)
			return not obstruction or (obstruction.Position-point).Magnitude<.5
		end,{player=record.owner,kind="Robot"})
		if #removed>0 then Economy.collectRobot(record.owner,#removed);Dust.confirm(record.owner,removed,"Robot") end
		return #removed
	end
	function io.delivering() return record.delivery~=nil end
	function io.deliver()
		if record.delivery or not io.ready() or record.robot.state~="UNLOADING" or (record.robot.frame.Position-record.dock.Position).Magnitude>.6 then return end
		local robot=owned(record.owner)
		if not robot or robot.collected<=robot.delivered then return end
		local total,amount=robot.collected,robot.collected-robot.delivered
		local job={}
		record.delivery=job
		task.spawn(function()
			while not record.cancelled and record.delivery==job and record.owner.Parent==Players do
				local saved,reason=Economy.robotAction(record.owner,"Deliver",total)
				if saved then
					record.delivery=nil
					result:FireClient(record.owner,"Delivered",amount)
					return
				end
				if reason=="SessionLost" or reason=="Closed" then return end
				task.wait(2) -- Retry the same absolute delivery, never a new sale amount.
			end
		end)
	end
	function io.publish(robot)
		if record.cancelled or not proxy.Parent then return end
		root.CFrame=robot.frame
		proxy:SetAttribute("Pose",robot.frame)
		local activity=if Economy.ready(record.owner) then robot.state else "PAUSED"
		proxy:SetAttribute("Activity",activity)
		proxy:SetAttribute("Speed",robot.speed)
		proxy:SetAttribute("Cargo",io.cargo())
		proxy:SetAttribute("Battery",robot.battery)
		record.owner:SetAttribute("RobotActivity",activity)
		record.owner:SetAttribute("RobotBattery",math.floor(robot.battery*10)/10)
		record.owner:SetAttribute("RobotDeployed",robot.deployed)
	end
	record.robot=Machine.new(io,record.dock)
	io.publish(record.robot)
end
function Service.register(player,garage)
	Service.remove(player)
	local record={owner=player,garage=garage,avoid={},doorParts={}}
	record.nav=Navigation.new(garage)
	record.dock=record.nav:sample(garage.frame:PointToWorldSpace(Vector3.new(0,0,3)))
	record.exit=record.nav:sample(garage.frame:PointToWorldSpace(Vector3.new(0,0,-17)))
	assert(record.dock and record.exit,"Garage requires a safe dock and exit surface")
	for _,part in garage.door:GetDescendants() do if part:IsA("BasePart") then table.insert(record.doorParts,{part=part,closed=part.CFrame,collision=part.CanCollide}) end end
	Service.records[player]=record
	garage.prompt.Triggered:Connect(function(who)
		local base=Economy.base(player)
		if who==player and near(player,record) and base and base.purchased.GarageBuilt then result:FireClient(player,"Open") end
	end)
	create(record)
end
function Service.adminRefresh(player)
 local record=Service.records[player]
 if not record or record.cancelled then return false,"GarageRequired" end
 create(record)
 return true
end
function Service.adminRecall(player)
 local record=Service.records[player]
 if not record or not record.robot then return false,"RobotUnavailable" end
 Machine.recall(record.robot)
 record.robot.io.publish(record.robot)
 return true
end
function Service.request(player,action)
	if action~="Buy" and action~="Deploy" and action~="Recall" then return end
	if jobs[player] or os.clock()-(last[player] or -math.huge)<Definitions.RequestCooldown then return end
	last[player]=os.clock()
	local record=Service.records[player]
	if not record or record.cancelled or not Economy.ready(player) then result:FireClient(player,"GarageRequired");return end
	local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health<=0 then return end
	if action=="Buy" then
		if owned(player) then result:FireClient(player,"Owned");return end
		if not near(player,record) then result:FireClient(player,"VisitGarage");return end
		local job={}
		jobs[player]=job;player:SetAttribute("RobotBusy",true)
		task.spawn(function()
			while jobs[player]==job and not record.cancelled and player.Parent==Players do
				local saved,reason=Economy.robotAction(player,"Buy")
				if saved then
					jobs[player]=nil;player:SetAttribute("RobotBusy",false)
					create(record);result:FireClient(player,"Purchased");return
				end
				if reason=="InsufficientCoins" or reason=="LevelRequired" or reason=="GarageRequired" then
					jobs[player]=nil;player:SetAttribute("RobotBusy",false);result:FireClient(player,reason);return
				end
				if reason=="SessionLost" or reason=="Closed" then result:FireClient(player,"SessionLost");return end
				task.wait(2)
			end
		end)
	elseif owned(player) and record.robot then
		if action=="Deploy" then Machine.deploy(record.robot) else Machine.recall(record.robot) end
		record.robot.io.publish(record.robot)
	end
end
function Service.remove(player)
	local record=Service.records[player]
	if record then record.cancelled=true;if record.skinConnection then record.skinConnection:Disconnect() end;if record.proxy then record.proxy:Destroy() end end
	Service.records[player],jobs[player],last[player]=nil,nil,nil
end
function Service.step(dt)
	for _,record in Service.records do
		if not record.cancelled and not record.robot then door(record,false) end
		if record.robot and not record.cancelled then
			local ok,message=pcall(Machine.step,record.robot,dt)
			if not ok then
				record.robot.state,record.robot.resume="RECOVERING","RETURNING"
				if not record.errorAt or os.clock()-record.errorAt>10 then warn("Dustfall robot paused: "..tostring(message));record.errorAt=os.clock() end
			end
		end
	end
end
function Service.start()
	if started then return end
	started=true
	container=workspace:FindFirstChild("DustfallRobots") or Instance.new("Folder")
	container.Name,container.Parent="DustfallRobots",workspace
	-- Optional imported templates are replicated once; visuals are local per client.
	local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallBaseAssets")
	local templates=Replicated:FindFirstChild("DustfallRobotAssets") or Instance.new("Folder")
	templates.Name,templates.Parent="DustfallRobotAssets",Replicated
	for _,name in {"R1Body","R1Wheel","R1Sensor","R1Fan"} do
		if assets and assets:FindFirstChild(name) and not templates:FindFirstChild(name) then local template=assets:FindFirstChild(name):Clone();template.Parent=templates end
	end
	local request=Instance.new("RemoteEvent")
	request.Name,request.Parent="RobotRequest",Shared
	result=Instance.new("RemoteEvent")
	result.Name,result.Parent="RobotResult",Shared
	request.OnServerEvent:Connect(function(player,...) if select("#",...)==1 then Service.request(player,...) end end)
	Players.PlayerRemoving:Connect(Service.remove)
	local elapsed=0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		elapsed+=dt
		if elapsed<Config.Tick then return end
		Service.step(elapsed);elapsed=0
	end)
end
return Service
