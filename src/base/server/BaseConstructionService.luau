local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage").DustfallBase
local Config=require(Shared.BaseConfig)
local Rules=require(Shared.BaseRules)
local Placement=require(script.Parent.BasePlacementUtils)
local Factory=require(script.Parent.BaseModelFactory)
local Animation=require(script.Parent.ConstructionAnimationController)
local Pads=require(script.Parent.PurchasePadController)
local Vacuum=game:GetService("ServerScriptService").VacuumRuntime
local Economy=require(Vacuum.EconomyService)
local Sell=require(Vacuum.SellService)
local Shop=require(Vacuum.VacuumShopTerminal)
local Equipment=require(Vacuum.EquipmentService)
local MissionTerminal=require(Vacuum.MissionTerminal)
local Dust=require(game:GetService("ServerScriptService").DustRuntime.DustService)
local Garage=require(script.Parent.RobotGarage)
local Expansion=require(script.Parent.BaseExpansionService)
local Robots=require(script.Parent.RobotService)
local Tween=game:GetService("TweenService")
local Service={plots={}}
local slots={}
local container,notices

local function notify(plot,message)
	if plot.owner.Parent==Players then notices:FireClient(plot.owner,message) end
end
local function blocked(plot,message)
	local now=os.clock()
	if now-(plot.lastBlockedAt or -math.huge)<2 then return end
	plot.lastBlockedAt=now
	notify(plot,message)
end
local function requirementName(saveKey)
	for _,item in Config.Buildings do if item.SaveKey==saveKey then return item.Name end end
	return tostring(saveKey):gsub("Built$",""):upper()
end

local function foundation(plot,model)
	local endFrame=Placement.ground(plot.frame,Vector3.new(0,0,-23))
	local bottom=plot.frame:PointToObjectSpace(endFrame.Position).Y+.15
	local rise=.4-bottom
	local ramp=Factory.collider(model,Vector3.new(7,.3,math.sqrt(100+rise^2)),plot.frame*CFrame.new(0,(.4+bottom)/2,-18)*CFrame.Angles(-math.atan(rise/10),0,0),"EntranceRamp")
	ramp.Transparency,ramp.Color=0,Config.Colors.Navy
	for _,x in {-14,14} do for _,z in {-12,0,12} do
		local ground=Placement.ground(plot.frame,Vector3.new(x,0,z))
		local height=math.max(.3,-plot.frame:PointToObjectSpace(ground.Position).Y)
		local leg=Factory.collider(model,Vector3.new(height,1,1),plot.frame*CFrame.new(x,-height/2,z)*CFrame.Angles(0,0,math.pi/2),"FoundationPiston")
		leg.Shape,leg.Transparency,leg.Color=Enum.PartType.Cylinder,0,Config.Colors.Dark
		leg.CanCollide,leg.CanQuery=false,false
	end end
end

local function collector(plot,model,cf)
	local anchor=Instance.new("Part")
	anchor.Name,anchor.Size,anchor.CFrame="CollectorControl",Vector3.one*.2,cf*CFrame.new(0,5,-2.2)
	anchor.Anchored,anchor.CanCollide,anchor.CanTouch,anchor.CanQuery=true,false,false,false
	anchor.Transparency=1
	anchor.Parent=model
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="SellDust","Sell Dust · 1 = 1 Coin","DUSTFALL / COLLECTION"
	prompt.HoldDuration,prompt.MaxActivationDistance,prompt.RequiresLineOfSight=0,9,false
	prompt.KeyboardKeyCode=Enum.KeyCode.E
	prompt:SetAttribute("OwnerUserId",plot.owner.UserId)
	prompt.Parent=anchor
	prompt.Triggered:Connect(function(player)
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if player~=plot.owner or plot.cancelled or not plot.purchased.DustCollectorBuilt or not root or not humanoid or humanoid.Health<=0 then return end
		if not prompt.Enabled or (root.Position-anchor.Position).Magnitude>prompt.MaxActivationDistance then return end
		Sell.request(player)
	end)
	local face=Instance.new("Part")
	face.Name,face.Size,face.CFrame="CollectorDisplay",Vector3.new(2.1,1.05,.02),cf*CFrame.new(-1.3,6.25,-1.91)
	face.Anchored,face.CanCollide,face.CanTouch,face.CanQuery=true,false,false,false
	face.Transparency=1
	face.Parent=model
	local screen=Instance.new("SurfaceGui")
	screen.Name,screen.CanvasSize,screen.Face="CollectorBranding",Vector2.new(420,210),Enum.NormalId.Front
	screen.LightInfluence=0
	screen.Parent=face
	local label=Instance.new("TextLabel")
	label.Size,label.BackgroundTransparency=UDim2.fromScale(1,1),1
	label.Font,label.TextSize,label.TextColor3=Enum.Font.GothamBold,38,Config.Colors.Cyan
	label.Text="DUSTFALL\n1 DUST = 1 COIN"
	label.Parent=screen
end

local function construct(plot,definition,animate)
	local expansion=definition.Id=="Solar" or definition.Id=="DustSilo" or definition.Id=="ResearchLab" or definition.Id=="ProcessingFacility"
	local cf=if expansion then Placement.ground(plot.frame,definition.Position) else plot.frame*CFrame.new(definition.Position)
	local garage
	local model
	if definition.Id=="Garage" then
		garage=Garage.build(plot);cf=garage.frame;model=garage.model
		Dust.clearFootprint(cf,24,20,plot.owner)
		Dust.clearFootprint(cf*CFrame.new(0,0,-13),12,10,plot.owner)
	else model=Factory.stage(plot.model,definition,cf) end
	if expansion then Expansion.attach(plot,definition,cf) end
	if animate then Animation.play(model,plot.frame,definition.Animation) end
	if plot.cancelled then return end
	if garage then Robots.register(plot.owner,garage);plot.garage=garage end
	if definition.Id=="Floor" then foundation(plot,model) end
	if definition.Id=="Collector" then collector(plot,model,cf) end
	if definition.Id=="Solar" then plot.model:SetAttribute("BasePowerOnline",true) end
	if definition.Id=="DustSilo" then Equipment.refreshCapacity(plot.owner) end
	if definition.Id=="ResearchLab" or definition.Id=="ProcessingFacility" then model:SetAttribute("PowerOnline",plot.model:GetAttribute("BasePowerOnline")==true) end
	if definition.Id=="Walls" then
		plot.doors={}
		for _,door in model:GetChildren() do
			local side=door:GetAttribute("DoorSide")
			if side then
				Factory.collider(door,Vector3.new(3.45,8.5,.5),door:GetPivot()*CFrame.new(0,4.5,0),"DoorCollision")
				for _,p in door:GetDescendants() do
					if p:IsA("BasePart") then table.insert(plot.doors,{part=p,closed=p.CFrame,side=side,collision=p.CanCollide}) end
				end
			end
		end
	end
	plot.model:SetAttribute(definition.SaveKey,true)
	plot.owner:SetAttribute(definition.SaveKey,true)
 if definition.Id=="Floor" then Economy.tutorialEvent(plot.owner,"Floor") end
end

local function nextPad(plot)
	local function select(lane,expansion)
		if lane.pad then lane.pad:Destroy();lane.pad=nil end
		lane.definition=nil;lane.surface=nil
		for _,definition in Config.Buildings do
			if (definition.Lane=="Expansion")==expansion and Rules.available(definition,plot.purchased) then
				lane.definition=definition
				lane.pad,lane.surface=Factory.pad(plot.model,lane.padFrame,plot.owner,definition)
				lane.entry={armed=false}
				return
			end
		end
	end
	select(plot,false)
	select(plot.expansion,true)
end

function Service.buy(plot,lane)
	lane=lane or plot
	local definition=lane.definition
	if plot.cancelled or not definition then return end
	if plot.busy then blocked(plot,"CONSTRUCTION SAVING · PLEASE WAIT");return end
	if plot.purchased[definition.SaveKey] then blocked(plot,"ALREADY BUILT · "..definition.Name);return end
	for _,key in definition.Prerequisites do
		if not plot.purchased[key] then blocked(plot,"BUILD UNAVAILABLE · REQUIRES "..requirementName(key));return end
	end
	if not Economy.ready(plot.owner) then blocked(plot,"PROFILE LOADING · CONSTRUCTION TEMPORARILY UNAVAILABLE");return end
	local level=Economy.progression(plot.owner).level
	if level<definition.MinLevel then blocked(plot,string.format("REQUIRES LEVEL %d · YOU ARE LEVEL %d",definition.MinLevel,level));return end
	local coins=plot.owner:GetAttribute("Coins") or 0
	if definition.Price>coins then blocked(plot,string.format("NEED %d MORE COINS FOR %s",definition.Price-coins,definition.Name));return end
	plot.busy=true
	lane.pad:SetAttribute("Busy",true)
	task.spawn(function()
		while not plot.cancelled do
			local base,reason=Economy.build(plot.owner,definition.Id)
			if plot.cancelled then return end
			if base then
				plot.purchased=base.purchased
				lane.pad:Destroy();lane.pad=nil
				if definition.Id=="Floor" then Dust.clearFootprint(plot.frame*CFrame.new(0,0,-5),34,42,plot.owner) end
				local ok,message=pcall(construct,plot,definition,true)
				if not ok then warn("Dustfall base assembly: "..tostring(message)); notify(plot,"Construction saved · rejoin to restore"); return end
				if plot.cancelled then return end
				notify(plot,definition.Message)
				plot.busy=false
				nextPad(plot)
				return
			end
			if reason=="SessionLost" or reason=="Closed" then notify(plot,"Base session unavailable · rejoin"); return end
			if reason=="InsufficientCoins" or reason=="Prerequisite" or reason=="LevelRequired" then
				plot.busy=false
				lane.pad:SetAttribute("Busy",false)
				if reason=="InsufficientCoins" then
					blocked(plot,string.format("NEED %d MORE COINS FOR %s",math.max(0,definition.Price-(plot.owner:GetAttribute("Coins") or 0)),definition.Name))
				elseif reason=="LevelRequired" then
					blocked(plot,string.format("REQUIRES LEVEL %d",definition.MinLevel))
				else
					for _,key in definition.Prerequisites do if not (Economy.base(plot.owner) or {purchased={}}).purchased[key] then blocked(plot,"BUILD UNAVAILABLE · REQUIRES "..requirementName(key));break end end
				end
				return
			end
			notify(plot,"Saving construction…")
			task.wait(5) -- Same stage ID, including a write whose response was lost.
		end
	end)
end
function Service.adminBuild(player,id,opId)
 local plot=Service.plots[player]
 if not plot or not plot.model or plot.busy or plot.cancelled then return nil,"BaseUnavailable" end
 local definition
 for _,item in Config.Buildings do if item.Id==id then definition=item;break end end
 if not definition then return nil,"InvalidBuilding" end
 local current=Economy.base(player)
 if not current then return nil,"Unavailable" end
 if current.purchased[definition.SaveKey] then return nil,"AlreadyBuilt" end
 for _,key in definition.Prerequisites do if not current.purchased[key] then return nil,"Prerequisite" end end
 plot.busy=true
 local result,reason=Economy.adminAction(player,opId,"BaseGrant",id)
 if not result then plot.busy=false;return nil,reason end
 local base=Economy.base(player)
 plot.purchased=base.purchased
 if plot.pad then plot.pad:Destroy();plot.pad=nil end
 if plot.expansion.pad then plot.expansion.pad:Destroy();plot.expansion.pad=nil end
 if id=="Floor" then Dust.clearFootprint(plot.frame*CFrame.new(0,0,-5),34,42,player) end
 local ok,message=pcall(construct,plot,definition,true)
 plot.busy=false
 if not ok then warn("Dustfall admin construction restore needed: "..tostring(message));return nil,"SavedButAssemblyFailed" end
 nextPad(plot)
 notify(plot,definition.Message)
 return {Building=id}
end

function Service.add(player)
	if Service.plots[player] then return end
	local slot
	for index=1,Config.MaxPlots do if not slots[index] then slot=index; break end end
	if not slot then notices:FireClient(player,"All lunar base plots are occupied"); return end
	local plot={owner=player,slot=slot,purchased={},cancelled=false}
	Service.plots[player],slots[slot]=plot,plot
	task.spawn(function()
		while player.Parent==Players and not Economy.ready(player) do task.wait(.25) end
		if plot.cancelled or player.Parent~=Players then return end
		local base=Economy.base(player)
		if not base then return end
		plot.purchased=base.purchased
		plot.frame=Placement.frame(slot)
		plot.padFrame=Placement.ground(plot.frame,Config.PadOffset)
		plot.expansion={owner=player,padFrame=Placement.ground(plot.frame,Config.ExpansionPadOffset)}
		plot.model=Instance.new("Model")
		plot.model.Name="Base_"..player.UserId
		plot.model:SetAttribute("OwnerUserId",player.UserId)
		plot.model:SetAttribute("OwnerName",player.DisplayName)
		plot.model:SetAttribute("PlotSlot",slot)
		plot.model.Parent=container
		plot.expansion.model=plot.model
		player:SetAttribute("BasePlotSlot",slot)
		-- The outdoor workstation is reachable even before the free floor is built.
		local shopFrame=Placement.ground(plot.frame,Vector3.new(10,0,-25))
		Dust.clearFootprint(shopFrame,12,10,plot.owner)
		Shop.create(plot.model,shopFrame,player)
		local missionFrame=Placement.ground(plot.frame,Vector3.new(-22,0,-2))
		Dust.clearFootprint(missionFrame,9,8,plot.owner)
		MissionTerminal.create(plot.model,missionFrame,player)
		Dust.clearFootprint(plot.padFrame,7,7,plot.owner)
		Dust.clearFootprint(plot.expansion.padFrame,7,7,plot.owner)
		if base.purchased.FloorBuilt then Dust.clearFootprint(plot.frame*CFrame.new(0,0,-5),34,42,plot.owner) end
		for _,definition in Config.Buildings do
			if base.purchased[definition.SaveKey]==true then construct(plot,definition,false) end
		end
		nextPad(plot)
	end)
end
function Service.remove(player)
	local plot=Service.plots[player]
	if not plot then return end
	plot.cancelled=true
	Robots.remove(player)
	if plot.siloUpdater then plot.siloUpdater:Disconnect();plot.siloUpdater=nil end
	Expansion.remove(player)
	if plot.model then plot.model:Destroy() end
	slots[plot.slot],Service.plots[player]=nil,nil
end
local doorClock=0
function Service.step(dt)
	doorClock+=dt
	local updateDoors=doorClock>=.2
	if updateDoors then doorClock=0 end
	for _,plot in Service.plots do
		if not plot.model then continue end
		for _,lane in {plot,plot.expansion} do
			if lane.pad and not plot.busy then
				local eligible=Economy.ready(plot.owner) and Economy.progression(plot.owner).level>=lane.definition.MinLevel
				if Pads.step(lane,eligible) then Service.buy(plot,lane) end
			end
		end
		if not updateDoors or not plot.doors then continue end
		local center=plot.frame:PointToWorldSpace(Vector3.new(0,4,-13))
		local open=false
		for _,player in Players:GetPlayers() do
			local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position-center).Magnitude<11 then open=true; break end
		end
		if open==plot.doorOpen then continue end
		plot.doorOpen=open
		plot.doorTransition=(plot.doorTransition or 0)+1
		local transition=plot.doorTransition
		for _,door in plot.doors do
			local target=door.closed+plot.frame.RightVector*(if open then door.side*3.6 else 0)
			door.part.CanCollide,door.part.CanQuery=false,false
			Tween:Create(door.part,TweenInfo.new(.4),{CFrame=target}):Play()
			if not open and door.collision then task.delay(.4,function()
				if door.part.Parent and not plot.doorOpen and plot.doorTransition==transition then door.part.CanCollide,door.part.CanQuery=true,true end
			end) end
		end
	end
end
function Service.start(folder,remote) container,notices=folder,remote;Expansion.start(folder);Robots.start() end
return Service
