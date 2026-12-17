-- Loading and optional onboarding presentation. Never grants progress/rewards.
local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local studio=game:GetService("RunService"):IsStudio()
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local Layout=require(script.Parent.HUDLayout)
local UI={}
local titles={"Equip your vacuum","Clean 10 Dust","Sell your dust","Construct your base","Explore and progress"}
local tips={
 "Hold your vacuum to collect lunar dust.","Sell collected Dust to earn Coins.",
 "Each vacuum tier improves your cleaning equipment.","Build your lunar base using circular construction pads.",
 "Explore five distinct regions of the Moon.","Follow lunar events using your Moon radar.",
 "Your permanent Moon cleanup progress is saved.","View earned discoveries in your Research Laboratory.",
}
local paint=Theme.Colors
local navy,white,cyan,orange=paint.Ink,paint.Cream,paint.Teal,paint.Amber
local function label(parent,name,value,size,position,textSize,color)
 local object=Instance.new("TextLabel")
 object.Name,object.Text=name,value
 object.Size,object.Position=size,position
 object.BackgroundTransparency=1
 object.TextColor3=color or white
 object.Font=Theme.font(textSize>=16)
 object.TextSize=textSize
 object.TextXAlignment=Enum.TextXAlignment.Left
 object.TextWrapped=true
 object.Parent=parent
 return object
end
local function rounded(parent,color,size,position)
 local p=Instance.new("Frame");p.Size,p.Position,p.BackgroundColor3=size,position,color;p.BorderSizePixel=0;p.Parent=parent
 local c=Instance.new("UICorner");c.CornerRadius=UDim.new(1,0);c.Parent=p
 return p
end
function UI.loading()
 local player=Players.LocalPlayer
 local parent=player:WaitForChild("PlayerGui")
 local previous=parent:FindFirstChild("DustfallWelcome")
 if previous then previous:Destroy() end
 local gui=Instance.new("ScreenGui")
 gui.Name,gui.ResetOnSpawn,gui.DisplayOrder="DustfallWelcome",false,60
 gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
 gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
 gui.Parent=parent
 local root=Instance.new("Frame")
 root.Name="CinematicCanvas";root.Size=UDim2.fromScale(1,1);root.BackgroundColor3=navy;root.BorderSizePixel=0;root.Parent=gui
 local stars=Instance.new("Frame");stars.Name="Starfield";stars.Size=UDim2.fromScale(1,1);stars.BackgroundTransparency=1;stars.Parent=root
 for index=1,27 do
  local x=((index*73)%97)/100
  local y=((index*41+11)%89)/100
  local star=rounded(stars,if index%5==0 then cyan else white,UDim2.fromOffset(if index%4==0 then 3 else 2,if index%4==0 then 3 else 2),UDim2.fromScale(x,y))
  star.BackgroundTransparency=if index%3==0 then .45 else .7
 end
 local moon=rounded(root,paint.Cream,UDim2.fromOffset(430,430),UDim2.fromScale(.64,.13))
 moon.Name="CrateredMoon"
 local moonAspect=Instance.new("UIAspectRatioConstraint");moonAspect.AspectRatio=1;moonAspect.Parent=moon
 local rim=Instance.new("UIStroke");rim.Color=paint.Rim;rim.Thickness=5;rim.Transparency=0;rim.Parent=moon
 local craters={{.15,.18,.16},{.55,.16,.09},{.70,.39,.17},{.28,.51,.11},{.53,.70,.16},{.09,.72,.07},{.81,.72,.06},{.42,.31,.055}}
 for index,crater in craters do
  local pit=rounded(moon,paint.Biscuit,UDim2.fromScale(crater[3],crater[3]),UDim2.fromScale(crater[1],crater[2]))
  pit.Name="Crater"..index;pit.BackgroundTransparency=0
  local edge=Instance.new("UIStroke");edge.Color=paint.Rim;edge.Thickness=2;edge.Transparency=.45;edge.Parent=pit
 end
 local art=Instance.new("ImageLabel")
 art.Name="MoonArtwork";art.Size=UDim2.fromScale(1,1);art.BackgroundTransparency=1
 art.Image="" -- Set after uploading assets/release/Dustfall_LoadingMoon.png in Studio.
 art.Visible=art.Image~="";art.Parent=moon
 local brand=label(root,"Brand","PROJECT DUSTFALL",UDim2.new(.86,0,0,76),UDim2.new(.07,0,.18,0),46,white)
 brand.Font=Theme.font(true)
 brand.TextTransparency=1
 Glass.animate(brand,{TextTransparency=0},.6)
 local subtitle=label(root,"Subtitle","RESTORE THE MOON",UDim2.new(.8,0,0,34),UDim2.new(.075,0,.29,0),21,paint.Leaf)
 local operations=label(root,"Operations","One little patch at a time",UDim2.new(.8,0,0,24),UDim2.new(.075,0,.35,0),16,orange)
 local panel=Glass.panel(root,"Loading",UDim2.new(.86,0,0,168),UDim2.new(.07,0,1,-196))
 local status=label(panel,"Status","CONNECTING TO LUNAR SYSTEMS...",UDim2.new(1,-40,0,42),UDim2.fromOffset(20,10),17,paint.Link)
 local scanner=rounded(panel,cyan,UDim2.fromOffset(8,8),UDim2.fromOffset(19,59));scanner.Name="Scanner"
 local track=Instance.new("Frame");track.Name="ProgressTrack";track.Size=UDim2.new(1,-64,0,5);track.Position=UDim2.fromOffset(45,60);track.BackgroundColor3=paint.Track;track.BorderSizePixel=0;track.Parent=panel
 local fill=rounded(track,cyan,UDim2.fromScale(.18,1),UDim2.fromScale(0,0));fill.Name="ProgressFill"
 local tip=label(panel,"Tip",tips[1],UDim2.new(1,-34,0,42),UDim2.fromOffset(20,74),15,paint.Ink)
 local detail=label(panel,"Detail","Waiting for verified mission systems",UDim2.new(1,-40,0,40),UDim2.fromOffset(20,118),13,paint.Secondary)
 local dismiss=Glass.button(panel,"DismissLoading","HIDE MOON ART",UDim2.fromOffset(156,44),UDim2.fromOffset(12,-50))
 dismiss.Visible=false
 local self={gui=gui,root=root,panel=panel,status=status,dismiss=dismiss,moon=moon,stars=stars,brand=brand,subtitle=subtitle,operations=operations,fill=fill,scanner=scanner,tip=tip,detail=detail,started=os.clock(),tipIndex=1,controllersReady=false}
 dismiss.Activated:Connect(function() self.artHidden=true;moon.Visible=false;stars.Visible=false;dismiss.Visible=false end)
 return setmetatable(self,{__index=UI})
end
function UI:attach(hud)
 self.hud=hud
 local player=Players.LocalPlayer
 local shared=game:GetService("ReplicatedStorage").DustfallVacuum
 local panel=Glass.panel(self.root,"Tutorial",UDim2.new(.9,0,0,192),UDim2.new(.05,0,.55,0))
 panel.Visible=false;self.tutorial=panel
 local panelScale=Instance.new("UIScale")
 panelScale.Parent=panel
 local title=Glass.button(panel,"CollapseTutorial","",UDim2.new(1,-20,0,44),UDim2.fromOffset(10,4))
 title.TextSize=15
 local body=Glass.text(panel,"Instruction","",UDim2.new(1,-32,0,84),UDim2.fromOffset(16,52),14)
 body.TextWrapped=true;body.TextTruncate=Enum.TextTruncate.None
 local guide=Glass.button(panel,"Guide","SHOW ME",UDim2.new(.62,-20,0,44),UDim2.fromOffset(12,142))
 local skip=Glass.button(panel,"Skip","SKIP",UDim2.new(.38,-12,0,44),UDim2.new(.62,0,0,142))
 local collapsed=false
 title.Activated:Connect(function() collapsed=not collapsed end)
 local busy=false
 local function action(name)
  if busy then return end
  local remote=shared:FindFirstChild("TutorialAction")
  if remote then busy=true;remote:FireServer(name);task.delay(1.1,function() busy=false end) end
 end
 skip.Activated:Connect(function() action("Skip") end)
 guide.Activated:Connect(function()
  local step=player:GetAttribute("TutorialStep")
  if step==1 then
   local bag=player:FindFirstChild("Backpack")
   local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
   if bag and humanoid then for _,tool in bag:GetChildren() do
    if tool:IsA("Tool") and tool:GetAttribute("DustfallVacuum") then humanoid:EquipTool(tool);break end
   end end
  elseif step==3 then
   if not hud.requestDustSale or not hud.requestDustSale() then
    hud:notifyBase("Sell Dust is beside your storage meter. Wait for it to become available.")
   end
  elseif step==5 then action("Complete")
  else
   local snapshot=hud.map.snapshot
   local destination
   if step==2 and snapshot then
    local hotspot=snapshot.Hotspots and snapshot.Hotspots[1]
    if hotspot then destination={Name="Tutorial: nearby dust sector",Position=hotspot.Position} end
   elseif step==4 then
    local dust=game:GetService("ReplicatedStorage").DustfallDust
    local landmarks=require(dust.MapLandmarks)
    for _,marker in landmarks.list(player) do
     if marker.Mine and marker.Kind=="Site" then destination=marker;break end
    end
    if not destination and snapshot then
     for _,marker in snapshot.Landmarks or {} do
      if marker.Mine and marker.Kind=="Site" then destination=marker;break end
     end
    end
   end
   if destination then
    hud.map.waypoint:set(destination.Name,destination.Position);self.target=hud.map.waypoint.active
    hud:notifyBase("Waypoint set. Follow its distance and direction in the HUD.")
   elseif step==4 then hud:notifyBase("Open the Moon map and choose Mark Base, or try again when your site appears.")
   else hud:notifyBase("Move toward visible dust and hold Clean. You can try Show Me again.") end
  end
 end)
 task.spawn(function()
  local previous,previousAvatarStatus,reportedCharacter
  while self.gui.Parent do
   local world=workspace:FindFirstChild("DustfallMoonWorld")
   local character=player.Character
   local root=character and character:FindFirstChild("HumanoidRootPart")
   local humanoid=character and character:FindFirstChildOfClass("Humanoid")
   local boot=workspace:GetAttribute("DustfallBootError")
   local restoreFailed=player:GetAttribute("CleaningRestoreFailed")==true
   local avatarStatus=player:GetAttribute("AvatarStartupStatus")
   local avatarFailed=avatarStatus=="Failed"
   if self.loaded and avatarStatus~=previousAvatarStatus then
    if avatarFailed then hud:notifyBase("Avatar setup failed. Rejoin to try again.",10)
    elseif avatarStatus=="Recovering" then hud:notifyBase("Recovering your avatar…") end
   end
   previousAvatarStatus=avatarStatus
   local ready=not boot and not restoreFailed and not avatarFailed and world and world:GetAttribute("Ready") and player:GetAttribute("CoinsReady")==true
    and player:GetAttribute("CleaningReady")==true and humanoid and humanoid.Health>0
    and root and root:GetAttribute("PlanetControllerReady") and self.controllersReady
   if studio and ready and character~=reportedCharacter and player:GetAttribute("EquipmentChanging")~=true then
    local start=character:GetAttribute("StudioAvatarStartedAt")
    local controllerAt=character:GetAttribute("StudioAvatarControllerAt")
    local controlsAt=character:GetAttribute("StudioAvatarControlsAt")
    local vacuumAt=character:GetAttribute("StudioAvatarVacuumAt")
    if start and controllerAt and controlsAt and vacuumAt
     and character:GetAttribute("StudioAvatarVacuumId")==player:GetAttribute("EquippedVacuumId") then
     reportedCharacter=character
     local now=workspace:GetServerTimeNow()
     print(string.format("[Dustfall respawn %d] Camera and input ready +%.3fs (after controller %.3fs); vacuum restored +%.3fs; playable observed +%.3fs (after both %.3fs)",
      player.UserId,controlsAt-start,math.max(0,controlsAt-controllerAt),vacuumAt-start,now-start,math.max(0,now-math.max(vacuumAt,controlsAt))))
    end
   end
   if ready and not self.loaded then
    self.loaded=true
    self.status.Text="READY FOR DEPLOYMENT"
    self.detail.Text="Mission systems confirmed"
    self.fill.Visible=true
    self.fill.Size=UDim2.fromScale(1,1)
    task.delay(.15,function()
     if not self.gui.Parent then return end
     Glass.animate(self.root,{BackgroundTransparency=1},.45)
     Glass.animate(self.moon,{BackgroundTransparency=1},.45)
     task.delay(.45,function()
      if self.panel.Parent then self.panel:Destroy() end
      self.moon:Destroy();self.stars:Destroy();self.brand:Destroy();self.subtitle:Destroy();self.operations:Destroy()
      self.root.BackgroundTransparency=1
     end)
    end)
   elseif not self.loaded then
    local economy=player:GetAttribute("EconomyStatus") or "Connecting player data"
    self.status.Text=if boot then "MISSION INITIALIZATION DELAYED — Moon preparation failed"
     elseif restoreFailed then "MISSION INITIALIZATION DELAYED — Surface restoration failed"
     elseif avatarFailed then "MISSION INITIALIZATION DELAYED — Avatar setup failed"
     elseif avatarStatus=="Recovering" then "RECOVERING YOUR AVATAR..."
     elseif not world or not world:GetAttribute("Ready") then "GENERATING MOON TERRAIN..."
     elseif not player:GetAttribute("CoinsReady") then "LOADING PLAYER PROFILE... saved progress pending"
     elseif player:GetAttribute("CleaningReady")~=true then "RESTORING CLEANED SURFACE... cleaned ground pending"
     elseif not root or not root:GetAttribute("PlanetControllerReady") then "PREPARING EQUIPMENT AND MOVEMENT..."
     else "FINALIZING MISSION..."
    self.detail.Text=if boot then tostring(boot) elseif restoreFailed then "Saved surface could not be restored. Rejoin and report this error if it persists."
     elseif avatarFailed then "Rejoin to try again. Your saved progress is protected."
     elseif avatarStatus=="Recovering" then "Retrying movement setup." else economy
    local terrainProgress=world and world:GetAttribute("Progress")
    local measured=not boot and world and not world:GetAttribute("Ready") and type(terrainProgress)=="number" and terrainProgress>=0 and terrainProgress<=100
    self.fill.Visible=measured==true
    if measured then
     self.fill.Size=UDim2.fromScale(math.max(.03,math.min(.97,terrainProgress/100)),1)
    end
    if os.clock()-self.started>45 then
     self.dismiss.Visible=not self.artHidden and self.root.AbsoluteSize.Y>=460
     if not boot and not restoreFailed and not avatarStatus then self.detail.Text="Still waiting. Your saved progress is protected. Rejoin if this persists." end
    end
    if os.clock()-(self.lastTip or self.started)>7 then
     self.lastTip=os.clock();self.tipIndex=self.tipIndex%#tips+1;self.tip.Text=tips[self.tipIndex]
    end
    if not boot and not Theme.preferences().reducedMotion then
     self.scanner.Position=UDim2.fromOffset(19+math.floor((os.clock()*15)%20),59)
     self.moon.Rotation=math.sin(os.clock()*.14)*2
    end
   if not self.loaded then
    local screen=self.root.AbsoluteSize
    local portrait=screen.Y>screen.X and screen.Y>=520
    local panelHeight=168
    local top=math.max(64,screen.Y-panelHeight-24)
    local width=math.max(220,math.min(660,screen.X-32))
    local textWidth=math.min(510,screen.X*(if portrait then .90 else .53))
    local x=if portrait then (screen.X-textWidth)/2 else (screen.X-math.min(960,screen.X*.88))/2
    local titleSize=math.floor(math.clamp(math.min(textWidth/10.6,top*.26),15,54))
    local y=math.max(4,math.floor(top*(if portrait then .06 else .44)-titleSize*.55))
    self.brand.TextSize=titleSize
    self.brand.Position,self.brand.Size=UDim2.fromOffset(x,y),UDim2.fromOffset(textWidth,titleSize*1.35)
    self.subtitle.Position,self.subtitle.Size=UDim2.fromOffset(x,y+titleSize*1.42),UDim2.fromOffset(textWidth,26)
    self.subtitle.TextSize=math.min(22,math.floor(textWidth/11))
    self.operations.Visible=top>180
    self.operations.Position,self.operations.Size=UDim2.fromOffset(x,y+titleSize*1.42+29),UDim2.fromOffset(textWidth,24)
    local alignment=if portrait then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
    self.brand.TextXAlignment,self.subtitle.TextXAlignment,self.operations.TextXAlignment=alignment,alignment,alignment
    local moonSize=math.min(340,screen.X*(if portrait then .59 else .29),top*(if portrait then .46 else .68))
    local center=if portrait then screen.X*.5 else screen.X-x-moonSize*.53
    self.moon.Size=UDim2.fromOffset(moonSize,moonSize)
    self.moon.Position=UDim2.fromOffset(center-moonSize/2,top*(if portrait then .68 else .5)-moonSize/2)
    self.panel.Size=UDim2.fromOffset(width,panelHeight)
    self.panel.AnchorPoint=Vector2.new(.5,0)
    self.panel.Position=UDim2.new(.5,0,0,top)
    self.status.TextSize=if width<390 then 14 else 17
    self.tip.TextSize=if width<390 then 13 else 15
    self.detail.TextSize=if width<390 then 12 else 13
   end
   end
   local step=player:GetAttribute("TutorialStep")
   panel.Visible=self.loaded==true and step~=nil and step<6 and hud.selected==nil and hud.layout~=nil and not (hud.navExpanded and hud.layout.collapsed)
   if panel.Visible then
    local size=self.root.AbsoluteSize
    local rect,scale=Layout.tutorial(size.X,size.Y,hud.layout,hud.interfaceScale.Scale,collapsed)
    panelScale.Scale=scale
    panel.Size=UDim2.fromOffset(rect[3],rect[4])
    panel.Position=UDim2.fromOffset(rect[1],rect[2])
   end
   body.Visible,guide.Visible,skip.Visible=not collapsed,not collapsed,not collapsed
   if step and step<6 then
    title.Text=step.." / 5 · "..titles[step]..(if collapsed then "  +" else "  −")
    local clean=if Input.TouchEnabled then "Hold the Clean touch button" elseif Input.GamepadEnabled then "Hold RT / R2" else "Hold the left mouse button"
    body.Text=({
     "Your free MK1 is in the backpack. Select it, or use Equip below. You can keep playing while this guide is open.",
     clean.." and sweep across the grey dust. Collected "..tostring(player:GetAttribute("TutorialCollected") or 0).." / 10. Use Show Me to find more dust.",
     "Sell your first load below or beside the storage meter. Each Dust sells for 1 Coin. You can use the base collector after you build it.",
     "Step on the free floor pad to start your base. Mark Floor Pad shows you the way.",
     "On the Moon map, scroll down the Globe tab to Lunar Contracts. Accept First Sweep before cleaning for credit. Mark Base guides you home."
    })[step]
    guide.Text=if step==1 then "EQUIP VACUUM" elseif step==3 then "SELL DUST"
     elseif step==4 then "MARK FLOOR PAD" elseif step==5 then "FINISH GUIDE" else "SHOW ME"
   elseif step==6 and previous and previous<6 then
    hud:notifyBase(if player:GetAttribute("TutorialSkipped") then "GUIDE SKIPPED · Continue at your own pace" else "TUTORIAL COMPLETE · Welcome to Dustfall")
   end
   if step~=previous and self.target and hud.map.waypoint.active==self.target then hud.map.waypoint:clear();self.target=nil end
   previous=step
   -- Reuse authoritative map summaries; never scan every dust cell locally.
   if panel.Visible and step==2 and hud.selected==nil and not self.fetching and os.clock()-(self.fetchedAt or -math.huge)>3 then
    self.fetchedAt=os.clock();self.fetching=true
    task.spawn(function()
     local remote=game:GetService("ReplicatedStorage").DustfallDust:FindFirstChild("MapSnapshot")
     if remote then local ok,value=pcall(function() return remote:InvokeServer("Radar") end)
      if ok and value then hud.map.snapshot=value end
     end
     self.fetching=false
    end)
   end
   task.wait(.25)
  end
 end)
end
return UI
