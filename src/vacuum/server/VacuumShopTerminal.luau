local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Recipe=require(Shared.VacuumShopRecipe)
local Definitions=require(Shared.EquipmentDefinitions)
local Equipment=require(script.Parent.EquipmentService)
local Factory=require(game:GetService("ServerScriptService").BaseRuntime.BaseModelFactory)
local Terminal={}

function Terminal.create(parent,frame,owner)
	local model=Factory.component(parent,"VacuumShop",frame,0,Recipe)
	model:SetAttribute("OwnerUserId",owner.UserId)
	-- Collision only on the low platform and machine; no invisible wall in front.
	local floor=Factory.collider(model,Vector3.new(9,.4,6),frame*CFrame.new(0,.25,0),"ShopPlatform")
	floor.Transparency,floor.Color=0,Color3.fromRGB(50,78,100)
	Factory.collider(model,Vector3.new(4.8,4,2.8),frame*CFrame.new(1.3,2.5,.8),"ShopMachineCollision")
	local control=Instance.new("Part")
	control.Name,control.Size,control.CFrame="ShopControl",Vector3.one*.1,frame*CFrame.new(0,3,-1.5)
	control.Anchored,control.Transparency=true,1
	control.CanCollide,control.CanTouch,control.CanQuery=false,false,false
	control.Parent=model
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="VacuumShopPrompt","Open Vacuum Shop","DUSTFALL EQUIPMENT"
	prompt.KeyboardKeyCode=Enum.KeyCode.E
	prompt.GamepadKeyCode=Enum.KeyCode.ButtonX
	prompt.HoldDuration,prompt.MaxActivationDistance,prompt.RequiresLineOfSight=0,Definitions.InteractionRange,false
	prompt:SetAttribute("OwnerUserId",owner.UserId)
	prompt.Parent=control
	Equipment.registerShop(owner,control)
	prompt.Triggered:Connect(function(player)
		if player==owner and prompt.Enabled then Equipment.openShop(player,control) end
	end)
	local sign=Instance.new("Part")
	sign.Name,sign.Size,sign.CFrame="ShopSign",Vector3.new(7.8,.8,.05),frame*CFrame.new(0,6.6,1.2)
	sign.Anchored,sign.Transparency=true,1
	sign.CanCollide,sign.CanTouch,sign.CanQuery=false,false,false
	sign.Parent=model
	local gui=Instance.new("SurfaceGui")
	gui.Face,gui.CanvasSize,gui.LightInfluence=Enum.NormalId.Front,Vector2.new(780,80),0
	gui.Parent=sign
	local text=Instance.new("TextLabel")
	text.Size,text.BackgroundTransparency=UDim2.fromScale(1,1),1
	text.Text,text.Font,text.TextScaled="DUSTFALL / VACUUM SHOP",Enum.Font.GothamBold,true
	text.TextColor3=Color3.fromRGB(93,212,208)
	text.Parent=gui
	return model
end
return Terminal
