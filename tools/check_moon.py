"""Verify the active Luau source and actual terrain/gravity mathematics.

Requires official Luau CLI binaries. No Roblox engine is emulated: native terrain
rendering/collision, character controllers, input, and replication need Studio.
"""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", required=True, type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
sources = sorted((root / "src/moon").rglob("*.luau"))
subprocess.run([str(args.luau_dir / "luau-compile"), "--null", *map(str, sources)], check=True)
project = json.loads((root / "default.project.json").read_text())
assert project["tree"]["ReplicatedStorage"]["DustfallMoon"]["$path"] == "src/moon/shared"
assert project["tree"]["ServerScriptService"]["MoonRuntime"]["$path"] == "src/moon/server"
assert project["tree"]["StarterPlayer"]["StarterPlayerScripts"]["MoonRuntime"]["$path"] == "src/moon/client"

prefix = r'''
local mt = {}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
mt.__index = function(v,k)
 if k=="Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
 if k=="Unit" then return v/v.Magnitude end
 return mt[k]
end
mt.__add = function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
mt.__sub = function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
mt.__unm = function(a) return vec(-a.X,-a.Y,-a.Z) end
mt.__mul = function(a,b)
 if type(a)=="number" then return vec(a*b.X,a*b.Y,a*b.Z) end
 return vec(a.X*b,a.Y*b,a.Z*b)
end
mt.__div = function(a,b) return vec(a.X/b,a.Y/b,a.Z/b) end
function mt:Dot(b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
function mt:Cross(b) return vec(self.Y*b.Z-self.Z*b.Y,self.Z*b.X-self.X*b.Z,self.X*b.Y-self.Y*b.X) end
function mt:Lerp(b,t) return self+(b-self)*t end
local Vector3 = {new=vec,xAxis=vec(1,0,0),yAxis=vec(0,1,0),zAxis=vec(0,0,1),zero=vec(0,0,0),one=vec(1,1,1)}
local Color3 = {fromRGB=function(r,g,b) return {r,g,b} end}
local Enum = {Material=setmetatable({}, {__index=function(_,k) return k end})}
local modules = {}
local function require(module) return modules[module] end
local script = {Parent=setmetatable({}, {__index=function(_,k) return k end})}
local game = {GetService=function() return {DustfallMoon=script.Parent} end}
'''
order = ["PlanetConfig", "PlanetSurfaceUtilities", "PlanetRegionGenerator", "CraterGenerator", "PlanetHeight"]
bundles = [prefix]
for name in order:
    source = (root / f"src/moon/shared/{name}.luau").read_text()
    bundles.append(f'modules["{name}"] = (function()\n{source}\nend)()\n')
source = (root / "src/moon/server/PlanetGravityController.luau").read_text()
bundles.append(f'modules.Gravity = (function()\n{source}\nend)()\n')
bundles.append(r'''
local Config = modules.PlanetConfig
local Surface = modules.PlanetSurfaceUtilities
local Regions = modules.PlanetRegionGenerator
local Craters = modules.CraterGenerator
local Height = modules.PlanetHeight
assert(Config.Radius==600 and #Craters.List==300)
local counts = {0,0,0,0,0}
local minHeight,maxHeight,maxSlope = math.huge,-math.huge,0
local directions,ids = {},{}
for i=1,12000 do
 local y=1-2*(i-.5)/12000
 local az=i*math.pi*(3-math.sqrt(5))
 local d=vec(math.sqrt(1-y*y)*math.cos(az),y,math.sqrt(1-y*y)*math.sin(az))
 local h=Height.sample(d)
 assert(h==h and math.abs(h-Config.Radius)<Config.Radius*Config.Terrain.HeightLimitFraction)
 minHeight,maxHeight=math.min(minHeight,h),math.max(maxHeight,h)
 local id=Regions.sample(d)
 counts[id]+=1
 directions[i],ids[i]=d,id
 local tangent=Surface.forward(vec(1,0,0),d)
 local other=d:Cross(tangent)
 local derivative={}
 for n,t in {tangent,other} do
  local h1=Height.sample((d+t*.002).Unit)
  local h0=Height.sample((d-t*.002).Unit)
  derivative[n]=(h1-h0)/(2*.002*Config.Radius)
 end
 local slope=math.deg(math.atan(math.sqrt(derivative[1]^2+derivative[2]^2)))
 maxSlope=math.max(maxSlope,slope)
end
assert(maxSlope<Config.Movement.MaxSlopeDegrees-5,"Terrain slopes exceed controller safety margin")
for index,count in counts do
 assert(count>700,"A region is too small")
 print(string.format("Region %d: %.1f%% of sampled surface",index,count/120))
end
assert(Regions.sample(-Config.SpawnDirection)==5)
-- All five patches should form connected geographies on a wrapped lat/lon grid.
local width,height = 128,64
local grid,totals = {},{0,0,0,0,0}
for y=0,height-1 do
 local theta=(y+.5)*math.pi/height
 for x=0,width-1 do
  local phi=x*2*math.pi/width
  local d=vec(math.sin(theta)*math.cos(phi),math.cos(theta),math.sin(theta)*math.sin(phi))
  local id=Regions.sample(d)
  grid[y*width+x+1]=id
  totals[id]+=1
 end
end
local visited,largest = {},{0,0,0,0,0}
for start,id in grid do
 if visited[start] then continue end
 local queue={start}; visited[start]=true; local head=1
 while head<=#queue do
  local n=queue[head]; head+=1
  local x=(n-1)%width; local y=math.floor((n-1)/width)
  local neighbors={y*width+(x+1)%width+1,y*width+(x+width-1)%width+1}
  if y>0 then table.insert(neighbors,n-width) end
  if y<height-1 then table.insert(neighbors,n+width) end
  for _,nextIndex in neighbors do
   if not visited[nextIndex] and grid[nextIndex]==id then visited[nextIndex]=true; table.insert(queue,nextIndex) end
  end
 end
 largest[id]=math.max(largest[id],#queue)
end
for id,total in totals do assert(largest[id]/total>.99,"Region fragmented into islands") end
assert(math.abs(Height.sample(Config.SpawnDirection)-600)<.001)
local recessed=0
for _,crater in Craters.List do
 assert(crater.Direction:Dot(Config.SpawnDirection)<math.cos(Config.SmoothCapAngle))
 if Craters.displacement(crater.Direction)<-crater.Depth*.8 then recessed+=1 end
end
assert(recessed>=290,"Crater centers are not recessed")
print(string.format("Terrain: 300 craters, %.2f–%.2f stud radii, maximum sampled slope %.2f°",minHeight,maxHeight,maxSlope))

-- Actual gravity module: direction/force and ballistic return at six locations.
local center=Config.Center
for _,axis in {Vector3.xAxis,-Vector3.xAxis,Vector3.yAxis,-Vector3.yAxis,Vector3.zAxis,-Vector3.zAxis} do
 local body={Position=center+axis*603,AssemblyLinearVelocity=axis*Config.Movement.JumpVelocity,AssemblyMass=17}
 local force={}
 local peak=0
 local landed=false
 for step=1,480 do
  local up=modules.Gravity.step(body,force)
  assert((force.Force+up*Config.Movement.Gravity*17).Magnitude<1e-6)
  body.AssemblyLinearVelocity+=force.Force/17/480
  body.Position+=body.AssemblyLinearVelocity/480
  local height=(body.Position-center).Magnitude-603
  peak=math.max(peak,height)
  if step>2 and height<=0 then landed=true; break end
 end
 assert(landed and peak>5 and peak<6,"Normal jump failed to return")
end
Config.Center=vec(140,-270,830)
assert((Surface.up(Config.Center+vec(0,-620,0))+Vector3.yAxis).Magnitude<1e-6)
Config.Center=center
assert(Surface.forward(Vector3.yAxis,Vector3.yAxis).Magnitude>.99)
print("PASS: finite geometry, five regions, recessed craters, spawn cap, slope margin, center offset, pole-safe frames, six-axis radial jump return")
''')
# Run the actual voxel writer at a reduced test radius with fake engine IO.
# This exercises array shape, grid alignment, bounded writes and cache behavior,
# without representing the fake IO as a Roblox terrain/collision test.
bundles.append('modules.PlanetConfig.Radius=120; modules.PlanetConfig.Center=vec(100,-80,300); modules.PlanetConfig.Terrain.Rocks=0\n')
for name in ("CraterGenerator", "PlanetHeight"):
    source = (root / f"src/moon/shared/{name}.luau").read_text()
    bundles.append(f'modules["{name}"]=(function()\n{source}\nend)()\n')
bundles.append(r'''
local writes,partials,clears=0,0,0
local function node()
 local attrs={}
 return {
  SetAttribute=function(_,k,v) attrs[k]=v end,
  GetAttribute=function(_,k) return attrs[k] end,
  Destroy=function() end,
 }
end
local terrain=node()
function terrain:SetMaterialColor() end
function terrain:FillBlock(_,size,material)
 assert(size.X>0 and size.Y>0 and size.Z>0 and material=="Air")
 clears+=1
end
function terrain:FillBall(_,radius,material) assert(radius>0 and material=="Rock") end
function terrain:WriteVoxels(region,resolution,materials,occupancy)
 assert(resolution==4)
 local n=modules.PlanetConfig.Terrain.ChunkVoxels
 assert(#materials==n and #occupancy==n)
 for _,axis in {"X","Y","Z"} do
  assert(region.min[axis]%4==0 and region.max[axis]-region.min[axis]==n*4)
 end
 for x=1,n do
  assert(#materials[x]==n and #occupancy[x]==n)
  for y=1,n do
   assert(#materials[x][y]==n and #occupancy[x][y]==n)
   for z=1,n do
    local value=occupancy[x][y][z]
    assert(value>=0 and value<=1)
    if value>0 and value<1 then partials+=1 end
    if value>0 then assert(materials[x][y][z]~="Air") end
   end
  end
 end
 writes+=1
end
local workspace={Terrain=terrain}
function workspace:FindFirstChild(name) return self.current end
local Instance={new=function() return node() end}
local Random={new=function() return {} end}
local CFrame={new=function(position) return position end}
local Region3={new=function(minimum,maximum) return {min=minimum,max=maximum} end}
local task={wait=function() end}
function script:FindFirstChild() return nil end
-- ConfigureMaterials closes over the real-style workspace supplied above.
modules.PlanetRegionGenerator.configureMaterials=function()
 for _,region in modules.PlanetRegionGenerator.Definitions do terrain:SetMaterialColor(region.Material,region.Color) end
end
''')
source = (root / "src/moon/server/PlanetGenerator.luau").read_text()
bundles.append(f'local Generator=(function()\n{source}\nend)()\n')
bundles.append(r'''
local world=Generator.build()
assert(world:GetAttribute("Ready") and world:GetAttribute("Progress")==100)
assert(writes>0 and partials>0 and clears==1)
workspace.current=world
local previous=writes
assert(Generator.build()==world and writes==previous)
print(string.format("PASS: actual voxel generator IO test, %d reduced-radius chunks, %d fractional cells, aligned arrays, cache reuse",writes,partials))
''')
with tempfile.TemporaryDirectory(prefix="dustfall-moon-check-") as directory:
    harness = Path(directory) / "check.luau"
    harness.write_text("\n".join(bundles))
    subprocess.run([str(args.luau_dir / "luau"), str(harness)], check=True)
print(f"PASS: {len(sources)} active files compiled; Rojo maps only the single-Moon implementation")
