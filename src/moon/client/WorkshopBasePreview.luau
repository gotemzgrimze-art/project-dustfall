-- A single local snapshot of the built plot. Never copy scripts, prompts or physics.
local Preview={}
function Preview.show(parent,shop,player,config)
	local bases=workspace:FindFirstChild("DustfallBases")
	local plot=bases and bases:FindFirstChild("Base_"..player.UserId)
	local floor=plot and plot:FindFirstChild("Floor")
	local anchor=floor and floor:FindFirstChild("FloorCollision")
	if not anchor then return end
	local parts={}
	for _,definition in config.Buildings do
		local stage=plot:FindFirstChild(definition.Id)
		if not stage then continue end
		for _,piece in stage:GetDescendants() do
			if piece:IsA("BasePart") and piece.Anchored and piece.Transparency<1 and piece.Archivable then
				table.insert(parts,piece)
				if #parts>420 then return end -- dense fallback station, keep the text view
			end
		end
	end
	if #parts==0 then return end
	local world=shop:viewport(parent,"WorkshopPlot",UDim2.new(1,-12,0,154),UDim2.new())
	local viewport=world.Parent
	viewport.LayoutOrder=#parent:GetChildren()
	local model=Instance.new("Model")
	for _,piece in parts do
		local copy=piece:Clone()
		for _,child in copy:GetChildren() do
			if not child:IsA("SurfaceAppearance") and not child:IsA("SpecialMesh") then child:Destroy() end
		end
		copy.CanCollide,copy.CanTouch,copy.CanQuery=false,false,false
		copy.CFrame=anchor.CFrame:ToObjectSpace(piece.CFrame)
		copy.Parent=model
	end
	model.PrimaryPart=nil
	model.WorldPivot=CFrame.identity
	model.Parent=world
	local center,size=model:GetBoundingBox()
	local camera=viewport.CurrentCamera
	local distance=size.Magnitude*.54/math.sin(math.rad(camera.FieldOfView/2))
	camera.CFrame=CFrame.lookAt(center.Position+Vector3.new(-.45,.75,-1).Unit*distance,center.Position)
end
return Preview
