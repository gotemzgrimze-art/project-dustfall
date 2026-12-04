local Config = require(script.Parent.DustConfig)
local Grid = require(script.Parent.DustGrid)
local State = {}
State.__index = State

function State.new()
	return setmetatable({chunks={},counts={},partial={},partialCounts={},partialTotal=0,coverage=0,version=0},State)
end

function State:removed(face,x,y)
	local id,bit = Grid.address(face,x,y)
	local data = self.chunks[id]
	return data ~= nil and bit32.band(buffer.readu8(data,math.floor(bit/8)),2^(bit%8))~=0
end

function State:mask(face,x,y)
	if self:removed(face,x,y) then return Grid.All end
	local id,bit=Grid.address(face,x,y)
	return self.partial[id] and self.partial[id][bit] or 0
end

function State:cover(face,x,y,mask)
	local before=self:mask(face,x,y)
	local after=bit32.bor(before,mask)
	if before==after then return 0 end
	local added=Grid.pop(after)-Grid.pop(before)
	self.coverage+=added/16
	local id,bit = Grid.address(face,x,y)
	if before~=0 then
		self.partial[id][bit]=nil
		self.partialCounts[id]-=1
		self.partialTotal-=1
		if self.partialCounts[id]==0 then self.partial[id],self.partialCounts[id]=nil,nil end
	end
	if after~=Grid.All then
		local chunk=self.partial[id] or {}
		self.partial[id]=chunk
		chunk[bit]=after
		self.partialCounts[id]=(self.partialCounts[id] or 0)+1
		self.partialTotal+=1
		return added
	end
	local data = self.chunks[id]
	if not data then data=buffer.create(Config.ChunkCells^2/8); self.chunks[id]=data end
	local offset = math.floor(bit/8)
	buffer.writeu8(data,offset,bit32.bor(buffer.readu8(data,offset),2^(bit%8)))
	self.counts[id] = (self.counts[id] or 0)+1
	return added
end

function State:remove(face,x,y)
	if self:cover(face,x,y,Grid.All)==0 then return false end
	self.version+=1
	return true
end

function State:hasPartial(face,x,y,size)
	local chunk=Config.ChunkCells
	if size>=chunk then
		for yy=y,y+size-1,chunk do for xx=x,x+size-1,chunk do
			if self.partialCounts[Grid.address(face,xx,yy)] then return true end
		end end
	else
		local data=self.partial[Grid.address(face,x,y)]
		if data then
			for yy=y,y+size-1 do for xx=x,x+size-1 do
				local _,bit=Grid.address(face,xx,yy)
				if data[bit] then return true end
			end end
		end
	end
	return false
end

function State:count(face,x,y,size)
	local chunk = Config.ChunkCells
	if size>=chunk then
		local count=0
		for yy=y,y+size-1,chunk do
			for xx=x,x+size-1,chunk do
				local id=Grid.address(face,xx,yy)
				count += self.counts[id] or 0
			end
		end
		return count
	end
	local count=0
	for yy=y,y+size-1 do for xx=x,x+size-1 do if self:removed(face,xx,yy) then count+=1 end end end
	return count
end

function State:snapshot()
	local chunks,partial={},{}
	for id,data in self.chunks do chunks[tostring(id)]={buffer.tostring(data),self.counts[id]} end
	for id,data in self.partial do partial[tostring(id)]=Grid.packPartial(data) end
	return {version=self.version,chunks=chunks,partial=partial}
end

function State.fromSnapshot(snapshot)
	local state=State.new()
	state.version=snapshot.version
	for id,record in snapshot.chunks do
		id=tonumber(id)
		state.chunks[id]=buffer.fromstring(record[1])
		state.counts[id]=record[2]
		state.coverage+=record[2]
	end
	for id,chunk in snapshot.partial or {} do
		id=tonumber(id)
		local copy=Grid.unpackPartial(chunk)
		local count=0
		for _,mask in copy do
			state.coverage+=Grid.pop(mask)/16
			count+=1
		end
		state.partial[id],state.partialCounts[id]=copy,count
		state.partialTotal+=count
	end
	return state
end

return State
