"""Exercise actual dust topology/removal code with bounded EditableMesh doubles."""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text()]
for directory,names in [('moon/shared',['PlanetConfig','PlanetSurfaceUtilities','PlanetRegionGenerator','CraterGenerator','PlanetHeight']),
                        ('dust/shared',['DustConfig','DustGrid','DustState','DustPlanner','DustSurface']),
                        ('dust/client',['DustVisualIndex','DustContour','DustBackend','DustRenderer'])]:
    for name in names:
        source=(root/f'src/{directory}/{name}.luau').read_text()
        parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
local Backend=modules.DustBackend
local Index=modules.DustVisualIndex
local Renderer=modules.DustRenderer
local State=modules.DustState
local function quad(x,y,size)
 local function point(a,b) return {position=vec(a,600.65,b),ground=vec(a,600,b)} end
 return {point(x,y),point(x+size,y),point(x+size,y+size),point(x,y+size),x=x,y=y,size=size,face=3}
end
local index=Index.new(function(q) return q end,function() end)
index:insert(quad(0,0,16))
assert(index:remove(8,7))
local area=0
for _,record in index.leaves do
 local q=record.q; area+=q.size^2
 assert(not (8>=q.x and 8<q.x+q.size and 7>=q.y and 7<q.y+q.size))
end
assert(area==255)
assert(index:remove(8,7))
for x=0,15 do for y=0,15 do assert(index:remove(x,y)) end end
assert(next(index.leaves)==nil)

local large={}
for y=0,29 do for x=0,69 do table.insert(large,quad(x,y,1)) end end
local folder=Instance.new("Folder"); folder.Parent=workspace
local handle
task.spawn(function() handle=assert(Backend.mesh(large,folder)) end)
advance(1)
assert(handle and #folder:GetChildren()==3,"Meshes must split before 20k triangles")
local function faces()
 local count=0
 for _,part in folder:GetChildren() do assert(part.Mesh.liveFaces<=20000); count+=part.Mesh.liveFaces end
 return count
end
assert(faces()==21000)
assert(handle:RemoveCell(15,14) and faces()==20990)
assert(handle:RemoveCell(15,14) and faces()==20990)
handle:Destroy()
local coarse
task.spawn(function() coarse=assert(Backend.mesh({quad(0,0,16)},folder)) end)
advance(.01)
assert(coarse:RemoveCell(8,7))
local topArea=0
for _,part in folder:GetChildren() do
 for _,face in part.Mesh.faces do
  local a,b,c=part.Mesh.vertices[face[1]],part.Mesh.vertices[face[2]],part.Mesh.vertices[face[3]]
  if math.abs(a.Y)+math.abs(b.Y)+math.abs(c.Y)<1e-8 then topArea+=(b-a):Cross(c-a).Magnitude/2 end
 end
end
assert(math.abs(topArea-255)<1e-6,"Coarse dust removal must leave a one-cell hole")
coarse:Destroy()
local fallback=Backend.wedges({quad(0,0,16)},folder)
assert(fallback:RemoveCell(8,7))
assert(#folder:GetDescendants()>4)
fallback:Destroy()
print("PASS: actual mesh/fallback topology removes coarse and fine cells independently; duplicate removal is safe; 21k triangles split into bounded meshes")

-- Exhaust the actual incremental topology guard. The edit that cannot fit
-- must still reach logical state and request a replacement face.
do
 local crowded=Renderer.new(State.new())
 task.spawn(function() crowded.faces[3]=assert(Backend.mesh({quad(0,0,512)},crowded.folder)) end)
 advance(.01)
 local mesh=crowded.folder:GetChildren()[1].Mesh
 for n=0,4095 do
  local x,y=(n%64)*8,math.floor(n/64)*8
  assert(Renderer.changes(crowded,n+1,{{3,x,y}}))
  assert(crowded.state:removed(3,x,y))
  if crowded.dirty[3] then break end
 end
 assert(crowded.dirty[3] and mesh.liveFaces<20000 and mesh.nextVertex<60000)
 local built=false
 task.spawn(function() built=Renderer.face(crowded,3,nil) end)
 advance(3)
 assert(built and mesh.destroyed and crowded.mesh)
 print("PASS: incremental mesh requested rebuild after",crowded.state.version,"updates at",mesh.liveFaces,"faces and",mesh.nextVertex,"vertices")
 crowded.faces[3]:Destroy()
 crowded.folder:Destroy()
end

-- Lose the native allocation budget on the second batch. The first staged
-- part and mesh must be released before the fallback takes over.
do
 local limited=Renderer.new(State.new())
 local start=#meshObjects
 local allocate=AssetService.CreateEditableMesh
 local attempts=0
 function AssetService:CreateEditableMesh()
  attempts+=1
  if attempts==2 then return nil end
  return allocate(self)
 end
 local built=false
 task.spawn(function() built=Renderer.face(limited,3,nil) end)
 advance(3)
 AssetService.CreateEditableMesh=allocate
 assert(built and attempts==2 and not limited.mesh)
 assert(#meshObjects==start+1 and meshObjects[start+1].destroyed)
 assert(not limited.folder:FindFirstChildWhichIsA("MeshPart",true))
 assert(limited.folder:FindFirstChildWhichIsA("WedgePart",true))
 assert(Renderer.changes(limited,1,{{3,8,7}}) and limited.state:removed(3,8,7))
 limited.faces[3]:Destroy()
 assert(#limited.folder:GetDescendants()==0)
 limited.folder:Destroy()
 print("PASS: second mesh allocation failed, staged mesh released, wedge fallback accepted edits and tore down")
end

-- Force a highly fragmented face, far beyond the ordinary wedge budget.
-- Verify retained near cells against actual masks, then move the view.
do
 local dense=Renderer.new(State.new())
 dense.mesh=false
 for y=0,511,2 do for x=0,511,2 do dense.state:remove(3,x,y) end end
 local before=dense.state.coverage
 local planner=modules.DustPlanner
 local real=planner.face
 local leaves
 planner.face=function(...)
  leaves=real(...)
  return leaves
 end
 for _,cx in {256,360} do
  local focus=modules.DustGrid.direction(3,cx,256)*600
  local built
  task.spawn(function() built=Renderer.face(dense,3,focus) end)
  advance(3)
  assert(built and dense.streamed[3] and #leaves<=4096 and dense.state.coverage==before)
  local visible={}
  for _,q in leaves do
   assert(q.size==1 and not dense.state:removed(3,q.x,q.y))
   visible[q.x*512+q.y]=true
  end
  for x=cx-4,cx+4 do for y=252,260 do
   assert((visible[x*512+y]==true)~=dense.state:removed(3,x,y))
  end end
  assert(#dense.folder:GetChildren()==1)
  print("PASS: streamed 65536-hole face, retained leaves",#leaves,"descendants",#dense.folder:GetDescendants())
 end
 planner.face=real
 dense.faces[3]:Destroy()
 assert(#dense.folder:GetDescendants()==0)
 dense.folder:Destroy()
end
do
 local start=#meshObjects
 local stage=Instance.new("Folder")
 local stopped=0
 task.spawn(function() assert(not Backend.mesh(large,stage,function() return true end));stopped+=1 end)
 task.spawn(function() assert(not Backend.wedges(large,stage,function() return true end));stopped+=1 end)
 advance(.1)
 assert(stopped==2 and #meshObjects==start+1 and meshObjects[start+1].destroyed)
 assert(#stage:GetDescendants()==0)
 print("PASS: superseded mesh and wedge builds cancel during staging and release allocated resources")
end

local renderer={state=State.new(),faces={},dirty={}}
local visual=Index.new(function(q) return q end,function() end)
visual:insert(quad(0,0,16))
renderer.faces[3]={RemoveCell=function(_,x,y) return visual:remove(x,y) end}
assert(Renderer.changes(renderer,1,{{3,8,7}}))
assert(renderer.state:removed(3,8,7) and next(renderer.dirty)==nil)
assert(Renderer.changes(renderer,1,{{3,8,7}}) and renderer.state.version==1)
assert(not Renderer.changes(renderer,3,{{3,9,7}}))
assert(not renderer.state:removed(3,9,7) and renderer.state.version==1)
local snapshot=State.new(); snapshot:remove(3,8,7); snapshot:remove(3,8,8)
renderer.state=State.fromSnapshot(snapshot:snapshot())
assert(Renderer.changes(renderer,3,{{3,9,7}}) and renderer.state.version==3)
assert(renderer.state:removed(3,8,8) and renderer.state:removed(3,9,7))
renderer.faces[3]={RemoveCell=function() error("Injected graphics allocation failure") end}
assert(Renderer.changes(renderer,4,{{3,10,7}}))
assert(renderer.state:removed(3,10,7) and renderer.dirty[3] and renderer.state.version==4)
print("PASS: production renderer handles duplicate deltas, detects missing batches, accepts snapshot replay, and avoids whole-face rebuilds for successful leaf removal")

local raced=Renderer.new(State.new())
local done=false
task.spawn(function() done=Renderer.face(raced,3,nil) end)
task.delay(.0005,function() assert(Renderer.changes(raced,1,{{3,256,256}})) end)
advance(2)
assert(done and raced.state:removed(3,256,256))
assert(raced.faces[3]:RemoveCell(256,256))
raced.faces[3]:Destroy(); raced.folder:Destroy()
print("PASS: cleaning during an async coarse-face build survives replacement without repainting the cleaned cell")
local footprint=quad(256,256,1)
local smooth
task.spawn(function() smooth=assert(Backend.mesh({footprint},folder)) end)
advance(.01)
assert(smooth:RemoveCell(256,256,function(q)
 q.mask=0x0660
 return q
end))
local live=folder:GetChildren()[1].Mesh
local roof,slope=0,0
for _,face in live.faces do
 local a,b,c=live.vertices[face[1]],live.vertices[face[2]],live.vertices[face[3]]
 local n=(b-a):Cross(c-a)
 roof+=math.abs(n.Y)/2
 if math.abs(n.Y)>1e-8 and math.max(a.Y,b.Y,c.Y)-math.min(a.Y,b.Y,c.Y)>1e-4 then slope+=1 end
end
assert(roof>=.75 and roof<.98 and slope>0,"Shoulder must preserve unapproved dust and leave a sloped opening")
smooth:Destroy()
local survivors=#folder:GetDescendants()
local perCycle
for cycle=1,50 do
 local smoothFallback=Backend.wedges({footprint},folder)
 assert(smoothFallback:RemoveCell(256,256,function(q) q.mask=0x0660;return q end))
 local wedges=0
 for _,part in folder:GetDescendants() do if part:IsA("WedgePart") then wedges+=1 end end
 assert(wedges>4 and (not perCycle or wedges==perCycle))
 perCycle=wedges
 smoothFallback:Destroy()
 assert(#folder:GetDescendants()==survivors,"Fallback rebuild left descendants behind")
end
print("fallback redraws",50,"wedges in fixture",perCycle,"retained descendants",#folder:GetDescendants()-survivors)
print("PASS: mesh and wedge backends redraw a fractional hole locally with no excess area removed")
local Contour=modules.DustContour
local masks=State.new()
masks:cover(3,255,256,0x00f0)
masks:cover(3,256,256,0x00f0)
assert(modules.DustGrid.address(3,255,256)~=modules.DustGrid.address(3,256,256))
local function edgeAndCoverage(x)
 local points={}
 local area,count=0,0
 local q=Contour.prepare(masks,quad(x,256,1))
 Contour.draw(q,function(a,b,c)
  local cross=(b-a):Cross(c-a)
  assert(cross.Magnitude>1e-8)
  if math.abs(cross.Y)>1e-8 then
   area+=math.abs(cross.Y)/2
   -- Project onto the floor and test that the one-sample throat actually
   -- leaves rock visible, rather than only storing a connected mask.
   local point=vec(x+.41,0,256+.375)
   local function sign(p,r)
    return (r.X-p.X)*(point.Z-p.Z)-(r.Z-p.Z)*(point.X-p.X)
   end
   local u,v,w=sign(a,b),sign(b,c),sign(c,a)
   assert(not ((u>=0 and v>=0 and w>=0) or (u<=0 and v<=0 and w<=0)),"The bevel paved over a narrow clear lane")
  end
  count+=1
  for _,p in {a,b,c} do
   assert(p.Y>=600-1e-7 and p.Y<=600.65+1e-7)
   if math.abs(p.X-256)<1e-8 then points[string.format("%.7f %.7f",p.Y,p.Z)]=true end
  end
 end)
 assert(area>=.75 and area<.99 and count<=256)
 return points
end
local left,right=edgeAndCoverage(255),edgeAndCoverage(256)
assert(next(left))
for p in left do assert(right[p],"Right chunk is missing a shoulder vertex at the seam") end
for p in right do assert(left[p],"Left chunk is missing a shoulder vertex at the seam") end
print("PASS: contour shoulder leaves a one-sample rock opening and agrees on both sides of a chunk seam")
print("NOT TESTED: native rendered appearance, GPU updates, memory allocation limits, terrain seams or device frame rate")
''')
client=(root/"src/dust/client/DustLayer.client.luau").read_text()
parts.append(f"local function runDustClient()\n{client}\nend")
parts.append((root/"tests/dust_resync.spec.luau").read_text())
with tempfile.TemporaryDirectory(prefix='dustfall-visual-check-') as directory:
    harness=Path(directory)/'check.luau'; harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
