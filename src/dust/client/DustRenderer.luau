local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Config=require(Shared.DustConfig)
local Grid=require(Shared.DustGrid)
local Surface=require(Shared.DustSurface)
local Planner=require(Shared.DustPlanner)
local Backend=require(script.Parent.DustBackend)
local Renderer={}

function Renderer.changes(renderer,version,cells)
	if version<=renderer.state.version then return true,false end
	-- Version is the number of removed cells, not the number of messages.
	-- Do not skip a lost batch and silently declare a divergent state current.
	if version~=renderer.state.version+#cells then return false,false end
	for _,cell in cells do
		renderer.state:remove(cell[1],cell[2],cell[3])
		local handle=renderer.faces[cell[1]]
		local ok,removed=false,false
		if handle then ok,removed=pcall(handle.RemoveCell,handle,cell[2],cell[3]) end
		if not ok or not removed then renderer.dirty[cell[1]]=true end
	end
	return true,true
end

function Renderer.new(state)
	local folder=Instance.new("Folder")
	folder.Name="LocalMoonDust"
	folder.Parent=workspace
	return {state=state,folder=folder,faces={},mesh=Backend.probe(),cache={},dirty={},lastFocus=nil}
end

function Renderer.face(renderer,face,focus)
	local cache=renderer.cache
	local lastYield=os.clock()
	local function sample(f,x,y)
		local direction=Grid.direction(f,x,y)
		-- Canonical direction cache shares vertices at cube-face edges.
		local key=string.format("%.7f:%.7f:%.7f",direction.X,direction.Y,direction.Z)
		local record=cache[key]
		local near=focus and (Surface.analytic(direction)-focus).Magnitude<Config.NearDistance*2
		if not record or (near and (not record.native or record.far)) then
			local position,ground,normal,native=Surface.sample(direction)
			record={position=position,ground=ground,normal=normal,native=native,far=not near}
			cache[key]=record
			if os.clock()-lastYield>0.006 then task.wait(); lastYield=os.clock() end
		end
		return record
	end
	local function plan()
		return Planner.face(face,renderer.state,focus,sample,{
			near=if renderer.mesh then Config.NearDistance else Config.FallbackNearDistance,
			farLevel=if renderer.mesh then Config.MeshMaxFarLevel else Config.FarLevel,
			budget=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace,
		})
	end
	local quads=plan()
	local target=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace
	if #quads>target and not renderer.complexityWarning then
		renderer.complexityWarning=true
		warn("Dustfall: fragmented cleaning exceeds the visual detail target; exact holes are retained. Profile this session's rendering cost.")
	end
	local replacement
	if #quads>0 then
		if renderer.mesh then
			local message
			replacement,message=Backend.mesh(quads,renderer.folder)
			if not replacement then
				warn("Dust EditableMesh unavailable; using coarse segmented fallback: "..tostring(message))
				renderer.mesh=false
				quads=plan()
				if not quads then return false end
			end
		end
		if not replacement then replacement=Backend.wedges(quads,renderer.folder) end
		-- Events can arrive while mesh creation yields. Do not repaint a cell
		-- that was collected during this build.
		for _,q in quads do
			local removed=renderer.state:count(face,q.x,q.y,q.size)
			if removed>0 then
				for y=q.y,q.y+q.size-1 do for x=q.x,q.x+q.size-1 do
					if renderer.state:removed(face,x,y) then
						local ok,erased=pcall(replacement.RemoveCell,replacement,x,y)
						if not ok or not erased then replacement:Destroy(); return false end
					end
				end end
			end
		end
	end
	local old=renderer.faces[face]
	renderer.faces[face]=replacement
	if old then old:Destroy() end
	return true
end

return Renderer
