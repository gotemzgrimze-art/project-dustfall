local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local Servers=game:GetService("ServerScriptService")
local RunService=game:GetService("RunService")
local Http=game:GetService("HttpService")
local Config=require(script.Parent.AdminConfig)
local Authorization=require(script.Parent.AdminAuthorization)
local Economy=require(Servers.VacuumRuntime.EconomyService)
local Inventory=require(Servers.VacuumRuntime.VacuumInventory)
local Equipment=require(Servers.VacuumRuntime.EquipmentService)
local Cosmetics=require(Servers.VacuumRuntime.CosmeticService)
local CosmeticDefinitions=require(Replicated.DustfallVacuum.CosmeticDefinitions)
local EquipmentDefinitions=require(Replicated.DustfallVacuum.EquipmentDefinitions)
local Levels=require(Replicated.DustfallVacuum.LevelConfig)
local Events=require(Servers.EventRuntime.LunarEventService)
local EventDefinitions=require(Replicated.DustfallEvents.EventDefinitions)
local Base=require(Servers.BaseRuntime.BaseConstructionService)
local Robots=require(Servers.BaseRuntime.RobotService)
local BaseConfig=require(Replicated.DustfallBase.BaseConfig)
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Surface=require(Replicated.DustfallMoon.PlanetSurfaceUtilities)
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Statistics=require(Servers.DustRuntime.CleaningStatisticsService)
local Service={}
local pending,last,history,replies,previous={},{},{},{},{}
local Registry={}
local function integer(value,limit)
 return type(value)=="number" and value==value and value%1==0 and value>=0 and value<=limit
end
local function shape(args,keys)
 if type(args)~="table" then return false end
 for key,value in args do
  if not keys[key] or typeof(value)=="Instance" or type(value)=="table" then return false end
 end
 return true
end
local function noArgs(args) return shape(args,{}) end
local function numberArg(args,limit)
 return shape(args,{Amount=true}) and integer(args.Amount,limit)
end
local function eventArg(args)
 return shape(args,{EventId=true}) and type(args.EventId)=="string" and EventDefinitions.ById[args.EventId]~=nil
end
local function equipmentArg(args)
 local item=shape(args,{EquipmentId=true}) and EquipmentDefinitions.ById[args.EquipmentId]
 return item~=nil and item.Premium~=true
end
local function baseArg(args)
 if not shape(args,{BuildingId=true}) then return false end
 for _,item in BaseConfig.Buildings do if item.Id==args.BuildingId then return true end end
 return false
end
local function register(id,category,validate,confirm,execute)
 Registry[id]={Id=id,Permission="Owner",Category=category,Validate=validate,Confirm=confirm,Execute=execute}
end
local function audit(player,command,args,ok,code,balance)
 local list=history[player] or {};history[player]=list
 table.insert(list,1,{Command=command,Arguments=tostring(args and (args.Amount or args.EventId or args.EquipmentId or args.BuildingId or args.Destination) or ""),
  Time=os.time(),UserId=player.UserId,Success=ok,Result=code,Balance=balance})
 while #list>Config.MaxAuditEntries do table.remove(list) end
end
local function status(player)
 local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
 local location=root and Regions.sample((root.Position-Planet.Center).Unit)
 local equipment=Economy.equipment(player)
 local base=Economy.base(player)
 local robot=Economy.robots(player)
 local event=Events.admin(player,"Status")
 return {UserId=player.UserId,Level=Economy.progression(player).level,TotalXP=player:GetAttribute("TotalXP") or 0,
  Coins=player:GetAttribute("Coins") or 0,Dust=player:GetAttribute("Dust") or 0,Capacity=player:GetAttribute("DustCapacity") or 0,
  Equipped=player:GetAttribute("EquippedVacuumId") or "MK1",Owned=equipment and equipment.owned or {},
  Region=location and Regions.Definitions[location].Name or "Unavailable",Position=root and root.Position or nil,
  CleanScore=player:GetAttribute("CleanScore") or 0,MoonCleanliness=player:GetAttribute("MoonCleaningPercent") or 0,
  Base=base and base.purchased or {},RobotOwned=robot and robot.owned.R1~=nil or false,
  RobotCargo=player:GetAttribute("RobotCargo") or 0,RobotActivity=player:GetAttribute("RobotActivity") or "Unavailable",
  ProfileReady=Economy.ready(player),SaveStatus=player:GetAttribute("SaveStatus") or "Unknown",LastSavedAt=player:GetAttribute("LastSavedAt"),
  Event=event,JobId=game.JobId,PlaceId=game.PlaceId,Studio=RunService:IsStudio(),MoonCenter=Planet.Center,MoonRadius=Planet.Radius,
  AutosaveSeconds=require(Replicated.DustfallVacuum.EconomyConfig).AutosaveSeconds}
end
register("Status","Read",noArgs,false,function(player) return status(player) end)
register("Audit","Read",noArgs,false,function(player) return table.clone(history[player] or {}) end)
register("EventsList","Read",noArgs,false,function()
 local result={}
 for _,item in EventDefinitions.Ordered do
  table.insert(result,{Id=item.Id,Name=item.Name,Region=if item.Rarity=="Legendary" then "Moon-wide" else Regions.Definitions[item.Region].Name,
   Rarity=item.Rarity,Duration=item.Duration,MinLevel=item.MinLevel,Coins=item.Coins,XP=item.XP})
 end
 return result
end)
register("EventStatus","Read",noArgs,false,function(player) return Events.admin(player,"Status") end)
for command,action in {EventStart="Start",EventStartNear="StartNear",EventWarning="Warn",EventQueue="Queue"} do
 register(command,"Event",eventArg,false,function(player,args) return Events.admin(player,action,args.EventId) end)
end
register("EventStop","Event",noArgs,true,function(player) return Events.admin(player,"Stop") end)
register("EventPause","Event",noArgs,false,function(player) return Events.admin(player,"Pause") end)
register("EventResume","Event",noArgs,false,function(player) return Events.admin(player,"Resume") end)
register("EventReset","Event",noArgs,true,function(player) return Events.admin(player,"Reset") end)
register("EventTimer","Event",function(args)
 return shape(args,{EventId=true,Seconds=true}) and EventDefinitions.ById[args.EventId]~=nil and integer(args.Seconds,1800) and args.Seconds>=30
end,false,function(player,args) return Events.admin(player,"Timer",args.EventId,args.Seconds) end)
for command,kind in {CoinsAdd="CoinsAdd",CoinsSet="CoinsSet",CoinsRemove="CoinsRemove"} do
 register(command,"Economy",function(args) return numberArg(args,Config.MaxCoinChange) end,
  function(args) return command=="CoinsSet" or args.Amount>=Config.LargeCoinConfirmation end,
  function(player,args,opId) return Economy.adminAction(player,opId,kind,args.Amount) end)
end
for command,kind in {XPAdd="XPAdd",XPSet="XPSet"} do
 register(command,"Economy",function(args) return numberArg(args,Config.MaxXPChange) end,
  function() return command=="XPSet" end,
  function(player,args,opId) return Economy.adminAction(player,opId,kind,args.Amount) end)
end
register("LevelSet","Economy",function(args) return numberArg(args,Levels.MaxLevel) and args.Amount>=1 end,true,
 function(player,args,opId) return Economy.adminAction(player,opId,"LevelSet",args.Amount) end)
register("DustAdd","Economy",function(args) return numberArg(args,Config.MaxDustChange) end,false,function(player,args)
 local target=(player:GetAttribute("Dust") or 0)+args.Amount
 return Economy.adminDust(player,target)
end)
register("DustFill","Economy",noArgs,false,function(player)
 return Economy.adminDust(player,player:GetAttribute("DustCapacity") or 0)
end)
register("DustClear","Economy",noArgs,true,function(player) return Economy.adminDust(player,0) end)
register("EquipmentStatus","Read",noArgs,false,function(player)
 local result={Owned=Economy.equipment(player).owned,Equipped=player:GetAttribute("EquippedVacuumId"),Definitions={}}
 for _,item in EquipmentDefinitions.Ordered do table.insert(result.Definitions,{Id=item.Id,Name=item.Name,Capacity=item.Capacity,Rate=item.Rate,Radius=item.Radius}) end
 return result
end)
register("CosmeticStatus","Read",noArgs,false,function(player) return Cosmetics.snapshot(player) end)
register("CosmeticEquip","Equipment",function(args)
 return shape(args,{Group=true,Id=true}) and type(args.Id)=="string" and type(args.Group)=="string"
  and CosmeticDefinitions.ById[args.Id]~=nil and CosmeticDefinitions.ById[args.Id].Group==args.Group
end,false,function(player,args) return Cosmetics.equipOwned(player,args.Group,args.Id) end)
register("CosmeticReset","Equipment",function(args)
 if not shape(args,{Group=true}) or type(args.Group)~="string" then return false end
 for _,group in CosmeticDefinitions.Groups do if group==args.Group then return true end end
 return false
end,false,function(player,args) return Cosmetics.equipOwned(player,args.Group,nil) end)
register("EquipmentGrant","Equipment",equipmentArg,true,function(player,args,opId)
 return Economy.adminAction(player,opId,"VacuumGrant",args.EquipmentId)
end)
register("EquipmentEquip","Equipment",equipmentArg,false,function(player,args) return Equipment.adminEquip(player,args.EquipmentId) end)
register("EquipmentRestore","Equipment",noArgs,false,function(player) return Equipment.adminEquip(player,"MK1") end)
register("BaseStatus","Read",noArgs,false,function(player) return Economy.base(player) end)
register("RobotStatus","Read",noArgs,false,function(player)
 return {Ownership=Economy.robots(player),Cargo=player:GetAttribute("RobotCargo"),Battery=player:GetAttribute("RobotBattery"),Activity=player:GetAttribute("RobotActivity")}
end)
register("BaseGrant","Base",baseArg,true,function(player,args,opId)
 return Base.adminBuild(player,args.BuildingId,opId)
end)
register("RobotGrant","Base",function(args) return shape(args,{RobotId=true}) and args.RobotId=="R1" end,true,function(player,args,opId)
 local result,reason=Economy.adminAction(player,opId,"RobotGrant",args.RobotId)
 if not result then return nil,reason end
 local refreshed,refreshReason=Robots.adminRefresh(player)
 if not refreshed then return nil,"SavedButModelPending:"..tostring(refreshReason) end
 return result
end)
register("RobotRecall","Base",noArgs,false,function(player) return Robots.adminRecall(player) end)
local destinations={Base=true,Starter=true,DustPlains=true,CraterFields=true,MeteorHighlands=true,DarkSide=true,Event=true,Previous=true}
register("Teleport","World",function(args) return shape(args,{Destination=true}) and destinations[args.Destination]==true end,false,function(player,args)
 if player:GetAttribute("CleaningReady")~=true then return nil,"MoonNotReady" end
 local character=player.Character
 local root=character and character:FindFirstChild("HumanoidRootPart")
 local humanoid=character and character:FindFirstChildOfClass("Humanoid")
 if not root or not humanoid or humanoid.Health<=0 then return nil,"CharacterUnavailable" end
 local destination=args.Destination
 local direction
 if destination=="Previous" then direction=previous[player]
 elseif destination=="Base" then
  local plot=Base.plots[player]
  if not plot or not plot.frame then return nil,"BaseUnavailable" end
  direction=(plot.frame:PointToWorldSpace(Vector3.new(0,0,-24))-Planet.Center).Unit
 elseif destination=="Event" then
  local event=Events.snapshot(player)
  if event.Phase~="ACTIVE" and event.Phase~="WARNING" then return nil,"EventUnavailable" end
  direction=(event.Position-Planet.Center).Unit
 else
  local index=({Starter=1,DustPlains=2,CraterFields=3,MeteorHighlands=4,DarkSide=5})[destination]
  direction=Regions.Definitions[index].Direction
 end
 if not direction then return nil,"PreviousUnavailable" end
 local hit=Surface.raycast(direction)
 if not hit or hit.Instance~=workspace.Terrain or hit.Normal:Dot(direction)<.72 then return nil,"UnsafeDestination" end
 local old=(root.Position-Planet.Center).Unit
 local offset=Surface.characterOffset(character,root,humanoid)+1.5
 root.CFrame=Surface.frame(hit.Position+hit.Normal*offset,hit.Normal,root.CFrame.LookVector)
 root.AssemblyLinearVelocity=Vector3.zero
 previous[player]=old
 return {Destination=destination,Position=root.Position,Region=Regions.Definitions[Regions.sample(direction)].Name}
end)
register("WorldStatus","Read",noArgs,false,function(player)
 local summary=Statistics.summary(player,false)
 if not summary then return nil,"CleaningNotReady" end
 local result=status(player)
 result.Regions={}
 for index,definition in Regions.Definitions do result.Regions[index]={Name=definition.Name,Percent=summary.Regions[index]/summary.Totals[index]*100} end
 result.EventDeposits=0
 for _,site in result.Event.Sites or {} do result.EventDeposits+=site.Remaining end
 return result
end)
register("SafeSave","Save",noArgs,false,function(player)
 local saved,reason=Economy.save(player)
 if not saved then return nil,reason or "SaveFailed" end
 return {Saved=true,LastSavedAt=player:GetAttribute("LastSavedAt")}
end)

local function authorized(player)
 return player.Parent==Players and Authorization.allowed(player,RunService:IsStudio())
end
function Service.dispatch(player,request)
 if type(request)~="table" or typeof(request)=="Instance" then return {ok=false,code="Malformed"} end
 if request.Command=="Capability" then return {ok=true,authorized=authorized(player)} end
 if not authorized(player) then return {ok=false,code="Unauthorized"} end
 if not Economy.ready(player) then return {ok=false,code="ProfileUnavailable"} end
 local command,args,requestId=request.Command,request.Args,request.RequestId
 local definition=type(command)=="string" and Registry[command]
 if not definition or not definition.Validate(args) then return {ok=false,code="InvalidCommand"} end
 if type(requestId)~="string" or #requestId<8 or #requestId>64 or not requestId:match("^[%w%-]+$") then return {ok=false,code="InvalidRequestId"} end
 local cached=replies[player] and replies[player][requestId]
 if cached then return cached end
 local now=os.clock()
 local category=definition.Category
 local previousAt=last[player] and last[player][category] or -math.huge
 local interval=if category=="Save" then 15 else Config.MinCommandInterval
 if request.ConfirmToken==nil and now-previousAt<interval then return {ok=false,code="RateLimited"} end
 last[player]=last[player] or {};last[player][category]=now
 local confirm=if type(definition.Confirm)=="function" then definition.Confirm(args) else definition.Confirm
 if confirm then
  local entry=pending[player]
  if not entry or entry.requestId~=requestId or entry.command~=command then
   local token=Http:GenerateGUID(false)
   pending[player]={token=token,requestId=requestId,command=command,args=table.clone(args),expires=now+Config.ConfirmationSeconds}
   return {ok=false,code="ConfirmationRequired",token=token,command=command,summary=command.." "..tostring(args.Amount or args.EventId or args.EquipmentId or args.BuildingId or args.RobotId or "")}
  end
  if request.ConfirmToken~=entry.token or now>entry.expires then return {ok=false,code="ConfirmationRequired"} end
  pending[player]=nil -- Consume before any yielding DataStore operation.
  args=entry.args
 elseif request.ConfirmToken~=nil then return {ok=false,code="UnexpectedConfirmation"} end
 local opId=tostring(player.UserId)..":"..requestId
 local ok,result,reason=pcall(definition.Execute,player,args,opId)
 local success=ok and result~=nil and result~=false
 local response={ok=success,code=if success then "OK" elseif ok then tostring(reason or "Unavailable") else "ServerError",data=if success then result else nil}
 if not ok then warn("Dustfall admin command "..command.." failed: "..tostring(result)) end
 replies[player]=replies[player] or {}
 if success then
  replies[player][requestId]=response
  local count=0;for _ in replies[player] do count+=1 end
  if count>64 then replies[player]={} end
 end
 if category~="Read" then audit(player,command,args,success,response.code,player:GetAttribute("Coins")) end
 return response
end
function Service.start(remote)
 remote.OnServerInvoke=function(player,request) return Service.dispatch(player,request) end
 Events.start()
 Players.PlayerRemoving:Connect(function(player)
  pending[player],last[player],history[player],replies[player],previous[player]=nil,nil,nil,nil,nil
 end)
end
Service.Registry=Registry
return Service
