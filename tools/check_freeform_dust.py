"""Exercise the production brush, profile encoding, and contour tessellation."""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", type=Path, required=True)
parser.add_argument("--preview", type=Path)
parser.add_argument("--verification-dir", type=Path)
args = parser.parse_args()
tree = ast.parse((ROOT / "tools/check_moon.py").read_text())
prefix = next(ast.literal_eval(node.value) for node in tree.body
              if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "prefix" for t in node.targets))
parts = [prefix, 'game.GetService=function() return {DustfallMoon=script.Parent,DustfallDust=script.Parent} end']
for directory, names in [
    ("moon/shared", "PlanetConfig PlanetSurfaceUtilities PlanetRegionGenerator CraterGenerator PlanetHeight"),
    ("dust/shared", "DustConfig DustGrid MapConfig CleaningSurfaceIndex CleaningState DustState DustSurface"),
    ("dust/server", "DustService"), ("dust/client", "DustContour"),
]:
    for name in names.split():
        code = (ROOT / "src" / directory / (name + ".luau")).read_text()
        parts.append(f'modules["{name}"]=(function()\n{code}\nend)()')
parts.append(f'local renderPreviews={str(bool(args.preview or args.verification_dir)).lower()}')
parts.append(r'''
local Grid,State,Cleaning=modules.DustGrid,modules.DustState,modules.CleaningState
local Service,Surface,Contour=modules.DustService,modules.DustSurface,modules.DustContour
local planet=modules.PlanetConfig
function workspace:Raycast(_,delta)
 local direction=-delta.Unit
 return {Position=planet.Center+direction*planet.Radius,Normal=direction}
end
local function ground(face,x,y)
 return planet.Center+Grid.direction(face,x,y)*planet.Radius
end
local actor={kind="Manual",player={}}
local entry=ground(3,255,255)
for _,kind in {"Robot","Manual"} do
 local beforeRestore={player=actor.player,kind=kind}
 assert(#Service.sweep(entry,nil,2.5,1,nil,beforeRestore)==0)
 assert(#Service.cleanAt(entry,2.5,1,nil,beforeRestore)==0)
end
assert(Service.state.version==0 and Service.state.coverage==0)
Service.setAuthority(function(player) return player==actor.player end)
local profile=Cleaning.mark(Cleaning.read(nil),{{3,2,2}},"Manual")
local legacy=Cleaning.read(profile)
assert(legacy.version==1 and Cleaning.surface(legacy).units==1)
local units=0
local crossed={}
local function pass(face,x,y,previous,radius,budget)
 local point=ground(face,x,y)
 local before=Service.state.coverage
 local records=Service.sweep(point,previous,radius,budget,nil,actor)
 assert(#records<=budget and Service.state.coverage-before==#records)
 Grid.eachChange(records,function(f) crossed[f]=true end)
 profile=Cleaning.mark(profile,records,"Manual")
 units+=#records
 return point
end
assert(#Service.sweep(ground(3,255,255),nil,2.5,0,nil,actor)==0 and Service.state.coverage==0)
local previous
local old=State.new()
local function path(x)
 return 253.5+2.4*math.sin((x-246)/5)+0.25*(x-246)
end
for i=0,86 do
 local x=246+i/4
 local y=path(x)
 local point=ground(3,x,y)
 previous=pass(3,x,y,previous,2.5,2)
 Service.state,old=old,Service.state
 Service.cleanAt(point,2.5,2)
 Service.state,old=old,Service.state
end
assert(Service.state.partialTotal>0 and units>30)
local middle=0
for x=247,265 do
 local found=false
 for dy=-1,1 do if Service.state:mask(3,x,math.floor(path(x))+dy)>0 then found=true end end
 if found then middle+=1 end
end
assert(middle==19,"Swept path has a whole-cell gap")
local visual=Service.state
local before=visual.coverage
local copy=State.fromSnapshot(visual:snapshot())
assert(copy.coverage==visual.coverage and copy.partialTotal==visual.partialTotal)
local v2=Cleaning.read(profile)
assert(v2.version==2 and v2.manual==units+1 and Cleaning.surface(v2).units==units+1)
local rejoined=State.new()
Cleaning.eachCoverage(Cleaning.surface(v2),function(f,x,y,mask) rejoined:cover(f,x,y,mask or Grid.All) end)
assert(rejoined.coverage==visual.coverage+1 and rejoined:removed(3,2,2))
for id,chunk in visual.partial do assert(Grid.packPartial(chunk)==Grid.packPartial(rejoined.partial[id])) end
assert(Cleaning.read(Cleaning.merge(legacy,v2)).manual==units+1)
local packedBytes=0
for _,packed in Cleaning.surface(v2).partial do packedBytes+=#packed end
assert(packedBytes<visual.partialTotal*6+1)
assert(Grid.MaxPartial*6+6144*(64+16)<1600000,"Worst-case dust mask byte allocation")
-- A second full pass eventually hits the same exact sample coverage.
Service.state=State.new()
local center=ground(3,256,256)
local narrow=#Service.sweep(center,nil,2.5,999,nil,actor)
local after=Service.state.coverage
assert(#Service.sweep(center,nil,2.5,999,nil,actor)==0 and after==narrow)
Service.state=State.new()
local wide=#Service.sweep(center,nil,5,999,nil,actor)
assert(wide>narrow*2)
Service.state=State.new()
local _,b=Surface.sample(Grid.direction(3,511.95,256))
pass(3,511.95,256,b,5,30)
assert(crossed[1] and crossed[3],"Brush must cross cube faces")
assert(Service.state.coverage>0)
print("PASS: real tangent sweeps, curved continuity, width, budgets, repeat immunity, cube-face crossing and v1/v2 save reconstruction")
assert(visual.coverage==before)
local function printTriangle(mode,a,b,c)
 if not renderPreviews then return end
 print(string.format("TRI %s %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f",
  mode,a.X,a.Y,a.Z,b.X,b.Y,b.Z,c.X,c.Y,c.Z))
end

-- One MK1 credit at 18 studs/s spans approximately 3.6 studs.
-- Exercise the real capped allocator on a straight and a diagonal interval.
for _,rise in {0,0.8} do
 Service.state=State.new()
 local x,y=250.5,256.38
 local extent=math.sqrt(1.54^2-rise^2)
 local path={}
 for i=0,4 do
  path[i+1]=ground(3,x+extent*i/4,y+rise*i/4)
 end
 local beforeBudget=Service.state.coverage
 local result=Service.sweepPath(path,2.5,1,nil,actor)
 assert(#result==1 and Service.state.coverage-beforeBudget==1)
 local sections={}
 Grid.eachChange(result,function(f,cx,cy,mask)
  assert(f==3)
  for bit=0,15 do
   if bit32.band(mask,2^bit)==0 then continue end
   local xx=cx+(bit%4+.5)/4-x
   local yy=cy+(math.floor(bit/4)+.5)/4-y
   local progress=(xx*extent+yy*rise)/(extent^2+rise^2)
   sections[math.clamp(math.floor(progress*4),0,3)]=true
  end
 end)
 for i=0,3 do assert(sections[i],"Fast one-credit stroke bunched up and skipped an arc section") end
end
print("PASS: straight and diagonal full-speed MK1 intervals distribute exactly one Dust over the full stroke")
do
 Service.state=State.new()
 local path={ground(3,250.5,256.4)}
 local rejects=0
 local none,outcome=Service.sweepPath(path,2.5,1,function()
  rejects+=1
  return rejects<=15
 end,actor)
 assert(#none==0 and outcome==nil and Service.state.coverage==0,
  "A subunit of valid samples must neither remove dust nor be reported as clean")
 for y=253,259 do for x=247,253 do Service.state:remove(3,x,y) end end
 none,outcome=Service.sweepPath(path,2.5,1,nil,actor)
 assert(#none==0 and outcome=="AlreadyClean","A fully cleared brush may report already clean")
end
print("PASS: brush feedback distinguishes cleared coverage from an incomplete Dust unit")

-- A bent path between credit ticks must clean the turn instead of the
-- midpoint of a chord joining its endpoints.
Service.state=State.new()
local cornerUnits=Service.sweepPath({
 ground(3,250.25,250.25),ground(3,251.10,250.25),ground(3,251.95,250.25),
 ground(3,251.95,251.10),ground(3,251.95,251.95),
},1.15,20,nil,actor)
assert(#cornerUnits>0 and Service.state:mask(3,251,250)>0)
assert(bit32.band(Service.state:mask(3,251,251),1)==0,"Stroke rounded off the turn into unswept dust")

local function emit(name,mode,state)
 local function point(x,y)
  local position,ground=Surface.sample(Grid.direction(3,x,y))
  if mode=="legacy" then position=ground+ground.Unit*.65 end
  return {position=position,ground=ground}
 end
 for y=248,268 do for x=243,271 do
  local q={point(x,y),point(x+1,y),point(x+1,y+1),point(x,y+1),x=x,y=y,face=3}
  local mask=state:mask(3,x,y)
  local function triangle(a,b,c) printTriangle(name.."_"..mode,a,b,c) end
  if mask==0 then
   triangle(q[1].position,q[2].position,q[3].position)
   triangle(q[1].position,q[3].position,q[4].position)
   for i in Contour.cutEdges(state,3,x,y) or {} do
    local j=i%4+1
    triangle(q[i].position,q[i].ground,q[j].position)
    triangle(q[i].ground,q[j].ground,q[j].position)
   end
  elseif mask~=Grid.All then
   local topArea=0
   Contour.draw(Contour.prepare(state,q),function(a,b,c)
    topArea+=math.abs((b-a):Cross(c-a):Dot(Vector3.yAxis))/2
    triangle(a,b,c)
   end)
   local whole=math.abs((q[2].position-q[1].position):Cross(q[4].position-q[1].position):Dot(Vector3.yAxis))
   assert(topArea>=whole*(16-Grid.pop(mask))/16-.03,"Contour removed unapproved coverage")
  end
  local a,b,c,d=q[1].ground,q[2].ground,q[3].ground,q[4].ground
  printTriangle(name.."_"..mode.."rock",a,b,c)
  printTriangle(name.."_"..mode.."rock",a,c,d)
 end end
end

local examples={
 {"straight",function(_) return 258.39 end},
 {"curved",function(t) return 253+6.5*math.sin(t*math.pi) end},
 {"s_shape",function(t) return 258+4.8*math.sin(t*math.pi*2) end},
 {"diagonal",function(t) return 251+14*t end},
 {"chunk_boundary",function(t) return 260.0+2.2*math.cos(t*math.pi) end},
}
for _,example in examples do
 local name,shape=example[1],example[2]
 local current,legacyState=State.new(),State.new()
 local trace,previous={}
 for i=0,126 do
  local t=i/126
  local position=ground(3,245+t*24,shape(t))
  if previous then
   table.insert(trace,position)
  else trace={position} end
  previous=position
  if i%2==0 then
   Service.state=current
   local before=current.coverage
   local delta=Service.sweepPath(trace,2.5,2,nil,actor)
   assert(current.coverage-before==#delta)
   trace={position}
   Service.state=legacyState
   Service.cleanAt(position,2.5,2)
  end
 end
 local function covered(sx,sy)
  local x,y=math.floor(sx/4),math.floor(sy/4)
  return bit32.band(current:mask(3,x,y),2^((sy%4)*4+sx%4))~=0
 end
 -- Verify the fine samples form a connected path across the whole image.
 local queue,seen={},{}
 local function push(x,y)
  local key=x*4096+y
  if seen[key] or not covered(x,y) then return end
  seen[key]=true
  table.insert(queue,{x,y})
 end
 for y=math.floor(shape(0)*4)-4, math.floor(shape(0)*4)+4 do push(246*4,y) end
 local i,connected=1,false
 while queue[i] do
  local x,y=queue[i][1],queue[i][2]
  if x>=268*4 then connected=true;break end
  push(x+1,y);push(x-1,y);push(x,y+1);push(x,y-1)
  i+=1
 end
 assert(connected,"Four-connected sample coverage broke in "..name)
 if name=="chunk_boundary" then
  local seam=false
  for y=248*4,268*4 do
   if covered(255*4+3,y) and covered(256*4,y) then seam=true;break end
  end
  assert(seam,"No connected cleared sample pair on the chunk border")
  assert(Grid.address(3,255,260)~=Grid.address(3,256,260))
 end
 emit(name,"legacy",legacyState)
 emit(name,"brush",current)
 print("PASS: "..name.." produces one connected trail at fine-sample resolution")
end
''')
with tempfile.TemporaryDirectory(prefix="dustfall-brush-") as folder:
    harness = Path(folder) / "brush.luau"
    harness.write_text("\n".join(parts))
    result = subprocess.run([str(args.luau_dir / "luau"), str(harness)], capture_output=True, text=True)
    if result.returncode:
        print(result.stderr)
        result.check_returncode()

triangles = {}
for line in result.stdout.splitlines():
    if line.startswith("TRI "):
        _, mode, *xyz = line.split()
        vertices = list(zip(*[iter(map(float, xyz))] * 3))
        triangles.setdefault(mode, []).append(vertices)
    else:
        print(line)
print("PASS: production contour triangles retain unauthorized dust and emit cut walls")

if args.preview or args.verification_dir:
    from PIL import Image, ImageDraw, ImageFont
    import numpy as np

    def render(scene, output):
        image = Image.new("RGB", (1360, 560), "#101923")
        draw = ImageDraw.Draw(image)
        font = ImageFont.truetype("DejaVuSans.ttf", 26)
        small = ImageFont.truetype("DejaVuSans.ttf", 16)
        draw.text((30, 16), f"DUST V2 GEOMETRY  /  {scene.replace(chr(95), chr(32)).upper()}  /  HEADLESS", font=font, fill="#dbe7ed")
        for i, (mode, title) in enumerate((("legacy", "OLD   /   SQUARE CELLS"), ("brush", "NEW   /   SWEPT COVERAGE"))):
            x0 = i * 680 + 30
            draw.text((x0, 61), title, font=font, fill="#a8dcd9")
            faces = [(np.array(t), is_rock) for is_rock, key in ((True, mode+"rock"), (False, mode))
                     for t in triangles[scene+"_"+key]]
            def project(v):
                x, y, z = v
                return (x0+280+x*8.8+z*1.1, 314+z*6.9-x*1.1-(y-600)*9.6)
            pixels=np.array(image)
            depth_buffer=np.full(pixels.shape[:2], -np.inf)
            for vertices, rock in faces:
                a, b, c = vertices
                normal = np.cross(b-a, c-a)
                n = np.linalg.norm(normal)
                if n < 1e-7:
                    continue
                normal /= n
                wall = abs(normal[1]) < .65
                tint = np.array([57, 66, 78] if rock else [120,122,128] if wall else [171,174,180])
                light = max(0, float(np.dot(normal, [-.36, .85, .28])))
                color=(tint*(0.71+0.29*light)).astype(np.uint8)
                screen=np.array([project(v) for v in vertices])
                z=vertices@np.array([-.1056,.6193,.8448])
                left, top=np.maximum(0,np.floor(screen.min(axis=0))).astype(int)
                right, bottom=np.minimum([pixels.shape[1],pixels.shape[0]],np.ceil(screen.max(axis=0))).astype(int)
                if left>=right or top>=bottom:
                    continue
                x,y=np.meshgrid(np.arange(left,right)+.5,np.arange(top,bottom)+.5)
                v0,v1=screen[1]-screen[0],screen[2]-screen[0]
                det=v0[0]*v1[1]-v1[0]*v0[1]
                if abs(det)<1e-8:
                    continue
                u=((x-screen[0,0])*v1[1]-(y-screen[0,1])*v1[0])/det
                v=(v0[0]*(y-screen[0,1])-v0[1]*(x-screen[0,0]))/det
                w=1-u-v
                depth=z[0]*w+z[1]*u+z[2]*v
                region=depth_buffer[top:bottom,left:right]
                visible=(u>=-1e-8)&(v>=-1e-8)&(w>=-1e-8)&(depth>region)
                pixels[top:bottom,left:right][visible]=color
                region[visible]=depth[visible]
            image=Image.fromarray(pixels)
            draw=ImageDraw.Draw(image)
            if scene=="chunk_boundary":
                x,y=project((0,600,20))
                draw.line((x,y,x+1,y-13), fill="#69d1ce", width=2)
                draw.text((x+9,y-6),"Chunk border",font=small,fill="#a8dcd9")
            draw.text((x0, 522), "0.65 stud mean depth" if mode=="legacy" else "0.90 stud mean depth · tapered shoulders",
                      font=small, fill="#c2cfd7")
        output.parent.mkdir(parents=True, exist_ok=True)
        image.save(output)
    if args.preview:
        render("curved", args.preview)
    if args.verification_dir:
        for scene in ("straight","curved","s_shape","diagonal","chunk_boundary"):
            render(scene, args.verification_dir/(scene+".png"))
