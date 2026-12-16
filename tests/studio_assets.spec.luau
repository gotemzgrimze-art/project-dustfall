-- Engine doubles for axis-aligned imports. Intentionally start far from origin at the wrong scale.
function methods:GetPivot() return if self.PrimaryPart then self.PrimaryPart.CFrame else self.WorldPivot or CFrame.identity end
function methods:GetBoundingBox()
	local lo,hi=vec(999,999,999),vec(-999,-999,-999)
	for _,p in self:GetChildren() do
		local a,b=p.Position-p.Size*.5,p.Position+p.Size*.5
		lo=vec(math.min(lo.X,a.X),math.min(lo.Y,a.Y),math.min(lo.Z,a.Z))
		hi=vec(math.max(hi.X,b.X),math.max(hi.Y,b.Y),math.max(hi.Z,b.Z))
	end
	return CFrame.new((lo+hi)*.5),hi-lo
end
local files,prepare,report=modules.StudioAssetCatalog,modules.StudioMeshImport,modules.StudioAssetReport
local selected={}
services.Selection={Get=function() return selected end}
services.RunService.IsRunning=function() return false end
local storage=services.ServerStorage
local total,count=0,0
for _,row in report.inventory(storage) do assert(row.status=="Missing") end
for name in files do assert(actual[name],name) end
for name,records in actual do
	local entry=assert(files[name],name)
	local model=Instance.new("Model")
	model.Name=name..".glb"
	for key in entry.bounds do assert(records[key],name.."/"..key) end
	for key,record in records do
		local b=assert(entry.bounds[key],name.."/"..key)
		for _,field in {"size","center"} do
			local error=(vec(table.unpack(record[field]))-vec(table.unpack(b[field]))).Magnitude
			assert(error<.002,name.."/"..key.." "..field.." error "..error)
		end
		local node=Instance.new("Model")
		node.Name,node.Parent=key.."_Node",model
		local mesh=Instance.new("MeshPart")
		mesh.Name,mesh.MeshId,mesh.Parent="primitive","test-only",node
		mesh.Size=vec(table.unpack(record.size))*2
		mesh.CFrame=CFrame.new(100,200,300)
		count+=1
	end
	if entry.kind=="expansion" then table.insert(selected,1,model) else table.insert(selected,model) end
	total+=1
end
local event="Dustfall_SupplyPod_GameReady"
for _,model in selected do
	if model.Name==event..".glb" then
		local bad=model:Clone()
		bad:GetChildren()[1]:Destroy()
		assert(not pcall(prepare.one,event,bad) and not storage:FindFirstChild(files[event].folder))
	end
end
services.RunService.IsRunning=function() return true end
assert(not pcall(prepare.prepare))
services.RunService.IsRunning=function() return false end
assert(prepare.prepare()==total and total==41)
local rows=report.inventory(storage)
for _,row in rows do
	if row.kind~="rock" then assert(row.status=="Imported and valid",row.name.." "..row.status) end
end
for id,item in modules.EquipmentDefinitions.ById do
	local avatar=Instance.new("Model")
	local tool,nozzle=modules.VacuumModel.create(item)
	tool.Parent=avatar
	assert(tool:GetAttribute("ImportedVacuumVisual") and nozzle.Parent==tool.Handle)
	assert((nozzle.CFrame.Position-item.NozzleOffset.Position).Magnitude<.0001)
	for _,record in modules[item.Geometry].parts do
		local part=tool:FindFirstChild(record.name)
		assert(part and not part.CanCollide and part.Massless and not part.Anchored)
		if record.name=="Trigger" or record.name=="DustFill" or record.name=="Turbine" then
			local motor=tool.Handle:FindFirstChild("VacuumJoint_"..record.name)
			assert(motor and motor.Part1==part and motor.Part0==tool.Handle)
			assert(((motor.C0*motor.C1:Inverse()).Position-vec(table.unpack(record.center))).Magnitude<.0001)
		end
	end
	local status=modules.StudioAssetPage.observe(nil,{character=avatar})[item.Model]
	assert(status.imported and not status["missing nozzle"])
	avatar:Destroy()
end
local old=storage.DustfallAssets.VacuumMK1
assert(not pcall(prepare.one,"Dustfall_MK1_GameReady",old) and storage.DustfallAssets.VacuumMK1==old)
old.ChamberGlass:Destroy()
local partial=modules.VacuumModel.create(modules.EquipmentDefinitions.ById.MK1)
assert(not partial:GetAttribute("ImportedVacuumVisual") and not partial:FindFirstChild("DustFill"))
for _,row in report.inventory(storage) do
	if row.name=="VacuumMK1" then assert(row.status:find("missing ChamberGlass")) end
end
print("PASS",total,"GLBs",count,"components",#rows-1,"installed models, edit guard, missing part, duplicate and damaged template")
local liveRoot=Instance.new("Model")
local tool=Instance.new("Tool")
tool:SetAttribute("EquipmentId","MK1")
tool.Parent=liveRoot
local fallback=Instance.new("Folder")
fallback.Name,fallback.Parent="MK1PrimitiveFallback_NotMasterAsset",tool
local eventRoot=Instance.new("Model")
eventRoot.Parent=liveRoot
eventRoot:SetAttribute("VisualTemplate","SupplyPod")
eventRoot:SetAttribute("ImportedVisual",false)
local observe=modules.StudioAssetPage.observe
local live=observe(nil,{character=liveRoot})
assert(live.VacuumMK1["fallback geometry"] and live.VacuumMK1["missing nozzle"])
assert(live.SupplyPod["fallback geometry"] and not live.VacuumMK2)
eventRoot:SetAttribute("ImportedVisual",true)
fallback.Name="ActualMK1MeshVisuals"
live=observe(nil,{character=liveRoot})
assert(live.SupplyPod.imported and live.VacuumMK1["runtime mesh"] and not live.VacuumMK1["fallback geometry"])
