local Config = require(script.Parent.DustConfig)
local Grid = {}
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

function Grid.cell(direction)
	local face,best = 1,-math.huge
	for index,axes in Grid.Faces do
		local dot = direction:Dot(axes[1])
		if dot>best then face,best=index,dot end
	end
	local axes = Grid.Faces[face]
	local x = math.floor((direction:Dot(axes[2])/best+1)*0.5*Config.CellsPerFace)
	local y = math.floor((direction:Dot(axes[3])/best+1)*0.5*Config.CellsPerFace)
	return face,math.clamp(x,0,Config.CellsPerFace-1),math.clamp(y,0,Config.CellsPerFace-1)
end

function Grid.address(face,x,y)
	local size = Config.ChunkCells
	local width = Config.CellsPerFace/size
	return (face-1)*width*width+math.floor(y/size)*width+math.floor(x/size)+1,(y%size)*size+x%size
end

return Grid
