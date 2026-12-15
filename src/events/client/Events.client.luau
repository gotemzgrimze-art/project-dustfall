local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local TweenService=game:GetService("TweenService")
local Debris=game:GetService("Debris")
local player=Players.LocalPlayer
local moonRuntime=player:WaitForChild("PlayerScripts"):WaitForChild("MoonRuntime")
local Glass=require(moonRuntime:WaitForChild("GlassComponents"))
local Theme=require(moonRuntime:WaitForChild("LiquidGlassTheme"))
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local remote=Replicated:WaitForChild("DustfallEvents"):WaitForChild("EventState")
local gui=player:WaitForChild("PlayerGui"):WaitForChild("MoonExplorationHUD")
local root=gui:WaitForChild("SafeArea")
local panel=Glass.panel(root,"LunarEventTracker",UDim2.fromOffset(240,130),UDim2.new(1,-20,0,110))
panel.AnchorPoint=Vector2.new(1,0)
panel.Visible=false
local icons=require(moonRuntime.HUDIcons)
icons.draw(panel,"Events",18,UDim2.fromOffset(8,9),Theme.Colors.Coins)
local title=Glass.text(panel,"EventTitle","",UDim2.new(1,-62,0,32),UDim2.fromOffset(30,2),12,Theme.Colors.White)
title.TextWrapped=true
local detail=Glass.text(panel,"EventDetail","",UDim2.new(1,-24,0,22),UDim2.fromOffset(12,29),11,Theme.Colors.Secondary)
local countLabel=Glass.text(panel,"EventCount","",UDim2.new(1,-24,0,18),UDim2.fromOffset(12,51),10,Theme.Colors.White)
local progress=Glass.progress(panel,"EventProgress",UDim2.fromOffset(12,72),UDim2.new(1,-24,0,7))
local reward=Glass.text(panel,"EventReward","",UDim2.new(1,-24,0,18),UDim2.fromOffset(12,83),10,Theme.Colors.Coins)
local timer=Glass.text(panel,"EventTimer","",UDim2.new(.55,-12,0,18),UDim2.fromOffset(12,105),10,Theme.Colors.Secondary)
local waypoint=Glass.button(panel,"EventWaypoint","SET WAYPOINT",UDim2.new(.43,-8,0,24),UDim2.new(.57,0,0,101),Theme.Colors.Cyan)
waypoint.TextSize=10
local collapse=Glass.button(panel,"CollapseEvent","−",UDim2.fromOffset(23,23),UDim2.new(1,-29,0,6))
collapse.TextSize=13
local state
local folded=false
local color={Common=Color3.fromRGB(96,195,177),Uncommon=Color3.fromRGB(91,162,230),Rare=Color3.fromRGB(184,116,230),Legendary=Theme.Colors.Coins}
local presentedId
local function surfaceAxes(position)
 local up=(position-Planet.Center).Unit
 local tangent=up:Cross(Vector3.yAxis)
 if tangent.Magnitude<.1 then tangent=up:Cross(Vector3.xAxis) end
 return up,tangent.Unit
end
local function effectPart(position,size,tint)
 local piece=Instance.new("Part")
 piece.Shape=Enum.PartType.Ball;piece.Size=size;piece.Position=position
 piece.Material=Enum.Material.Neon;piece.Color=tint;piece.Transparency=.35
 piece.Anchored=true;piece.CanCollide=false;piece.CanTouch=false;piece.CanQuery=false;piece.CastShadow=false
 piece.Parent=workspace
 return piece
end
local function pulse(position,tint,diameter)
 local up,tangent=surfaceAxes(position)
 local ring=effectPart(position+up*.45,Vector3.new(2,.12,2),tint)
 ring.CFrame=CFrame.fromMatrix(ring.Position,tangent,up)
 TweenService:Create(ring,TweenInfo.new(1.2,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),
  {Size=Vector3.new(diameter,.12,diameter),Transparency=1}):Play()
 Debris:AddItem(ring,1.3)
end
local function arrival(position,tint,pod,eventId)
 local up,tangent=surfaceAxes(position)
 local start=position+up*(if pod then 19 else 25)+tangent*9
 local piece=effectPart(start,if pod then Vector3.new(2.4,3.1,2.4) else Vector3.new(1.5,1.5,1.5),tint)
 local front=Instance.new("Attachment");front.Position=Vector3.new(0,0,.5);front.Parent=piece
 local back=Instance.new("Attachment");back.Position=Vector3.new(0,0,-.5);back.Parent=piece
 local trail=Instance.new("Trail")
 trail.Attachment0=front;trail.Attachment1=back;trail.Lifetime=.27;trail.MinLength=.1
 trail.Color=ColorSequence.new(tint);trail.Transparency=NumberSequence.new(.25)
 trail.Parent=piece
 TweenService:Create(piece,TweenInfo.new(1.25,Enum.EasingStyle.Quad,Enum.EasingDirection.In),
  {Position=position+up*1.5,Transparency=.7}):Play()
 Debris:AddItem(piece,1.35)
 task.delay(1.2,function()
  if state and state.Id==eventId and state.Phase=="ACTIVE" then
   pulse(position,tint,if pod then 8 else 11)
   if not pod then
    local hud=require(moonRuntime.LiquidGlassHUD).get()
    if hud.audio then hud.audio.play("Meteor_Impact") end
   end
  end
 end)
end
local function presentArrival(incoming)
 local id=incoming.EventId
 local impact=id=="GoldenMicrometeor" or id=="FragmentShower" or id=="GreatMeteorStorm"
 local drop=id=="SupplyPod" or id=="MiningSatellite"
 local prefs=Theme.preferences()
 if prefs.reducedMotion then return end
 local quality=prefs.quality
 for index,site in incoming.Sites or {} do
  if quality=="Low" and index>1 then break end
  if impact and quality~="Low" then arrival(site.Position,color[incoming.Rarity] or Theme.Colors.Coins,false,incoming.Id)
  elseif drop and quality~="Low" then arrival(site.Position,Theme.Colors.Warning,true,incoming.Id)
  elseif id=="LunarAnomaly" or id=="EclipseAnomaly" or id=="ElectrostaticBloom" or id=="GhostSignal" then
   pulse(site.Position,color[incoming.Rarity] or Theme.Colors.Cyan,10)
  end
 end
end
local function active()
 return state and (state.Phase=="WARNING" or state.Phase=="ACTIVE" or state.Phase=="REWARD_PENDING")
end
local function render()
 panel.Visible=active()==true
 if not panel.Visible then return end
 local small=root.AbsoluteSize.X<570
 panel.Size=UDim2.fromOffset(if small then 202 else 240,if folded then 36 else 130)
 panel.Position=UDim2.new(1,if small then -8 else -20,0,if small then 116 else 110)
 title.Text=state.Name:upper()
 title.TextColor3=Theme.Colors.White
 title.Size=UDim2.new(1,-62,0,32)
 detail.Visible=not folded;countLabel.Visible=not folded;reward.Visible=not folded;timer.Visible=not folded;waypoint.Visible=not folded
 local remaining=math.max(0,(if state.Phase=="WARNING" then state.StartsAt else state.EndsAt or 0)-workspace:GetServerTimeNow())
 timer.Text=if state.Phase=="REWARD_PENDING" then "SAVING REWARD…" else (if state.Phase=="WARNING" then "STARTS " else "ENDS ")..string.format("%d:%02d",math.floor(remaining/60),math.floor(remaining)%60)
 local recovered=state.Recovered or 0
 detail.Text=state.Rarity:upper().." · "..(state.RegionName or Regions.Definitions[state.Region].Name):upper()
 local cleared=0
 for _,site in state.Sites or {} do if site.Remaining==0 then cleared+=1 end end
 local action=if state.Objective=="Clean" then "CLEAN" elseif state.Objective=="Recover" then "RECOVER" else "CLEAN + E"
 countLabel.Text=string.format("%s · %d/%d DUST%s",action,state.Cleaned or 0,state.Total or 0,
  if #state.Sites>1 then " · "..(if state.Objective=="Recover" then recovered else cleared).."/"..#state.Sites else "")
 reward.Text=(if state.Phase=="REWARD_PENDING" then "CONFIRMING · " else "REWARD · ").."+"..state.Coins.." COINS · +"..state.XP.." XP"
 progress((state.Cleaned or 0)/math.max(1,state.Total or 1),false)
 local track=panel:FindFirstChild("EventProgress")
 if track then track.Visible=not folded end
end
collapse.Activated:Connect(function() folded=not folded;collapse.Text=if folded then "+" else "−";render() end)
waypoint.Activated:Connect(function()
 if not active() then return end
 local target=state.Position
 for _,site in state.Sites or {} do if not site.Recovered then target=site.Position;break end end
 local hud=require(moonRuntime.LiquidGlassHUD).get()
 if hud.map and target then hud.map.waypoint:set(state.Name,target);hud:notifyBase("EVENT WAYPOINT SET · "..state.Name);hud:refresh() end
end)
remote.OnClientEvent:Connect(function(incoming)
 if incoming.Phase=="REWARD" then
  local hud=require(moonRuntime.LiquidGlassHUD).get()
  if hud.audio and incoming.Rarity=="Rare" then hud.audio.play("Rare_Discovery") end
  hud:notifyBase("LUNAR EVENT · "..incoming.Name:upper().." · "..(if incoming.Tier=="Complete" then "COMPLETE" else "PARTIAL REWARD"))
  hud:notifySale("+"..incoming.Coins.." COINS · +"..incoming.XP.." XP",true)
  return
 end
 state=incoming
 if incoming.Phase=="WARNING" then
  local hud=require(moonRuntime.LiquidGlassHUD).get()
  if hud.audio then hud.audio.play(if incoming.Rarity=="Legendary" then "Legendary_Announcement" else "Event_Warning") end
  hud:notifyBase("LUNAR EVENT DETECTED · "..incoming.Name:upper())
 elseif incoming.Phase=="ACTIVE" then
  local hud=require(moonRuntime.LiquidGlassHUD).get()
  if hud.audio and (incoming.EventId=="GreatMeteorStorm" or incoming.EventId=="FragmentShower" or incoming.EventId=="GoldenMicrometeor") then hud.audio.play("Meteor_Flight") end
  hud:notifyBase("LUNAR EVENT ACTIVE · "..incoming.Name:upper())
  if presentedId~=incoming.Id then presentedId=incoming.Id;presentArrival(incoming) end
 elseif incoming.Phase=="EXPIRED" then
  local hud=require(moonRuntime.LiquidGlassHUD).get()
  hud:notifyBase("LUNAR EVENT EXPIRED · "..incoming.Name:upper())
 end
 render()
end)
task.spawn(function()
 while gui.Parent do
  if active() then render() end
  task.wait(1)
 end
end)
