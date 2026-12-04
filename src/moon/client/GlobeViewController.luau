local Input=game:GetService("UserInputService")
local Replicated=game:GetService("ReplicatedStorage")
local Config=require(Replicated.DustfallDust.MapConfig)
local DustConfig=require(Replicated.DustfallDust.DustConfig)
local Grid=require(Replicated.DustfallDust.DustGrid)
local Coordinates=require(Replicated.DustfallDust.SurfaceCoordinates)
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Height=require(Replicated.DustfallMoon.PlanetHeight)
local Regions=require(Replicated.DustfallMoon.PlanetRegionGenerator)
local Unlocks=require(Replicated.DustfallVacuum.ProgressionUnlocks)
local Glass=require(script.Parent.GlassComponents)
local Theme=require(script.Parent.LiquidGlassTheme)
local rarityColors={
	Common=Color3.fromRGB(96,195,177),Uncommon=Color3.fromRGB(91,162,230),
	Rare=Color3.fromRGB(184,116,230),Legendary=Theme.Colors.Coins,
}
local Globe={}
Globe.__index=Globe
local function decorate(part,region)
	part.Name="HologramRegion"..region
	part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false
	part.CastShadow=false
	part.Material=Enum.Material.Neon
end
local function quads(resolution)
	local result={}
	local size=DustConfig.CellsPerFace/resolution
	for face=1,6 do for y=0,resolution-1 do for x=0,resolution-1 do
		local points={}
		for _,offset in {{0,0},{1,0},{1,1},{0,1}} do
			local direction=Grid.direction(face,(x+offset[1])*size,(y+offset[2])*size)
			table.insert(points,direction*(Height.sample(direction)/Planet.Radius*Config.MapRadius))
		end
		table.insert(result,{points=points,region=Regions.sample(Grid.direction(face,(x+.5)*size,(y+.5)*size))})
	end end end
	return result
end
local function wedge(a,b,c,parent,region)
	local ab,ac,bc=b-a,c-a,c-b
	if ab:Dot(ab)>ac:Dot(ac) and ab:Dot(ab)>bc:Dot(bc) then a,c=c,a
	elseif ac:Dot(ac)>bc:Dot(bc) then a,b=b,a end
	ab,ac,bc=b-a,c-a,c-b
	local right=ac:Cross(ab).Unit
	local back=bc.Unit
	local up=back:Cross(right).Unit
	local parts={}
	for _,data in {{(a+b)/2,right,back,math.abs(ab:Dot(back))},{(a+c)/2,-right,-back,math.abs(ac:Dot(back))}} do
		local part=Instance.new("WedgePart")
		decorate(part,region)
		part.Size=Vector3.new(.015,math.max(.001,math.abs(ab:Dot(up))),math.max(.001,data[4]))
		part.CFrame=CFrame.fromMatrix(data[1],data[2],up,data[3])
		part.Parent=parent
		table.insert(parts,part)
	end
	return parts
end
function Globe.new(parent,onPick,onMarker)
	local self=setmetatable({yaw=.25,pitch=.15,distance=34,connections={},parts={},meshes={},markers={},onPick=onPick,onMarker=onMarker},Globe)
	local view=Instance.new("ViewportFrame")
	view.Name,view.Size,view.BackgroundTransparency="HolographicMoon",UDim2.fromScale(1,1),1
	view.Ambient,view.LightColor=Color3.fromRGB(185,205,222),Color3.fromRGB(232,247,255)
	view.LightDirection=Vector3.new(-1,-1,-1)
	view.Active,view.Parent=true,parent
	self.view=view
	self.world=Instance.new("WorldModel");self.world.Parent=view
	self.camera=Instance.new("Camera");self.camera.FieldOfView=35;self.camera.Parent=view
	view.CurrentCamera=self.camera
	self.overlay=Instance.new("Frame");self.overlay.Size,self.overlay.BackgroundTransparency=UDim2.fromScale(1,1),1;self.overlay.Parent=parent
	table.insert(self.connections,view.InputBegan:Connect(function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then self.drag=input;self.last=input.Position;self.moved=0 end
	end))
	table.insert(self.connections,Input.InputChanged:Connect(function(input)
		if self.dead then return end
		if self.drag and (input==self.drag or input.UserInputType==Enum.UserInputType.MouseMovement) then
			local delta=input.Position-self.last
			self.last=input.Position;self.moved+=delta.Magnitude
			self.yaw-=delta.X*.008;self.pitch=math.clamp(self.pitch+delta.Y*.008,-1.45,1.45)
			self:cameraUpdate()
		elseif input.UserInputType==Enum.UserInputType.MouseWheel then
			local p=input.Position;local origin,size=view.AbsolutePosition,view.AbsoluteSize
			if p.X>=origin.X and p.X<=origin.X+size.X and p.Y>=origin.Y and p.Y<=origin.Y+size.Y then self:zoom(-p.Z*2) end
		end
	end))
	table.insert(self.connections,Input.InputEnded:Connect(function(input)
		if self.drag and (input==self.drag or input.UserInputType==Enum.UserInputType.MouseButton1) then
			if self.moved<6 then
				local p=Vector2.new(input.Position.X,input.Position.Y)-view.AbsolutePosition
				local direction=Coordinates.pick(self.camera.CFrame,p.X,p.Y,view.AbsoluteSize.X,view.AbsoluteSize.Y,35,Config.MapRadius)
				if direction then self.onPick(Regions.sample(direction),direction) end
			end
			self.drag=nil
		end
	end))
	self:cameraUpdate()
	task.spawn(function() self:build() end)
	return self
end
function Globe:cameraUpdate()
	local rotation=CFrame.Angles(0,self.yaw,0)*CFrame.Angles(self.pitch,0,0)
	self.camera.CFrame=CFrame.lookAt(rotation:PointToWorldSpace(Vector3.new(0,0,self.distance)),Vector3.zero,rotation.UpVector)
	self:updateMarkers()
end
function Globe:zoom(delta) self.distance=math.clamp(self.distance+delta,23,60);self:cameraUpdate() end
function Globe:build()
	if self.dead then return end
	local ok=pcall(function()
		local geometry=quads(Config.GlobeResolution)
		for region=1,5 do
			local mesh=game:GetService("AssetService"):CreateEditableMesh()
			assert(mesh,"Map mesh budget unavailable")
			table.insert(self.meshes,mesh)
			for _,quad in geometry do if quad.region==region then
				local ids={}
				for _,point in quad.points do table.insert(ids,mesh:AddVertex(point)) end
				mesh:AddTriangle(ids[1],ids[2],ids[3]);mesh:AddTriangle(ids[1],ids[3],ids[4])
			end end
			local part=game:GetService("AssetService"):CreateMeshPartAsync(Content.fromObject(mesh))
			if self.dead then part:Destroy();error("Closed") end
			decorate(part,region)
			part.CFrame,part.Size=CFrame.new(mesh:GetCenter()),mesh:GetSize()
			part.Parent=self.world
			self.parts[region]={part}
		end
	end)
	if not ok then
		for _,parts in self.parts do for _,part in parts do part:Destroy() end end
		for _,mesh in self.meshes do mesh:Destroy() end
		self.parts,self.meshes={},{}
		if self.dead then return end
		for index,quad in quads(Config.FallbackResolution) do
			local p=quad.points
			local pieces=wedge(p[1],p[2],p[3],self.world,quad.region)
			for _,part in wedge(p[1],p[3],p[4],self.world,quad.region) do table.insert(pieces,part) end
			self.parts[quad.region]=self.parts[quad.region] or {}
			for _,part in pieces do table.insert(self.parts[quad.region],part) end
			if index%24==0 then task.wait();if self.dead then return end end
		end
	end
	self:colors(self.snapshot,self.level or 1)
end
function Globe:colors(snapshot,level)
	self.snapshot,self.level=snapshot,level
	for region,parts in self.parts do
		local ratio=if snapshot then snapshot.Regions[region]/snapshot.Totals[region] else 0
		local color=Regions.Definitions[region].Color:Lerp(Color3.fromRGB(153,152,154),.35*(1-ratio)):Lerp(Theme.Colors.Cyan,ratio*.7)
		local locked=level<Unlocks.Regions[region]
		if locked then color=color:Lerp(Theme.Colors.Deep,.55) end
		for _,part in parts do part.Color,part.Transparency=color,if locked then .35 else .18 end
	end
end
function Globe:setMarkers(markers)
	self.markerData=markers
	for id,button in self.markers do
		local found=false;for _,marker in markers do if marker.Id==id then found=true end end
		if not found then button:Destroy();self.markers[id]=nil end
	end
	for _,marker in markers do if not self.markers[marker.Id] then
		local accent=rarityColors[marker.Rarity]
		local button,select=Glass.button(self.overlay,marker.Id,marker.Symbol or "•",UDim2.fromOffset(28,28),UDim2.new(),accent)
		button.TextSize=12
		if accent then select(true) end
		button.Activated:Connect(function()
			for _,current in self.markerData do if current.Id==marker.Id then self.onMarker(current);return end end
		end)
		self.markers[marker.Id]=button
	end end
	self:updateMarkers()
end
function Globe:updateMarkers()
	if not self.markerData then return end
	local size=self.view.AbsoluteSize
	for _,marker in self.markerData do
		local button=self.markers[marker.Id]
		local point=Coordinates.map(marker.Position,Config.MapRadius)
		local front=point:Dot(self.camera.CFrame.Position-point)>0
		local screen=Coordinates.project(self.camera.CFrame,point,size.X,size.Y,35)
		button.Visible=front and screen~=nil and screen.X>=0 and screen.X<=size.X and screen.Y>=0 and screen.Y<=size.Y
		if screen then button.Position=UDim2.fromOffset(screen.X-14,screen.Y-14) end
	end
end
function Globe:destroy()
	self.dead=true
	for _,connection in self.connections do connection:Disconnect() end
	self.overlay:Destroy();self.view:Destroy()
	for _,mesh in self.meshes do mesh:Destroy() end
	self.meshes={}
end
return Globe
