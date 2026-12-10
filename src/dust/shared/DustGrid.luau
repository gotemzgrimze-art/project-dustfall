local Config = require(script.Parent.DustConfig)
local Grid = {}
Grid.Samples = 4
Grid.All = 65535
-- Bound the additional JSON payload even in a highly fragmented save.
Grid.MaxPartial = 180000
Grid.Faces = {
	{Vector3.xAxis,-Vector3.zAxis,Vector3.yAxis},
	{-Vector3.xAxis,Vector3.zAxis,Vector3.yAxis},
	{Vector3.yAxis,Vector3.xAxis,-Vector3.zAxis},
	{-Vector3.yAxis,Vector3.xAxis,Vector3.zAxis},
	{Vector3.zAxis,Vector3.xAxis,Vector3.yAxis},
	{-Vector3.zAxis,-Vector3.xAxis,Vector3.yAxis},
}

function Grid.direction(face,x,y)
	local axes = Grid.Faces[face]
	return (axes[1]+axes[2]*(x/Config.CellsPerFace*2-1)+axes[3]*(y/Config.CellsPerFace*2-1)).Unit
end

function Grid.coordinates(direction)
	local face,best = 1,-math.huge
	for index,axes in Grid.Faces do
		local dot = direction:Dot(axes[1])
		if dot>best then face,best=index,dot end
	end
	local axes = Grid.Faces[face]
	return face,(direction:Dot(axes[2])/best+1)*0.5*Config.CellsPerFace,
		(direction:Dot(axes[3])/best+1)*0.5*Config.CellsPerFace
end

function Grid.cell(direction)
	local face,x,y=Grid.coordinates(direction)
	return face,math.clamp(math.floor(x),0,Config.CellsPerFace-1),math.clamp(math.floor(y),0,Config.CellsPerFace-1)
end

-- Resolve a fractional cube-face coordinate even across a face edge.
function Grid.microAddress(face,x,y)
	if x<0 or y<0 or x>=Config.CellsPerFace or y>=Config.CellsPerFace then
		face,x,y=Grid.coordinates(Grid.direction(face,x,y))
	end
	-- At a cube corner the remap can land exactly on the other face's
	-- upper edge. Clamp in sample space before computing a chunk address.
	local samples=Grid.Samples
	local last=Config.CellsPerFace*samples-1
	local sx=math.clamp(math.floor(x*samples),0,last)
	local sy=math.clamp(math.floor(y*samples),0,last)
	return face,math.floor(sx/samples),math.floor(sy/samples),(sy%samples)*samples+sx%samples
end

function Grid.address(face,x,y)
	local size = Config.ChunkCells
	local width = Config.CellsPerFace/size
	return (face-1)*width*width+math.floor(y/size)*width+math.floor(x/size)+1,(y%size)*size+x%size
end

function Grid.pop(mask)
	mask-=bit32.band(bit32.rshift(mask,1),0x5555)
	mask=bit32.band(mask,0x3333)+bit32.band(bit32.rshift(mask,2),0x3333)
	mask=bit32.band(mask+bit32.rshift(mask,4),0x0f0f)
	return bit32.band(mask+bit32.rshift(mask,8),0x1f)
end

function Grid.eachChange(records,callback)
	for _,record in records do
		if record[6] then
			for _,delta in record[6] do callback(delta[1],delta[2],delta[3],delta[4]) end
		else
			callback(record[1],record[2],record[3],Grid.All)
		end
	end
end

function Grid.packPartial(chunk)
	local parts={}
	for bit=0,255 do
		if chunk[bit] then table.insert(parts,string.format("%02x%04x",bit,chunk[bit])) end
	end
	return table.concat(parts)
end

function Grid.eachPartial(data,validate,visit)
	local previous=-1
	if validate then
		assert(type(data)=="string" and #data>0 and #data<=1536 and #data%6==0
			and not data:find("[^0-9a-f]"),"Invalid dust coverage record")
	end
	for i=1,#data,6 do
		local record=tonumber(data:sub(i,i+5),16)
		local bit,mask=bit32.rshift(record,16),bit32.band(record,0xffff)
		if validate then assert(bit>previous and mask>0 and mask<Grid.All,"Invalid dust coverage mask") end
		visit(bit,mask)
		previous=bit
	end
end

function Grid.unpackPartial(data,validate)
	local chunk={}
	Grid.eachPartial(data,validate,function(bit,mask) chunk[bit]=mask end)
	return chunk
end

return Grid
