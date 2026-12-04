local Shared=game:GetService("ReplicatedStorage").DustfallDust
local Config=require(Shared.DustConfig)
local Planet=require(game:GetService("ReplicatedStorage").DustfallMoon.PlanetConfig)
local Grid=require(Shared.DustGrid)
local Surface=require(Shared.DustSurface)
local Planner=require(Shared.DustPlanner)
local Backend=require(script.Parent.DustBackend)
local Renderer={}

local function microAddress(face,x,y)
	if x<0 or y<0 or x>=Config.CellsPerFace or y>=Config.CellsPerFace then
		face,x,y=Grid.coordinates(Grid.direction(face,x,y))
	end
	local xx,yy=math.floor(x),math.floor(y)
	return face,xx,yy,math.clamp(math.floor((y-yy)*4),0,3)*4+math.clamp(math.floor((x-xx)*4),0,3)
end

local function decorate(state,q)
	q=table.clone(q)
	q.mask=state:mask(q.face,q.x,q.y)
	q.neighbor=function(x,y)
		local f,xx,yy,bit=microAddress(q.face,q.x+(x+.5)/4,q.y+(y+.5)/4)
		return bit32.band(state:mask(f,xx,yy),2^bit)~=0
	end
	return q
end

local function visualChange(renderer,handle,face,x,y,focus)
	if not handle then return false end
	local mask=renderer.state:mask(face,x,y)
	local replace
	if mask>0 and mask<Grid.All and focus then
		local direction=Grid.direction(face,x+.5,y+.5)
		local focusDirection=(focus-Planet.Center).Unit
		local detail=if renderer.mesh then Config.NearDistance else Config.FallbackNearDistance
		if (direction-focusDirection).Magnitude<(detail+4)/Planet.Radius then
			replace=function(q) return decorate(renderer.state,q) end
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
	Grid.eachChange(cells,function(face,x,y,mask)
		renderer.state:cover(face,x,y,mask)
		dirtyChunks[Grid.address(face,x,y)]=true
		touch(face,x,y)
		for _,offset in {{-1,0},{1,0},{0,-1},{0,1}} do
			local f,xx,yy=microAddress(face,x+offset[1]+.5,y+offset[2]+.5)
			local other=renderer.state:mask(f,xx,yy)
			if other>0 and other<Grid.All then touch(f,xx,yy) end
		end
	end)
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
	return {state=state,folder=folder,faces={},mesh=Backend.probe(),cache={},dirty={},building={},lastFocus=nil}
end

function Renderer.face(renderer,face,focus)
	local cache=renderer.cache
	local edits={}
	renderer.building[face]=edits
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
		local detail=if renderer.mesh then Config.NearDistance else Config.FallbackNearDistance
		local quads=Planner.face(face,renderer.state,focus,sample,{
			near=detail,
			farLevel=if renderer.mesh then Config.MeshMaxFarLevel else Config.FarLevel,
			budget=if renderer.mesh then Config.MaxQuadsPerFace else Config.FallbackMaxQuadsPerFace,
		})
		for i,q in quads do
			if q.size==1 and renderer.state:mask(face,q.x,q.y)>0 and focus
				and (q[1].position-focus).Magnitude<detail+4 then
				local mask=renderer.state:mask(face,q.x,q.y)
				if mask<Grid.All then quads[i]=decorate(renderer.state,q) end
			end
		end
		return quads
	end
	local startState=renderer.state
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
				if not quads then renderer.building[face]=nil;return false end
			end
		end
		if not replacement then replacement=Backend.wedges(quads,renderer.folder) end
		-- A snapshot replacement can invalidate even unedited leaves.
		if renderer.state~=startState then replacement:Destroy();renderer.building[face]=nil;return false end
		for _,cell in edits do
			if not visualChange(renderer,replacement,face,cell[2],cell[3],focus) then
				replacement:Destroy();renderer.building[face]=nil;return false
			end
		end
	end
	renderer.building[face]=nil
	local old=renderer.faces[face]
	renderer.faces[face]=replacement
	if old then old:Destroy() end
	return true
end

return Renderer
