local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Config=require(Shared.DustConfig)
local Planet=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetConfig)
local Grid=require(Shared.DustGrid)
local Surface=require(Shared.DustSurface)
local Planner=require(Shared.DustPlanner)
local Backend=require(script.Parent.DustBackend)
local Renderer={}

local Contour=require(script.Parent.DustContour)

local adjacent={{-1,0},{1,0},{0,-1},{0,1},{-1,-1},{-1,1},{1,-1},{1,1}}

local function visualChange(renderer,handle,face,x,y,focus)
	if not handle then return false end
	local mask=renderer.state:mask(face,x,y)
	local replace
	if mask<Grid.All and focus and (mask>0 or not renderer.mesh) then
		local direction=Grid.direction(face,x+.5,y+.5)
		local focusDirection=(focus-Planet.Center).Unit
		local detail=if renderer.mesh then Config.NearDistance else Config.FallbackNearDistance
		if (direction-focusDirection).Magnitude<(detail+4)/Planet.Radius then
			if mask>0 then
				replace=function(q) return Contour.prepare(renderer.state,q) end
			else
				local cutEdges=Contour.cutEdges(renderer.state,face,x,y)
				if cutEdges then
					replace=function(q) q.cutEdges=cutEdges;return q end
				end
			end
		end
	end
	if mask~=Grid.All and not replace then return true end
	local ok,applied=pcall(handle.RemoveCell,handle,x,y,replace)
	return ok and applied
end

function Renderer.changes(renderer,version,cells)
	if version<=renderer.state.version then return true,false end
	if version~=renderer.state.version+#cells then return false,false end
	local started=os.clock()
	local touched,dirtyChunks={},{}
	local function touch(face,x,y)
		local key=face..":"..x..":"..y
		touched[key]={face,x,y}
	end
	local sources={}
	Grid.eachChange(cells,function(face,x,y,mask)
		renderer.state:cover(face,x,y,mask)
		local key=face..":"..x..":"..y
		if not sources[key] then
			local cell={face,x,y}
			sources[key],touched[key]=cell,cell
			dirtyChunks[Grid.address(face,x,y)]=true
		end
	end)
	for _,cell in sources do
		local face,x,y=cell[1],cell[2],cell[3]
		for _,offset in adjacent do
			local f,xx,yy=Grid.microAddress(face,x+offset[1]+.5,y+offset[2]+.5)
			local other=renderer.state:mask(f,xx,yy)
			if (other>0 and other<Grid.All) or (other==0 and not renderer.mesh and renderer.state:removed(face,x,y)) then
				touch(f,xx,yy)
			end
		end
	end
	renderer.state.version=version
	for key,cell in touched do
		local face,x,y=cell[1],cell[2],cell[3]
		if renderer.building and renderer.building[face] then renderer.building[face][key]=cell end
		if not visualChange(renderer,renderer.faces[face],face,x,y,renderer.lastFocus) then renderer.dirty[face]=true end
	end
	local count=0
	for _ in dirtyChunks do count+=1 end
	renderer.lastChange={records=#cells,chunks=count,seconds=os.clock()-started}
	return true,true
end

function Renderer.new(state)
	local folder=Instance.new("Folder")
	folder.Name="LocalMoonDust"
	folder.Parent=workspace
	return {state=state,folder=folder,faces={},streamed={},mesh=Backend.probe(),cache={},dirty={},building={},lastFocus=nil}
end

function Renderer.face(renderer,face,focus)
	local startState=renderer.state
	local function stale() return renderer.state~=startState end
	local cache=renderer.cache
	local edits={}
	renderer.building[face]=edits
	local lastYield=os.clock()
	local focusDirection=focus and (focus-Planet.Center).Unit
	local nearDot=math.cos(Config.NearDistance*2/Planet.Radius)
	local function sample(f,x,y)
		local direction=Grid.direction(f,x,y)
		-- Canonical direction cache shares vertices at cube-face edges.
		local key=string.format("%.7f:%.7f:%.7f",direction.X,direction.Y,direction.Z)
		local record=cache[key]
		local near=focusDirection and direction:Dot(focusDirection)>nearDot
		if not record or (near and (not record.native or record.far)) then
			local position,ground,normal,native=Surface.sample(direction)
			record={position=position,ground=ground,normal=normal,native=native,far=not near}
			if (renderer.cached or 0)>=32768 then
				cache={}
				renderer.cache=cache
				renderer.cached=0
			end
			cache[key]=record
			renderer.cached=(renderer.cached or 0)+1
			if os.clock()-lastYield>0.006 then task.wait(); lastYield=os.clock() end
		end
		return record
	end
	local function plan()
		local detail=if renderer.mesh then Config.NearDistance else Config.FallbackNearDistance
		local options={
			near=detail,
			farLevel=if renderer.mesh then Config.MeshMaxFarLevel else Config.FarLevel,
			budget=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace,
			limit=if renderer.mesh then 18000 else 4096,
		}
		local function partition()
			return Planner.face(face,startState,focus,sample,options)
		end
		local quads
		if not renderer.streamed[face] then quads=partition() end
		if not quads then
			-- Do not allocate a planet-sized checkerboard of wedges. Stream
			-- nearby exact leaves on this face until the next full snapshot.
			if not renderer.streamed[face] then
				warn("Dustfall: streaming local dust on heavily fragmented face "..face)
			end
			renderer.streamed[face]=true
			if not focusDirection then return {} end
			for _,distance in {48,32,24} do
				options.visible=function(x,y,size)
					-- Normalizing points on the cube face cannot expand this
					-- center-to-corner distance (the face lies one unit out).
					local center=Grid.direction(face,x+size/2,y+size/2)
					return (center-focusDirection).Magnitude<=distance/Planet.Radius+math.sqrt(2)*size/Config.CellsPerFace
				end
				quads=partition()
				if quads then break end
			end
		end
		if not quads or stale() then return nil end
		for i,q in quads do
			if q.size==1 and focus
				and (q[1].position-focus).Magnitude<detail+4 then
				local mask=renderer.state:mask(face,q.x,q.y)
				if mask>0 and mask<Grid.All then
					quads[i]=Contour.prepare(renderer.state,q)
				elseif mask==0 and not renderer.mesh then
					q.cutEdges=Contour.cutEdges(renderer.state,face,q.x,q.y)
				end
			end
		end
		return quads
	end
	local quads=plan()
	if not quads then renderer.building[face]=nil;return false end
	local target=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace
	if #quads>target and not renderer.complexityWarning then
		renderer.complexityWarning=true
		warn("Dustfall: fragmented cleaning exceeds the visual detail target; exact holes are retained. Profile this session's rendering cost.")
	end
	local replacement
	if #quads>0 then
		-- Do not show replacement geometry before replaying edits that arrived
		-- during mesh allocation. Otherwise an old hole can flash dusty again.
		local staging=Instance.new("Folder")
		staging.Name="DustFace"..face
		if renderer.mesh then
			local message
			replacement,message=Backend.mesh(quads,staging,stale)
			if not replacement and stale() then staging:Destroy();renderer.building[face]=nil;return false end
			if not replacement then
				warn("Dust EditableMesh unavailable; using coarse segmented fallback: "..tostring(message))
				renderer.mesh=false
				quads=plan()
				if not quads then staging:Destroy();renderer.building[face]=nil;return false end
			end
		end
		if not replacement then
			replacement=Backend.wedges(quads,staging,stale)
			if not replacement then staging:Destroy();renderer.building[face]=nil;return false end
		end
		-- A snapshot replacement can invalidate even unedited leaves.
		if stale() then replacement:Destroy();staging:Destroy();renderer.building[face]=nil;return false end
		for _,cell in edits do
			if not visualChange(renderer,replacement,face,cell[2],cell[3],focus) then
				replacement:Destroy();staging:Destroy();renderer.building[face]=nil;return false
			end
		end
		local backend=replacement
		replacement={
			RemoveCell=function(_,x,y,replace) return backend:RemoveCell(x,y,replace) end,
			Destroy=function() backend:Destroy();staging:Destroy() end,
		}
		staging.Parent=renderer.folder
	end
	if stale() then renderer.building[face]=nil;return false end
	renderer.building[face]=nil
	local old=renderer.faces[face]
	renderer.faces[face]=replacement
	if old then old:Destroy() end
	return true
end

return Renderer
