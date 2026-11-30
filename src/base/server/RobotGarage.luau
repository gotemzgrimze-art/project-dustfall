local Replicated=game:GetService("ReplicatedStorage")
local Planet=require(Replicated.DustfallMoon.PlanetConfig)
local Surface=require(Replicated.DustfallMoon.PlanetSurfaceUtilities)
local Factory=require(script.Parent.BaseModelFactory)
local Recipes=require(Replicated.DustfallBase.RobotRecipes)
local Definitions=require(Replicated.DustfallBase.RobotDefinitions)
local Placement=require(script.Parent.BasePlacementUtils)
local Garage={}
function Garage.build(plot)
	-- Outer side of each plot, away from the other player's station.
	local sign=if plot.slot%2==1 then -1 else 1
	local grounded=Placement.ground(plot.frame,Vector3.new(sign*36,0,0))
	local up=(grounded.Position-Planet.Center).Unit
	local cf=Surface.frame(grounded.Position,up,plot.frame.RightVector*sign)
	local highest=0
	for _,x in {-11,0,11} do for _,z in {-9,0,9} do
		local hit=Surface.raycast((cf:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit)
		if hit then highest=math.max(highest,cf:PointToObjectSpace(hit.Position).Y) end
	end end
	cf*=CFrame.new(0,highest+.25,0)
	local model=Instance.new("Model")
	model.Name,model.WorldPivot="Garage",cf
	model.Parent=plot.model
	for order,name in {"GarageFoundation","GarageFrame","GaragePanels","GarageRoof","GarageDoor","GarageDock"} do
		Factory.component(model,name,cf,order,Recipes)
	end
	local floor=Factory.collider(model,Vector3.new(22,.6,18),cf*CFrame.new(0,-.1,0),"GarageFloor")
	for _,x in {-9,9} do for _,z in {-7,7} do
		local hit=Surface.raycast((cf:PointToWorldSpace(Vector3.new(x,0,z))-Planet.Center).Unit)
		if hit then
			local bottom=cf:PointToObjectSpace(hit.Position).Y
			local height=math.max(.3,.2-bottom)
			local leg=Factory.collider(model,Vector3.new(height,1,1),cf*CFrame.new(x,.2-height/2,z)*CFrame.Angles(0,0,math.pi/2),"GaragePiston")
			leg.Shape,leg.Transparency,leg.Color=Enum.PartType.Cylinder,0,Color3.fromRGB(37,44,56)
			leg.CanCollide,leg.CanQuery=false,false
		end
	end end
	for _,x in {-10.5,10.5} do Factory.collider(model,Vector3.new(.8,8,18),cf*CFrame.new(x,4.6,0),"GarageWall") end
	Factory.collider(model,Vector3.new(22,8,.8),cf*CFrame.new(0,4.6,8.5),"GarageBack")
	for _,x in {-8.2,8.2} do Factory.collider(model,Vector3.new(5.6,8,.8),cf*CFrame.new(x,4.6,-8.5),"GarageJamb") end
	Factory.collider(model,Vector3.new(22,.7,18),cf*CFrame.new(0,10,0),"GarageCeiling")
	local rampGround=Placement.ground(cf,Vector3.new(0,0,-15))
	local bottom=cf:PointToObjectSpace(rampGround.Position).Y+.1
	local rise=.2-bottom
	local ramp=Factory.collider(model,Vector3.new(10,.25,math.sqrt(36+rise^2)),cf*CFrame.new(0,(.2+bottom)/2,-12)*CFrame.Angles(-math.atan(rise/6),0,0),"GarageRamp")
	ramp.Transparency,ramp.Color=0,Color3.fromRGB(50,78,100)
	local door=model:FindFirstChild("GarageDoor")
	Factory.collider(door,Vector3.new(10.8,7.8,.45),cf*CFrame.new(0,4.6,-8.7),"DoorCollision")
	local indicator=Factory.collider(model,Vector3.new(3,.05,.2),cf*CFrame.new(0,.65,5.5),"ChargingIndicator")
 indicator.Transparency,indicator.Color,indicator.Material=0,Color3.fromRGB(93,212,208),Enum.Material.Neon
 indicator.CanCollide,indicator.CanQuery=false,false
	local port=Factory.collider(model,Vector3.new(.45,.45,.3),cf*CFrame.new(0,1.3,6.2),"GarageUnloadingPort")
	port.Transparency,port.Color=0,Color3.fromRGB(246,184,93)
	port.CanCollide,port.CanQuery=false,false
 local anchor=Instance.new("Part")
	anchor.Name,anchor.CFrame,anchor.Size="RobotControl",cf*CFrame.new(7,3,1),Vector3.one*.2
	anchor.Anchored,anchor.CanCollide,anchor.CanTouch,anchor.CanQuery=true,false,false,false
	anchor.Transparency,anchor.Parent=1,model
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="ManageRobots","MANAGE ROBOTS","DUSTFALL / ROBOT GARAGE"
	prompt.KeyboardKeyCode,prompt.GamepadKeyCode=Enum.KeyCode.E,Enum.KeyCode.ButtonX
	prompt.RequiresLineOfSight,prompt.HoldDuration,prompt.MaxActivationDistance=false,0,Definitions.InteractionRange
	prompt:SetAttribute("OwnerUserId",plot.owner.UserId)
	prompt.Parent=anchor
	model:SetAttribute("OwnerUserId",plot.owner.UserId)
	local signPart=Instance.new("Part")
	signPart.Name,signPart.CFrame,signPart.Size="GarageSign",cf*CFrame.new(0,9.45,-9.2),Vector3.new(8,.7,.05)
	signPart.Anchored,signPart.CanCollide,signPart.CanTouch,signPart.CanQuery=true,false,false,false
	signPart.Transparency,signPart.Parent=1,model
	local gui=Instance.new("SurfaceGui")
	gui.Face,gui.CanvasSize,gui.LightInfluence,gui.Parent=Enum.NormalId.Front,Vector2.new(600,80),0,signPart
	local label=Instance.new("TextLabel")
	label.Size,label.BackgroundTransparency=UDim2.fromScale(1,1),1
	label.Text,label.Font,label.TextSize,label.TextColor3="DUSTFALL / ROBOT GARAGE",Enum.Font.GothamBold,30,Color3.fromRGB(93,212,208)
	label.Parent=gui
	return {model=model,frame=cf,anchor=anchor,prompt=prompt,door=door,support={floor,ramp}}
end
return Garage
