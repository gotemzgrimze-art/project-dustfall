local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local Http=game:GetService("HttpService")
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Craters=require(Replicated.DustfallMoon.CraterGenerator)
local Surface=require(Replicated.DustfallMoon.PlanetSurfaceUtilities)
local Definitions=require(Replicated.DustfallEvents.EventDefinitions)
local Selector=require(Replicated.DustfallEvents.EventSelector)
local EventDust=require(Replicated.DustfallEvents.EventDustState)
local Economy=require(game:GetService("ServerScriptService").VacuumRuntime.EconomyService)
local Service={}
local rng=Random.new()
local states={}
local cooldowns={}
local schedules={}
local started=false
local folder=Instance.new("Folder")
folder.Name="DustfallEventWorld"
folder.Parent=workspace
local remote=Instance.new("RemoteEvent")
remote.Name="EventState"
remote.Parent=Replicated.DustfallEvents

local rarityColor={Common=Color3.fromRGB(96,195,177),Uncommon=Color3.fromRGB(91,162,230),Rare=Color3.fromRGB(184,116,230),Legendary=Color3.fromRGB(255,207,110)}
local function random() return rng:NextNumber() end
local function worldReady(player)
 local moon=workspace:FindFirstChild("DustfallMoonWorld")
 return player.Parent==Players and Economy.ready(player) and player:GetAttribute("CleaningReady")==true and moon and moon:GetAttribute("Ready")==true
end
local function ownerRoot(player)
 local character=player.Character
 local humanoid=character and character:FindFirstChildOfClass("Humanoid")
 return if humanoid and humanoid.Health>0 then character:FindFirstChild("HumanoidRootPart") else nil
end
local function view(state)
 if not state then return {Phase="WAITING"} end
 local d=state.definition
 local coins,xp=d.Coins,d.XP
 if state.expired then
  if d.Id=="FragmentShower" then coins,xp=1500,600 end
  if d.Id=="GreatMeteorStorm" then coins,xp=4500,1800 end
  if d.Id=="EclipseAnomaly" then coins,xp=7000,2800 end
 end
 local sites={}
 for _,site in state.sites do table.insert(sites,{Id=site.id,Position=site.position,Region=site.region,Remaining=site.remaining,Total=site.total,Recovered=site.recovered}) end
 return {Phase=state.phase,Id=state.id,EventId=d.Id,Name=d.Name,Rarity=d.Rarity,Region=d.Region,
  RegionName=if d.Rarity=="Legendary" then "Moon-wide" else Regions.Definitions[d.Region].Name,Objective=d.Objective,
  EndsAt=state.endsAt,StartsAt=state.startsAt,Coins=coins,XP=xp,Total=d.Dust,
  Cleaned=state.cleaned,Recovered=state.recovered,RequiredSites=if d.Objective=="Interact" then 1 else d.Sites,Position=state.position,Sites=sites}
end
local function notify(state,force)
 local now=os.clock()
 if not force and now-(state.lastNotice or 0)<0.4 then return end
 state.lastNotice=now
 if state.player.Parent==Players then remote:FireClient(state.player,view(state)) end
end
local function blocked(point,player)
 local root=ownerRoot(player)
 if root and (root.Position-point).Magnitude<18 then return true end
 local moon=workspace:FindFirstChild("DustfallMoonWorld")
 local geology=moon and moon:FindFirstChild("Geology")
 if geology then for _,rock in geology:GetChildren() do
  if rock:IsA("BasePart") and (rock.Position-point).Magnitude<math.max(rock.Size.X,rock.Size.Z)*.5+5 then return true end
 end end
 local bases=workspace:FindFirstChild("DustfallBases")
 if bases then
  for _,base in bases:GetChildren() do
   local marker=base:FindFirstChild("FloorCollision",true) or base:FindFirstChild("PressureSurface",true)
   if marker and marker:IsA("BasePart") and (marker.Position-point).Magnitude<75 then return true end
  end
 end
 return false
end
local function safeSurface(direction,region,player)
 if Regions.sample(direction)~=region then return nil end
 local hit=Surface.raycast(direction)
 if not hit or hit.Instance~=workspace.Terrain then return nil end
 if hit.Normal:Dot(direction)<0.74 or blocked(hit.Position,player) then return nil end
 return hit.Position,hit.Normal
end
local function placeSite(player,region,anchor,index,count,existing,craterFloor)
 local up=anchor
 local east=Surface.forward(Vector3.xAxis,up)
 local north=up:Cross(east)
 for attempt=1,Definitions.PlacementAttempts do
  local angle=2*math.pi*((index-1)/count+random()*0.17)
  local radius=if craterFloor then 0.018+random()*.023 elseif count==1 then 0.025+random()*0.07 else 0.045+random()*0.075
  local direction=(anchor+east*math.cos(angle)*radius+north*math.sin(angle)*radius).Unit
  local position,normal=safeSurface(direction,region,player)
  if position then
   local separated=true
   for _,site in existing do if (site.position-position).Magnitude<18 then separated=false;break end end
   if separated then return position,normal end
  end
 end
 return nil
end
local function part(parent,name,shape,size,cf,color,material,alpha)
 local p=Instance.new("Part")
 p.Name=name;p.Shape=shape;p.Size=size;p.CFrame=cf;p.Color=color;p.Material=material or Enum.Material.SmoothPlastic
 p.Transparency=alpha or 0;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false;p.Parent=parent
 return p
end
local WHITE=Color3.fromRGB(232,237,240)
local NAVY=Color3.fromRGB(50,78,100)
local DARK=Color3.fromRGB(37,44,56)
local CYAN=Color3.fromRGB(93,212,208)
local ORANGE=Color3.fromRGB(246,184,93)
local DUST=Color3.fromRGB(152,154,159)
local function buildObject(site,state)
 local m=site.model
 local cf=Surface.frame(site.position+site.normal*1.2,site.normal)
 local id=state.definition.Id
 local rare=state.definition.Rarity=="Rare" or state.definition.Rarity=="Legendary"
 local core=part(m,"EventCore",Enum.PartType.Ball,Vector3.new(3.6,2.4,3.2),cf,if id=="SilverVein" then Color3.fromRGB(184,192,200) elseif id=="AncientCore" then DARK else WHITE)
 local visual=Definitions.Visuals[id]
 if id=="GreatMeteorStorm" and site.index==state.definition.Sites then visual="AncientCore" end
 if (id=="LunarAnomaly" or id=="EclipseAnomaly") and site.index==state.definition.Sites then visual="ResearchBeacon" end
 local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallEventAssets")
 local template=visual and assets and assets:FindFirstChild(visual)
 local imported=template and template:IsA("Model")
 site.model:SetAttribute("VisualTemplate",visual or "FallbackOnly")
 site.model:SetAttribute("ImportedVisual",imported==true)
 if imported then
  local clone=template:Clone()
  clone.Name="Imported"..visual
  clone.Parent=m
  clone:PivotTo(Surface.frame(site.position,site.normal))
  for _,piece in clone:GetDescendants() do
   if piece:IsA("BasePart") then piece.Anchored=true;piece.CanCollide=false;piece.CanTouch=false;piece.CanQuery=false end
  end
  core.Transparency=1
 end
 if id=="DustSurge" or id=="StaticDustDrift" or id=="CraterDustfall" or id=="MineralTremor" or id=="ElectrostaticBloom" then core.Transparency=1 end
 local dome=core
 if not imported then
 for i=1,4 do
  local angle=i*math.pi/2
  local side=cf*CFrame.new(math.cos(angle)*1.65,0,math.sin(angle)*1.4)
  part(m,"Brace"..i,Enum.PartType.Block,Vector3.new(.35,1.5,.55),side,NAVY)
 end
 dome=part(m,"SignalDome",Enum.PartType.Ball,Vector3.new(2,1,2),cf*CFrame.new(0,1.25,0),if rare then ORANGE else CYAN,Enum.Material.Neon,.25)
 part(m,"Antenna",Enum.PartType.Cylinder,Vector3.new(.2,2,.2),cf*CFrame.new(0,2,0),DARK)
 part(m,"AntennaTip",Enum.PartType.Ball,Vector3.new(.5,.5,.5),cf*CFrame.new(0,3,0),rarityColor[state.definition.Rarity],Enum.Material.Neon,.2)
 if id=="LostRover" then
  for x=-1,1,2 do for z=-1,1,2 do
   part(m,"Wheel",Enum.PartType.Cylinder,Vector3.new(.9,.4,.9),cf*CFrame.new(x*2,-.65,z*1.5),DARK)
  end end
 elseif id=="SupplyPod" or id=="MiningSatellite" or id=="ResearchProbe" then
  for x=-1,1,2 do part(m,"Panel",Enum.PartType.Block,Vector3.new(2,.12,1.4),cf*CFrame.new(x*2.7,.25,0),NAVY) end
 elseif rare then
  for i=1,3 do
   part(m,"ImpactFin"..i,Enum.PartType.Block,Vector3.new(1,1.6,1.5),cf*CFrame.Angles(0,i*2*math.pi/3,0)*CFrame.new(0,0,2),NAVY)
  end
 end
 end
 local sign=Instance.new("BillboardGui")
 sign.Name="EventLabel";sign.Size=UDim2.fromOffset(180,42);sign.StudsOffsetWorldSpace=Vector3.new(0,4,0);sign.AlwaysOnTop=true;sign.MaxDistance=180;sign.Adornee=dome;sign.Parent=m
 local text=Instance.new("TextLabel")
 text.Size=UDim2.fromScale(1,1);text.BackgroundTransparency=.3;text.BackgroundColor3=DARK;text.TextColor3=rarityColor[state.definition.Rarity]
 text.TextScaled=true;text.Text=state.definition.Name:upper();text.Font=Enum.Font.GothamBold;text.Parent=sign
 local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,8);corner.Parent=text
 return core
end
local function patch(site,state,index,amount)
 local tangent=Surface.forward(Vector3.xAxis,site.normal)
 local side=site.normal:Cross(tangent)
 local angle=index*2.39996
 local distance=math.sqrt(index)*1.1
 local direction=((site.position-Planet.Center).Unit+(tangent*math.cos(angle)+side*math.sin(angle))*distance/Planet.Radius).Unit
 local hit=Surface.raycast(direction)
 if not hit or Regions.sample(direction)~=site.region then return nil end
 local cf=Surface.frame(hit.Position+hit.Normal*.2,hit.Normal)
 local p=part(site.model,"EventDust",Enum.PartType.Ball,Vector3.new(2.6,.42,2.6),cf,DUST,Enum.Material.Sand,.12)
 p:SetAttribute("ResourceClass","EventDust")
 p:SetAttribute("EventId",state.id)
 p:SetAttribute("Remaining",amount)
 return {part=p,position=hit.Position,remaining=amount,total=amount}
end
local function refreshPatch(patchState)
 if patchState.remaining<=0 then patchState.part:Destroy();return end
 local ratio=patchState.remaining/patchState.total
 patchState.part.Size=Vector3.new(2.6*math.sqrt(ratio),.42,2.6*math.sqrt(ratio))
 patchState.part.Transparency=.12+.6*(1-ratio)
 patchState.part:SetAttribute("Remaining",patchState.remaining)
end
local function cleanup(state)
 if state.model then state.model:Destroy();state.model=nil end
 state.sites={}
 if states[state.player]==state then states[state.player]=nil end
 cooldowns[state.player]=os.clock()+math.max(Definitions.Cooldown,Definitions.Interval)
 if state.player.Parent==Players then remote:FireClient(state.player,{Phase="COOLDOWN",EventId=state.definition.Id}) end
end
local objective
local function grant(state,tier,coins,xp,finish)
 if state.grants[tier] or state.pending[tier] then return end
 if not Economy.queueEventReward(state.player,state.id,state.definition.Id,tier,coins,xp) then
  if state.player.Parent==Players then task.delay(15,function() if states[state.player]==state then grant(state,tier,coins,xp,finish) end end) end
  return
 end
 state.pending[tier]=true
 task.spawn(function()
  local ok=false
  for attempt=1,5 do
   if not Economy.ready(state.player) then break end
   local result,reason=Economy.eventReward(state.player,state.id,state.definition.Id,tier,coins,xp)
   if result then ok=true;break end
   warn("Dustfall event grant retry "..state.definition.Id.." "..tostring(reason))
   task.wait(math.min(8,2^attempt))
  end
  state.pending[tier]=nil
  if ok then
   state.grants[tier]=true
   if state.player.Parent==Players then remote:FireClient(state.player,{Phase="REWARD",Name=state.definition.Name,Rarity=state.definition.Rarity,Coins=coins,XP=xp,Tier=tier}) end
   if finish then state.phase="COMPLETED";notify(state,true);cleanup(state) end
   if not finish then
    if state.expired then cleanup(state) else objective(state) end
   end
  else
   warn("Dustfall event reward remains unconfirmed: "..state.id..":"..tier)
   if states[state.player]==state and state.player.Parent==Players then
    task.delay(15,function() if states[state.player]==state then grant(state,tier,coins,xp,finish) end end)
   end
  end
 end)
end
objective=function(state)
 local definition=state.definition
 if state.phase~="ACTIVE" and state.phase~="REWARD_PENDING" then return end
 if definition.Objective=="Clean" then
  if state.cleaned>=definition.Dust then state.phase="REWARD_PENDING";notify(state,true);grant(state,"Complete",definition.Coins,definition.XP,true) end
  return
 end
 if definition.Objective=="Interact" then
  if state.sites[1].recovered then
   local coins=definition.Coins+(if definition.Id=="SupplyPod" and state.bonus then 250 else 0)
   state.phase="REWARD_PENDING";notify(state,true)
   grant(state,"Complete",coins,definition.XP,true)
  end
  return
 end
 local count=0
 for _,site in state.sites do if site.recovered then count+=1 end end
 state.recovered=count
 if definition.Id=="FragmentShower" and count>=3 and not state.grants.Three then
  grant(state,"Three",1500,600,false)
 end
 if definition.Id=="GreatMeteorStorm" and count>=3 and not state.grants.Three then
  grant(state,"Three",4500,1800,false)
 end
 if definition.Id=="EclipseAnomaly" and count>=5 and not state.grants.Five then
  grant(state,"Five",7000,2800,false)
 end
 if count>=definition.Sites then
  state.phase="REWARD_PENDING";notify(state,true)
  if definition.Id=="FragmentShower" and not state.grants.Three then return end
  if definition.Id=="GreatMeteorStorm" and not state.grants.Three then return end
  if definition.Id=="EclipseAnomaly" and not state.grants.Five then return end
  local coins,xp=definition.Coins,definition.XP
  if definition.Id=="FragmentShower" then coins-=1500;xp-=600 end
  if definition.Id=="GreatMeteorStorm" then coins-=4500;xp-=1800 end
  if definition.Id=="EclipseAnomaly" then coins-=7000;xp-=2800 end
  grant(state,"Complete",coins,xp,true)
 end
end
local function canRecover(state,site)
 if state.definition.Objective~="Recover" or site.remaining>0 or site.recovered then return false end
 local sequential=state.definition.Id=="GhostSignal" or state.definition.Id=="LunarAnomaly" or state.definition.Rarity=="Legendary"
 if sequential then for i=1,site.index-1 do if not state.sites[i].recovered then return false end end end
 return true
end
local function interactionAction(definition,index)
 local id=definition.Id
 if id=="SupplyPod" then return "OPEN POD" end
 if id=="ResearchProbe" or id=="LostRover" then return "RESTORE" end
 if id=="MiningSatellite" or id=="GhostSignal" then return "ACTIVATE" end
 if id=="SilverVein" then return "COLLECT" end
 if id=="LunarAnomaly" then return if index==definition.Sites then "RESEARCH" else "SCAN" end
 if id=="EclipseAnomaly" then return if index==definition.Sites then "STABILIZE" else "SCAN" end
 if id=="GreatMeteorStorm" and index==definition.Sites then return "ACTIVATE" end
 return "RECOVER"
end
local function interact(state,site,player)
 if states[player]~=state or state.phase~="ACTIVE" or player~=state.player or site.remaining>0 or site.recovered then return end
 local root=ownerRoot(player)
 if not root or (root.Position-site.position).Magnitude>13 then return end
 if Economy.progression(player).level<state.definition.MinLevel then return end
 if state.definition.Objective=="Interact" and (site.index~=1 or state.cleaned<state.definition.Dust) then return end
 if state.definition.Objective=="Recover" and not canRecover(state,site) then return end
 site.recovered=true
 state.recovered+=1
 site.prompt.Enabled=false
 site.model:SetAttribute("Recovered",true)
 if state.definition.Objective=="Recover" then
  local nextSite=state.sites[site.index+1]
  if nextSite and nextSite.prompt then nextSite.prompt.Enabled=canRecover(state,nextSite) end
 end
 notify(state,true);objective(state)
end
local function create(player,definition,nearPlayer)
 local anchor=Regions.Definitions[definition.Region].Direction
 local root=ownerRoot(player)
 if nearPlayer then
  if not root then return nil end
  local nearby=(root.Position-Planet.Center).Unit
  if Regions.sample(nearby)~=definition.Region then return nil end
  anchor=nearby
 elseif definition.Region==1 and root then
  local nearby=(root.Position-Planet.Center).Unit
  if Regions.sample(nearby)==1 then anchor=nearby end
 end
 if not nearPlayer and definition.Region==3 and definition.Rarity~="Legendary" then
  local candidates={}
  for _,crater in Craters.List do
   if crater.Angle>=.085 and Regions.sample(crater.Direction)==3 then table.insert(candidates,crater) end
  end
  if #candidates>0 then anchor=candidates[rng:NextInteger(1,#candidates)].Direction end
 end
 local state={player=player,definition=definition,id=Http:GenerateGUID(false),phase="WARNING",sites={},cleaned=0,recovered=0,grants={},pending={}}
 state.bonus=definition.Id=="SupplyPod" and random()<0.1
 local model=Instance.new("Model")
 model.Name="LunarEvent_"..definition.Id
 model:SetAttribute("OwnerUserId",player.UserId)
 model:SetAttribute("Rarity",definition.Rarity)
 model:SetAttribute("EventName",definition.Name)
 model:SetAttribute("Objective",definition.Objective)
 model.Parent=folder
 state.model=model
 for index=1,definition.Sites do
  local siteRegion=definition.Region
  if definition.Id=="GreatMeteorStorm" then siteRegion=({1,2,3,3})[index] end
  if definition.Id=="EclipseAnomaly" then siteRegion=({1,2,3,4,5,5})[index] end
  local siteAnchor=if siteRegion==definition.Region then anchor else Regions.Definitions[siteRegion].Direction
  local position,normal=placeSite(player,siteRegion,siteAnchor,index,definition.Sites,state.sites,definition.Id=="CraterDustfall")
  if not position then model:Destroy();return nil end
  local siteModel=Instance.new("Model");siteModel.Name="Site"..index;siteModel.Parent=model
  siteModel:SetAttribute("SiteIndex",index)
  local site={id=state.id..":"..index,index=index,region=siteRegion,position=position,normal=normal,model=siteModel,patches={},remaining=0,total=0,recovered=false}
  table.insert(state.sites,site)
  local core=buildObject(site,state)
  siteModel.PrimaryPart=core
  local particles=Instance.new("ParticleEmitter")
  particles.Name="EventSignalParticles";particles.Enabled=false
  particles.Rate=if definition.Rarity=="Common" then 2 elseif definition.Rarity=="Legendary" then 6 else 4
  particles.Lifetime=NumberRange.new(.4,.9);particles.Speed=NumberRange.new(.2,.8)
  particles.Size=NumberSequence.new(.13)
  particles.Color=ColorSequence.new(rarityColor[definition.Rarity])
  particles.LightEmission=.12
  particles.Parent=core
  site.particles=particles
  if definition.Rarity=="Rare" or definition.Rarity=="Legendary" then
   local light=Instance.new("PointLight")
   light.Color=rarityColor[definition.Rarity];light.Range=8;light.Brightness=.35;light.Enabled=false;light.Parent=core
   site.light=light
  end
  local allocated=math.floor(definition.Dust/definition.Sites)+(if index<=definition.Dust%definition.Sites then 1 else 0)
  local count=math.ceil(allocated/10)
  for j=1,count do
   local amount=math.min(10,allocated-(j-1)*10)
   local dustPatch=patch(site,state,j,amount)
   if dustPatch then table.insert(site.patches,dustPatch);site.remaining+=amount;site.total+=amount end
  end
  if site.total~=allocated then model:Destroy();return nil end
  siteModel:SetAttribute("Remaining",site.remaining)
  if definition.Objective=="Recover" or definition.Objective=="Interact" and index==1 then
   local prompt=Instance.new("ProximityPrompt")
   prompt.Name="EventInteraction";prompt.ActionText=interactionAction(definition,index)
   prompt.ObjectText=definition.Name;prompt.KeyboardKeyCode=Enum.KeyCode.E;prompt.MaxActivationDistance=10
   prompt.RequiresLineOfSight=true;prompt.Enabled=false;prompt.Parent=core
   prompt.Triggered:Connect(function(actor) interact(state,site,actor) end)
   site.prompt=prompt
  end
  -- The warning is a navigation announcement. Its physical dust and prop
  -- appear only when the event actually becomes active.
  site.hidden={}
  for _,piece in siteModel:GetDescendants() do
   if piece:IsA("BasePart") then site.hidden[piece]=piece.Transparency;piece.Transparency=1 end
  end
 end
 state.position=state.sites[1].position
 model:SetAttribute("MapPosition",state.position)
 state.startsAt=os.time()+Definitions.Warning
 states[player]=state
 notify(state,true)
 return state
end
function Service.collect(player,origin,hitPosition,radius,limit,forward)
 local state=states[player]
 if not state or state.phase~="ACTIVE" or limit<=0 or not Economy.ready(player) then return 0,nil end
 if Economy.progression(player).level<state.definition.MinLevel then return 0,nil end
 local best,bestSite,bestDistance
 for _,site in state.sites do
  for _,item in site.patches do
   if item.remaining>0 then
    local delta=item.position-origin
    local distance=delta.Magnitude
    if distance<=radius+0.4 and (item.position-hitPosition).Magnitude<=radius+1 and delta:Dot(forward)>=-0.3
      and (not bestDistance or distance<bestDistance) then best,bestSite,bestDistance=item,site,distance end
   end
  end
 end
 if not best then return 0,nil end
 local amount=EventDust.take(state,bestSite,best,limit)
 bestSite.model:SetAttribute("Remaining",bestSite.remaining)
 refreshPatch(best)
 if bestSite.remaining==0 and bestSite.prompt and state.definition.Objective=="Recover" then bestSite.prompt.Enabled=canRecover(state,bestSite) end
 if state.cleaned>=state.definition.Dust and state.definition.Objective=="Interact" then state.sites[1].prompt.Enabled=true end
 notify(state,false)
 return amount,state
end
function Service.confirmCollected(player,amount,state)
 if amount<=0 or not state or state.player~=player then return end
 objective(state)
end
function Service.snapshot(player) return view(states[player]) end
local function schedule(player)
 local current=schedules[player]
 if not current then current={nextAt=os.clock()+Definitions.Interval,paused=false};schedules[player]=current end
 return current
end
local function activate(state)
 state.phase="ACTIVE";state.endsAt=os.time()+state.definition.Duration
 for _,site in state.sites do
  for piece,transparency in site.hidden or {} do if piece.Parent then piece.Transparency=transparency end end
  site.hidden=nil
  site.particles.Enabled=true
  if site.light then site.light.Enabled=true end
 end
 notify(state,true)
end
-- Only server code may call these methods. AdminCommandService performs the
-- owner UserId check before invoking them; no event-control Remote is exposed.
function Service.admin(player,action,id,value)
 local plan=schedule(player)
 if action=="Status" then
  local result=view(states[player]);result.Paused=plan.paused;result.Queued=plan.queued
  result.NextEvaluation=plan.nextAt;return result
 end
 if action=="Pause" then plan.paused=true;return Service.admin(player,"Status") end
 if action=="Resume" then plan.paused=false;return Service.admin(player,"Status") end
 if action=="Reset" then
  plan.paused=false;plan.queued=nil;plan.nextAt=os.clock()+Definitions.Interval
  return Service.admin(player,"Status")
 end
 if action=="Stop" then
  local state=states[player]
  if not state then return nil,"NoActiveEvent" end
  if state.phase=="REWARD_PENDING" then return nil,"RewardPending" end
  state.phase="EXPIRED";notify(state,true);cleanup(state)
  plan.nextAt=os.clock()+Definitions.Interval
  return Service.admin(player,"Status")
 end
 local definition=Definitions.ById[id]
 if not definition then return nil,"UnknownEvent" end
 if not worldReady(player) then return nil,"WorldNotReady" end
 if Economy.progression(player).level<definition.MinLevel then return nil,"LevelRequired" end
 if action=="Queue" then plan.queued=id;return Service.admin(player,"Status") end
 if action=="Timer" then
  local state=states[player]
  if not state or state.definition.Id~=id or state.phase~="ACTIVE" then return nil,"NoActiveEvent" end
  if type(value)~="number" or value%1~=0 or value<30 or value>1800 then return nil,"InvalidTimer" end
  state.endsAt=os.time()+value;notify(state,true);return Service.admin(player,"Status")
 end
 if action~="Start" and action~="Warn" and action~="StartNear" then return nil,"UnknownAction" end
 if states[player] then return nil,"EventAlreadyActive" end
 local ok,state=pcall(create,player,definition,action=="StartNear")
 if not ok then warn("Dustfall manual event placement failed: "..tostring(state));return nil,"PlacementFailed" end
 if not state then return nil,"PlacementFailed" end
 plan.previous=id;plan.nextAt=math.huge
 if action~="Warn" then activate(state) end
 return Service.admin(player,"Status")
end
function Service.start()
 if started then return end
 started=true
 Players.PlayerRemoving:Connect(function(player)
  local state=states[player]
  if state then cleanup(state) end
  cooldowns[player]=nil
  schedules[player]=nil
 end)
 local function run(player)
  task.spawn(function()
   local plan=schedule(player)
   while player.Parent==Players do
    task.wait(1)
    if not worldReady(player) then plan.nextAt=os.clock()+Definitions.Interval;continue end
    local state=states[player]
    if state then
     if state.phase=="WARNING" and os.time()>=state.startsAt then
      activate(state)
     elseif state.phase=="ACTIVE" and os.time()>=state.endsAt then
      state.expired=true
      local partial=state.definition.Id=="FragmentShower" and state.recovered>=3 and not state.grants.Three
       or state.definition.Id=="GreatMeteorStorm" and state.recovered>=3 and not state.grants.Three
       or state.definition.Id=="EclipseAnomaly" and state.recovered>=5 and not state.grants.Five
      if partial then
       state.phase="REWARD_PENDING";notify(state,true)
      else
       state.phase="EXPIRED";notify(state,true);cleanup(state)
      end
      plan.nextAt=os.clock()+Definitions.Interval
     end
    elseif not plan.paused and os.clock()>=math.max(plan.nextAt==math.huge and (cooldowns[player] or math.huge) or plan.nextAt,cooldowns[player] or 0) then
     local definition=if plan.queued then Definitions.ById[plan.queued] else Selector.choose(Economy.progression(player).level,plan.previous,random)
     if definition and Economy.progression(player).level<definition.MinLevel then definition=nil;plan.queued=nil end
     if definition then
      local ok,created=pcall(create,player,definition)
      if not ok then
       warn("Dustfall event placement failed for "..definition.Id..": "..tostring(created))
       for _,orphan in folder:GetChildren() do
        if orphan:GetAttribute("OwnerUserId")==player.UserId and not states[player] then orphan:Destroy() end
       end
       created=nil
      end
      if created then plan.previous=definition.Id;plan.queued=nil;plan.nextAt=math.huge else plan.nextAt=os.clock()+60 end
     else plan.nextAt=os.clock()+60 end
    end
    if state and state.phase=="COMPLETED" then plan.nextAt=os.clock()+Definitions.Interval end
   end
  end)
 end
 Players.PlayerAdded:Connect(run)
 for _,player in Players:GetPlayers() do run(player) end
end
return Service
