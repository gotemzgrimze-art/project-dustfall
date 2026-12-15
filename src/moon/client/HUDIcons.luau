-- Each mark is drawn on a 24-unit canvas. Shapes use center, size,
-- corner radius, rotation and optional outline width. No image download.
local Icons={}
Icons.shapes={
	Shop={{12,14,17,14,3,0,2},{12,7,8,9,4,0,2}},
	Inventory={{12,4,7,4,2,0,2},{12,14,16,16,5,0,2},{12,16,10,6,2,0,2}},
	Vacuum={{14,8,13,8,3,-30,2},{8,14,3,9,1,27},{7,19,12,4,2},{19,14,3,8,1,-32}},
	Coins={{12,12,18,18,9,0,2},{12,12,6,10,3,0,2}},
	Dust={{6,15,7,7,4},{15,17,5,5,3},{13,8,8,8,4},{21,10,3,3,2}},
	Map={{6,12,6,16,1,0,2},{12,14,6,16,1,0,2},{18,12,6,16,1,0,2}},
	Missions={{12,13,16,17,3,0,2},{12,4,8,4,2},{10,14,7,2.5,1,45},{15,12,9,2.5,1,-45}},
	Settings={{12,7,19,2,1},{12,17,19,2,1},{8,7,6,7,3},{16,17,6,7,3}},
	Base={{7,8,14,2.5,1,-39},{17,8,14,2.5,1,39},{5,15,2.5,12,1},{19,15,2.5,12,1},{12,20,16,2,1},{12,17,4,7,1}},
	Robots={{12,14,18,13,4,0,2},{8,14,3,5,2},{16,14,3,5,2},{12,5,2,5,1},{12,3,4,4,2}},
	Events={{9,15,12,12,6,0,2},{14,6,10,2,1,-45},{19,10,9,2,1,-45},{20,4,3,3,2}},
	Upgrades={{8,8,13,3,1,-42},{16,8,13,3,1,42},{8,16,13,3,1,-42},{16,16,13,3,1,42}},
	Close={{12,12,20,3,2,45},{12,12,20,3,2,-45}},
	Back={{12,12,20,2.5,1},{7,8,12,2.5,1,-45},{7,16,12,2.5,1,45}},
	Planets={{12,12,15,15,8,0,2},{12,12,23,6,3,-25,2}},
}
function Icons.draw(parent,name,size,position,tint)
	local canvas=Instance.new("Frame")
	canvas.Name,canvas.BackgroundTransparency,canvas.ZIndex=name.."Icon",1,4
	canvas.Size,canvas.Position=UDim2.fromOffset(size,size),position
	canvas.Parent=parent
	for _,s in Icons.shapes[name] do
		local shape=Instance.new("Frame")
		shape.AnchorPoint=Vector2.new(.5,.5)
		shape.Size,shape.Position=UDim2.fromScale(s[3]/24,s[4]/24),UDim2.fromScale(s[1]/24,s[2]/24)
		shape.Rotation,shape.BorderSizePixel,shape.ZIndex=s[6] or 0,0,4
		shape.BackgroundColor3=tint or Color3.new(1,1,1)
		shape.Parent=canvas
		local corner=Instance.new("UICorner")
		corner.CornerRadius,corner.Parent=UDim.new(0,s[5]*size/24),shape
		if s[7] then
			shape.BackgroundTransparency=1
			local stroke=Instance.new("UIStroke")
			stroke.Color,stroke.Thickness,stroke.Parent=shape.BackgroundColor3,s[7]*size/24,shape
		end
	end
	return canvas
end
return Icons
