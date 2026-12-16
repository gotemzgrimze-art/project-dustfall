-- On-demand, read-only structural checks. The client adds what it actually sees.
local files=require(script.Parent.StudioAssetCatalog)
local Report={}
local function near(a,b) return (a-b).Magnitude<.025 end
local function validate(model,name,entry,bounds)
	if not model:IsA("Model") or model.Archivable==false then return "expected a cloneable Model" end
	local found={}
	for _,part in model:GetDescendants() do
		if part:IsA("LuaSourceContainer") or part:IsA("JointInstance") or part:IsA("WeldConstraint") then return "unexpected "..part.Name end
		if not part:IsA("BasePart") then continue end
		local key=if entry.kind=="expansion" and part.Name=="ImportPivot" then "__ImportPivot" else part.Name
		local record=bounds[key]
		if not record or found[key] or part.Parent~=model then return "extra, duplicate or nested "..key end
		found[key]=true
		if not part.Anchored or part.CanCollide or part.CanTouch or part.CanQuery or part.Archivable==false then return "unsafe flags on "..key end
		if not near(part.Position,Vector3.new(table.unpack(record.center))) or
			not near(part.CFrame.UpVector,Vector3.yAxis) or not near(part.CFrame.RightVector,Vector3.xAxis) then return "transform of "..key end
		if key=="__ImportPivot" then
			if model.PrimaryPart~=part or part.Transparency~=1 then return "origin marker" end
		elseif not part:IsA("MeshPart") or part.MeshId=="" then return "missing mesh content on "..key
		elseif record.alpha and math.abs(part.Transparency-record.alpha)>.02 then return "transparency of "..key
		elseif not near(part.Size,Vector3.new(table.unpack(record.size))) then return "size of "..key end
	end
	for key in bounds do if not found[key] then return "missing "..key end end
	local origin=Vector3.zero
	if entry.kind=="expansion" then
		if model:GetAttribute("VisualRevision")~=entry.recipe.VisualRevision or not model:GetAttribute("ImportedGameReady") then return "wrong expansion revision" end
		origin=Vector3.new(table.unpack(bounds.__ImportPivot.center))
	elseif entry.kind=="events" or name=="SupporterFlag" then
		local frame,size=model:GetBoundingBox()
		origin=frame.Position-Vector3.new(0,if entry.kind=="events" then size.Y/2 else 0,0)
	end
	local pivot=model:GetPivot()
	if not near(pivot.Position,origin) or not near(pivot.UpVector,Vector3.yAxis) or not near(pivot.RightVector,Vector3.xAxis) then return "model pivot" end
end

function Report.inventory(storage)
	local rows={}
	for _,entry in files do
		local folder=storage:FindFirstChild(entry.folder)
		for name,bounds in entry.models do
			local model=folder and folder:FindFirstChild(name)
			local state="Missing"
			if model then
				local issue=validate(model,name,entry,bounds)
				state=if issue then "Invalid components • "..issue else "Imported and valid"
			end
			table.insert(rows,{name=name,file=entry.file,id=entry.id,folder=entry.folder,kind=entry.kind,status=state})
		end
	end
	local rock=storage:FindFirstChild("LunarFormation")
	table.insert(rows,{name="LunarFormation",folder="",file="Optional creator mesh",kind="rock",
		status=if not rock then "Missing" elseif rock:IsA("MeshPart") and rock.MeshId~="" and rock.Archivable and #rock:GetChildren()==0
			then "Imported and valid" else "Invalid components • expected one childless MeshPart"})
	table.sort(rows,function(a,b) return a.folder..a.name<b.folder..b.name end)
	return rows
end

function Report.inspect(player)
	local rs=game:GetService("ReplicatedStorage")
	local server=game:GetService("ServerScriptService")
	local vac=rs.DustfallVacuum
	local economy=require(vac.EconomyConfig)
	local admin=require(server.AdminRuntime.AdminConfig)
	local offers=require(vac.MonetizationConfig)
	local passes=require(server.VacuumRuntime.CosmeticPassConfig)
	local missing,silent={},{}
	if offers.Prismatic.GamePassId==0 then table.insert(missing,"Prismatic") end
	for _,offer in offers.CoinPacks do if offer.ProductId==0 then table.insert(missing,offer.Key) end end
	for key in require(vac.CosmeticDefinitions).Bundles do if not passes[key] or passes[key]==0 then table.insert(missing,key) end end
	for key,id in require(rs.DustfallMoon.AudioConfig) do if id=="" then table.insert(silent,key) end end
	table.sort(missing)
	table.sort(silent)
	local notes={}
	local function note(s) table.insert(notes,s) end
	if not economy.SoloRelease or economy.StudioSuffix=="" or admin.EnableStudioTestMode then note("BLOCK • check solo, isolation or admin test mode") end
	if workspace:GetAttribute("DustfallBootError") then note("BLOCK • "..tostring(workspace:GetAttribute("DustfallBootError"))) end
	if player:GetAttribute("CleaningRestoreFailed") then note("BLOCK • cleaning restore failed") end
	if player:GetAttribute("ProfileSessionLost") then note("BLOCK • profile session lost") end
	if player:GetAttribute("AvatarStartupStatus")=="Failed" then note("BLOCK • avatar setup failed") end
	local world=workspace:FindFirstChild("DustfallMoonWorld")
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for label,ready in {Moon=world and world:GetAttribute("Ready")==true or false,
		Profile=player:GetAttribute("CoinsReady")==true,Surface=player:GetAttribute("CleaningReady")==true,
		Controller=root and root:GetAttribute("PlanetControllerReady")==true or false} do
		if not ready then note("Pending • "..label) end
	end
	note("Studio store "..economy.StoreName..economy.StudioSuffix.." • save "..tostring(player:GetAttribute("SaveStatus") or "unknown"))
	note("Owner commands in production • "..(if admin.Enabled and admin.AllowProductionCommands and next(admin.OwnerUserIds) then "allowlist configured" else "disabled"))
	note("Studio only • asset inspector, walk tuning and F7 diagnostics")
	note("Verify manually • Max Players 1, API access in isolated test, media permissions, mesh APIs for detailed runtime geometry")
	if #missing>0 then note("Optional offers disabled • "..table.concat(missing,", ")) end
	if #silent>0 then note("Optional audio IDs missing • "..table.concat(silent,", ")) end
	return {rows=Report.inventory(game:GetService("ServerStorage")),notes=notes}
end
return Report
