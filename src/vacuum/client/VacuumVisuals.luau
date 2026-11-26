local Replicated=game:GetService("ReplicatedStorage")
local AssetService=game:GetService("AssetService")
local Config=require(Replicated.DustfallVacuum.VacuumConfig)
local Geometry=require(Replicated.DustfallVacuum.MK1Geometry)
local Visuals={}
local sources={}
local unavailable=false

local function discardUnused()
	if not unavailable then return end
	for name,entry in sources do
		if entry.refs==0 then entry.mesh:Destroy(); sources[name]=nil end
	end
end

local function vector(value) return Vector3.new(value[1],value[2],value[3]) end
local function configure(part)
	part.Anchored=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	part.CastShadow=false
	part.Material=Enum.Material.SmoothPlastic
end

local function wordmark(part)
	local gui=Instance.new("SurfaceGui")
	gui.Name="OriginalDustfallMark"
	gui.Face=Enum.NormalId.Right
	gui.CanvasSize=Vector2.new(512,256)
	gui.Parent=part
	local label=Instance.new("TextLabel")
	label.Size=UDim2.fromScale(1,1)
	label.BackgroundTransparency=1
	label.Text="DUSTFALL\nLUNAR / MK1"
	label.TextColor3=Color3.fromRGB(50,78,100)
	label.Font=Enum.Font.GothamBold
	label.TextScaled=true
	label.Parent=gui
end

local function source(record)
	if sources[record.name] then return sources[record.name] end
	local editable=AssetService:CreateEditableMesh()
	assert(editable,"EditableMesh allocation denied or budget exhausted")
	local ok,message=pcall(function()
		local center=vector(record.center)
		local ids={}
		local normals={}
		for i=1,#record.vertices,3 do
			ids[(i+2)/3]=editable:AddVertex(Vector3.new(record.vertices[i],record.vertices[i+1],record.vertices[i+2])-center)
			normals[(i+2)/3]=editable:AddNormal(Vector3.new(record.normals[i],record.normals[i+1],record.normals[i+2]))
		end
		for i=1,#record.faces,3 do
			local face=editable:AddTriangle(ids[record.faces[i]],ids[record.faces[i+1]],ids[record.faces[i+2]])
			editable:SetFaceNormals(face,{normals[record.faces[i]],normals[record.faces[i+1]],normals[record.faces[i+2]]})
		end
	end)
	if not ok then editable:Destroy(); error(message) end
	local entry={mesh=editable,refs=0}
	sources[record.name]=entry
	return entry
end

local function runtimeModel(tool)
	assert(not unavailable,"Runtime mesh API disabled after an earlier allocation failure")
	local folder=Instance.new("Folder")
	folder.Name="ActualMK1MeshVisuals"
	local records={}
	local acquired={}
	local ok,message=pcall(function()
		for _,record in Geometry.parts do
			local entry=source(record)
			entry.refs+=1
			table.insert(acquired,entry)
			local editable=entry.mesh
			local part=AssetService:CreateMeshPartAsync(Content.fromObject(editable))
			configure(part)
			part.Name=record.name
			local color=record.color
			part.Color=Color3.fromRGB(color[1],color[2],color[3])
			part.Transparency=if record.name=="ChamberGlass" then .65 else 0
			part.Size=editable:GetSize()
			part.Parent=folder
			if record.name=="LogoPlate" then wordmark(part) end
			table.insert(records,{part=part,data=record,size=part.Size})
		end
	end)
	if not ok then
		folder:Destroy()
		unavailable=true
		for _,entry in acquired do entry.refs-=1 end
		-- Retain sources used by other Tools, release orphaned partial builds.
		discardUnused()
		error(message)
	end
	return {folder=folder,records=records,tool=tool,angle=0,leases=acquired}
end

local function fallback(tool)
	local folder=Instance.new("Folder")
	folder.Name="MK1PrimitiveFallback_NotMasterAsset"
	local records={}
	local function add(name,kind,size,center,color,shape,rotation,pivot)
		local part=Instance.new("Part")
		configure(part)
		part.Name,part.Size,part.Color=name,size,color
		if shape then part.Shape=shape end
		part.Parent=folder
		table.insert(records,{part=part,size=size,rotation=rotation or CFrame.identity,
			data={name=kind,center={center.X,center.Y,center.Z},pivot=pivot or {0,0,0},axis={0,1,0}}})
		return part
	end
	local white,blue,dark,orange=Color3.fromRGB(232,237,240),Color3.fromRGB(50,78,100),Color3.fromRGB(37,44,56),Color3.fromRGB(246,184,93)
	add("Motor","MotorHousing",Vector3.new(.9,.96,.96),Vector3.new(0,.63,.12),blue,Enum.PartType.Cylinder,CFrame.Angles(0,math.pi/2,0))
	add("Grip","Mechanicals",Vector3.new(.28,1.12,.32),Vector3.new(0,-.35,.15),dark)
	local chamber=add("Chamber","ChamberGlass",Vector3.new(.83,.72,.72),Vector3.new(0,.13,-.72),Color3.fromRGB(170,193,207),Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2))
	chamber.Transparency=.7
	add("Filter","WhiteShell",Vector3.new(.59,.28,.28),Vector3.new(0,.12,-.72),white,Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2))
	add("Fill","DustFill",Vector3.new(.6,.6,.6),Vector3.new(0,.02,-.72),Color3.fromRGB(153,152,154),Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2),{0,-.28,-.72})
	add("Trigger","Trigger",Vector3.new(.1,.3,.1),Vector3.new(0,0,-.16),orange,nil,nil,{0,.12,-.08})
	for i=0,7 do
		local angle=i*math.pi/4
		add("Blade"..i,"Turbine",Vector3.new(.2,.025,.05),Vector3.new(.18*math.cos(angle),.46,-.72+.18*math.sin(angle)),white,nil,CFrame.Angles(0,-angle,0),{0,.46,-.72})
	end
	for _,item in {{0,-.54,.85,.05},{0,-.26,.85,.05},{-.4,-.4,.05,.28},{.4,-.4,.05,.28}} do
		add("MouthRail","MotorHousing",Vector3.new(item[3],item[4],.3),Vector3.new(item[1],item[2],-1.5),blue)
	end
	local logo=add("Logo","LogoPlate",Vector3.new(.05,.14,.34),Vector3.new(.49,.48,-.02),white)
	wordmark(logo)
	local light=add("PowerIndicator","StatusLights",Vector3.one*.08,Vector3.new(0,1.11,.06),Color3.fromRGB(93,212,208),Enum.PartType.Ball)
	light.Material=Enum.Material.Neon
	return {folder=folder,records=records,tool=tool,angle=0,fallback=true}
end

function Visuals.create(tool)
	if tool:GetAttribute("ImportedVacuumVisual") then
		local records={}
		for _,record in Geometry.parts do
			local part=tool:WaitForChild(record.name,5)
			assert(part,"Imported MK1 component has not replicated: "..record.name)
			-- DustFill.Size is already animated locally. Capturing that shrunk
			-- size on re-equip compounds the scale and eventually empties the model.
			local original=vector(record.size)
			local size=Vector3.new(math.max(.05,original.X),math.max(.05,original.Y),math.max(.05,original.Z))
			table.insert(records,{part=part,data=record,size=size,joint=tool.Handle:FindFirstChild("VacuumJoint_"..record.name)})
		end
		return {records=records,tool=tool,angle=0,imported=true}
	end
	local ok,model=pcall(runtimeModel,tool)
	if not ok then
		warn("Dustfall MK1: actual runtime meshes unavailable. Import GameReady GLB for premium visuals. Using functional primitive fallback. "..tostring(model))
		model=fallback(tool)
	end
	return model
end

function Visuals.loading(tool) return fallback(tool) end

function Visuals.update(model,dt,ratio,suction)
	local tool=model.tool
	local handle=tool:FindFirstChild("Handle")
	if not handle then return end
	local active=if suction~=nil then suction else tool:GetAttribute("SuctionActive")==true
	local smoothing=1-math.exp(-dt*12)
	model.spin=(model.spin or 0)+((if active then Config.TurbineSpeed else 0)-(model.spin or 0))*smoothing
	model.fill=(model.fill or ratio)+(ratio-(model.fill or ratio))*smoothing
	model.trigger=(model.trigger or 0)+((if active then -.16 else 0)-(model.trigger or 0))*smoothing
	model.angle=(model.angle+dt*model.spin)%(math.pi*2)
	for _,record in model.records do
		local part,data=record.part,record.data
		local center,pivot,axis=vector(data.center),vector(data.pivot),vector(data.axis)
		local transform=CFrame.identity
		if data.name=="Turbine" then transform=CFrame.fromAxisAngle(axis,model.angle)
		elseif data.name=="Trigger" then transform=CFrame.Angles(model.trigger,0,0)
		elseif data.name=="DustFill" then
			part.Material=Enum.Material.Sand
			local fill=math.clamp(model.fill,0,1)
			local height=record.size.Y
			if model.fallback then
				part.Size=Vector3.new(math.max(.01,record.size.X*fill),record.size.Y,record.size.Z)
				height=record.size.X
			else part.Size=Vector3.new(record.size.X,math.max(.01,record.size.Y*fill),record.size.Z) end
			part.Transparency=if fill<.001 then 1 else .05
			transform=CFrame.new(0,-height*.5*(1-fill),0)
		end
		if data.name=="StatusLights" then part.Material=Enum.Material.Neon end
		if record.joint then record.joint.Transform=transform
		elseif not model.imported then
			part.CFrame=handle.CFrame*CFrame.new(pivot)*transform*CFrame.new(center-pivot)*(record.rotation or CFrame.identity)
		end
	end
	if model.folder and not model.folder.Parent then model.folder.Parent=tool end
end

function Visuals.destroy(model)
	if model.released then return end
	model.released=true
	if model.folder then model.folder:Destroy() end
	for _,entry in model.leases or {} do entry.refs-=1 end
	discardUnused()
end

return Visuals
