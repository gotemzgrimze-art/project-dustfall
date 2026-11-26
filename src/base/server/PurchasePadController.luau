local Rules=require(game:GetService("ReplicatedStorage").DustfallBase.BaseRules)
local Controller={}
function Controller.step(plot,canPurchase)
	local root=plot.owner.Character and plot.owner.Character:FindFirstChild("HumanoidRootPart")
	local humanoid=plot.owner.Character and plot.owner.Character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health<=0 then plot.entry.armed=false; return false end
	local offset=plot.padFrame:PointToObjectSpace(root.Position)
	local radius=Vector2.new(offset.X,offset.Z).Magnitude
	local over=radius<1.9 and offset.Y>0 and offset.Y<7.5
	-- Standing on the actual plate is required, not jumping/flying above its label.
	local params=RaycastParams.new()
	params.FilterType=Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances={workspace.Terrain,plot.model}
	local hit=if over then workspace:Raycast(root.Position,-plot.padFrame.UpVector*8,params) else nil
	local inside=over and root:GetAttribute("Grounded")==true and hit~=nil and hit.Instance==plot.surface
	if radius<2.8 and not inside then return false end -- Hysteresis; airborne doesn't re-arm.
	return Rules.entry(plot.entry,inside,canPurchase)
end
return Controller
