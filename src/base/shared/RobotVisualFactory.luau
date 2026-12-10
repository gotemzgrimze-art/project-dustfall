-- Client/Viewport-only geometry. Server movement replicates one proxy per rover.
local Replicated=game:GetService("ReplicatedStorage")
local Recipes=require(script.Parent.RobotRecipes)
local Config=require(script.Parent.RobotDefinitions).R1
local Factory={}
local SKINS={
	CyberSweeper={White={65,82,99},Navy={35,57,78},Orange={93,212,208},Cyan={93,212,208}},
	GoldenExplorer={White={239,239,230},Navy={95,91,82},Orange={218,176,100},Cyan={255,218,146}},
	ArcticRover={White={221,237,243},Navy={94,138,161},Orange={180,221,236},Cyan={174,235,250}},
	LegendaryExplorer={White={234,237,239},Navy={63,57,85},Orange={218,176,100},Cyan={185,153,255}},
}
local function component(parent,name)
	local templates=Replicated:FindFirstChild("DustfallRobotAssets")
	local source=templates and templates:FindFirstChild(name)
	local model
	if source then model=source:Clone();model:PivotTo(CFrame.identity)
	else
		model=Instance.new("Model")
		model.Name=name
		for _,entry in Recipes.components[name] do
			local part=Instance.new("Part")
			part.Name=entry.color
			part.Size=Vector3.new(table.unpack(entry.size))
			part.CFrame=CFrame.new(table.unpack(entry.position))*CFrame.fromEulerAnglesXYZ(math.rad(entry.rotation[1]),math.rad(entry.rotation[2]),math.rad(entry.rotation[3]))
			if entry.shape=="Cylinder" then
				part.Shape=Enum.PartType.Cylinder
				part.Size=Vector3.new(entry.size[2],entry.size[1],entry.size[3])
				part.CFrame*=CFrame.Angles(0,0,math.pi/2)
			elseif entry.shape=="Ring" then
				-- Lightweight native ring proxy. Imported GLB preserves open torus geometry.
				part.Shape=Enum.PartType.Cylinder
				part.Size=Vector3.new(entry.size[2],entry.size[1],entry.size[3])
				part.CFrame*=CFrame.Angles(0,0,math.pi/2)
			end
			part.Transparency=entry.alpha
			part.Color=Color3.fromRGB(table.unpack(Recipes.colors[entry.color]))
			part.Material=if entry.color=="Cyan" then Enum.Material.Neon else Enum.Material.SmoothPlastic
			part.Parent=model
		end
		model:SetAttribute("ProvisionalNativeVisual",true)
	end
	model.WorldPivot=CFrame.identity
	for _,part in model:GetDescendants() do if part:IsA("BasePart") then part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false end end
	model.Parent=parent
	return model
end
function Factory.create(parent)
	local model=Instance.new("Model")
	model.Name,model.WorldPivot="LunarSweeperR1Visual",CFrame.identity
	model.Parent=parent
	local body=component(model,"R1Body")
	local sensor=component(model,"R1Sensor")
	local fan=component(model,"R1Fan")
	local wheels={}
	for _,x in {-1.95,1.95} do for _,z in {-1.25,0,1.25} do
		table.insert(wheels,{model=component(model,"R1Wheel"),offset=CFrame.new(x,.65,z)})
	end end
	local fill=Instance.new("Part")
	fill.Name,fill.Shape="DustFill",Enum.PartType.Cylinder
	fill.Anchored,fill.CanCollide,fill.CanTouch,fill.CanQuery=true,false,false,false
	fill.Color,fill.Material=Color3.fromRGB(153,152,154),Enum.Material.SmoothPlastic
	fill.Parent=model
	local brand=Instance.new("Part")
 brand.Name,brand.Size,brand.Transparency="DustfallMark",Vector3.new(1.2,.45,.02),1
 brand.Anchored,brand.CanCollide,brand.CanTouch,brand.CanQuery=true,false,false,false
 brand.Parent=model
 local gui=Instance.new("SurfaceGui")
 gui.Face,gui.CanvasSize,gui.LightInfluence,gui.Parent=Enum.NormalId.Front,Vector2.new(240,90),0,brand
 local text=Instance.new("TextLabel")
 text.Size,text.BackgroundTransparency=UDim2.fromScale(1,1),1
 text.Text,text.Font,text.TextSize,text.TextColor3="DUSTFALL / R1",Enum.Font.GothamBold,26,Color3.fromRGB(50,78,100)
 text.Parent=gui
 local status=Instance.new("Part")
 status.Name,status.Size="RobotStatus",Vector3.new(.4,.08,.28)
 status.Anchored,status.CanCollide,status.CanTouch,status.CanQuery=true,false,false,false
 status.Material,status.Parent=Enum.Material.Neon,model
 local visual={model=model,body=body,wheels=wheels,sensor=sensor,fan=fan,fill=fill,status=status,brand=brand,spin=0,sensorSpin=0,fanSpin=0}
	Factory.update(visual,CFrame.identity,0,0,0,"IDLE")
	return visual
end
function Factory.applySkin(visual,id)
	if visual.skinId==id then return end
	visual.skinId=id
	visual.originalColors=visual.originalColors or {}
	local palette=SKINS[id]
	for _,part in visual.model:GetDescendants() do
		if not part:IsA("BasePart") or part==visual.fill or part==visual.status then continue end
		if not visual.originalColors[part] then visual.originalColors[part]=part.Color end
		local slot=part.Name:match("__(%a+)") or part.Name:match("^(%a+)_") or part.Name
		local rgb=palette and palette[slot]
		part.Color=if rgb then Color3.fromRGB(rgb[1],rgb[2],rgb[3]) else visual.originalColors[part]
	end
end
function Factory.update(visual,pose,dt,speed,ratio,state)
	if state=="IDLE" and speed==0 and visual.idlePose==pose and visual.idleRatio==ratio then return end
	visual.idlePose=if state=="IDLE" and speed==0 then pose else nil
	visual.idleRatio=ratio
	visual.spin+=speed*dt/Config.WheelRadius
	visual.fanSpin+=dt*(if state=="CLEANING" then 35 else 0)
	visual.fan:PivotTo(pose*CFrame.new(0,1.15,-2.86)*CFrame.Angles(0,0,visual.fanSpin))
	visual.status.CFrame=pose*CFrame.new(-.7,2.6,.45)
	visual.status.Color=Color3.fromRGB(93,212,208)
	visual.status.Transparency=if state=="IDLE" then .7 elseif state=="CHARGING" then .25+.2*math.sin(visual.sensorSpin*3) else .05
	visual.sensorSpin+=dt*(if state=="IDLE" then 0 else .9)
	visual.body:PivotTo(pose)
	visual.brand.CFrame=pose*CFrame.new(-.85,1.85,-1.49)
	visual.sensor:PivotTo(pose*CFrame.new(0,2.8,-.3)*CFrame.Angles(0,visual.sensorSpin,0))
	for index,wheel in visual.wheels do
  local suspension=if speed>.1 then math.sin(visual.spin*.8+index)*.025 else 0
  wheel.model:PivotTo(pose*wheel.offset*CFrame.new(0,suspension,0)*CFrame.Angles(visual.spin,0,0))
 end
	local height=math.max(.02,1.35*math.clamp(ratio,0,1))
	visual.fill.Size=Vector3.new(height,.88,.88)
	visual.fill.Transparency=if ratio<=0 then 1 else .1
	visual.fill.CFrame=pose*CFrame.new(.75,1+height/2,.45)*CFrame.Angles(0,0,math.pi/2)
end
return Factory
