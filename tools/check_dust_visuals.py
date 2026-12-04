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
local roof,wall=0,0
for _,face in live.faces do
 local a,b,c=live.vertices[face[1]],live.vertices[face[2]],live.vertices[face[3]]
 local n=(b-a):Cross(c-a)
 if math.abs(n.Y)>1e-8 then roof+=math.abs(n.Y)/2 else wall+=n.Magnitude/2 end
end
assert(roof>=.75 and roof<.8 and wall>0,"Partial redraw must preserve occupied dust and expose rounded thickness")
smooth:Destroy()
local smoothFallback=Backend.wedges({footprint},folder)
assert(smoothFallback:RemoveCell(256,256,function(q) q.mask=0x0660;return q end))
assert(#folder:GetDescendants()>4)
smoothFallback:Destroy()
print("PASS: mesh and wedge backends redraw a fractional hole locally with no excess area removed")
print("NOT TESTED: native rendered appearance, GPU updates, memory allocation limits, terrain seams or device frame rate")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-visual-check-') as directory:
    harness=Path(directory)/'check.luau'; harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
