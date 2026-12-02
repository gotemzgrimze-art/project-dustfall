-- Local, noncolliding suit accessories. Original avatar clothing and joints stay intact.
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local player=Players.LocalPlayer
local imported=game:GetService("ReplicatedStorage"):WaitForChild("DustfallSuitAssets")
local styles={
	LunarCommander={armor=Color3.fromRGB(232,237,240),trim=Color3.fromRGB(246,184,93),pack=Color3.fromRGB(50,78,100)},
	DeepSpaceExplorer={armor=Color3.fromRGB(72,91,108),trim=Color3.fromRGB(93,212,208),pack=Color3.fromRGB(37,44,56)},
	PrismaticAstronaut={armor=Color3.fromRGB(235,240,244),trim=Color3.fromRGB(181,137,255),pack=Color3.fromRGB(50,55,69)},
	ResearcherAccents={armor=Color3.fromRGB(210,227,237),trim=Color3.fromRGB(93,212,208),pack=Color3.fromRGB(66,107,133)},
}
local visual
local glow
local nameplate
local elapsed=0
local function attach(parent,name,body,size,offset,color,shape,alpha,template)
	local source=template and template:FindFirstChild(name,true)
	local part=if source and source:IsA("MeshPart") then source:Clone() else Instance.new("Part")
	part.Name,part.Size,part.Color=name,size,color
	if part:IsA("Part") then part.Shape=shape or Enum.PartType.Block;part.Material=Enum.Material.SmoothPlastic end
	part.Transparency=alpha or 0
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	part.Anchored=false
	part.Massless=true
	part.CFrame=body.CFrame*offset
	part.Parent=parent
	local weld=Instance.new("WeldConstraint")
	weld.Part0,weld.Part1=body,part
	weld.Parent=part
	return part
end
local function apply()
	if visual then visual:Destroy();visual=nil;glow=nil end
	local style=styles[player:GetAttribute("CosmeticActiveAstronaut")]
	local template=imported:FindFirstChild(player:GetAttribute("CosmeticActiveAstronaut") or "")
	local character=player.Character
	if not style or not character then return end
	local head=character:FindFirstChild("Head")
	local torso=character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not head or not torso then return end
	visual=Instance.new("Model")
	visual.Name="DustfallSuitVisual"
	visual.Parent=character
	local helmet=attach(visual,"HelmetShell",head,head.Size*1.32,CFrame.identity,style.armor,Enum.PartType.Ball,.58,template)
	attach(visual,"HelmetVisor",head,Vector3.new(head.Size.X*.91,head.Size.Y*.47,.13),CFrame.new(0,0,-head.Size.Z*.66),style.pack,nil,.2,template)
	attach(visual,"LifeSupportPack",torso,Vector3.new(1.25,1.65,.5),CFrame.new(0,.1,torso.Size.Z*.72),style.pack,nil,nil,template)
	attach(visual,"PackIndicator",torso,Vector3.new(.55,.13,.04),CFrame.new(0,.4,torso.Size.Z*.98),style.trim,nil,nil,template)
	for _,side in {-1,1} do
		attach(visual,"ShoulderArmor_"..side,torso,Vector3.new(.52,.28,.72),CFrame.new(side*(torso.Size.X*.55),torso.Size.Y*.36,0),style.armor,nil,nil,template)
		attach(visual,"ShoulderTrim_"..side,torso,Vector3.new(.5,.07,.75),CFrame.new(side*(torso.Size.X*.55),torso.Size.Y*.53,0),style.trim,nil,nil,template)
	end
	glow=attach(visual,"HelmetIndicator",head,Vector3.new(.22,.07,.05),CFrame.new(0,head.Size.Y*.5,-head.Size.Z*.57),style.trim,nil,nil,template)
	glow.Material=Enum.Material.Neon
	helmet.CastShadow=false
end
local function supporter()
	if nameplate then nameplate:Destroy();nameplate=nil end
	local head=player.Character and player.Character:FindFirstChild("Head")
	if not head or player:GetAttribute("CosmeticSupporterOwned")~=true then return end
	nameplate=Instance.new("BillboardGui")
	nameplate.Name="DustfallSupporterNameplate"
	nameplate.Size=UDim2.fromOffset(170,28)
	nameplate.StudsOffsetWorldSpace=Vector3.new(0,1.5,0)
	nameplate.AlwaysOnTop=false
	local text=Instance.new("TextLabel")
	text.Name="SupporterLabel"
	text.Size=UDim2.fromScale(1,1)
	text.BackgroundColor3=Color3.fromRGB(37,44,56)
	text.BackgroundTransparency=.25
	text.Text="DUSTFALL SUPPORTER"
	text.TextColor3=Color3.fromRGB(246,184,93)
	text.Font=Enum.Font.GothamBold
	text.TextSize=13
	text.Parent=nameplate
	local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,8);corner.Parent=text
	nameplate.Parent=head
end
local function onCharacter(character)
	task.spawn(function()
		character:WaitForChild("Head",10)
		local deadline=os.clock()+10
		while player.Character==character and not (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) and os.clock()<deadline do task.wait(.1) end
		if player.Character==character then apply();supporter() end
	end)
end
player.CharacterAdded:Connect(onCharacter)
player:GetAttributeChangedSignal("CosmeticActiveAstronaut"):Connect(apply)
player:GetAttributeChangedSignal("CosmeticSupporterOwned"):Connect(supporter)
Run.Heartbeat:Connect(function(dt)
	if not glow or player:GetAttribute("CosmeticActiveAstronaut")~="PrismaticAstronaut" then return end
	elapsed+=dt
	if elapsed<.12 then return end
	elapsed=0
	glow.Color=Color3.fromHSV((os.clock()*.12)%1,.5,1)
end)
if player.Character then onCharacter(player.Character) end
