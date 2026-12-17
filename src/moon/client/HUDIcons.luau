-- Workshop stickers. Each stamp uses a 24-unit canvas and the same paints as the menus.
-- center x/y, width/height, rounding, angle, optional outline, paint index
local Icons={}
Icons.paints={"Paper","Ink","Amber","Teal","Rust","Leaf","Cream","Link","Ochre"}
Icons.shapes={
	Shop={{12,14,18,14,4,0,0,1},{12,16,14,8,2,0,0,3},{12,7,21,8,3,0,0,1},{6,7,5,7,2,-10,0,5},{12,7,5,7,2,0,0,5},{18,7,5,7,2,10,0,5},{12,17,5,7,2,0,0,2}},
	Inventory={{12,5,9,6,3,0,2,1},{12,14,18,17,6,0,0,1},{12,14,15,15,5,0,0,3},{12,16,12,7,2,0,0,9},{12,15,12,5,2,0,0,5},{12,14,3,3,1,0,0,1}},
	Vacuum={{13,9,20,12,6,-26,0,1},{13,9,17,9,5,-26,0,4},{18,7,6,10,3,-26,0,3},{16,16,4,10,2,-26,0,1},{6,15,4,9,2,20,0,1},{6,20,12,4,2,0,0,3},{9,10,5,3,1,-26,0,2}},
	Coins={{12,13,21,21,11,0,0,9},{12,11,20,20,10,0,0,3},{12,11,14,14,7,0,1.6,9},{12,11,4,9,2,12,0,1},{7,5,5,2,1,-34,0,1}},
	Dust={{8,15,13,12,6,0,0,9},{14,14,16,12,6,0,0,9},{8,13,12,10,5,0,0,7},{15,12,13,11,6,0,0,7},{6,13,4,3,2,0,0,9},{13,10,3,3,1,0,0,9},{6,4,4,4,2,0,0,3},{21,5,3,3,2,0,0,5}},
	Map={{6,12,7,17,2,6,0,1},{12,13,7,17,2,-6,0,6},{18,12,7,17,2,6,0,1},{13,10,10,10,5,0,0,5},{13,14,6,6,1,45,0,5},{13,10,4,4,2,0,0,1}},
	Missions={{12,13,17,19,4,0,0,3},{12,13,13,14,2,0,0,1},{12,5,10,5,2,0,0,4},{9,14,6,3,1,45,0,8},{14,13,9,3,1,-45,0,8}},
	Settings={{12,7,20,3,2,0,0,1},{12,17,20,3,2,0,0,1},{8,7,8,8,4,0,0,3},{16,17,8,8,4,0,0,6},{8,7,3,3,2,0,0,2},{16,17,3,3,2,0,0,2}},
	Base={{12,14,19,16,7,0,0,1},{12,19,22,5,2,0,0,3},{12,16,9,12,4,0,0,2},{12,13,5,4,2,0,0,4},{17,5,2,7,1,0,0,1},{19,3,6,4,1,0,0,5}},
	Robots={{12,6,3,8,1,0,0,1},{12,3,5,5,2,0,0,3},{12,14,21,15,6,0,0,1},{12,14,17,10,4,0,0,2},{8,14,4,6,2,0,0,6},{16,14,4,6,2,0,0,6}},
	Events={{14,10,21,9,3,-43,0,3},{14,9,13,3,1,-43,0,1},{9,15,15,15,7,0,0,5},{9,15,10,10,5,0,0,3},{7,14,4,4,2,0,0,1}},
	Upgrades={{8,8,13,4,2,-42,0,3},{16,8,13,4,2,42,0,3},{8,16,13,4,2,-42,0,6},{16,16,13,4,2,42,0,6}},
	Close={{12,12,21,4,2,45},{12,12,21,4,2,-45}},
	Back={{12,12,20,3,1},{7,8,12,3,1,-45},{7,16,12,3,1,45}},
	Planets={{12,12,17,17,9,0,0,1},{8,11,5,5,3,0,0,4},{14,7,3,3,2,0,0,4},{12,13,23,6,3,-25,2,3}},
}
function Icons.draw(parent,name,size,position,tint)
	local palette=require(script.Parent.LiquidGlassTheme).Colors
	local canvas=Instance.new("Frame")
	canvas.Name,canvas.BackgroundTransparency,canvas.ZIndex=name.."Icon",1,4
	canvas.Size,canvas.Position=UDim2.fromOffset(size,size),position
	canvas.Parent=parent
	for _,s in Icons.shapes[name] do
		local shape=Instance.new("Frame")
		shape.AnchorPoint=Vector2.new(.5,.5)
		shape.Size,shape.Position=UDim2.fromScale(s[3]/24,s[4]/24),UDim2.fromScale(s[1]/24,s[2]/24)
		shape.Rotation,shape.BorderSizePixel,shape.ZIndex=s[6] or 0,0,4
		shape.BackgroundColor3=if s[8] then palette[Icons.paints[s[8]]] else tint or Color3.new(1,1,1)
		shape.Parent=canvas
		local corner=Instance.new("UICorner")
		corner.CornerRadius,corner.Parent=UDim.new(0,s[5]*size/24),shape
		if (s[7] or 0)>0 then
			shape.BackgroundTransparency=1
			local stroke=Instance.new("UIStroke")
			stroke.Color,stroke.Thickness,stroke.Parent=shape.BackgroundColor3,s[7]*size/24,shape
		end
	end
	return canvas
end
return Icons
