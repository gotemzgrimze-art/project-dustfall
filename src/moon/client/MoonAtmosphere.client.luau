-- Small client-side region grade. It never changes the shared skybox or terrain.
local Players=game:GetService("Players")
local Lighting=game:GetService("Lighting")
local Tween=game:GetService("TweenService")
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated:WaitForChild("DustfallMoon")
local Regions=require(Shared:WaitForChild("PlanetRegionGenerator"))
local Planet=require(Shared:WaitForChild("PlanetConfig"))
local player=Players.LocalPlayer
local existing=Lighting:FindFirstChild("DustfallRegionGrade")
if existing then existing:Destroy() end
local grade=Instance.new("ColorCorrectionEffect")
grade.Name="DustfallRegionGrade"
grade.Brightness=0
grade.Contrast=0
grade.Saturation=0
grade.Parent=Lighting
local colors={
 Color3.fromRGB(250,252,255),Color3.fromRGB(255,251,245),
 Color3.fromRGB(244,249,255),Color3.fromRGB(235,244,255),
 Color3.fromRGB(218,236,250),
}
local current=0
local transition
task.spawn(function()
 while grade.Parent and script.Parent do
  local character=player.Character
  local root=character and character:FindFirstChild("HumanoidRootPart")
  if root and (root.Position-Planet.Center).Magnitude>10 then
   local region=Regions.sample((root.Position-Planet.Center).Unit)
   if region~=current then
    current=region
    if transition then transition:Cancel() end
    transition=Tween:Create(grade,TweenInfo.new(1.4,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{
     TintColor=colors[region],Brightness=if region==5 then .025 else 0,
     Contrast=if region==5 then .015 else .025,
    })
    transition:Play()
   end
  end
  task.wait(1.5)
 end
end)
script.Destroying:Once(function()
 if transition then transition:Cancel() end
 grade:Destroy()
end)
