local Shared=game:GetService("ReplicatedStorage").DustfallBase
local Recipes=require(Shared.BaseRecipes)
local ExpansionRecipes=require(Shared.BaseExpansionRecipes)
local Factory={}
local function frame(position,rotation)
	return CFrame.new(table.unpack(position))*CFrame.fromEulerAnglesXYZ(math.rad(rotation[1]),math.rad(rotation[2]),math.rad(rotation[3]))
end
local function part(parent,name,size,cf,color,alpha,shape)
	local p=Instance.new("Part")
	p.Name,p.Size,p.CFrame=name,size,cf
	p.Color,p.Transparency=color,alpha or 0
	p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
	p.Material=if name:find("Cyan") or name:find("Green") then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if shape then p.Shape=shape end
	p:SetAttribute("AssemblyOrder",0)
	p.Parent=parent
	return p
end
function Factory.collider(parent,size,cf,name)
	local p=part(parent,name or "Collision",size,cf,Color3.new(),1)
	p.CanCollide,p.CanQuery=true,true
	return p
end
function Factory.component(parent,name,cf,order,recipes)
	recipes=recipes or Recipes
	local model=Instance.new("Model")
	model.Name=name
	local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallBaseAssets")
	local template=assets and assets:FindFirstChild(name)
	if template then
		model:Destroy()
		model=template:Clone()
		model:PivotTo(cf)
	else
		for i,record in recipes.components[name] do
			local color=Color3.fromRGB(table.unpack(recipes.colors[record.color]))
			local localFrame=cf*frame(record.position,record.rotation)
			local size=Vector3.new(table.unpack(record.size))
			local label=record.color.."_"..i
			if record.shape=="Cylinder" then
				part(model,label,Vector3.new(size.Y,size.X,size.Z),localFrame*CFrame.Angles(0,0,math.pi/2),color,record.alpha,Enum.PartType.Cylinder)
			elseif record.shape=="Ring" then
				for segment=1,12 do
					local angle=segment*math.pi/6
					part(model,label,Vector3.new(size.X*math.pi/12,size.Y*2,size.Y*2),localFrame*CFrame.Angles(0,angle,0)*CFrame.new(0,0,size.X/2),color,record.alpha)
				end
			elseif record.shape=="Arch" then
				for segment=1,12 do
					local x=-size.X/2+(segment-.5)*size.X/12
					local height=size.Y-2*(x/(size.X/2))^2
					part(model,label,Vector3.new(size.X/12,height,size.Z),localFrame*CFrame.new(x,height/2,0),color,record.alpha)
				end
			else
				part(model,label,size,localFrame,color,record.alpha)
			end
		end
		model:SetAttribute("NativeGeometryFallback",true)
	end
	for _,p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
			p:SetAttribute("AssemblyOrder",order or 0)
		end
	end
	model.WorldPivot=cf
	model.Parent=parent
	return model
end
function Factory.stage(parent,definition,cf)
	local model=Instance.new("Model")
	model.Name=definition.Id
	local recipes=if Recipes.assemblies[definition.Model] then Recipes else ExpansionRecipes
	for _,entry in recipes.assemblies[definition.Model] do
		local component=Factory.component(model,entry.component,cf*frame(entry.position,entry.rotation),entry.order,recipes)
		if entry.component=="SlidingDoor" then component:SetAttribute("DoorSide",if entry.position[1]<0 then -1 else 1) end
	end
	if definition.Id=="Floor" then
		local floor=Factory.collider(model,Vector3.new(30,.7,26),cf*CFrame.new(0,.05,0),"FloorCollision")
		-- Authoring sockets use the station's tangent frame, including on the underside.
		for _,mount in {{"StationOrigin",Vector3.zero},{"EntranceCenter",Vector3.new(0,.4,-13)},
			{"PortExpansion",Vector3.new(-15,.4,0)},{"StarboardExpansion",Vector3.new(15,.4,0)}} do
			local socket=Instance.new("Attachment")
			socket.Name=mount[1]
			socket.CFrame=floor.CFrame:Inverse()*cf*CFrame.new(mount[2])
			socket.Parent=floor
		end
	elseif definition.Id=="Walls" then
		for _,x in {-15,15} do Factory.collider(model,Vector3.new(.9,11,26),cf*CFrame.new(x,6,0)) end
		Factory.collider(model,Vector3.new(30,11,.9),cf*CFrame.new(0,6,13))
		for _,x in {-10.25,10.25} do Factory.collider(model,Vector3.new(9.5,11,.9),cf*CFrame.new(x,6,-13)) end
		Factory.collider(model,Vector3.new(11,1,.9),cf*CFrame.new(0,11,-13))
	elseif definition.Id=="Roof" then
		for _,x in {-11.25,-3.75,3.75,11.25} do
			local y=13.5-2*(x/15)^2
			Factory.collider(model,Vector3.new(7.6,.65,26),cf*CFrame.new(x,y,0)*CFrame.Angles(0,0,math.atan(-4*x/225)))
		end
	elseif definition.Id=="Collector" then Factory.collider(model,Vector3.new(6,8,4),cf*CFrame.new(0,4.5,0))
	elseif definition.Id=="Solar" then
		Factory.collider(model,Vector3.new(12,.8,10),cf*CFrame.new(0,.4,0),"SolarFoundationCollision")
		Factory.collider(model,Vector3.new(3,7,3),cf*CFrame.new(0,4,0),"PowerTowerCollision")
	elseif definition.Id=="DustSilo" then
		Factory.collider(model,Vector3.new(11,1,11),cf*CFrame.new(0,.5,0),"SiloFoundationCollision")
		local tank=Factory.collider(model,Vector3.new(18,9,9),cf*CFrame.new(0,10,0)*CFrame.Angles(0,0,math.pi/2),"SiloTankCollision");tank.Shape=Enum.PartType.Cylinder
	elseif (definition.Id=="ResearchLab" or definition.Id=="ProcessingFacility") and model:FindFirstChild(definition.Model) and model:FindFirstChild(definition.Model):GetAttribute("VisualRevision")==2 then
		Factory.collider(model,Vector3.new(26,.5,24),cf*CFrame.new(0,1.1,0),"ExpansionFloorCollision")
		if definition.Id=="ResearchLab" then
			for i=0,11 do
				if i~=9 then
					local angle=i*math.pi/6
					Factory.collider(model,Vector3.new(6.25,10,.55),cf*CFrame.new(12*math.cos(angle),6.4,12*math.sin(angle))*CFrame.Angles(0,math.pi/2-angle,0),"PanoramicWallCollision")
				end
			end
			Factory.collider(model,Vector3.new(24,.6,24),cf*CFrame.new(0,11.8,0),"ExpansionRoofCollision")
		else
			Factory.collider(model,Vector3.new(10.5,10,10.5),cf*CFrame.new(0,6.3,0),"CentrifugeCollision")
			for _,side in {-1,1} do
				Factory.collider(model,Vector3.new(4.2,9,4.2),cf*CFrame.new(side*9,6,5),"FilterCollision")
			end
		end
	elseif definition.Id=="ResearchLab" or definition.Id=="ProcessingFacility" then
		local width,depth,height
		if definition.Id=="ResearchLab" then width,depth,height=25,20,12 else width,depth,height=29,25,15 end
		Factory.collider(model,Vector3.new(width,1,depth),cf*CFrame.new(0,.5,0),"ExpansionFloorCollision")
		local wallY=height/2+1
		for _,side in {-1,1} do Factory.collider(model,Vector3.new(1,height,depth),cf*CFrame.new(side*(width/2),wallY,0),"ExpansionSideCollision") end
		Factory.collider(model,Vector3.new(width,height,1),cf*CFrame.new(0,wallY,depth/2),"ExpansionRearCollision")
		local jamb=(width/2-4.5)/2
		for _,side in {-1,1} do Factory.collider(model,Vector3.new(jamb,height,1),cf*CFrame.new(side*(4.5+jamb/2),wallY,-depth/2),"ExpansionDoorJambCollision") end
		Factory.collider(model,Vector3.new(width,1,depth),cf*CFrame.new(0,height+1,0),"ExpansionRoofCollision")
	end
	model.Parent=parent
	return model
end
function Factory.pad(parent,cf,owner,definition)
	local model=Factory.component(parent,"PurchasePad",cf,0)
	model:SetAttribute("OwnerUserId",owner.UserId)
	model:SetAttribute("BuildingId",definition.Id)
	model:SetAttribute("Price",definition.Price)
	local surface=Factory.collider(model,Vector3.new(.16,3.7,3.7),cf*CFrame.new(0,.38,0)*CFrame.Angles(0,0,math.pi/2),"PressureSurface")
	surface.Shape=Enum.PartType.Cylinder
	surface.Transparency=1
	local anchor=part(model,"LabelAnchor",Vector3.one*.1,cf*CFrame.new(0,3.8,0),Color3.new(),1)
	local gui=Instance.new("BillboardGui")
	gui.Name,gui.Size,gui.MaxDistance="PurchaseLabel",UDim2.fromOffset(244,88),52
	gui.AlwaysOnTop=false
	gui.Parent=anchor
	local text=Instance.new("TextLabel")
	text.Name,text.BackgroundTransparency,text.Size="PriceLabel",1,UDim2.fromScale(1,1)
	text.Font,text.TextSize=Enum.Font.GothamBold,14
	text.BackgroundColor3,text.BackgroundTransparency=Color3.fromRGB(29,44,61),.1
	text.TextWrapped,text.BorderSizePixel=true,0
	text.TextColor3,text.TextStrokeTransparency=Color3.new(1,1,1),.3
	text.Text="BUILD "..definition.Name.."\n"..(if definition.Price==0 then "FREE" else definition.Price.." COINS")..(if (definition.MinLevel or 1)>1 then "\nREQUIRES LEVEL "..definition.MinLevel else "")
	text.Parent=gui
	return model,surface
end
return Factory
