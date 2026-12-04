-- Index every rendered leaf, including coarse LOD leaves. A cleaned cell can
-- split its containing leaf without waiting for a whole-face async rebuild.
local Index={}
Index.__index=Index
local function key(x,y,size) return x..":"..y..":"..size end
function Index.new(draw,erase,capacity)
	return setmetatable({leaves={},draw=draw,erase=erase,capacity=capacity},Index)
end
function Index:insert(q,group)
	local record={q=q,group=group,visual=self.draw(q,group)}
	self.leaves[key(q.x,q.y,q.size)]=record
end
local function child(q,x,y,size)
	local function point(xx,yy)
		local u,v=(xx-q.x)/q.size,(yy-q.y)/q.size
		local function interpolate(field) return q[1][field]:Lerp(q[2][field],u):Lerp(q[4][field]:Lerp(q[3][field],u),v) end
		return {position=interpolate("position"),ground=interpolate("ground")}
	end
	return {point(x,y),point(x+size,y),point(x+size,y+size),point(x,y+size),face=q.face,x=x,y=y,size=size}
end
function Index:remove(x,y,replace)
	local record
	for level=0,9 do
		local size=2^level
		record=self.leaves[key(math.floor(x/size)*size,math.floor(y/size)*size,size)]
		if record then break end
	end
	if not record then return true end -- Already absent, or removed during this build.
	local siblings={}
	local function split(q)
		if q.size==1 then
			if replace then table.insert(siblings,replace(q)) end
			return
		end
		local half=q.size/2
		for _,offset in {{0,0},{half,0},{half,half},{0,half}} do
			local leaf=child(q,q.x+offset[1],q.y+offset[2],half)
			if x>=leaf.x and x<leaf.x+half and y>=leaf.y and y<leaf.y+half then split(leaf)
			else table.insert(siblings,leaf) end
		end
	end
	split(record.q)
	if self.capacity and not self.capacity(record.group,#siblings-1,replace~=nil) then return false end
	self.erase(record.visual,record.group)
	self.leaves[key(record.q.x,record.q.y,record.q.size)]=nil
	for _,q in siblings do self:insert(q,record.group) end
	return true
end
return Index
