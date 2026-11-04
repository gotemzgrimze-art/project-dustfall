local AssetService=game:GetService("AssetService")
local Config=require(game:GetService("ReplicatedStorage").DustfallDust.DustConfig)
local Backend={}

local function decorate(part)
	part.Name="DustVisual"
	part.Anchored=true
	part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
	part.CastShadow=false
	part.Material=Enum.Material.Sand
	part.Color=Config.Color
	part.Reflectance=0
end

function Backend.probe()
	local ok,mesh=pcall(function() return AssetService:CreateEditableMesh() end)
	if ok and mesh then mesh:Destroy(); return true end
	return false
end

function Backend.mesh(quads,parent)
	local mesh
	local part
	local cells={}
	local ok,message=pcall(function()
		mesh=AssetService:CreateEditableMesh()
		assert(mesh,"EditableMesh memory budget exhausted")
		local anchor=quads[1][1].position
		local vertices={}
		local activeFaces
		local activeColor
		local colors={}
		local function vertex(position)
			local key=string.format("%.7f:%.7f:%.7f",position.X,position.Y,position.Z)
			local id=vertices[key]
			if not id then id=mesh:AddVertex(position-anchor); vertices[key]=id end
			return id
		end
		local function triangle(a,b,c)
			local id=mesh:AddTriangle(vertex(a),vertex(b),vertex(c))
			mesh:SetFaceColors(id,{activeColor,activeColor,activeColor})
			if activeFaces then table.insert(activeFaces,id) end
		end
		for index,q in quads do
			local variation=(q.x*13+q.y*7+q.face)%7-3
			activeColor=colors[variation]
			if not activeColor then
				activeColor=mesh:AddColor(Color3.fromRGB(153+variation,152+variation,154+variation),1)
				colors[variation]=activeColor
			end
			activeFaces=if q.size==1 then {} else nil
			if activeFaces then cells[q.x..":"..q.y]=activeFaces end
			triangle(q[1].position,q[2].position,q[3].position)
			triangle(q[1].position,q[3].position,q[4].position)
			-- Narrow side skirts close LOD T-junctions down to the permanent
			-- surface. They disappear with the same leaf as the top dust face.
			for i=1,4 do
				local j=i%4+1
				triangle(q[i].position,q[i].ground,q[j].position)
				triangle(q[i].ground,q[j].ground,q[j].position)
			end
			if index%100==0 then task.wait() end
		end
		part=AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
		decorate(part)
		part.Color=Color3.new(1,1,1)
		part.CFrame=CFrame.new(anchor+mesh:GetCenter())
		part.Size=mesh:GetSize()
		-- Top faces have verified outward winding; no restricted DoubleSided
		-- authoring-property write is required at runtime.
		part.Parent=parent
	end)
	if not ok then
		if part then part:Destroy() end
		if mesh then mesh:Destroy() end
		return nil,message
	end
	return {
		Destroy=function() part:Destroy(); mesh:Destroy() end,
		RemoveCell=function(_,x,y)
			local key=x..":"..y
			local faces=cells[key]
			if not faces then return false end
			for _,id in faces do mesh:RemoveFace(id) end
			cells[key]=nil
			return true
		end,
	}
end

-- Two thin WedgeParts form one triangle. This uses built-in geometry and needs
-- neither mesh uploads nor Editable APIs. Lower distant detail is explicit.
local function triangle(a,b,c,parent,color)
	local ab,ac,bc=b-a,c-a,c-b
	if ab:Dot(ab)>ac:Dot(ac) and ab:Dot(ab)>bc:Dot(bc) then a,c=c,a
	elseif ac:Dot(ac)>bc:Dot(bc) then a,b=b,a end
	ab,ac,bc=b-a,c-a,c-b
	local normal=ac:Cross(ab)
	if normal.Magnitude<1e-6 or bc.Magnitude<1e-6 then return end
	local right=normal.Unit
	local back=bc.Unit
	local up=back:Cross(right).Unit
	local height=math.abs(ab:Dot(up))
	for _,data in {{(a+b)/2,right,back,math.abs(ab:Dot(back))},{(a+c)/2,-right,-back,math.abs(ac:Dot(back))}} do
		if height<0.001 or data[4]<0.001 then continue end
		local wedge=Instance.new("WedgePart")
		decorate(wedge)
		wedge.Color=color
		wedge.Size=Vector3.new(0.05,height,data[4])
		wedge.CFrame=CFrame.fromMatrix(data[1],data[2],up,data[3])
		wedge.Parent=parent
	end
end

function Backend.wedges(quads,parent)
	local folder=Instance.new("Folder")
	folder.Name="SegmentedDustFallback"
	local cells={}
	for index,q in quads do
		local variation=(q.x*13+q.y*7+q.face)%7-3
		local color=Color3.fromRGB(153+variation,152+variation,154+variation)
		local target=folder
		if q.size==1 then
			target=Instance.new("Folder")
			target.Name="FineCell"
			target.Parent=folder
			cells[q.x..":"..q.y]=target
		end
		triangle(q[1].position,q[2].position,q[3].position,target,color)
		triangle(q[1].position,q[3].position,q[4].position,target,color)
		if index%50==0 then task.wait() end
	end
	folder.Parent=parent
	return {
		Destroy=function() folder:Destroy() end,
		RemoveCell=function(_,x,y)
			local key=x..":"..y
			if not cells[key] then return false end
			cells[key]:Destroy(); cells[key]=nil
			return true
		end,
	}
end

return Backend
