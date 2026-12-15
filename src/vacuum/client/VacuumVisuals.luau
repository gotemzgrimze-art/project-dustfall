local Replicated=game:GetService("ReplicatedStorage")
local AssetService=game:GetService("AssetService")
local Definitions=require(Replicated.DustfallVacuum.EquipmentDefinitions)
local Visuals={}
local sources={}
local unavailable=false
local SKINS={
	SilverCleaner={shell={190,204,214},frame={75,94,108},accent={93,212,208},status={93,212,208}},
	PrismaticCyclone={shell={239,243,246},frame={30,36,46},accent={93,212,208},status={180,130,255}},
	BlackTitanium={shell={48,55,64},frame={31,36,44},accent={108,129,142},status={93,212,208}},
	GoldenLunar={shell={238,238,229},frame={113,91,53},accent={218,176,100},status={255,214,121}},
	FrozenCrystal={shell={213,229,237},frame={102,145,165},accent={170,227,244},status={174,235,250}},
	Meteorite={shell={69,74,79},frame={44,48,54},accent={232,132,70},status={255,159,87}},
	SupporterAccent={shell={232,237,240},frame={50,78,100},accent={246,184,93},status={93,212,208}},
}
local function skinColor(name,skin,original)
	if name=="DustFill" then return original end
	local slot=if name:find("White") or name:find("Armor") then "shell"
		elseif name:find("Navy") or name:find("Titanium") or name:find("Motor") or name:find("Mechanical") then "frame"
		elseif name:find("Orange") or name:find("Safety") or name:find("Accent") then "accent"
		elseif name=="StatusLights" or name:find("RGB") then "status" else nil
	if not slot then return original end
	local rgb=skin[slot];return Color3.fromRGB(rgb[1],rgb[2],rgb[3])
end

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

local function definition(tool) return Definitions.ById[tool:GetAttribute("EquipmentId")] or Definitions.ById.MK1 end
local function geometry(tool) return require(Replicated.DustfallVacuum[definition(tool).Geometry]) end

local function wordmark(part,id)
	local gui=Instance.new("SurfaceGui")
	gui.Name="OriginalDustfallMark"
	gui.Face=Enum.NormalId.Right
	gui.CanvasSize=Vector2.new(512,256)
	gui.Parent=part
	local label=Instance.new("TextLabel")
	label.Size=UDim2.fromScale(1,1)
	label.BackgroundTransparency=1
	label.Text="DUSTFALL\nLUNAR / "..id
	label.TextColor3=Color3.fromRGB(50,78,100)
	label.Font=Enum.Font.GothamBold
	label.TextScaled=true
	label.Parent=gui
end

local function source(record,id)
	local key=id..":"..record.name
	if sources[key] then return sources[key] end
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
	sources[key]=entry
	return entry
end

local function runtimeModel(tool)
	local item=definition(tool)
	local Geometry=geometry(tool)
	assert(not unavailable,"Runtime mesh API disabled after an earlier allocation failure")
	local folder=Instance.new("Folder")
	folder.Name="Actual"..item.Id.."MeshVisuals"
	local records={}
	local acquired={}
	local ok,message=pcall(function()
		for _,record in Geometry.parts do
			local entry=source(record,item.Id)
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
			if record.name=="LogoPlate" then wordmark(part,item.Id) end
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
	local item=definition(tool)
	local tier=item.Tier
	local folder=Instance.new("Folder")
	folder.Name=item.Id.."PrimitiveFallback_NotMasterAsset"
	local records={}
	local function add(name,kind,size,center,color,shape,rotation,pivot)
		if tier>1 then
			local scale=if kind=="MotorHousing" then 1+(tier-1)*.10 elseif kind=="ChamberGlass" or kind=="DustFill" then 1+(tier-1)*.14 else 1
			size=Vector3.new(size.X*scale,size.Y*scale,size.Z*scale)
			if name=="MouthRail" then center=Vector3.new(center.X*(1+(tier-1)*.13),center.Y,item.NozzleZ+.15) end
		end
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
	for _,rail in {{0,-.54,.85,.05},{0,-.26,.85,.05},{-.4,-.4,.05,.28},{.4,-.4,.05,.28}} do
		add("MouthRail","MotorHousing",Vector3.new(rail[3],rail[4],.3),Vector3.new(rail[1],rail[2],-1.5),blue)
	end
	local logo=add("Logo","LogoPlate",Vector3.new(.05,.14,.34),Vector3.new(.49,.48,-.02),white)
	wordmark(logo,item.Id)
	if tier>=4 then
		for _,side in {-1,1} do
			add("AuxiliaryMotor","MotorHousing",Vector3.new(.6,.48,.48),Vector3.new(side*.6,.65,.26),blue,Enum.PartType.Cylinder,CFrame.Angles(0,math.pi/2,0))
		end
	elseif tier==3 then
		for index=-1,1 do add("CycloneCrown","MotorHousing",Vector3.new(.4,.34,.34),Vector3.new(index*.32,1.12,-.12),blue,Enum.PartType.Cylinder,CFrame.Angles(0,0,math.pi/2)) end
	end
	local light=add("PowerIndicator","StatusLights",Vector3.one*.08,Vector3.new(0,1.11,.06),Color3.fromRGB(93,212,208),Enum.PartType.Ball)
	light.Material=Enum.Material.Neon
	return {folder=folder,records=records,tool=tool,angle=0,fallback=true}
end

function Visuals.create(tool)
	local Geometry=geometry(tool)
	if tool:GetAttribute("ImportedVacuumVisual") then
		local records={}
		for _,record in Geometry.parts do
			local part=tool:WaitForChild(record.name,5)
			assert(part,"Imported MK1 component has not replicated: "..record.name)
			-- DustFill.Size is already animated locally. Capturing that shrunk
			-- size on re-equip compounds the scale and eventually empties the model.
			local size=vector(record.size)
			table.insert(records,{part=part,data=record,size=size,joint=tool.Handle:FindFirstChild("VacuumJoint_"..record.name)})
		end
		return {records=records,tool=tool,angle=0,imported=true}
	end
	local ok,model=pcall(runtimeModel,tool)
	if not ok then
		warn("Dustfall "..definition(tool).Id..": runtime meshes unavailable. Import its GameReady GLB for detailed visuals. Using provisional primitive fallback. "..tostring(model))
		model=fallback(tool)
	end
	return model
end

function Visuals.loading(tool) return fallback(tool) end

-- Fit the visible parts in camera space. The invisible handle and Tool
-- bounds include grip offsets that can otherwise leave the nozzle offscreen.
function Visuals.framePreview(model,viewport)
	local camera=viewport.CurrentCamera
	local axis=Vector3.new(1,.42,-.54).Unit
	local right=Vector3.yAxis:Cross(axis).Unit
	local up=axis:Cross(right)
	local points={}
	local left,bottom,back=math.huge,math.huge,math.huge
	local rightEdge,top,front=-math.huge,-math.huge,-math.huge
	for _,record in model.records do
		local part=record.part
		if part.Transparency==1 then continue end
		local half=part.Size*.5
		for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do
			local point=part.CFrame:PointToWorldSpace(Vector3.new(x*half.X,y*half.Y,z*half.Z))
			local u,v,w=right:Dot(point),up:Dot(point),axis:Dot(point)
			left,bottom,back=math.min(left,u),math.min(bottom,v),math.min(back,w)
			rightEdge,top,front=math.max(rightEdge,u),math.max(top,v),math.max(front,w)
			table.insert(points,Vector3.new(u,v,w))
		end end end
	end
	if #points==0 then return end
	local mid=Vector3.new(left+rightEdge,bottom+top,back+front)*.5
	local center=right*mid.X+up*mid.Y+axis*mid.Z
	local function fit()
		local size=viewport.AbsoluteSize
		local aspect=if size and size.Y>0 and size.X>0 then size.X/size.Y else 1
		local distance=0
		local scale=1.12/math.tan(math.rad(camera.FieldOfView*.5))
		for _,point in points do
			local d=point-mid
			distance=math.max(distance,d.Z+math.max(.6,math.abs(d.X)*scale/aspect,math.abs(d.Y)*scale))
		end
		camera.CFrame=CFrame.lookAt(center+axis*distance,center,Vector3.yAxis)
	end
	fit()
	model.resizeConnection=viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
end

function Visuals.preview(id,parent)
	local tool=Instance.new("Tool")
	tool.Name="Preview_"..id
	tool:SetAttribute("EquipmentId",id)
	local handle=Instance.new("Part")
	handle.Name,handle.Transparency,handle.Anchored="Handle",1,true
	handle.CFrame=CFrame.identity
	handle.Parent=tool
	tool.Parent=parent
	local previews=Replicated.DustfallVacuum:FindFirstChild("ImportedPreviews")
	local template=previews and previews:FindFirstChild(definition(tool).Model)
	local model
	if template then
		local records={}
		local folder=template:Clone()
		for _,data in geometry(tool).parts do
			local part=folder:FindFirstChild(data.name)
			if not part or not part:IsA("MeshPart") then break end
			table.insert(records,{part=part,data=data,size=part.Size})
		end
		if #records==#geometry(tool).parts then
			model={folder=folder,records=records,tool=tool,angle=0}
		else
			folder:Destroy()
		end
	end
	local ok=true
	if not model then ok,model=pcall(Visuals.create,tool) end
	if not ok then tool:Destroy(); error(model) end
	model.preview=true
	Visuals.update(model,0,0,false)
	local viewport=parent.Parent
	if viewport and viewport:IsA("ViewportFrame") and viewport.CurrentCamera and viewport.Name~="CosmeticPreview" then
		Visuals.framePreview(model,viewport)
	end
	return model
end

function Visuals.update(model,dt,ratio,suction,reducedMotion)
	local tool=model.tool
	local handle=tool:FindFirstChild("Handle")
	if not handle then return end
	local active=if suction~=nil then suction else tool:GetAttribute("SuctionActive")==true
	local skinId=tool:GetAttribute("CosmeticSkinId")
	if model.appliedSkin~=skinId then
		model.appliedSkin=skinId
		local skin=SKINS[skinId]
		for _,record in model.records do
			local data=record.data
			if not record.originalColor then record.originalColor=if data.color then Color3.fromRGB(data.color[1],data.color[2],data.color[3]) else record.part.Color end
			local original=record.originalColor
			record.part.Color=if skin then skinColor(data.name,skin,original) else original
		end
	end
	local smoothing=1-math.exp(-dt*12)
	model.spin=(model.spin or 0)+((if active then definition(tool).Effects.TurbineSpeed else 0)-(model.spin or 0))*smoothing
	local level=math.clamp(ratio,0,1)
	local previous=model.fill or level
	model.fill=if reducedMotion or math.abs(level-previous)<.001 then level else previous+(level-previous)*smoothing
	model.trigger=(model.trigger or 0)+((if active then -.16 else 0)-(model.trigger or 0))*smoothing
	if not reducedMotion then model.angle=(model.angle+dt*model.spin)%(math.pi*2) end
	local rgb=definition(tool).Effects.RGB or skinId=="PrismaticCyclone"
	model.rgbClock=(model.rgbClock or 0)+dt*(if active then .16 else .08)
	model.rgbPower=(model.rgbPower or 0)+((if active then 1 else 0)-(model.rgbPower or 0))*smoothing
	model.rgbElapsed=(model.rgbElapsed or 0)+dt
	local updateRGB=rgb and (model.rgbElapsed>=1/15 or not model.rgbInitialized)
	if updateRGB then
		model.rgbElapsed=0
		model.rgbInitialized=true
		local ok,reduced=pcall(function() return game:GetService("GuiService").ReducedMotionEnabled end)
		reduced=reducedMotion or (ok and reduced)
		model.rgbHue=if reduced then .48 else model.rgbClock%1
		model.rgbValue=math.clamp(.78+.18*model.rgbPower+(if reduced then 0 else .04*model.rgbPower*math.sin(model.rgbClock*math.pi*8)),0,1)
	end
	for _,record in model.records do
		local part,data=record.part,record.data
		if not record.centerVector then
			record.centerVector,record.pivotVector,record.axisVector=vector(data.center),vector(data.pivot),vector(data.axis)
		end
		local center,pivot,axis=record.centerVector,record.pivotVector,record.axisVector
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
		if updateRGB then
			if data.name:match("^RGB") or data.name=="StatusLights" then
				local offset=if data.name:find("Strips") then .28 elseif data.name:find("Nozzle") then .55 else 0
				part.Material=Enum.Material.Neon
				part.Color=Color3.fromHSV((model.rgbHue+offset)%1,.58,model.rgbValue)
			elseif data.name=="ChamberGlass" then
				part.Color=Color3.fromRGB(169,201,218):Lerp(Color3.fromHSV(model.rgbHue,.4,1),.08)
			end
		end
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
	if model.resizeConnection then model.resizeConnection:Disconnect() end
	if model.folder then model.folder:Destroy() end
	if model.preview then model.tool:Destroy() end
	for _,entry in model.leases or {} do entry.refs-=1 end
	discardUnused()
end

return Visuals
