local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Definitions=require(Shared.MissionDefinitions)
local Recipe=require(Shared.MissionTerminalRecipe)
local Missions=require(script.Parent.MissionService)
local Factory=require(game:GetService("ServerScriptService").BaseRuntime.BaseModelFactory)
local Terminal={}
function Terminal.create(parent,frame,owner)
	local model=Factory.component(parent,"MissionTerminal",frame,0,Recipe)
	model:SetAttribute("OwnerUserId",owner.UserId)
	Factory.collider(model,Vector3.new(6.8,.4,5.2),frame*CFrame.new(0,.25,0),"MissionPlatform")
	Factory.collider(model,Vector3.new(5.2,5.5,1.8),frame*CFrame.new(0,3.2,.7),"MissionHousing")
	local control=Instance.new("Part")
	control.Name,control.Size,control.CFrame="MissionControl",Vector3.one*.1,frame*CFrame.new(0,3,-1)
	control.Anchored,control.Transparency=true,1
	control.CanCollide,control.CanQuery,control.CanTouch=false,false,false
	control.Parent=model
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="ViewMissions","VIEW MISSIONS","LUNAR CONTRACTS"
	prompt.KeyboardKeyCode,prompt.GamepadKeyCode=Enum.KeyCode.E,Enum.KeyCode.ButtonX
	prompt.HoldDuration,prompt.MaxActivationDistance,prompt.RequiresLineOfSight=0,Definitions.Range,false
	prompt:SetAttribute("OwnerUserId",owner.UserId)
	prompt.Parent=control
	Missions.register(owner,control)
	prompt.Triggered:Connect(function(player) if player==owner and prompt.Enabled then Missions.open(player,control) end end)
	local function screen(name,position,size,text,color)
		local face=Instance.new("Part")
		face.Name,face.Size,face.CFrame=name,size,frame*CFrame.new(position)
		face.Anchored,face.Transparency=true,1
		face.CanCollide,face.CanQuery,face.CanTouch=false,false,false
		face.Parent=model
		local gui=Instance.new("SurfaceGui")
		gui.Face,gui.CanvasSize,gui.LightInfluence=Enum.NormalId.Front,Vector2.new(600,200),0
		gui.Parent=face
		local label=Instance.new("TextLabel")
		label.Size,label.BackgroundTransparency=UDim2.fromScale(1,1),1
		label.Text,label.TextColor3,label.TextScaled,label.Font=text,color,true,Enum.Font.GothamBold
		if name=="ContractsSign" then
			label.BackgroundColor3=Color3.fromRGB(33,49,62)
			label.BackgroundTransparency=.08
		end
		label.Parent=gui
	end
	screen("ContractsSign",Vector3.new(0,6.25,-.15),Vector3.new(6,1,.02),"MISSIONS   /   CONTRACTS",Color3.fromRGB(131,241,230))
	screen("MissionDisplay",Vector3.new(0,4.1,-.20),Vector3.new(3.3,2,.02),"DUSTFALL\nLUNAR OPERATIONS\nCOLLECT · DELIVER · EARN",Color3.fromRGB(38,60,82))
	return model
end
return Terminal
