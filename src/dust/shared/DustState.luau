local Config = require(script.Parent.DustConfig)
local Grid = require(script.Parent.DustGrid)
local State = {}
State.__index = State

function State.new()
	return setmetatable({chunks={},counts={},version=0},State)
end

function State:removed(face,x,y)
	local id,bit = Grid.address(face,x,y)
	local data = self.chunks[id]
	return data ~= nil and bit32.band(buffer.readu8(data,math.floor(bit/8)),2^(bit%8))~=0
end

function State:remove(face,x,y)
	if self:removed(face,x,y) then return false end
	local id,bit = Grid.address(face,x,y)
	local data = self.chunks[id]
	if not data then data=buffer.create(Config.ChunkCells^2/8); self.chunks[id]=data end
	local offset = math.floor(bit/8)
	buffer.writeu8(data,offset,bit32.bor(buffer.readu8(data,offset),2^(bit%8)))
	self.counts[id] = (self.counts[id] or 0)+1
	self.version += 1
	return true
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
	local chunks={}
	for id,data in self.chunks do chunks[id]={buffer.tostring(data),self.counts[id]} end
	return {version=self.version,chunks=chunks}
end

function State.fromSnapshot(snapshot)
	local state=State.new()
	state.version=snapshot.version
	for id,record in snapshot.chunks do
		state.chunks[id]=buffer.fromstring(record[1])
		state.counts[id]=record[2]
	end
	return state
end

return State
