local Players=game:GetService("Players")
local HttpService=game:GetService("HttpService")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated.DustfallBase
local Config=require(Shared.BaseConfig)
local Economy=require(game:GetService("ServerScriptService").VacuumRuntime.EconomyService)
local Events=require(Replicated.DustfallEvents.EventDefinitions)
local Service={}
local notice,request,stateRemote
local terminals=setmetatable({},{__mode="k"})
local regionNames={"Starter Grounds","Dust Plains","Crater Fields","Meteor Highlands","Dark Side"}

local function at(model,name,cf,size,color)
	local part=Instance.new("Part")
	part.Name,part.Size,part.CFrame=name,size,cf
	part.Anchored=true;part.CanCollide=false;part.CanTouch=false;part.CanQuery=false
	part.Material=Enum.Material.SmoothPlastic;part.Color=color;part.Parent=model
	return part
end

function Service.attach(plot,definition,cf)
	if definition.Id=="DustSilo" then
		local fill=Instance.new("Part");fill.Name="Silo_LiveInventoryFill";fill.Shape=Enum.PartType.Cylinder
		fill.Anchored=true;fill.CanCollide=false;fill.CanTouch=false;fill.CanQuery=false;fill.Material=Enum.Material.Slate
		fill.Color=Color3.fromRGB(116,124,128);fill.Transparency=.18;fill.Parent=plot.model
		local display=at(plot.model,"Silo_LiveStatusDisplay",cf*CFrame.new(0,13,-5.25),Vector3.new(2.1,1.15,.08),Color3.fromRGB(37,44,56))
		local surface=Instance.new("SurfaceGui");surface.Name="StorageReadout";surface.CanvasSize=Vector2.new(300,150);surface.Face=Enum.NormalId.Front;surface.LightInfluence=0;surface.Parent=display
		local text=Instance.new("TextLabel");text.Name="StorageText";text.Size=UDim2.fromScale(1,1);text.BackgroundTransparency=1;text.Font=Enum.Font.GothamBold;text.TextColor3=Color3.fromRGB(93,212,208);text.TextSize=30;text.Text="STORAGE 0%";text.Parent=surface
		local level=nil;local accumulated=0
		plot.model:SetAttribute("SiloFillHeight",0)
		local function update()
			local capacity=math.max(1,plot.owner:GetAttribute("DustCapacity") or 1)
			local fraction=math.clamp((plot.owner:GetAttribute("Dust") or 0)/capacity,0,1)
			local height=math.max(.05,15.2*fraction)
			if level==fraction then return end;level=fraction
			fill.Transparency=if fraction==0 then 1 else .18
			fill.Size=Vector3.new(height,8.5,8.5)
			fill.CFrame=cf*CFrame.new(0,3.25+height/2,0)*CFrame.Angles(0,0,math.pi/2)
			text.Text=string.format("STORAGE %d%%",math.floor(fraction*100+.5))
			plot.model:SetAttribute("SiloFillHeight",fraction)
		end
		update()
		plot.siloUpdater=game:GetService("RunService").Heartbeat:Connect(function(dt)
			if plot.cancelled or not fill.Parent then return end
			accumulated+=dt;if accumulated<.75 then return end;accumulated=0
			update()
		end)
		return
	end
	if definition.Id~="ResearchLab" and definition.Id~="ProcessingFacility" then return end
	local lab=definition.Id=="ResearchLab"
	local kind=if lab then "Research" else "Processing"
	local terminalZ=if lab then -7 else -13
	local anchor=at(plot.model,kind.."TerminalAnchor",cf*CFrame.new(0,3,terminalZ),Vector3.new(2.4,2.4,.3),Color3.fromRGB(50,78,100))
	local screen=at(plot.model,kind.."TerminalDisplay",cf*CFrame.new(0,3,terminalZ-.18),Vector3.new(2,.9,.08),Color3.fromRGB(93,212,208))
	screen.Material=Enum.Material.Neon
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="Open"..kind,if lab then "Open Discovery Archive" else "Manage Processing Contracts",if lab then "DUSTFALL RESEARCH" else "DUST PROCESSING"
	prompt.KeyboardKeyCode=Enum.KeyCode.E;prompt.HoldDuration=0;prompt.MaxActivationDistance=10;prompt.RequiresLineOfSight=false
	prompt:SetAttribute("OwnerUserId",plot.owner.UserId);prompt.Parent=anchor
	terminals[plot.owner]=terminals[plot.owner] or {}
	terminals[plot.owner][kind]={anchor=anchor,prompt=prompt,model=plot.model}
	prompt.Triggered:Connect(function(player)
		if player~=plot.owner or not Economy.ready(player) or not plot.purchased[definition.SaveKey] then return end
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position-anchor.Position).Magnitude>15 then return end
		notice:FireClient(player,"Open",kind)
	end)
end

local function near(player,kind)
	local item=terminals[player] and terminals[player][kind]
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local saveKey=if kind=="Research" then "ResearchLabBuilt" else "ProcessingFacilityBuilt"
	return item and item.anchor.Parent and root and Economy.ready(player) and player:GetAttribute(saveKey)==true
		and (root.Position-item.anchor.Position).Magnitude<=14
end

local function archive(player)
	local state=Economy.events(player)
	if not state then return nil,"Unavailable" end
	local rows={}
	for _,item in Events.Ordered do
		if item.Discovery then table.insert(rows,{id=item.Discovery,name=item.Name,region=regionNames[item.Region],rarity=item.Rarity,found=state.discoveries[item.Discovery]==true}) end
	end
	return {records=rows,unlocks=table.clone(state.unlocks)}
end

local function contract(player)
	local profile=Economy.processing(player)
	if not profile then return nil end
	local current
	local id=profile.active
	if id then for _,candidate in Config.ProcessingContracts do if candidate.Id==id then current=candidate end end
	else current=Config.ProcessingContracts[profile.nextIndex] end
	return {contract=current,progress=profile.progress,active=profile.active~=nil,readyToClaim=current~=nil and profile.active==current.Id and profile.progress>=current.Required,
		cooldownSeconds=math.max(0,profile.nextAcceptAt-os.time()),completed=profile.completed}
end

function Service.start(folder)
	notice=folder:FindFirstChild("ExpansionNotice") or Instance.new("RemoteEvent")
	notice.Name,notice.Parent="ExpansionNotice",Shared
	request=Shared:FindFirstChild("ExpansionRequest") or Instance.new("RemoteFunction")
	request.Name,request.Parent="ExpansionRequest",Shared
	stateRemote=Shared:FindFirstChild("ExpansionState") or Instance.new("RemoteFunction")
	stateRemote.Name,stateRemote.Parent="ExpansionState",Shared
	request.OnServerInvoke=function(player,kind,action,contractId,operationId)
		if type(kind)~="string" or type(action)~="string" or (kind~="Research" and kind~="Processing") or not near(player,kind) then return nil,"Unavailable" end
		if kind=="Research" then
			if action~="Get" or contractId~=nil or operationId~=nil then return nil,"InvalidRequest" end
			return archive(player)
		end
		if action=="Get" and contractId==nil and operationId==nil then return contract(player) end
		if (action~="Accept" and action~="Claim") or type(contractId)~="string" or #contractId>40
			or type(operationId)~="string" or #operationId<8 or #operationId>96 then return nil,"InvalidRequest" end
		local result,reason=Economy.processingAction(player,action,contractId,operationId)
		if not result then return nil,reason end
		return contract(player)
	end
	stateRemote.OnServerInvoke=function(player,kind)
		if type(kind)~="string" or not near(player,kind) then return nil,"Unavailable" end
		return if kind=="Research" then archive(player) else contract(player)
	end
end

function Service.remove(player) terminals[player]=nil end
return Service
