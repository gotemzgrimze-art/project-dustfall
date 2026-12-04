"""Exercise full-sphere dust grid/state/planner against actual Luau modules.

Uses the existing verification vector doubles, not the Roblox renderer/physics.
"""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--luau-dir",type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
sources=sorted((root/"src/dust").rglob("*.luau"))
subprocess.run([str(args.luau_dir/"luau-compile"),"--null",*map(str,sources)],check=True)
syntax=ast.parse((root/"tools/check_moon.py").read_text())
prefix=next(ast.literal_eval(n.value) for n in syntax.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=="prefix" for t in n.targets))
parts=[prefix]
for directory,name in [("moon/shared","PlanetConfig"),("moon/shared","PlanetSurfaceUtilities"),("moon/shared","PlanetRegionGenerator"),("moon/shared","CraterGenerator"),("moon/shared","PlanetHeight"),("dust/shared","DustConfig"),("dust/shared","DustGrid"),("dust/shared","DustState"),("dust/shared","DustPlanner")]:
    source=(root/f"src/{directory}/{name}.luau").read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
local Config=modules.DustConfig
local Grid=modules.DustGrid
local State=modules.DustState
local Planner=modules.DustPlanner
local planet=modules.PlanetConfig
local Height=modules.PlanetHeight
local originalService=game.GetService
game.GetService=function(self,name)
 if name=="ReplicatedStorage" then return {DustfallMoon=script.Parent,DustfallDust=script.Parent} end
 return originalService(self,name)
end
function workspace:Raycast(origin,delta)
 local direction=-delta.Unit
 return {Position=planet.Center+direction*Height.sample(direction),Normal=direction}
end
''')
for directory,name in [("dust/shared","DustSurface"),("dust/server","DustService")]:
    source=(root/f"src/{directory}/{name}.luau").read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
local Surface=modules.DustSurface
local state=State.new()
assert(next(state.chunks)==nil)
local depthSum=0
for face=1,6 do
 for y=0,511,7 do for x=0,511,7 do
  local direction=Grid.direction(face,x+.5,y+.5)
  local f,xx,yy=Grid.cell(direction)
  assert(f==face and xx==x and yy==y)
  local depth=Surface.depth(direction)
  assert(depth>=Config.MinDepth and depth<=Config.MaxDepth)
  depthSum+=depth
 end end
 local a=Grid.direction(face,250,250)
 local b=Grid.direction(face,251,250)
 local c=Grid.direction(face,250,251)
 assert((b-a):Cross(c-a):Dot(a)>0,"inward mesh winding")
 assert(state:remove(face,0,0))
 assert(not state:remove(face,0,0))
 assert(state:count(face,0,0,512)==1)
 assert(state:count(face,0,0,16)==1)
end
assert(state.version==6)
assert(math.abs(depthSum/32856-.90)<.01,"average depth drifted")
for face=1,6 do
 for y=0,511 do for x=0,511 do
  local id,bit=Grid.address(face,x,y)
  local chunk=id-1
  local restoredFace=math.floor(chunk/1024)+1
  local restoredX=(chunk%32)*16+bit%16
  local restoredY=math.floor(chunk%1024/32)*16+math.floor(bit/16)
  assert(restoredFace==face and restoredX==x and restoredY==y)
 end end
end
local copy=State.fromSnapshot(state:snapshot())
assert(copy.version==6)
for face=1,6 do assert(copy:removed(face,0,0)) end
local bytes=0
for _,data in copy.chunks do bytes+=buffer.len(data) end
assert(bytes==6*32)
-- All cube edges have canonical matching directions on an adjacent face.
for face=1,6 do
 for i=0,512,16 do
  for _,xy in {{0,i},{512,i},{i,0},{i,512}} do
   local d=Grid.direction(face,xy[1],xy[2])
   local matches=0
   for other=1,6 do
    if other==face then continue end
    for j=0,512,16 do
     for _,edge in {{0,j},{512,j},{j,0},{j,512}} do
      if (Grid.direction(other,edge[1],edge[2])-d).Magnitude<1e-7 then matches+=1 end
     end
    end
   end
   assert(matches>=1,"cube seam direction mismatch")
  end
 end
end
for face=1,6 do
 for _,x in {-0.125,0,511.875,512,512.125} do
  for _,y in {-0.125,0,511.875,512,512.125} do
   local f,cx,cy,bit=Grid.microAddress(face,x,y)
   assert(f>=1 and f<=6 and cx>=0 and cx<512 and cy>=0 and cy<512 and bit>=0 and bit<16,
    string.format("Contour neighbor aliases a different chunk: face %d (%g,%g) -> %d (%d,%d)",face,x,y,f,cx,cy))
  end
 end
end
print("PASS: 32,856 cell roundtrips, six-face winding/seams, depth range, sparse bitmaps, snapshots, duplicate removal")
print("PASS: cross-face microcell addresses stay in bounds at cube corners")
print("PASS: exhaustive chunk-address inverse for all 1,572,864 cells; mean depth within 0.01 of 0.90")

local function sample(face,x,y)
 local direction=Grid.direction(face,x,y)
 local ground=planet.Center+direction*planet.Radius
 return {position=ground+direction*.65,ground=ground,normal=direction}
end
for face=1,6 do
 local quads=Planner.face(face,state,nil,sample,{near=28,farLevel=5,budget=4500})
 assert(quads)
 local area=0
 for _,q in quads do
  assert(state:count(face,q.x,q.y,q.size)==0)
  area+=q.size*q.size
 end
 assert(area==512*512-1,"planner failed full-face partition")
end
local focus=sample(3,256,256).position
local near=Planner.face(3,state,focus,function(face,x,y)
 assert(x%1==0 and y%1==0,"Planner sampled a midpoint for a one-cell leaf that cannot subdivide")
 return sample(face,x,y)
end,{near=28,farLevel=5,budget=4500})
assert(near,"mesh planning budget exceeded at starter pole")
local hasFineLeaf=false
for _,quad in near do if quad.size==1 then hasFineLeaf=true; break end end
assert(hasFineLeaf,"Near planner must still produce one-cell leaves")
local fallback=Planner.face(3,state,focus,sample,{near=10,farLevel=4,budget=850})
assert(fallback,"fallback planning budget exceeded at starter pole")
print(string.format("PASS: complete face partitions with independent clean holes; near %d quads, fallback %d",#near,#fallback))

local function terrainSample(face,x,y)
 local direction=Grid.direction(face,x,y)
 local position,ground,normal=Surface.sample(direction)
 assert(math.abs((position-ground).Magnitude-Surface.depth(direction))<1e-6)
 return {position=position,ground=ground,normal=normal}
end
for face=1,6 do
 local terrainFocus=terrainSample(face,256,256).position
 local plan=Planner.face(face,state,terrainFocus,terrainSample,{near=28,farLevel=5,budget=4500})
 assert(plan,"actual cratered terrain face exceeded mesh budget")
 local area=0
 for _,q in plan do area+=q.size^2 end
 assert(area==512^2-1)
end
print("PASS: all six actual cratered height-field faces retain complete logical coverage within mesh budgets")
local fragmented=State.new()
for i=1,500 do fragmented:remove(3,(i*71)%512,math.floor(i*199/512)%512) end
local exact=Planner.face(3,fragmented,nil,sample,{near=0,farLevel=4,budget=64})
local area=0
for _,q in exact do assert(fragmented:count(3,q.x,q.y,q.size)==0); area+=q.size*q.size end
assert(#exact>64 and area==512^2-fragmented.version)
print("PASS: heavily fragmented state exceeding a detail target still produces complete exact holes instead of retaining stale dust")

local service=modules.DustService
local target=Surface.analytic(Grid.direction(3,256.5,256.5))
local notifications=0
local disconnect=service.subscribe(function() notifications+=1 end)
assert(#service.cleanAt(target,2.5,1,function() return false end)==0)
assert(notifications==0)
local removed=service.cleanAt(target,2.5,1)
assert(#removed==1)
local cell=removed[1]
assert(service.state:removed(cell[1],cell[2],cell[3]))
assert(not service.state:remove(cell[1],cell[2],cell[3]))
assert(service.state.version==1)
assert(notifications==1)
disconnect()
print("PASS: actual server collection API radius/limit and single-authoritative removal")
local partialPoint=Surface.analytic(Grid.direction(3,260.5,260.5))
assert(service.state:cover(3,260,260,15)==4)
local emittedFraction=0
local unsub=service.subscribe(function(_,records)
 Grid.eachChange(records,function(_,_,_,mask) emittedFraction+=Grid.pop(mask)/16 end)
end)
local prior=service.state.coverage
assert(#service.cleanAt(partialPoint,.1,1)==1)
assert(service.state.coverage-prior==.75 and emittedFraction==.75,"Legacy/debug cleaning double-counted an existing partial mask")
unsub()
print("PASS: legacy cleaning broadcasts exactly the previously uncleared microcells")
local footprint={
 PointToWorldSpace=function(_,v) return planet.Center+vec(v.X,600,v.Z) end,
 PointToObjectSpace=function(_,v) return v-planet.Center-vec(0,600,0) end,
}
local silentCount=0
local silence=service.subscribe(function(_,cells,silent) assert(silent==true); silentCount+=#cells end)
local previous=service.state.version
local cleared=service.clearFootprint(footprint,34,42)
assert(cleared>100 and service.state.version==previous+cleared and silentCount==cleared)
assert(service.clearFootprint(footprint,34,42)==0)
assert(not pcall(service.clearFootprint,footprint,500,500))
silence()
print("PASS: bounded construction footprint clears actual dust cells once, broadcasts silently and never calls inventory/economy")
''')
with tempfile.TemporaryDirectory(prefix="dustfall-dust-check-") as directory:
    harness=Path(directory)/"check.luau"
    harness.write_text("\n".join(parts))
    subprocess.run([str(args.luau_dir/"luau"),str(harness)],check=True)
print(f"PASS: {len(sources)} dust files compile; native mesh display and performance NOT TESTED")
