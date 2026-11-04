local Config = require(script.Parent.PlanetConfig)
local Surface = require(script.Parent.PlanetSurfaceUtilities)
local Regions = {}

Regions.Definitions = {
	{Name="Starter Grounds",Level=1,Direction=Vector3.yAxis,Color=Color3.fromRGB(174,180,190),Material=Enum.Material.Limestone,AreaBias=0.02,Roughness=0.45,CraterDensity=0.55,RockDensity=0.45},
	{Name="Dust Plains",Level=2,Direction=Vector3.new(1,0.15,0).Unit,Color=Color3.fromRGB(167,155,144),Material=Enum.Material.Sandstone,AreaBias=0,Roughness=0.65,CraterDensity=0.65,RockDensity=0.65},
	{Name="Crater Fields",Level=3,Direction=Vector3.new(-0.7,0.05,0.75).Unit,Color=Color3.fromRGB(127,135,148),Material=Enum.Material.Rock,AreaBias=0,Roughness=0.9,CraterDensity=1.35,RockDensity=0.95},
	{Name="Meteor Highlands",Level=4,Direction=Vector3.new(-0.45,-0.02,-0.9).Unit,Color=Color3.fromRGB(98,105,120),Material=Enum.Material.Slate,AreaBias=0,Roughness=1.25,CraterDensity=1.2,RockDensity=1.3},
	{Name="The Dark Side",Level=5,Direction=-Vector3.yAxis,Color=Color3.fromRGB(48,55,71),Material=Enum.Material.Basalt,AreaBias=0.17,Roughness=1.05,CraterDensity=1.2,RockDensity=1.1},
}

-- Anchor geography to the configured starter direction, not global +Y.
local up = Config.SpawnDirection.Unit
local right = Surface.forward(Vector3.xAxis,up)
local back = right:Cross(up)
for _, region in Regions.Definitions do
	local direction = region.Direction
	region.Direction = right*direction.X+up*direction.Y+back*direction.Z
end

function Regions.sample(direction)
	local best,second,bestScore,secondScore = 1,1,-math.huge,-math.huge
	for index, region in Regions.Definitions do
		local score = direction:Dot(region.Direction)+region.AreaBias
			+Surface.noise(direction,6,index*2.17)*0.09
		if score > bestScore then
			second,secondScore = best,bestScore
			best,bestScore = index,score
		elseif score > secondScore then second,secondScore = index,score end
	end
	local blend = 0.5*(1-Surface.smooth(0,0.13,bestScore-secondScore))
	return best,second,blend
end

function Regions.material(direction)
	local first,second,blend = Regions.sample(direction)
	-- Smooth terrain supports one material per voxel, not vertex colors. Blend
	-- with coherent small material patches within a wide irregular boundary.
	local mix = Surface.noise(direction,85,2.8)*0.5+0.5
	local index = if mix < blend then second else first
	return Regions.Definitions[index].Material
end

function Regions.configureMaterials()
	for _, region in Regions.Definitions do workspace.Terrain:SetMaterialColor(region.Material,region.Color) end
end

return Regions
