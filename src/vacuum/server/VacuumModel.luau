local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Config=require(Shared.VacuumConfig)
local Definitions=require(Shared.EquipmentDefinitions)
local Surface=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetSurfaceUtilities)
local Model={}

local function vector(array) return Vector3.new(array[1],array[2],array[3]) end
local function configure(part)
	part.Anchored=false
	part.Massless=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
end

function Model.create(definition)
	definition=definition or Definitions.ById.MK1
	local Geometry=require(Shared[definition.Geometry])
	local tool=Instance.new("Tool")
	tool.Name=definition.Name
	tool.ToolTip=string.format("Hold to vacuum • %d dust • %d/s • %g stud radius",definition.Capacity,definition.Rate,definition.Radius)
	tool.CanBeDropped=false
	tool.RequiresHandle=true
	tool.Grip=CFrame.identity
	tool:SetAttribute("DustfallVacuum",true)
	tool:SetAttribute("DustfallVacuumMK1",definition.Id=="MK1")
	tool:SetAttribute("EquipmentId",definition.Id)
	tool:SetAttribute("SuctionActive",false)
	local handle=Instance.new("Part")
	handle.Name="Handle"
	handle.Size=Vector3.new(0.22,0.65,0.28)
	handle.Transparency=1
	configure(handle)
	handle.Parent=tool
	local nozzle=Instance.new("Attachment")
	nozzle.Name="VacuumNozzle"
	nozzle.CFrame=definition.NozzleOffset
	nozzle.Parent=handle
	local assets=game:GetService("ServerStorage"):FindFirstChild("DustfallAssets")
	local template=assets and assets:FindFirstChild(definition.Model)
	local imported={}
	if template then
		for _,record in Geometry.parts do
			local source=template:FindFirstChild(record.name,true)
			if not source or not source:IsA("MeshPart") then imported={}; break end
			table.insert(imported,{source,record})
		end
	end
	if #imported==#Geometry.parts then
		for _,item in imported do
			local part,record=item[1]:Clone(),item[2]
			for _,child in part:GetDescendants() do
				if child:IsA("JointInstance") or child:IsA("WeldConstraint") then child:Destroy() end
			end
			configure(part)
			part.Name=record.name
			local size=vector(record.size)
			part.Size=Vector3.new(math.max(.05,size.X),math.max(.05,size.Y),math.max(.05,size.Z))
			part.CFrame=CFrame.new(vector(record.center))
			if record.name=="ChamberGlass" then part.Transparency=.65 end
			if record.name=="DustFill" then part.Transparency=1 end
			part.Parent=tool
			if record.name=="Turbine" or record.name=="Trigger" or record.name=="DustFill" then
				local joint=Instance.new("Motor6D")
				joint.Name="VacuumJoint_"..record.name
				joint.Part0,joint.Part1=handle,part
				joint.C0=CFrame.new(vector(record.pivot))
				joint.C1=CFrame.new(vector(record.pivot)-vector(record.center))
				joint.Parent=handle
			else
				local weld=Instance.new("WeldConstraint")
				weld.Part0,weld.Part1,weld.Parent=handle,part,part
			end
		end
	end
	tool:SetAttribute("ImportedVacuumVisual",#imported==#Geometry.parts)
	return tool,nozzle
end

function Model.pose(character,tool,root,state)
	local hand=character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then return end
	local humanoid=character:FindFirstChildOfClass("Humanoid")
	local groundOffset=if humanoid then Surface.characterOffset(character,root,humanoid) else Config.ReferenceGroundOffset
	local hold=CFrame.new(0,Config.ReferenceGroundOffset-groundOffset,0)*Config.HoldOffset
	local grip=hand:FindFirstChild("RightGrip")
	if grip and grip:IsA("JointInstance") and grip.Part1==tool.Handle then
		-- Root-relative, not world-Y-relative. Both nozzle pose and hand target
		-- therefore work on the sides and underside of the spherical Moon.
		grip.C0=hand.CFrame:ToObjectSpace(root.CFrame*hold)
		grip.C1=CFrame.identity
	end
	if not state.poseCreated then
		state.poseCreated=true
		local upper=character:FindFirstChild("RightUpperArm")
		if upper and humanoid then
			local target=Instance.new("Attachment")
			target.Name="VacuumHandTarget"
			target.CFrame=hold*Config.HandContact
			target.Parent=root
			local control=Instance.new("IKControl")
			control.Name="VacuumHandPose"
			control.Type=Enum.IKControlType.Transform
			control.ChainRoot,control.EndEffector,control.Target=upper,hand,target
			control.Weight,control.SmoothTime=1,0.1
			control.Parent=humanoid
			state.ik,state.target=control,target
		else
			local torso=character:FindFirstChild("Torso")
			local shoulder=torso and torso:FindFirstChild("Right Shoulder")
			if shoulder and shoulder:IsA("Motor6D") then
				state.shoulder,state.originalShoulder=shoulder,shoulder.C0
				shoulder.C0=shoulder.C0*CFrame.Angles(0,0,math.rad(65))
			end
		end
	end
	if state.target then state.target.CFrame=hold*Config.HandContact end
end

function Model.releasePose(state)
	if state.ik then state.ik:Destroy(); state.ik=nil end
	if state.target then state.target:Destroy(); state.target=nil end
	if state.shoulder and state.shoulder.Parent then state.shoulder.C0=state.originalShoulder end
	state.shoulder,state.originalShoulder,state.poseCreated=nil,nil,false
end

return Model
