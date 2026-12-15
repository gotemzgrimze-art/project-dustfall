local AssetService=game:GetService("AssetService")
local Config=require(game:GetService("ReplicatedStorage").DustfallDust.DustConfig)
local Backend={}
local Index=require(script.Parent.DustVisualIndex)
local Contour=require(script.Parent.DustContour)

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

local function meshBatch(quads,parent,stale)
	local mesh
	local part
	local index
	local ok,message=pcall(function()
		mesh=AssetService:CreateEditableMesh()
		assert(mesh,"EditableMesh memory budget exhausted")
		local anchor=quads[1][1].position
		local vertices={}
		local activeColor
		local colors={}
		local count=0
		local vertexCount,triangleCount=0,0
		local function vertex(position)
			local key=string.format("%.7f:%.7f:%.7f",position.X,position.Y,position.Z)
			local id=vertices[key]
			if not id then id=mesh:AddVertex(position-anchor); vertices[key]=id; vertexCount+=1 end
			return id
		end
		local function triangle(a,b,c,faces)
			local id=mesh:AddTriangle(vertex(a),vertex(b),vertex(c))
			mesh:SetFaceColors(id,{activeColor,activeColor,activeColor})
			table.insert(faces,id)
			triangleCount+=1
		end
		local function draw(q)
			local faces={}
			local variation=(q.x*13+q.y*7+q.face)%7-3
			activeColor=colors[variation]
			if not activeColor then
				activeColor=mesh:AddColor(Color3.fromRGB(153+variation,152+variation,154+variation),1)
				colors[variation]=activeColor
			end
			if q.mask then
				Contour.draw(q,function(a,b,c) triangle(a,b,c,faces) end)
				count+=1
				return faces
			end
			triangle(q[1].position,q[2].position,q[3].position,faces)
			triangle(q[1].position,q[3].position,q[4].position,faces)
			-- Narrow side skirts close LOD T-junctions down to the permanent
			-- surface. They disappear with the same leaf as the top dust face.
			for i=1,4 do
				local j=i%4+1
				triangle(q[i].position,q[i].ground,q[j].position,faces)
				triangle(q[i].ground,q[j].ground,q[j].position,faces)
			end
			count+=1
			return faces
		end
		index=Index.new(draw,function(faces)
			for _,id in faces do mesh:RemoveFace(id) end
			count-=1
			triangleCount-=#faces
		end,function(_,increase,detail)
			local reserve=math.max(0,increase+1)*10+(if detail then 600 else 0)
			return triangleCount+reserve<19500 and vertexCount+reserve*3<58000
		end)
		for number,q in quads do
			index:insert(q)
			if number%100==0 or (q.mask and number%8==0) then
				task.wait()
				if stale and stale() then error("Snapshot replaced") end
			end
		end
		part=AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
		if stale and stale() then error("Snapshot replaced") end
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
		RemoveCell=function(_,x,y,replace) return index:remove(x,y,replace) end,
	}
end

function Backend.mesh(quads,parent,stale)
	-- Ten triangles per leaf including skirts: never exceed EditableMesh's
	-- documented 20,000-triangle limit, and reserve room for local subdivision.
	local batches={}
	local batch,cost={},0
	local function flush()
		local result,message=meshBatch(batch,parent,stale)
		if not result then
			for _,handle in batches do handle:Destroy() end
			return false,message
		end
		table.insert(batches,result)
		batch,cost={},0
		return true
	end
	for _,q in quads do
		local weight=if q.mask then 300 else 10
		if cost+weight>9000 then
			local ok,message=flush()
			if not ok then return nil,message end
		end
		table.insert(batch,q)
		cost+=weight
	end
	if #batch>0 then
		local ok,message=flush()
		if not ok then return nil,message end
	end
	return {
		Destroy=function() for _,handle in batches do handle:Destroy() end end,
		RemoveCell=function(_,x,y,replace)
			local removed=true
			for _,handle in batches do if not handle:RemoveCell(x,y,replace) then removed=false end end
			return removed
		end,
	}
end

-- Two thin WedgeParts form one triangle. This uses built-in geometry and needs
-- neither mesh uploads nor Editable APIs. Lower distant detail is explicit.
local function wedgeHalf(center,right,up,back,height,length,parent,color,created)
	if length<0.001 then return end
	local wedge=Instance.new("WedgePart")
	decorate(wedge)
	wedge.Color=color
	wedge.Size=Vector3.new(0.05,height,length)
	wedge.CFrame=CFrame.fromMatrix(center,right,up,back)
	wedge.Parent=parent
	table.insert(created,wedge)
end

local function triangle(a,b,c,parent,color,created)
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
	if height<0.001 then return end
	wedgeHalf((a+b)/2,right,up,back,height,math.abs(ab:Dot(back)),parent,color,created)
	wedgeHalf((a+c)/2,-right,up,-back,height,math.abs(ac:Dot(back)),parent,color,created)
end

function Backend.wedges(quads,parent,stale)
	local folder=Instance.new("Folder")
	folder.Name="SegmentedDustFallback"
	local stagedParts=0
	local leaves=Index.new(function(q)
		local variation=(q.x*13+q.y*7+q.face)%7-3
		local color=Color3.fromRGB(153+variation,152+variation,154+variation)
		local parts={}
		if q.mask then
			Contour.draw(q,function(a,b,c) triangle(a,b,c,folder,color,parts) end)
		else
			triangle(q[1].position,q[2].position,q[3].position,folder,color,parts)
			triangle(q[1].position,q[3].position,q[4].position,folder,color,parts)
			for i in q.cutEdges or {} do
				local j=i%4+1
				triangle(q[i].position,q[i].ground,q[j].position,folder,color,parts)
				triangle(q[i].ground,q[j].ground,q[j].position,folder,color,parts)
			end
		end
		stagedParts+=#parts
		return parts
	end,function(parts) for _,part in parts do part:Destroy() end end)
	-- A contoured leaf can contain hundreds of parts. Pace staging by
	-- actual allocation, without yielding from incremental delta application.
	local ok,message=pcall(function()
		for _,q in quads do
			leaves:insert(q)
			if stagedParts>=256 then
				stagedParts=0
				task.wait()
				if stale and stale() then return end
			end
		end
		folder.Parent=parent
	end)
	if not ok or (stale and stale()) then
		folder:Destroy()
		if not ok then warn("Dust fallback allocation failed: "..tostring(message)) end
		return nil
	end
	return {
		Destroy=function() folder:Destroy() end,
		RemoveCell=function(_,x,y,replace) return leaves:remove(x,y,replace) end,
	}
end

return Backend
