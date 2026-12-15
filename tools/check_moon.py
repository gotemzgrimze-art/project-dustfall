"""Verify the active Luau source and actual terrain/gravity mathematics.

Requires official Luau CLI binaries. No Roblox engine is emulated: native terrain
rendering/collision, character controllers, input, and replication need Studio.
"""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", required=True, type=Path)
parser.add_argument("--place", type=Path, help="Optional Rojo-built rbxlx to audit for duplicate entry scripts")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
sources = sorted((root / "src/moon").rglob("*.luau"))
subprocess.run([str(args.luau_dir / "luau-compile"), "--null", *map(str, sources)], check=True)
project = json.loads((root / "default.project.json").read_text())
assert project["tree"]["ReplicatedStorage"]["DustfallMoon"]["$path"] == "src/moon/shared"
assert project["tree"]["ServerScriptService"]["MoonRuntime"]["$path"] == "src/moon/server"
assert project["tree"]["StarterPlayer"]["StarterPlayerScripts"]["MoonRuntime"]["$path"] == "src/moon/client"
if args.place:
    place = ET.parse(args.place).getroot()
    entries = sorted((node.attrib["class"], node.findtext('./Properties/string[@name="Name"]'))
                     for node in place.iter("Item") if node.attrib.get("class") in ("Script", "LocalScript"))
    expected = [("LocalScript", "Base"), ("LocalScript", "DustLayer"), ("LocalScript", "Moon"), ("LocalScript", "Vacuum"), ("Script", "Base"), ("Script", "DustLayer"), ("Script", "Moon"), ("Script", "Vacuum")]
    expected.extend([("Script", "Monetization"),("Script","Exploration"),("LocalScript","RobotEffects"),("Script","Events"),("LocalScript","Events")])
    expected.extend([("Script","Admin"),("LocalScript","Admin"),("LocalScript","BaseCosmetics"),
                     ("LocalScript","Expansion"),("LocalScript","AstronautCosmetics"),
                     ("LocalScript","MoonAtmosphere"),("LocalScript","PlanetAvatarAnimation"),("LocalScript","PlanetDiagnostics")])
    expected.extend([("Script","StudioWalk"),("LocalScript","StudioWalk")])
    assert entries == sorted(expected), entries
    kill_plane = place.findtext("./Item[@class='Workspace']/Properties/float[@name='FallenPartsDestroyHeight']")
    assert kill_plane is not None and float(kill_plane) == -10000, "Authored kill plane missing"
    assert "workspace.FallenPartsDestroyHeight =" not in (root/"src/moon/server/Moon.server.luau").read_text()

    print("PASS: built place has one Moon, DustLayer, Vacuum, Base and Events entry per context, plus Monetization and Exploration server entries")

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
local function color(r,g,b)
 return {r,g,b,Lerp=function(self,target,t) return color(self[1]+(target[1]-self[1])*t,self[2]+(target[2]-self[2])*t,self[3]+(target[3]-self[3])*t) end}
end
local Color3 = {fromRGB=color}
local Enum = {Material=setmetatable({}, {__index=function(_,k) return k end})}
Enum.RaycastFilterType={Include="Include",Exclude="Exclude"}
Enum.CameraType={Scriptable="Scriptable"}
Enum.PartType={Ball="Ball"}
local RaycastParams={new=function() return {} end}
local workspace={Terrain={}}
local input={GamepadEnabled=false}
local cf={}
cf.__index=function(self,k)
 if k=="Position" then return self.p end
 if k=="LookVector" then return -self.b end
 if k=="UpVector" then return self.u end
 return cf[k]
end
local function frame(p,r,u,b) return setmetatable({p=p,r=r,u=u,b=b},cf) end
function cf:VectorToWorldSpace(v) return self.r*v.X+self.u*v.Y+self.b*v.Z end
function cf:Inverse()
 local inverse=frame(Vector3.zero,vec(self.r.X,self.u.X,self.b.X),vec(self.r.Y,self.u.Y,self.b.Y),vec(self.r.Z,self.u.Z,self.b.Z))
 inverse.p=-inverse:VectorToWorldSpace(self.p)
 return inverse
end
cf.__mul=function(a,b)
 return frame(a.p+a:VectorToWorldSpace(b.p),a:VectorToWorldSpace(b.r),a:VectorToWorldSpace(b.u),a:VectorToWorldSpace(b.b))
end
local CFrame={}
function CFrame.new(p) return frame(p or Vector3.zero,Vector3.xAxis,Vector3.yAxis,Vector3.zAxis) end
function CFrame.lookAt(p,target,up)
 local b=-(target-p).Unit
 local r=up:Cross(b).Unit
 return frame(p,r,b:Cross(r),b)
end
function CFrame.fromAxisAngle(axis,angle)
 local function rotate(v) return v*math.cos(angle)+axis:Cross(v)*math.sin(angle)+axis*axis:Dot(v)*(1-math.cos(angle)) end
 return frame(Vector3.zero,rotate(Vector3.xAxis),rotate(Vector3.yAxis),rotate(Vector3.zAxis))
end
CFrame.identity=CFrame.new()
function CFrame.Angles(x,y,z) return CFrame.fromAxisAngle(Vector3.xAxis,x)*CFrame.fromAxisAngle(Vector3.yAxis,y)*CFrame.fromAxisAngle(Vector3.zAxis,z) end
local modules = {}
local function require(module) return modules[module] end
local script = {Parent=setmetatable({}, {__index=function(_,k) return k end})}
local game = {GetService=function(_,name) return if name=="UserInputService" then input else {DustfallMoon=script.Parent} end}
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

-- Arbitrary directions and translated planet center, using the actual force code.
Config.Center=vec(140,-270,830)
for i=1,500 do
 local axis=vec(math.sin(i*.79),math.cos(i*.37),math.sin(i*1.17)).Unit
 local body={Position=Config.Center+axis*(Config.Radius+3+i%100),AssemblyMass=10+i%35,AssemblyLinearVelocity=Vector3.zero}
 local force={}
 modules.Gravity.step(body,force)
 assert(force.Force:Dot(axis)<0)
 assert((force.Force.Unit+axis).Magnitude<1e-6)
 assert(math.abs(force.Force.Magnitude/body.AssemblyMass-Config.Movement.Gravity)<1e-6)
 assert(math.abs(Surface.tangent(vec(1,2,3),axis):Dot(axis))<1e-6)
end
Config.Center=center
print("PASS: 500 arbitrary gravity vectors, translated center, tangent orthogonality")
''')
bundles.append((root / 'tests/ground_support.spec.luau').read_text())
# Reload the real generator modules to check deterministic reconstruction.
bundles.append('local savedCraters=modules.CraterGenerator.List; local savedHeights={}\nfor i=1,100 do savedHeights[i]=modules.PlanetHeight.sample(directions[i]) end\n')
for name in ("CraterGenerator", "PlanetHeight"):
    source = (root / f"src/moon/shared/{name}.luau").read_text()
    bundles.append(f'modules["{name}"]=(function()\n{source}\nend)()\n')
bundles.append(r'''
for i,c in modules.CraterGenerator.List do
 assert((c.Direction-savedCraters[i].Direction).Magnitude==0 and c.Depth==savedCraters[i].Depth)
end
for i=1,100 do assert(modules.PlanetHeight.sample(directions[i])==savedHeights[i]) end
print("PASS: deterministic crater reconstruction and repeated height samples")

function workspace:Raycast(origin,delta)
 local direction=-delta.Unit
 local position=modules.PlanetConfig.Center+direction*modules.PlanetHeight.sample(direction)
 return {Position=position,Normal=direction,Instance=self.Terrain}
end
''')
source = (root / "src/moon/server/PlanetSpawnService.luau").read_text()
bundles.append(f'local Spawn=(function()\n{source}\nend)()\n')
bundles.append(r'''
local Config=modules.PlanetConfig
Config.Center=vec(140,-270,830)
for _,direction in {Vector3.yAxis,-Vector3.yAxis,Vector3.xAxis,-Vector3.xAxis,Vector3.zAxis,-Vector3.zAxis,vec(1,2,3).Unit,vec(-3,-2,1).Unit} do
 local root={CFrame=CFrame.new(vec(5,6,7)),AssemblyLinearVelocity=vec(3,4,5),AssemblyAngularVelocity=vec(1,2,3)}
 local pivotOffset=CFrame.new(vec(1,2,3))
 local character={FindFirstChild=function() return root end,GetPivot=function() return root.CFrame*pivotOffset end}
 function character:PivotTo(target) root.CFrame=target*pivotOffset:Inverse() end
 local up,contact=Spawn.place(character,3,direction)
 assert(contact==nil,"Explicit checkpoints must reacquire terrain after placement")
 local expected=Config.Center+direction*(modules.PlanetHeight.sample(direction)+5)
 assert((root.CFrame.Position-expected).Magnitude<1e-6)
 assert(root.CFrame.UpVector:Dot(direction)>.99999 and up:Dot(direction)>.99999)
 assert(root.AssemblyLinearVelocity.Magnitude==0 and root.AssemblyAngularVelocity.Magnitude==0)
end
do
 local originalDirection,originalRay=Config.SpawnDirection,workspace.Raycast
 local root={CFrame=CFrame.identity}
 local character={FindFirstChild=function() return root end,GetPivot=function() return root.CFrame end}
 function character:PivotTo(target) root.CFrame=target end
 Config.SpawnDirection=vec(-1,-2,3).Unit
 local up,hit=Spawn.place(character,3)
 assert(hit and up:Dot(Config.SpawnDirection)>.99999)
 local gap=(root.CFrame.Position-hit.Position):Dot(up)-3
 assert(gap>0 and gap<Config.Movement.GroundMargin)
 function workspace:Raycast(origin,delta)
  local tilted=originalRay(self,origin,delta)
  tilted.Normal=Vector3.xAxis
  return tilted
 end
 local _,contact=Spawn.place(character,3)
 assert(contact==nil and math.abs((root.CFrame.Position-hit.Position).Magnitude-5)<1e-6)
 Config.SpawnDirection,workspace.Raycast=originalDirection,originalRay
end
Config.Center=center
print("PASS: level starter uses sensed contact on a rotated Moon, uneven hits keep the original air clearance")
print("PASS: actual spawn placement at eight directions with analytic surface hits and nonzero model pivot offset")
function workspace:Raycast() return nil end
workspace.CurrentCamera={}
''')
source = (root / "src/moon/client/PlanetCameraController.luau").read_text()
bundles.append(f'local Camera=(function()\n{source}\nend)()\n')
bundles.append(r'''
local root={Parent={}}
for i=0,1200 do
 local angle=i*2*math.pi/1200
 local up=vec(math.sin(angle),math.cos(angle),0)
 root.Position=center+up*603
 root.CFrame=Surface.frame(root.Position,up)
 Camera.step(root,1/60)
 local camera=workspace.CurrentCamera.CFrame
 assert(camera.Position.Magnitude==camera.Position.Magnitude)
 assert(camera.UpVector:Dot(up)>.85,"Camera flipped during polar traverse")
 assert(math.abs(camera.UpVector:Dot(camera.LookVector))<1e-6)
end
print("PASS: actual camera transform code over a complete polar loop; no obstruction/native rendering simulated")
Config.SpawnDirection=vec(1,2,3).Unit
''')
source = (root / "src/moon/shared/PlanetRegionGenerator.luau").read_text()
bundles.append(f'local rotatedRegions=(function()\n{source}\nend)()\n')
bundles.append('assert(rotatedRegions.sample(Config.SpawnDirection)==1 and rotatedRegions.sample(-Config.SpawnDirection)==5)\nConfig.SpawnDirection=Vector3.yAxis\nprint("PASS: rotated starter and opposite Dark Side anchors")\n')
# Run the actual voxel writer at a reduced test radius with fake engine IO.
# This exercises array shape, grid alignment, bounded writes and cache behavior,
# without representing the fake IO as a Roblox terrain/collision test.
bundles.append('modules.PlanetConfig.Radius=120; modules.PlanetConfig.Center=vec(100,-80,300); modules.PlanetConfig.Terrain.Rocks=320\n')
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
local imported
local originalService=game.GetService
function game:GetService(name)
 if name=="ServerStorage" then return {FindFirstChild=function(_,key) return key=="LunarFormation" and imported end} end
 return originalService(self,name)
end
local created={}
local Instance={new=function(class) local n=node(); n.class=class; table.insert(created,n); return n end}
local Random={new=function(seed)
 return {NextNumber=function(_,a,b)
  seed=seed*16807%2147483647
  return (a or 0)+((b or 1)-(a or 0))*seed/2147483647
 end}
end}
local Region3={new=function(minimum,maximum) return {min=minimum,max=maximum} end}
local task={wait=function() end}
function script:FindFirstChild() return nil end
modules.PlanetSurfaceUtilities.raycast=function(direction)
 return {Position=modules.PlanetConfig.Center+direction*modules.PlanetHeight.sample(direction),Normal=direction}
end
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
local rockCount=0
local formations={}
for _,object in created do
 if object.class=="WedgePart" then
  rockCount+=1
  local region=object:GetAttribute("GeologyRegion")
  formations[region]=(formations[region] or 0)+1
  if formations[region]<=2 then
   local f=object.CFrame
   local sz=object.Size
   print("WEDGE",region,sz.X,sz.Y,sz.Z,f.p.X,f.p.Y,f.p.Z,f.r.X,f.r.Y,f.r.Z,f.u.X,f.u.Y,f.u.Z,f.b.X,f.b.Y,f.b.Z,unpack(object.Color,1,3))
  end
  assert(object.Anchored and not object.CanCollide and not object.CanTouch and not object.CanQuery)
 end
end
for i=1,5 do assert(formations[i] and formations[i]%2==0) end
assert(rockCount>0)
function world:FindFirstChild(name)
 for _,item in created do if item.Parent==self and item.Name==name then return item end end
end
imported={Archivable=true,MeshId="fixture",IsA=function(_,c) return c=="MeshPart" end,GetChildren=function() return {} end}
local clones={}
function imported:Clone()
 local part=node()
 function part:PivotTo(target) self.target=target end
 table.insert(clones,part)
 return part
end
assert(Generator.build()==world and writes==previous)
assert(#clones==rockCount/2 and world:GetAttribute("FormationMesh")=="fixture")
for _,part in clones do assert(part.target and part.Anchored and not part.CanCollide and not part.CanQuery) end
print(string.format("PASS: actual decoration construction with test-double properties, %d anchored noncolliding rocks",rockCount))
print(string.format("PASS: actual voxel generator IO test, %d reduced-radius chunks, %d fractional cells, aligned arrays, cache reuse",writes,partials))
''')
with tempfile.TemporaryDirectory(prefix="dustfall-moon-check-") as directory:
    harness = Path(directory) / "check.luau"
    harness.write_text("\n".join(bundles))
    subprocess.run([str(args.luau_dir / "luau"), str(harness)], check=True)
print(f"PASS: {len(sources)} active files compiled; Rojo maps only the single-Moon implementation")
