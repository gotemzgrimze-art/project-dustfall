if not game:GetService("RunService"):IsStudio() then return end
local input=game:GetService("UserInputService")
local player=game:GetService("Players").LocalPlayer
local shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local remote=shared:WaitForChild("StudioWalk")
local Config=require(shared.PlanetConfig)
local Tuning=require(shared.WalkTuning)
local Glass=require(script.Parent.GlassComponents)
local gui=Instance.new("ScreenGui")
gui.Name,gui.ResetOnSpawn,gui.Enabled="StudioWalk",false,false
gui.DisplayOrder=90
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
gui.Parent=player:WaitForChild("PlayerGui")
local panel=Glass.panel(gui,"WalkLab",UDim2.new(1,-16,1,-16),UDim2.new(1,-8,0,8))
panel.AnchorPoint=Vector2.new(1,0)
local bounds=Instance.new("UISizeConstraint")
bounds.MaxSize=Vector2.new(344,642)
bounds.Parent=panel
local scroll=Instance.new("ScrollingFrame")
scroll.BackgroundTransparency,scroll.BorderSizePixel,scroll.ScrollBarThickness=1,0,4
scroll.Position,scroll.Size=UDim2.fromOffset(8,8),UDim2.new(1,-16,1,-16)
scroll.CanvasSize=UDim2.fromOffset(0,620)
scroll.Parent=panel
Glass.text(scroll,"Title","Walk lab",UDim2.new(1,-144,0,44),UDim2.fromOffset(6,0),17)
Glass.button(scroll,"Close","Close",UDim2.fromOffset(54,44),UDim2.new(1,-60,0,0)).Activated:Connect(function() gui.Enabled=false end)
local labels={}
for i,row in Tuning.rows do
	local y=i*49
	labels[i]=Glass.text(scroll,row[1],"",UDim2.new(1,-108,0,44),UDim2.fromOffset(4,y),14)
	for _,step in {-1,1} do
		local x=if step==1 then -50 else -98
		local control=Glass.button(scroll,row[1]..step,if step==1 then "+" else "−",UDim2.fromOffset(44,44),UDim2.new(1,x,0,y))
		control.Activated:Connect(function() remote:FireServer(row[1],step) end)
	end
end
for i,name in {"Quick","Soft","Reset"} do
	local preset=Glass.button(scroll,name,name,UDim2.new(1/3,-6,0,44),UDim2.new((i-1)/3,0,0,392))
	preset.Activated:Connect(function() remote:FireServer(name) end)
end
Glass.text(scroll,"Hint","Select and copy applied fields",UDim2.new(1,-8,0,24),UDim2.fromOffset(4,440),13)
local export=Instance.new("TextBox")
export.ClearTextOnFocus,export.MultiLine=false,true
export.TextSize,export.Font=13,Enum.Font.Code
export.TextColor3,export.BackgroundTransparency=require(script.Parent.LiquidGlassTheme).Colors.Ink,1
export.TextXAlignment=Enum.TextXAlignment.Left
export.Size,export.Position=UDim2.new(1,-10,0,150),UDim2.fromOffset(4,465)
export.Parent=scroll
local function display(values)
	for i,row in Tuning.rows do labels[i].Text=string.format("%s  %.4g",row[2],values[row[1]]) end
	export.Text=Tuning.export(values)
end
display(Tuning.read(Config))
export.FocusLost:Connect(function() display(Tuning.read(Config)) end)
remote.OnClientEvent:Connect(function(values)
	Tuning.apply(Config,values)
	display(values)
end)
input.InputBegan:Connect(function(key,processed)
	if not processed and (key.KeyCode==Enum.KeyCode.F6 or key.KeyCode==Enum.KeyCode.F4) then gui.Enabled=not gui.Enabled end
end)
local assets=Glass.button(scroll,"Assets","Assets",UDim2.fromOffset(72,44),UDim2.new(1,-138,0,0))
assets.Activated:Connect(function()
	if panel.Visible then
		require(script.Parent.StudioAssetPage).open(gui,panel,shared:WaitForChild("StudioAssets"),player)
	end
end)
