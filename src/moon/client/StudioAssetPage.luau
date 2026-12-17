-- Read once per refresh. Installed templates and observed render paths are independent.
local Page={}
function Page.observe(player,roots,world)
	local live={}
	local function note(name,source)
		if not name then return end
		live[name]=live[name] or {}
		live[name][source]=true
	end
	if world and world:GetAttribute("FormationMesh")~=nil then
		note("LunarFormation",if world:GetAttribute("FormationMesh")=="" then "fallback geometry" else "imported")
	end
	for scope,root in roots do
		for _,obj in root:GetDescendants() do
			local preview=scope=="preview"
			local function source(text) return if preview then "preview "..text else text end
			local id=obj:GetAttribute("EquipmentId")
			if obj:IsA("Tool") and id then
				local name="Vacuum"..id
				local handle=obj:FindFirstChild("Handle")
				if not preview and (not handle or not handle:FindFirstChild("VacuumNozzle")) then note(name,"missing nozzle") end
				if obj:GetAttribute("ImportedVacuumVisual") or obj:FindFirstChild(name) then
					note(name,source("imported"))
					if not preview and handle then
						for _,key in {"Trigger","Turbine","DustFill"} do
							if obj:FindFirstChild(key) and not handle:FindFirstChild("VacuumJoint_"..key) then note(name,"missing joint "..key) end
						end
					end
				elseif obj:FindFirstChild("Actual"..id.."MeshVisuals") then note(name,source("runtime mesh"))
				elseif obj:FindFirstChild(id.."PrimitiveFallback_NotMasterAsset") then note(name,source("fallback geometry"))
				else note(name,source("loading")) end
			elseif obj:GetAttribute("VisualTemplate") then
				note(obj:GetAttribute("VisualTemplate"),if obj:GetAttribute("ImportedVisual") then "imported" else "fallback geometry")
			elseif obj.Name=="DustfallSuitVisual" then
				for _,piece in obj:GetChildren() do
					if piece:IsA("BasePart") then note(player:GetAttribute("CosmeticActiveAstronaut"),if piece:IsA("MeshPart") then "imported" else "fallback geometry") end
				end
			elseif obj:IsA("Model") then
				local name=if obj.Name=="SupporterFlagVisual" then "SupporterFlag" else obj.Name
				if obj:GetAttribute("NativeGeometryFallback") or obj:GetAttribute("ProvisionalNativeVisual") then
					note(name,source("fallback geometry"))
				elseif obj:FindFirstChildOfClass("MeshPart") then
					note(name,source("imported"))
				elseif name=="SupporterFlag" then note(name,"fallback geometry") end
			end
		end
	end
	return live
end

function Page.open(gui,walk,remote,player)
	local Glass=require(script.Parent.GlassComponents)
	local panel=Glass.panel(gui,"AssetInspector",UDim2.new(1,-16,1,-16),UDim2.new(1,-8,0,8))
	panel.AnchorPoint=Vector2.new(1,0)
	local bounds=Instance.new("UISizeConstraint")
	bounds.MaxSize=Vector2.new(640,700)
	bounds.Parent=panel
	local scroll=Instance.new("ScrollingFrame")
	scroll.Size,scroll.Position=UDim2.new(1,-20,1,-68),UDim2.fromOffset(10,58)
	scroll.BackgroundTransparency,scroll.BorderSizePixel,scroll.ScrollBarThickness=1,0,6
	scroll.AutomaticCanvasSize,scroll.CanvasSize=Enum.AutomaticSize.Y,UDim2.fromOffset(0,0)
	scroll.Parent=panel
	local box=Instance.new("TextBox")
	box.Size,box.AutomaticSize=UDim2.new(1,-12,0,0),Enum.AutomaticSize.Y
	box.BackgroundTransparency,box.TextColor3,box.TextSize,box.Font=1,require(script.Parent.LiquidGlassTheme).Colors.Ink,14,Enum.Font.Code
	box.TextXAlignment,box.TextYAlignment=Enum.TextXAlignment.Left,Enum.TextYAlignment.Top
	box.TextWrapped,box.MultiLine,box.ClearTextOnFocus=true,true,false
	box.Parent=scroll
	local function button(i,title)
		return Glass.button(panel,title,title,UDim2.new(1/3,-10,0,44),UDim2.new((i-1)/3,5,0,7))
	end
	local back,refresh,toggle=button(1,"Back"),button(2,"Refresh"),button(3,"Missing")
	local busy,filtered,complete,gaps=false,false,"",""
	local function show()
		box.Text=if filtered then gaps else complete
		toggle.Text=if filtered then "All" else "Missing"
		scroll.CanvasPosition=Vector2.zero
	end
	local function inspect()
		if busy then return end
		busy=true
		box.Text="Checking Studio assets…"
		local ok,result=pcall(function() return remote:InvokeServer() end)
		busy=false
		if not panel.Parent then return end
		if not ok or not result then
			complete=if ok then "Wait one second and refresh." else "Inspection failed. Check server Output. "..tostring(result)
			gaps=complete
			show()
			return
		end
		local live=Page.observe(player,{base=workspace:FindFirstChild("DustfallBases"),robot=workspace:FindFirstChild("DustfallRobots"),
			event=workspace:FindFirstChild("DustfallEventWorld"),character=player.Character,preview=player.PlayerGui:FindFirstChild("MoonExplorationHUD")},workspace:FindFirstChild("DustfallMoonWorld"))
		local lines={"STUDIO • structural checks only. Select text to copy.",table.concat(result.notes,"\n")}
		if #require(script.Parent.AmbientMusic).Tracks==0 then table.insert(lines,"Optional music playlist empty") end
		if not player.PlayerGui:FindFirstChild("MoonExplorationHUD") then table.insert(lines,"Pending • client HUD") end
		local catalog=require(game:GetService("ReplicatedStorage").DustfallVacuum.CosmeticDefinitions)
		local procedural=table.clone(catalog.ById)
		local missing={"Missing or invalid templates in ServerStorage"}
		for _,row in result.rows do
			procedural[row.name]=nil
			local uses={}
			for path in live[row.name] or {} do table.insert(uses,path) end
			table.sort(uses)
			local label=row.name.." • "..row.status
			local usage=if #uses>0 then table.concat(uses,", ") else "not observed"
			table.insert(lines,label.."\nNow • "..usage)
			if row.status~="Imported and valid" then
				table.insert(missing,row.file.." → "..(if row.folder=="" then "" else row.folder.."/")..label)
			end
		end
		table.insert(lines,"Skin and theme GLBs are previews. Equipped colors and particle effects use code.")
		local names={}
		for name in procedural do table.insert(names,name) end
		table.sort(names)
		table.insert(lines,"No import • "..table.concat(names,", "))
		if live.FallbackOnly then table.insert(lines,"Procedural event geometry in use") end
		for _,name in {"Dustfall_CartoonMoon","Dustfall_Garage","Dustfall_R1"} do
			table.insert(lines,name.." • runtime integration unavailable for standalone reference")
		end
		if #missing==1 then table.insert(missing,"None") end
		complete,gaps=table.concat(lines,"\n\n"),table.concat(missing,"\n")
		show()
	end
	back.Activated:Connect(function() panel:Destroy();walk.Visible=true end)
	toggle.Activated:Connect(function() if not busy then filtered=not filtered;show() end end)
	refresh.Activated:Connect(inspect)
	walk.Visible=false
	inspect()
end
return Page
