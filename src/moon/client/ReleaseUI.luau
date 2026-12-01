-- Loading and optional onboarding presentation. Never grants progress/rewards.
local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local Glass=require(script.Parent.GlassComponents)
local UI={}
local titles={"Equip your vacuum","Clean 10 Dust","Sell your dust","Construct your base","Explore and progress"}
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
 gui.Parent=parent
 local root=Instance.new("Frame");root.Size,root.BackgroundTransparency=UDim2.fromScale(1,1),1;root.Parent=gui
 local panel=Glass.panel(root,"Loading",UDim2.new(.9,0,0,240),UDim2.new(.05,0,.5,-120))
 local moon=rounded(panel,Color3.fromRGB(174,180,190),UDim2.fromOffset(50,50),UDim2.fromOffset(20,20))
 rounded(moon,Color3.fromRGB(101,106,118),UDim2.fromOffset(15,15),UDim2.fromOffset(8,9))
 rounded(moon,Color3.fromRGB(127,135,148),UDim2.fromOffset(9,9),UDim2.fromOffset(29,28))
 Glass.animate(moon,{Rotation=16},2)
 Glass.text(panel,"Brand","PROJECT DUSTFALL",UDim2.new(1,-100,0,32),UDim2.fromOffset(82,25),22)
 local status=Glass.text(panel,"Status","Preparing the Moon…",UDim2.new(1,-40,0,90),UDim2.fromOffset(20,83),15)
 status.TextWrapped=true;status.TextTruncate=Enum.TextTruncate.None
 local dismiss=Glass.button(panel,"DismissLoading","CONTINUE WITHOUT OVERLAY",UDim2.new(1,-40,0,44),UDim2.fromOffset(20,178))
 dismiss.Visible=false
 local self={gui=gui,root=root,panel=panel,status=status,dismiss=dismiss,started=os.clock()}
 dismiss.Activated:Connect(function() panel.Visible=false end)
 return setmetatable(self,{__index=UI})
end
function UI:attach(hud)
 self.hud=hud
 local player=Players.LocalPlayer
 local shared=game:GetService("ReplicatedStorage").DustfallVacuum
 local panel=Glass.panel(self.root,"Tutorial",UDim2.new(.9,0,0,192),UDim2.new(.05,0,.55,0))
 panel.Visible=false;self.tutorial=panel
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
  elseif step==5 then action("Complete")
  else
   local snapshot=hud.map.snapshot
   local destination
   if step==2 and snapshot then
    local hotspot=snapshot.Hotspots and snapshot.Hotspots[1]
    if hotspot then destination={Name="Tutorial: nearby dust sector",Position=hotspot.Position} end
   elseif snapshot then
    for _,marker in snapshot.Landmarks do
     if marker.Mine and (step==3 and marker.Kind=="Collector" or step==4 and marker.Kind=="Site") then destination=marker;break end
    end
   end
   if destination then
    hud.map.waypoint:set(destination.Name,destination.Position);self.target=hud.map.waypoint.active
    hud:notifyBase("Follow the waypoint; the destination remains on the Moon")
   else hud:notifyBase(if step==3 then "Use the Sell Dust button beside storage" else "No nearby target available; explore or skip this guide") end
  end
 end)
 task.spawn(function()
  local previous
  while self.gui.Parent do
   local world=workspace:FindFirstChild("DustfallMoonWorld")
   local character=player.Character
   local root=character and character:FindFirstChild("HumanoidRootPart")
   local ready=world and world:GetAttribute("Ready") and player:GetAttribute("CoinsReady")==true
    and player:GetAttribute("CleaningReady")==true and root and root:GetAttribute("PlanetControllerReady")
   if ready and not self.loaded then
    self.loaded=true
    Glass.animate(self.panel,{BackgroundTransparency=1},.25)
    task.delay(.25,function() if self.panel.Parent then self.panel:Destroy() end end)
   elseif not self.loaded then
    local boot=workspace:GetAttribute("DustfallBootError")
    if boot then self.dismiss.Visible=true end
    local economy=player:GetAttribute("EconomyStatus") or "Connecting player data"
    self.status.Text=if boot then "Moon preparation failed. Rejoin a fresh test server.\n"..boot
     elseif not world or not world:GetAttribute("Ready") then "Building the playable Moon and collision surface…\n"..economy
     elseif not player:GetAttribute("CoinsReady") then "Loading your saved progress…\n"..economy
     elseif player:GetAttribute("CleaningReady")~=true then "Restoring your permanently cleaned ground…"
     else "Preparing your character and radial movement…"
    if os.clock()-self.started>45 then
     self.dismiss.Visible=true
     self.status.Text..="\nStill waiting. You can dismiss this screen; loading retries safely. If this persists, rejoin."
    end
   end
   local step=player:GetAttribute("TutorialStep")
   panel.Visible=self.loaded==true and step~=nil and step<6 and hud.selected==nil
   local width=math.max(220,math.min(440,self.root.AbsoluteSize.X-24))
   panel.Size=UDim2.fromOffset(width,if collapsed then 52 else 192)
   local panelHeight=if collapsed then 52 else 192
   local top=math.max(8,math.min(self.root.AbsoluteSize.Y-panelHeight-8,self.root.AbsoluteSize.Y*.5))
   panel.Position=UDim2.new(.5,-width/2,0,top)
   body.Visible,guide.Visible,skip.Visible=not collapsed,not collapsed,not collapsed
   if step and step<6 then
    title.Text=step.." / 5 · "..titles[step]..(if collapsed then "  +" else "  −")
    local clean=if Input.TouchEnabled then "Hold the Clean touch button" elseif Input.GamepadEnabled then "Hold RT / R2" else "Hold the left mouse button"
    body.Text=({
     "Your free MK1 is in the backpack. Select it, or use Equip below. You can keep playing while this guide is open.",
     clean.." and move the nozzle over visible dust. Real collection: "..tostring(player:GetAttribute("TutorialCollected") or 0).." / 10. Show Me points to a real dusty sector.",
     "Use Sell Dust beside storage. It exchanges 1 Dust for 1 Coin. Once built, the base collector also offers an interaction prompt (E / controller / touch).",
     "Walk onto BUILD FLOOR — FREE. Construction uses ground circles. If it is already built, this step completes automatically.",
     "Cleaning earns XP and unlocks regions. Open the Moon map for navigation, visit Lunar Contracts for missions, and the equipment terminal for Coin upgrades."
    })[step]
    guide.Text=if step==1 then "EQUIP VACUUM" elseif step==5 then "FINISH GUIDE" else "SHOW ME"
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
