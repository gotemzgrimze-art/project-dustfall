-- JSON double for data-only ASCII fixtures, not native HttpService verification.
local function jsonEncode(value)
 local kind=type(value)
 if kind=="nil" then return "null" end
 if kind=="string" then return string.format('%q',value) end
 if kind~="table" then return tostring(value) end
 local array=#value>0
 local result={}
 if array then for i=1,#value do table.insert(result,jsonEncode(value[i])) end
 else for key,item in value do table.insert(result,jsonEncode(tostring(key))..":"..jsonEncode(item)) end end
 return (if array then "[" else "{")..table.concat(result,",")..(if array then "]" else "}")
end
-- Test doubles only. Not a substitute for Roblox rendering, input or physics.
-- Existing multiplayer regressions explicitly opt out of the live solo guard.
-- Release tests re-enable it to exercise admission/rejection with this double.
setmetatable(modules,{__newindex=function(self,key,value)
 if key=="EconomyConfig" then value.SoloRelease=false end
 rawset(self,key,value)
end})
local clockTime,queue=0,{}
local task={}
function task.spawn(callback,...)
	local args=table.pack(...)
	local thread=coroutine.create(function() callback(table.unpack(args,1,args.n)) end)
	table.insert(queue,{at=clockTime,thread=thread})
	return thread
end
function task.delay(seconds,callback,...) return task.spawn(function(...) task.wait(seconds); callback(...) end,...) end
function task.cancel(thread)
	for index,job in queue do
		if job.thread==thread then
			table.remove(queue,index)
			break
		end
	end
	if coroutine.status(thread)~="dead" then coroutine.close(thread) end
end
function task.wait(seconds) return coroutine.yield(seconds or .001) end
local function advance(seconds)
	local target=clockTime+seconds
	local steps=0
	while true do
		local index
		for i,job in queue do if job.at<=target and (not index or job.at<queue[index].at) then index=i end end
		if not index then break end
		local job=table.remove(queue,index); clockTime=job.at
		local ok,delay=coroutine.resume(job.thread); assert(ok,tostring(delay))
		if coroutine.status(job.thread)~="dead" then job.at=clockTime+(delay or .001); table.insert(queue,job) end
		steps+=1; assert(steps<200000,"Test scheduler did not settle")
	end
	clockTime=target
end
local os={clock=function() return clockTime end,time=function() return 1000+math.floor(clockTime) end}
local warnings={}
local function warn(message) table.insert(warnings,message) end
local function signal()
	local listeners={}
	local value={}
	function value:Connect(callback)
		local record={active=true,callback=callback}; table.insert(listeners,record)
		return {Disconnect=function() record.active=false end}
	end
	function value:Once(callback)
		local connection
		connection=self:Connect(function(...) connection:Disconnect(); callback(...) end)
		return connection
	end
	function value:Fire(...)
		for _,record in table.clone(listeners) do if record.active then record.callback(...) end end
	end
	return value
end
local vectorFrame=CFrame.new
CFrame.new=function(x,y,z) return vectorFrame(if type(x)=="number" then vec(x,y or 0,z or 0) else x) end
CFrame.fromEulerAnglesXYZ=CFrame.Angles
CFrame.fromMatrix=frame
function cf:ToObjectSpace(other) return self:Inverse()*other end
function cf:PointToWorldSpace(point) return self.p+self:VectorToWorldSpace(point) end
function cf:PointToObjectSpace(point) return self:Inverse():VectorToWorldSpace(point-self.p) end
cf.__add=function(self,offset) return frame(self.p+offset,self.r,self.u,self.b) end
local frameIndex=cf.__index
cf.__index=function(self,key) return if key=="RightVector" then self.r else frameIndex(self,key) end
Color3.new=function(r,g,b) return color(r or 0,g or 0,b or 0) end
Color3.fromHSV=function(h,s,v)
	local k=h%1*6;local i=math.floor(k);local f=k-i
	local p,q,t=v*(1-s),v*(1-f*s),v*(1-(1-f)*s)
	local rgb=({{v,t,p},{q,v,p},{p,v,t},{p,q,v},{t,p,v},{v,p,q}})[i+1]
	return color(rgb[1]*255,rgb[2]*255,rgb[3]*255)
end
local Vector2={new=function(x,y) return vec(x,y,0) end,zero=vec(0,0,0)}
local UDim2={new=function(...) return {...} end,fromOffset=function(...) return {...} end,fromScale=function(...) return {...} end}
local function enum() return setmetatable({},{__index=function(self,key) rawset(self,key,key); return key end}) end
for _,name in {"PartType","Font","NormalId","EasingStyle","EasingDirection","IKControlType","KeyCode","RaycastFilterType","SensorUpdateType","ActuatorRelativeTo","ProductPurchaseDecision","InfoType","AutomaticSize","SortOrder","TextTruncate","ScreenInsets","ZIndexBehavior","TextXAlignment","DataStoreRequestType"} do Enum[name]=enum() end
local PhysicalProperties={new=function() return {} end}
local TweenInfo={new=function(seconds) return {Time=seconds} end}
local ColorSequence={new=function(...) return {...} end}
local NumberSequence={new=function(...) return {...} end}
local NumberRange={new=function(...) return {...} end}
local Content={fromObject=function(object) return {Object=object} end}
local Instance={}
local services={}
local methods={}
local objectMeta={}
function objectMeta.__index(self,key)
	local properties=rawget(self,"properties")
	if key=="Position" then return properties.CFrame.Position end
	if key=="WorldCFrame" then return properties.Parent.CFrame*properties.CFrame end
	if key=="WorldPosition" then return (properties.Parent.CFrame*properties.CFrame).Position end
	local value=methods[key]
	if value~=nil then return value end
	value=properties[key]
	if value~=nil then return value end -- Engine boolean properties must retain false.
	return self:FindFirstChild(key)
end
function objectMeta.__newindex(self,key,value)
	local p=self.properties
	local old=p[key]
	if key=="Position" then p.CFrame=CFrame.new(value) else p[key]=value end
	if key=="Parent" and old~=value then
		if old then
			for i,child in old.children do if child==self then table.remove(old.children,i); break end end
			old.ChildRemoved:Fire(self)
			if self:IsA("Tool") and old:FindFirstChildOfClass("Humanoid") then self.Unequipped:Fire() end
		end
		if value then
			table.insert(value.children,self); value.ChildAdded:Fire(self)
			local ancestor=value
			while ancestor do ancestor.DescendantAdded:Fire(self); ancestor=ancestor.Parent end
		end
	end
	if key=="C0" or key=="C1" or key=="Part0" or key=="Part1" then
		if p.Part0 and p.Part1 then p.Part1.CFrame=p.Part0.CFrame*(p.C0 or CFrame.identity)*(p.C1 or CFrame.identity):Inverse() end
	end
	if key=="Health" and old~=value then
		self.HealthChanged:Fire(value)
		if old and old>0 and value<=0 then self.Died:Fire() end
	end
	if self.attributeSignals["property_"..key] then self.attributeSignals["property_"..key]:Fire() end
end
function Instance.new(class)
	local properties={ClassName=class,Name=class,CFrame=CFrame.identity,Size=Vector3.one,Transparency=0,messages={},
		Color=Color3.new(1,1,1),CanCollide=true,CanQuery=true,CanTouch=true,Enabled=true,Health=100,
		AssemblyLinearVelocity=Vector3.zero,AssemblyAngularVelocity=Vector3.zero,AssemblyMass=10,HipHeight=2}
	for _,name in {"ChildAdded","ChildRemoved","DescendantAdded","Destroying","Equipped","Unequipped","Activated","Deactivated","Died","HealthChanged","CharacterAdded","PlayerAdded","PlayerRemoving","Heartbeat","PreSimulation","OnServerEvent","OnClientEvent","Triggered"} do properties[name]=signal() end
	return setmetatable({properties=properties,children={},attributes={},attributeSignals={}},objectMeta)
end
function methods:IsA(class)
	return self.ClassName==class
		or class=="BasePart" and (self.ClassName=="Part" or self.ClassName=="MeshPart" or self.ClassName=="WedgePart")
		or class=="JointInstance" and (self.ClassName=="Motor6D" or self.ClassName=="Weld")
end
function methods:GetChildren() return table.clone(self.children) end
function methods:GetDescendants()
	local result={}
	local function visit(node) for _,child in node.children do table.insert(result,child); visit(child) end end
	visit(self); return result
end
function methods:FindFirstChild(name,recursive)
	for _,child in self.children do if child.Name==name then return child end end
	if recursive then for _,child in self.children do local found=child:FindFirstChild(name,true); if found then return found end end end
	return nil
end
function methods:FindFirstChildOfClass(class) for _,child in self.children do if child:IsA(class) then return child end end; return nil end
function methods:FindFirstChildWhichIsA(class,recursive)
	for _,child in if recursive then self:GetDescendants() else self.children do if child:IsA(class) then return child end end; return nil
end
function methods:WaitForChild(name,timeout)
	local result=self.properties[name] or self:FindFirstChild(name)
	local deadline=clockTime+(timeout or 5)
	while not result and clockTime<deadline do task.wait(.001); result=self.properties[name] or self:FindFirstChild(name) end
	return result
end
function methods:IsDescendantOf(parent) local node=self; while node do if node==parent then return true end; node=node.Parent end; return false end
function methods:SetAttribute(name,value)
	self.attributes[name]=value
	if self.attributeSignals[name] then self.attributeSignals[name]:Fire() end
end
function methods:GetAttribute(name) return self.attributes[name] end
function methods:GetAttributes() return table.clone(self.attributes) end
function methods:GetAttributeChangedSignal(name)
	if not self.attributeSignals[name] then self.attributeSignals[name]=signal() end; return self.attributeSignals[name]
end
function methods:GetPropertyChangedSignal(name) return self:GetAttributeChangedSignal("property_"..name) end
function methods:SetNetworkOwner(owner) self.NetworkOwner=owner end
function methods:GetNetworkOwner() return self.NetworkOwner end
function methods:Destroy()
	if self.properties.Destroyed then return end
	self.properties.Destroyed=true; self.Destroying:Fire()
	for _,child in self:GetChildren() do child:Destroy() end
	self.Parent=nil
end
function methods:GetPivot() return self.WorldPivot or CFrame.identity end
function methods:Clone()
	local clone=Instance.new(self.ClassName)
	for key,value in self.properties do
		if key~="Parent" and not (type(value)=="table" and value.Connect) then clone.properties[key]=value end
	end
	clone.attributes=table.clone(self.attributes)
	for _,child in self.children do child:Clone().Parent=clone end
	return clone
end
function methods:PivotTo(target)
	local change=target*self:GetPivot():Inverse()
	for _,part in self:GetDescendants() do if part:IsA("BasePart") then part.CFrame=change*part.CFrame end end
	self.WorldPivot=target
end
function methods:FireServer(...) self.OnServerEvent:Fire(services.Players.LocalPlayer,...) end
function methods:FireClient(player,...)
	table.insert(self.messages,{player=player,args=table.pack(...)})
	if player==services.Players.LocalPlayer then self.OnClientEvent:Fire(...) end
end
function methods:FireAllClients(...) self.OnClientEvent:Fire(...) end
function methods:Play() self.IsPlaying=true; self.PlayCount=(self.PlayCount or 0)+1 end
function methods:Stop() self.IsPlaying=false end
function methods:Emit(count) self.Emitted=(self.Emitted or 0)+count end
-- Remote methods above bind this upvalue, assigned before tests invoke them.
local Players=Instance.new("Players")
services.Players=Players
local playerList={}
function Players:GetPlayers() return table.clone(playerList) end
function Players:GetPlayerByUserId(id)
	for _,player in playerList do if player.UserId==id and player.Parent==Players then return player end end
	return nil
end
local Replicated=Instance.new("Folder")
for _,namespace in {"DustfallMoon","DustfallDust","DustfallVacuum","DustfallBase","DustfallEvents"} do
	local folder=Instance.new("Folder"); folder.Name=namespace; folder.Parent=Replicated
	setmetatable(folder.properties,{__index=function(_,name) return if modules[name]~=nil then name else nil end})
end
services.ReplicatedStorage=Replicated
services.RunService=Instance.new("RunService")
function services.RunService:IsStudio() return false end
services.ServerStorage=Instance.new("Folder")
services.ServerScriptService={VacuumRuntime=script.Parent,DustRuntime=script.Parent,BaseRuntime=script.Parent}
services.UserInputService={WindowFocusReleased=signal(),InputBegan=signal(),GetFocusedTextBox=function() return nil end}
services.ContextActionService={bindings={}}
Enum.UserInputState=enum()
Enum.ContextActionResult=enum()
function services.ContextActionService:BindAction(name,callback,_touch,...)
 self.bindings[name]={callback=callback,inputs={...}}
end
function services.ContextActionService:SetTitle() end
function services.ContextActionService:SetPosition() end
function services.ContextActionService:GetButton() return nil end
services.GuiService={ReducedMotionEnabled=false}
local marketplace=Instance.new("MarketplaceService")
marketplace.PromptGamePassPurchaseFinished=signal()
marketplace.PromptProductPurchaseFinished=signal()
marketplace.entitlements={}
marketplace.products={}
marketplace.prompts={}
function marketplace:GetPassOwnershipAsync(player,_id)
	if self.entitlementDelay then task.wait(self.entitlementDelay) end
	if self.failEntitlement then error("Injected entitlement outage") end
	return self.entitlements[player.UserId] or {Owned=false,Active=false}
end
function marketplace:GetProductInfoAsync(id,kind)
	local info=self.products[tostring(kind)..":"..id]
	if not info then error("Injected missing product info") end
	return info
end
function marketplace:PromptProductPurchase(player,id) table.insert(self.prompts,{kind="Product",player=player,id=id}) end
function marketplace:PromptGamePassPurchase(player,id) table.insert(self.prompts,{kind="GamePass",player=player,id=id}) end
services.MarketplaceService=marketplace
services.TweenService={Create=function(_,part,info,properties)
	local tween={cancelled=false}
	function tween:Cancel() self.cancelled=true end
	function tween:Play() task.delay(info.Time,function() if not self.cancelled then for k,v in properties do part[k]=v end end end) end
	return tween
end}
services.Debris={AddItem=function(_,object,seconds) task.delay(seconds,function() object:Destroy() end) end}
local store={records={},writes=0}
function store:UpdateAsync(key,transform)
	local nextValue=transform(self.records[key])
	if nextValue then self.records[key]=nextValue; self.writes+=1 end
	return nextValue
end
services.DataStoreService={GetDataStore=function() return store end,GetRequestBudgetForRequestType=function() return 100 end}
local guid=0
services.HttpService={JSONEncode=function(_,value) return jsonEncode(value) end,GenerateGUID=function() guid+=1; return "test_"..guid end}
local meshObjects={}
local AssetService={}
function AssetService:CreateEditableMesh()
	local mesh={vertices={},faces={},nextVertex=0,nextFace=0,liveFaces=0,colors=0}
	function mesh:AddVertex(position) self.nextVertex+=1; assert(self.nextVertex<=60000); self.vertices[self.nextVertex]=position; return self.nextVertex end
	function mesh:AddNormal() return 1 end
	function mesh:AddColor() self.colors+=1; return self.colors end
	function mesh:AddTriangle(a,b,c)
		assert(self.liveFaces<20000,"Exceeded real EditableMesh triangle limit")
		assert(self.vertices[a] and self.vertices[b] and self.vertices[c])
		self.nextFace+=1; self.liveFaces+=1; self.faces[self.nextFace]={a,b,c}; return self.nextFace
	end
	function mesh:SetFaceColors() end
	function mesh:SetFaceNormals() end
	function mesh:RemoveFace(id) assert(self.faces[id]); self.faces[id]=nil; self.liveFaces-=1 end
	function mesh:GetCenter() return Vector3.zero end
	function mesh:GetSize() return Vector3.one end
	function mesh:Destroy() self.destroyed=true end
	table.insert(meshObjects,mesh); return mesh
end
function AssetService:CreateMeshPartAsync(content)
	if self.FailAfterParts~=nil then
		self.FailAfterParts-=1
		if self.FailAfterParts<0 then self.FailAfterParts=nil; error("Injected mesh display allocation failure") end
	end
	task.wait(.001)
	local part=Instance.new("MeshPart"); part.Mesh=content.Object; return part
end
services.AssetService=AssetService
local workspace=Instance.new("Workspace")
function workspace:GetServerTimeNow() return os.clock() end
local terrain=Instance.new("Terrain"); terrain.Parent=workspace
workspace.Terrain=terrain
local bases=Instance.new("Folder"); bases.Name="DustfallBases"; bases.Parent=workspace
local world=Instance.new("Model"); world.Name="DustfallMoonWorld"; world:SetAttribute("Ready",true); world.Parent=workspace
local obstruction
function workspace:Raycast(origin,delta,params)
	local planet=modules.PlanetConfig
	local direction=delta.Unit
	local offset=origin-planet.Center
	local b=offset:Dot(direction)
	local discriminant=b*b-offset:Dot(offset)+planet.Radius^2
	if discriminant<0 then return nil end
	local distance=-b-math.sqrt(discriminant)
	if distance<-.00001 or distance>delta.Magnitude+.00001 then return nil end
	if obstruction and params and #params.FilterDescendantsInstances>1 then return {Position=origin+delta*.25,Instance=obstruction,Normal=-direction} end
	local point=origin+direction*math.max(0,distance)
	return {Position=point,Normal=(point-planet.Center).Unit,Instance=terrain,Material=Enum.Material.Rock}
end
game.GetService=function(_,name) assert(services[name],"Unexpected test service "..name); return services[name] end
local shutdown
function game:BindToClose(callback) shutdown=callback end
local function newPlayer(id,coins)
	local player=Instance.new("Player"); player.UserId=id; player.Name="Player"..id; player.DisplayName=player.Name; player.Parent=Players
	local backpack=Instance.new("Backpack"); backpack.Name="Backpack"; backpack.Parent=player
	local character=Instance.new("Model"); character.Name="Character"; character.Parent=workspace
	local humanoid=Instance.new("Humanoid"); humanoid.Parent=character
	local root=Instance.new("Part"); root.Name="HumanoidRootPart"; root.Size=vec(2,2,1); root.Parent=character
	local hand=Instance.new("Part"); hand.Name="RightHand"; hand.Parent=character
	local upper=Instance.new("Part"); upper.Name="RightUpperArm"; upper.Parent=character
	player.Character=character
	store.records["player_"..id]={Coins=coins}
	table.insert(playerList,player)
	return player,root,humanoid
end
local function move(player,root,direction)
	local surface=modules.PlanetSurfaceUtilities
	root.CFrame=surface.frame(modules.PlanetConfig.Center+direction*603,direction)
	root:SetAttribute("Grounded",true)
	player.Character.RightHand.CFrame=root.CFrame*CFrame.new(1,0,0)
	local grip=player.Character.RightHand:FindFirstChild("RightGrip")
	if grip then grip.C0=grip.C0 end -- Boundary double for rigid-joint following.
end
local function equip(player,tool)
	local previous=player.Character.RightHand:FindFirstChild("RightGrip")
	if previous then previous:Destroy() end
	local grip=Instance.new("Motor6D"); grip.Name="RightGrip"; grip.Part0=player.Character.RightHand; grip.Part1=tool.Handle; grip.Parent=player.Character.RightHand
	tool.Parent=player.Character
end
function methods:EquipTool(tool)
	assert(self:IsA("Humanoid"))
	for _,player in Players:GetPlayers() do
		if player.Character==self.Parent then equip(player,tool); return end
	end
	error("No owner for test Humanoid")
end
local function frames(seconds,callback)
	for i=1,math.ceil(seconds*60) do
		if callback then callback(i) end
		services.RunService.PreSimulation:Fire(1/60)
		services.RunService.Heartbeat:Fire(1/60)
		advance(1/60)
	end
end
