-- Appearance only. All construction, collision and interaction stay server owned.
local Players=game:GetService("Players")
local player=Players.LocalPlayer
local bases=workspace:WaitForChild("DustfallBases")
local palette={
	LuxuryObservatory={White={245,243,233},Navy={81,91,103},Orange={218,176,100},Cyan={255,225,171},Metal={187,180,154}},
	IndustrialBlackout={White={80,87,94},Navy={35,41,50},Orange={246,151,81},Cyan={93,212,208},Metal={112,122,133}},
	AdvancedResearchBlue={White={219,233,241},Navy={37,70,105},Orange={111,173,217},Cyan={93,212,208},Metal={133,170,196}},
	SupporterFlag={White={236,239,242},Navy={50,78,100},Orange={246,184,93},Cyan={93,212,208},Metal={143,159,173}},
}
local originals=setmetatable({},{__mode="k"})
local current
local flag
local function slot(name)
	local marked=name:match("__(%a+)") or name:match("^(%a+)_")
	if marked and ({White=true,Navy=true,Orange=true,Cyan=true,Metal=true})[marked] then return marked end
	for _,color in {"White","Navy","Orange","Cyan","Metal"} do if name:find(color,1,true) then return color end end
	return nil
end
local function colorPart(part)
	if not part:IsA("BasePart") or part.Name=="FloorCollision" or part.Name=="EntranceRamp" then return end
	local key=slot(part.Name)
	if not key or not ({White=true,Navy=true,Orange=true,Cyan=true,Metal=true})[key] then return end
	if originals[part]==nil then originals[part]=part.Color end
	local values=palette[player:GetAttribute("CosmeticActiveBaseTheme")]
	local rgb=values and values[key]
	part.Color=if rgb then Color3.fromRGB(rgb[1],rgb[2],rgb[3]) else originals[part]
end
local function addFlag(base)
	if flag then flag:Destroy();flag=nil end
	if not base or player:GetAttribute("CosmeticActiveBaseDecor")~="SupporterFlag" then return end
	local floor=base:FindFirstChild("FloorCollision",true)
	if not floor then return end
	local origin=floor.CFrame*CFrame.new(0,-.05,0)
	local assets=game:GetService("ReplicatedStorage"):FindFirstChild("DustfallBaseCosmeticAssets")
	local template=assets and assets:FindFirstChild("SupporterFlag")
	if template and template:IsA("Model") then
		flag=template:Clone()
		flag.Name="SupporterFlagVisual"
		flag:PivotTo(origin*CFrame.new(14,4.1,-8))
		flag.Parent=base
		return
	end
	flag=Instance.new("Model")
	flag.Name="SupporterFlagVisual"
	local function part(name,size,cf,color)
		local p=Instance.new("Part")
		p.Name,p.Size,p.CFrame,p.Color=name,size,cf,color
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
		p.Parent=flag
	end
	part("FlagMast",Vector3.new(.12,8,.12),origin*CFrame.new(14,5,-8),Color3.fromRGB(143,159,173))
	part("FlagCloth",Vector3.new(2.9,1.6,.08),origin*CFrame.new(15.5,7.9,-8),Color3.fromRGB(50,78,100))
	part("FlagStripe",Vector3.new(2.9,.18,.09),origin*CFrame.new(15.5,7.65,-8.05),Color3.fromRGB(246,184,93))
	flag.Parent=base
end
local function apply()
	local base=bases:FindFirstChild("Base_"..player.UserId)
	if base~=current then current=base;originals=setmetatable({},{__mode="k"}) end
	if not base then if flag then flag:Destroy();flag=nil end;return end
	for _,part in base:GetDescendants() do colorPart(part) end
	addFlag(base)
end
bases.ChildAdded:Connect(function(child) if child.Name=="Base_"..player.UserId then task.defer(apply) end end)
bases.ChildRemoved:Connect(function(child) if child==current then task.defer(apply) end end)
bases.DescendantAdded:Connect(function(child)
	if current and child:IsDescendantOf(current) then
		task.defer(colorPart,child)
		if child.Name=="FloorCollision" then task.defer(addFlag,current) end
	end
end)
player:GetAttributeChangedSignal("CosmeticActiveBaseTheme"):Connect(apply)
player:GetAttributeChangedSignal("CosmeticActiveBaseDecor"):Connect(apply)
apply()
