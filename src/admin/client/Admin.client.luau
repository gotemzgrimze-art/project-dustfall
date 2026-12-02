local Players=game:GetService("Players")
local Replicated=game:GetService("ReplicatedStorage")
local Input=game:GetService("UserInputService")
local Http=game:GetService("HttpService")
local player=Players.LocalPlayer
local remote=Replicated:WaitForChild("DustfallAdmin"):WaitForChild("AdminRequest")
local moon=player:WaitForChild("PlayerScripts"):WaitForChild("MoonRuntime")
local Glass=require(moon:WaitForChild("GlassComponents"))
local Theme=require(moon:WaitForChild("LiquidGlassTheme"))
local function call(payload)
 local ok,result=pcall(function() return remote:InvokeServer(payload) end)
 return if ok and type(result)=="table" then result else {ok=false,code="ConnectionFailed"}
end
local capability=call({Command="Capability"})
if not capability.ok or not capability.authorized then return end
local CosmeticCatalog=require(Replicated.DustfallVacuum.CosmeticDefinitions)

local existing=player.PlayerGui:FindFirstChild("DustfallOwnerAdmin")
if existing then existing:Destroy() end
local gui=Instance.new("ScreenGui")
gui.Name="DustfallOwnerAdmin";gui.ResetOnSpawn=false;gui.IgnoreGuiInset=false
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling;gui.DisplayOrder=75;gui.Parent=player.PlayerGui
local shield=Glass.button(gui,"OwnerShield","◇",UDim2.fromOffset(46,46),UDim2.new(0,10,1,-60),Theme.Colors.Cyan)
shield.TextSize=23
local panel=Glass.panel(gui,"OwnerConsole",UDim2.fromOffset(620,500),UDim2.fromScale(.5,.5))
panel.AnchorPoint=Vector2.new(.5,.5);panel.Visible=false;panel.ClipsDescendants=true
local heading=Glass.text(panel,"Title","DUSTFALL CONTROL",UDim2.new(1,-125,0,24),UDim2.fromOffset(18,12),19,Theme.Colors.White)
heading.Font=Enum.Font.GothamBold
Glass.text(panel,"Subtitle","OWNER DEVELOPER CONSOLE",UDim2.new(1,-125,0,18),UDim2.fromOffset(18,36),10,Theme.Colors.Cyan)
local close=Glass.button(panel,"Close","×",UDim2.fromOffset(32,29),UDim2.new(1,-42,0,12))
local minimize=Glass.button(panel,"Minimize","−",UDim2.fromOffset(32,29),UDim2.new(1,-80,0,12))
local tabs=Instance.new("ScrollingFrame")
tabs.Name="Tabs";tabs.BackgroundTransparency=1;tabs.BorderSizePixel=0;tabs.Position=UDim2.fromOffset(12,65)
tabs.Size=UDim2.new(0,142,1,-113);tabs.ScrollBarThickness=3;tabs.AutomaticCanvasSize=Enum.AutomaticSize.Y
tabs.CanvasSize=UDim2.new();tabs.Parent=panel
local tabLayout=Instance.new("UIListLayout")
tabLayout.Padding=UDim.new(0,7);tabLayout.Parent=tabs
local content=Instance.new("ScrollingFrame")
content.Name="Content";content.BackgroundTransparency=1;content.BorderSizePixel=0
content.Position=UDim2.fromOffset(167,65);content.Size=UDim2.new(1,-180,1,-113)
content.ScrollBarThickness=4;content.AutomaticCanvasSize=Enum.AutomaticSize.Y;content.CanvasSize=UDim2.new();content.Parent=panel
local contentLayout=Instance.new("UIListLayout")
contentLayout.Padding=UDim.new(0,7);contentLayout.Parent=content
local feedback=Glass.text(panel,"Feedback","OWNER AUTHORIZED",UDim2.new(1,-42,0,25),UDim2.new(0,17,1,-34),12,Theme.Colors.Cyan)
local confirmation=Glass.panel(panel,"Confirmation",UDim2.new(1,-28,0,76),UDim2.new(0,14,1,-90))
confirmation.Visible=false;confirmation.ZIndex=10
local confirmationText=Glass.text(confirmation,"ConfirmText","Confirm operation?",UDim2.new(1,-125,0,52),UDim2.fromOffset(12,10),12,Theme.Colors.Warning)
confirmationText.TextWrapped=true
local confirmButton=Glass.button(confirmation,"Confirm","CONFIRM",UDim2.fromOffset(94,27),UDim2.new(1,-104,0,8),Theme.Colors.Warning)
local cancelButton=Glass.button(confirmation,"Cancel","CANCEL",UDim2.fromOffset(94,27),UDim2.new(1,-104,0,41))
local resize=Glass.button(panel,"Resize","◢",UDim2.fromOffset(22,22),UDim2.new(1,-24,1,-24))
resize.TextSize=12
local selected="Events"
local collapsed=false
local lastSize=Vector2.new(620,500)
local eventList={}
local selectedEvent
local lastStatus
local pendingConfirm
local function message(value,success)
 feedback.Text=tostring(value)
 feedback.TextColor3=if success then Theme.Colors.Cyan else Theme.Colors.Warning
end
local function fit()
 local viewport=workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800,600)
 lastSize=Vector2.new(math.clamp(lastSize.X,330,math.max(330,viewport.X-18)),math.clamp(lastSize.Y,300,math.max(300,viewport.Y-40)))
 panel.Size=UDim2.fromOffset(lastSize.X,if collapsed then 59 else lastSize.Y)
 tabs.Visible=not collapsed;content.Visible=not collapsed;feedback.Visible=not collapsed;resize.Visible=not collapsed
 local narrow=lastSize.X<470
 tabs.Size=UDim2.new(0,if narrow then 104 else 142,1,-113)
 content.Position=UDim2.fromOffset(if narrow then 119 else 167,65)
 content.Size=UDim2.new(1,if narrow then -131 else -180,1,-113)
end
fit()
if workspace.CurrentCamera then workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit) end
local function toggle()
 panel.Visible=not panel.Visible
 if not panel.Visible then confirmation.Visible=false;pendingConfirm=nil end
end
shield.Activated:Connect(toggle)
close.Activated:Connect(toggle)
minimize.Activated:Connect(function() collapsed=not collapsed;minimize.Text=if collapsed then "+" else "−";fit() end)
Input.InputBegan:Connect(function(input,processed)
 if processed or Input:GetFocusedTextBox() then return end
 if input.KeyCode==Enum.KeyCode.F8 then toggle() end
end)
local dragging,resizing,dragStart,origin
heading.InputBegan:Connect(function(input)
 if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
  dragging=true;dragStart=input.Position;origin=panel.Position
 end
end)
resize.InputBegan:Connect(function(input)
 if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
  resizing=true;dragStart=input.Position;origin=lastSize
 end
end)
Input.InputChanged:Connect(function(input)
 if input.UserInputType~=Enum.UserInputType.MouseMovement and input.UserInputType~=Enum.UserInputType.Touch then return end
 if dragging then
  local delta=input.Position-dragStart
  panel.Position=UDim2.new(origin.X.Scale,origin.X.Offset+delta.X,origin.Y.Scale,origin.Y.Offset+delta.Y)
 elseif resizing then lastSize=origin+Vector2.new(input.Position.X-dragStart.X,input.Position.Y-dragStart.Y);fit() end
end)
Input.InputEnded:Connect(function(input)
 if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=false;resizing=false end
end)
local function request(command,args,done)
 local id=Http:GenerateGUID(false)
 local payload={Command=command,Args=args or {},RequestId=id}
 task.spawn(function()
  local result=call(payload)
  if result.code=="ConfirmationRequired" and result.token then
   pendingConfirm={payload=payload,token=result.token,done=done}
   confirmationText.Text="CONFIRM: "..tostring(result.summary)
   confirmation.Visible=true
   message("Confirmation required",false)
   return
  end
  message(if result.ok then command.." completed" else command..": "..tostring(result.code),result.ok)
  if done then done(result) end
 end)
end
confirmButton.Activated:Connect(function()
 local pending=pendingConfirm
 if not pending then return end
 pendingConfirm=nil;confirmation.Visible=false
 pending.payload.ConfirmToken=pending.token
 task.spawn(function()
  local result=call(pending.payload)
  message(if result.ok then pending.payload.Command.." completed" else pending.payload.Command..": "..tostring(result.code),result.ok)
  if pending.done then pending.done(result) end
 end)
end)
cancelButton.Activated:Connect(function() pendingConfirm=nil;confirmation.Visible=false;message("Operation cancelled",false) end)
local function clear()
 for _,child in content:GetChildren() do if child~=contentLayout then child:Destroy() end end
 content.CanvasPosition=Vector2.zero
end
local function label(text,accent)
 local item=Glass.text(content,"Row",text,UDim2.new(1,-10,0,0),UDim2.new(),13,accent or Theme.Colors.Secondary)
 item.TextWrapped=true;item.TextTruncate=Enum.TextTruncate.None;item.AutomaticSize=Enum.AutomaticSize.Y
 item.LayoutOrder=#content:GetChildren();return item
end
local function button(text,command,args,done)
 local item=Glass.button(content,"Command",text,UDim2.new(1,-12,0,40),UDim2.new(),Theme.Colors.Cyan)
 item.LayoutOrder=#content:GetChildren()
 item.Activated:Connect(function() request(command,if type(args)=="function" then args() else args,done) end)
 return item
end
local function field(hint,default)
 local item=Instance.new("TextBox")
 item.Name="Input";item.Size=UDim2.new(1,-12,0,38);item.BackgroundColor3=Theme.Colors.Deep
 item.BackgroundTransparency=.24;item.TextColor3=Theme.Colors.White;item.PlaceholderColor3=Theme.Colors.Secondary
 item.PlaceholderText=hint;item.Text=default or "";item.Font=Enum.Font.GothamMedium;item.TextSize=14
 item.ClearTextOnFocus=false;item.Parent=content
 local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,12);corner.Parent=item
 local stroke=Instance.new("UIStroke");stroke.Color=Theme.Colors.White;stroke.Transparency=.62;stroke.Parent=item
 item.LayoutOrder=#content:GetChildren();return item
end
local function number(box)
 local value=tonumber(box.Text)
 if not value or value~=value or value%1~=0 then message("Enter a whole number",false);return nil end
 return value
end
local function statusText(state)
 if not state then return "No loaded status" end
 local event=state.Event or {}
 return string.format("UserId %s · %s · Level %s (%s XP)\nCoins %s · Dust %s/%s · %s\nRegion %s · Clean Score %s · Moon %.2f%%\nBase: %s · Robot: %s · Cargo: %s\nEvent: %s (%s) · Scheduler: %s\nProfile: %s · Save: %s",
  tostring(state.UserId),tostring(state.Studio and "STUDIO" or "PUBLISHED"),tostring(state.Level),tostring(state.TotalXP),
  tostring(state.Coins),tostring(state.Dust),tostring(state.Capacity),tostring(state.Equipped),
  tostring(state.Region),tostring(state.CleanScore),tonumber(state.MoonCleanliness) or 0,
  tostring(state.Base and state.Base.FloorBuilt and "Built" or "Unbuilt"),tostring(state.RobotOwned),tostring(state.RobotCargo),
  tostring(event.Name or "None"),tostring(event.Phase or "WAITING"),tostring(event.Paused and "PAUSED" or "RUNNING"),
  tostring(state.ProfileReady),tostring(state.SaveStatus))
end
local render
render=function(tab)
 selected=tab;clear()
 if tab=="Events" then
  label("LUNAR EVENTS · 17 configured contracts",Theme.Colors.White)
  local search=field("Search events…")
  local list=Instance.new("Frame");list.Name="EventList";list.Size=UDim2.new(1,-12,0,0);list.AutomaticSize=Enum.AutomaticSize.Y
  list.BackgroundTransparency=1;list.Parent=content;list.LayoutOrder=#content:GetChildren()
  local layout=Instance.new("UIListLayout");layout.Padding=UDim.new(0,5);layout.Parent=list
  local function draw()
   for _,child in list:GetChildren() do if child~=layout then child:Destroy() end end
   local query=search.Text:lower()
   for _,item in eventList do
    if query~="" and not (item.Name:lower():find(query,1,true) or item.Region:lower():find(query,1,true)) then continue end
    local row=Glass.button(list,item.Id,item.Name.." · "..item.Rarity.." · Lv"..item.MinLevel,UDim2.new(1,-5,0,34),UDim2.new())
    row.TextSize=11;row.LayoutOrder=#list:GetChildren()
    row.Activated:Connect(function() selectedEvent=item;message(item.Name.." · "..item.Region.." · "..item.Duration.."s · +"..item.Coins.." Coins / +"..item.XP.." XP",true) end)
   end
  end
  search:GetPropertyChangedSignal("Text"):Connect(draw)
  request("EventsList",{},function(result) if result.ok then eventList=result.data;draw() end end)
  label("SELECTED EVENT: choose a row above",Theme.Colors.Cyan)
  for _,choice in {{"START EVENT","EventStart"},{"START NEAR ME","EventStartNear"},{"TRIGGER WARNING","EventWarning"},{"QUEUE NEXT","EventQueue"}} do
   button(choice[1],choice[2],function() return {EventId=selectedEvent and selectedEvent.Id or ""} end)
  end
  local seconds=field("Remaining seconds (30–1800)","300")
  button("SET EVENT TIMER","EventTimer",function() return {EventId=selectedEvent and selectedEvent.Id or "",Seconds=number(seconds)} end)
  for _,choice in {{"VIEW EVENT STATUS","EventStatus"},{"STOP ACTIVE EVENT","EventStop"},{"PAUSE AUTOMATIC EVENTS","EventPause"},{"RESUME AUTOMATIC EVENTS","EventResume"},{"RESET EVENT SCHEDULER","EventReset"}} do
   button(choice[1],choice[2],{},function(result) if result.ok and type(result.data)=="table" then
    local e=result.data;message("Event "..tostring(e.Name or "none").." · "..tostring(e.Phase).." · queued "..tostring(e.Queued or "none"),true)
   end end)
  end
 elseif tab=="Economy" then
  label("AUTHORITATIVE COINS / XP / DUST",Theme.Colors.White)
  for _,amount in {100,1000,10000,100000} do button("ADD "..amount.." COINS","CoinsAdd",{Amount=amount}) end
  local coins=field("Custom Coin amount")
  button("ADD CUSTOM COINS","CoinsAdd",function() return {Amount=number(coins)} end)
  button("SET EXACT COINS","CoinsSet",function() return {Amount=number(coins)} end)
  button("REMOVE COINS","CoinsRemove",function() return {Amount=number(coins)} end)
  for _,amount in {100,1000,10000} do button("ADD "..amount.." XP","XPAdd",{Amount=amount}) end
  local xp=field("Custom XP or level")
  button("ADD CUSTOM XP","XPAdd",function() return {Amount=number(xp)} end)
  button("SET TOTAL XP","XPSet",function() return {Amount=number(xp)} end)
  button("SET LEVEL 1–50","LevelSet",function() return {Amount=number(xp)} end)
  local dust=field("Dust amount to add")
  button("ADD STORED DUST","DustAdd",function() return {Amount=number(dust)} end)
  button("FILL CURRENT VACUUM","DustFill",{})
  button("CLEAR STORED DUST","DustClear",{})
 elseif tab=="Player" then
  label("CURRENT OWNER PROFILE",Theme.Colors.White)
  local info=label(statusText(lastStatus))
  button("REFRESH PROFILE","Status",{},function(result) if result.ok then lastStatus=result.data;info.Text=statusText(lastStatus) end end)
  request("Status",{},function(result) if result.ok then lastStatus=result.data;info.Text=statusText(lastStatus) end end)
 elseif tab=="Equipment" then
  label("NORMAL VACUUM OWNERSHIP · PASS ENTITLEMENTS ARE EXCLUDED",Theme.Colors.White)
  local names={{"MK1","HANDHELD MK1"},{"MK2","LUNAR CYCLONE MK2"},{"MK3","ADVANCED CYCLONE MK3"},{"MK4","INDUSTRIAL MK4"},{"MK5","HEAVY EXTRACTOR MK5"}}
  for _,item in names do
   label(item[2],Theme.Colors.Cyan)
   button("GRANT "..item[1],"EquipmentGrant",{EquipmentId=item[1]})
   button("EQUIP "..item[1],"EquipmentEquip",{EquipmentId=item[1]})
  end
  button("RESTORE MK1","EquipmentRestore",{})
  button("VIEW EQUIPMENT STATUS","EquipmentStatus",{},function(result)
   if result.ok then message("Equipped: "..tostring(result.data.Equipped),true) end
  end)
  local cosmetics=label("COSMETICS · ownership verified on server",Theme.Colors.Cyan)
  button("VIEW COSMETIC INVENTORY","CosmeticStatus",{},function(result)
   if not result.ok or selected~="Equipment" then return end
   local owned={}
   for _,item in result.data.Items or {} do if item.Owned then table.insert(owned,item.Id) end end
   cosmetics.Text="OWNED COSMETICS: "..table.concat(owned,", ")
  end)
  local cosmeticId=field("Owned cosmetic ID, e.g. StarterMoon")
  button("EQUIP OWNED COSMETIC","CosmeticEquip",function()
   local item=CosmeticCatalog.ById[cosmeticId.Text]
   return {Group=item and item.Group or "",Id=cosmeticId.Text}
  end)
  for _,group in CosmeticCatalog.Groups do button("RESET "..group:upper(),"CosmeticReset",{Group=group}) end
 elseif tab=="World" then
  label("SPHERICAL SURFACE TELEPORTS",Theme.Colors.White)
  for _,destination in {{"MOON BASE","Base"},{"STARTER GROUNDS","Starter"},{"DUST PLAINS","DustPlains"},{"CRATER FIELDS","CraterFields"},
   {"METEOR HIGHLANDS","MeteorHighlands"},{"DARK SIDE","DarkSide"},{"CURRENT EVENT","Event"},{"PREVIOUS LOCATION","Previous"}} do
   button("TELEPORT · "..destination[1],"Teleport",{Destination=destination[2]})
  end
  button("VIEW WORLD STATUS","WorldStatus",{},function(result)
   if result.ok then
    local lines={string.format("Moon %.2f%% restored · %d event dust remaining",result.data.MoonCleanliness,result.data.EventDeposits)}
    for _,region in result.data.Regions do table.insert(lines,string.format("%s %.2f%%",region.Name,region.Percent)) end
    message(table.concat(lines," · "),true)
   end
  end)
 elseif tab=="Base & Robots" then
  label("VALID CONSTRUCTION STAGES · PREREQUISITES APPLY",Theme.Colors.White)
  for _,id in {"Floor","Walls","Roof","Collector","Garage"} do button("GRANT "..id:upper(),"BaseGrant",{BuildingId=id}) end
  button("VIEW BASE STATUS","BaseStatus",{},function(result) if result.ok then message("Base state refreshed",true) end end)
  button("GRANT LUNAR SWEEPER R1","RobotGrant",{RobotId="R1"})
  button("RECALL ROBOT","RobotRecall",{})
  button("VIEW ROBOT STATUS","RobotStatus",{},function(result) if result.ok then message("Robot activity: "..tostring(result.data.Activity),true) end end)
 else
  label("SERVER AND PERSISTENCE",Theme.Colors.White)
  local info=label(statusText(lastStatus))
  button("REFRESH STATUS","Status",{},function(result) if result.ok then lastStatus=result.data;info.Text=statusText(lastStatus) end end)
  button("REQUEST SAFE SAVE","SafeSave",{},function(result)
   if result.ok then message("Save confirmed at "..tostring(result.data.LastSavedAt),true) end
  end)
  button("VIEW ADMIN ACTIVITY","Audit",{},function(result)
   if not result.ok then return end
   clear();label("RECENT ADMIN ACTIONS",Theme.Colors.White)
   for _,entry in result.data do label(os.date("%H:%M:%S",entry.Time).." · "..entry.Command.." "..entry.Arguments.." · "..entry.Result.." · Coins "..tostring(entry.Balance)) end
   button("BACK","Status",{},function() render("Developer") end)
  end)
  request("Status",{},function(result) if result.ok then lastStatus=result.data;info.Text=statusText(lastStatus) end end)
 end
end
for _,name in {"Events","Economy","Player","Equipment","World","Base & Robots","Developer"} do
 local tab=Glass.button(tabs,"Tab",name,UDim2.new(1,-8,0,42),UDim2.new())
 tab.TextSize=12;tab.LayoutOrder=#tabs:GetChildren()
 tab.Activated:Connect(function() render(name) end)
end
render("Events")
