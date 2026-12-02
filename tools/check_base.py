"""Compile actual base source and exercise grounded entry and placement math.

Raycast/character objects are doubles; native physics acceptance needs Studio.
"""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
files=sorted((root/'src/base').rglob('*.luau'))+[root/'studio/PrepareBaseImport.luau']
subprocess.run([str(args.luau_dir/'luau-compile'),'--null',*map(str,files)],check=True)
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,r'''
game.GetService=function() return {DustfallBase=script.Parent,DustfallMoon=script.Parent,DustfallVacuum=script.Parent} end
local Vector2={new=function(x,y) return vec(x,y,0) end}
function cf:PointToWorldSpace(p) return self.p+self:VectorToWorldSpace(p) end
function cf:PointToObjectSpace(p) return self:Inverse():VectorToWorldSpace(p-self.p) end
local index=cf.__index
cf.__index=function(self,key) return if key=="RightVector" then self.r else index(self,key) end
local vectorFrame=CFrame.new
CFrame.new=function(x,y,z) return vectorFrame(if type(x)=="number" then vec(x,y or 0,z or 0) else x) end
''']
for name,directory in [('ProgressionUnlocks','vacuum/shared'),('PlanetConfig','moon/shared'),('PlanetSurfaceUtilities','moon/shared'),
                       ('BaseConfig','base/shared'),('BaseRules','base/shared'),
                       ('BasePlacementUtils','base/server'),('PurchasePadController','base/server')]:
    source=(root/f'src/{directory}/{name}.luau').read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
Color3.new=function(r,g,b) return color(r or 0,g or 0,b or 0) end
Enum.PartType.Cylinder="Cylinder"
Enum.Font={GothamBold="GothamBold"}
CFrame.fromEulerAnglesXYZ=CFrame.Angles
local UDim2={fromOffset=function(x,y) return {x,y} end,fromScale=function(x,y) return {x,y} end}
local Instance={}
function Instance.new(class)
 local item={ClassName=class,children={},attributes={}}
 function item:IsA(kind) return kind==class or kind=="BasePart" and class=="Part" end
 function item:SetAttribute(key,value) self.attributes[key]=value end
 function item:GetAttribute(key) return self.attributes[key] end
 function item:GetChildren() return self.children end
 function item:GetDescendants()
  local result={}
  local function visit(node) for _,child in node.children do table.insert(result,child); visit(child) end end
  visit(self); return result
 end
 function item:FindFirstChild(name) for _,child in self.children do if child.Name==name then return child end end; return nil end
 function item:GetPivot() return self.WorldPivot end
 return setmetatable(item,{__newindex=function(self,key,value)
  rawset(self,key,value)
  if key=="Parent" and value then table.insert(value.children,self) end
 end})
end
local services=game.GetService
game.GetService=function(self,name)
 if name=="ServerStorage" then return {FindFirstChild=function() return nil end} end
 return services(self,name)
end
''')
for name in ('BaseRecipes','BaseExpansionRecipes','BaseModelFactory'):
    directory='shared' if name in ('BaseRecipes','BaseExpansionRecipes') else 'server'
    source=(root/f'src/base/{directory}/{name}.luau').read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
local Config=modules.BaseConfig
local Placement=modules.BasePlacementUtils
local Pads=modules.PurchasePadController
local Planet=modules.PlanetConfig
local function sphereHit(origin,delta)
 local direction=delta.Unit
 local rel=origin-Planet.Center
 local b=rel:Dot(direction)
 local disc=b*b-(rel:Dot(rel)-Planet.Radius^2)
 if disc<0 then return nil end
 local distance=-b-math.sqrt(disc)
 if distance<0 or distance>delta.Magnitude then return nil end
 local point=origin+direction*distance
 return {Position=point,Normal=(point-Planet.Center).Unit,Instance=workspace.Terrain}
end
workspace.Raycast=function(_,origin,delta) return sphereHit(origin,delta) end
local centers={}
for _,up in {Vector3.yAxis,-Vector3.yAxis,Vector3.xAxis,Vector3.zAxis,vec(1,2,-3).Unit} do
 Planet.SpawnDirection=up
 for slot=1,4 do
  local f=Placement.frame(slot)
  local normal=(f.Position-Planet.Center).Unit
  assert(f.UpVector:Dot(normal)>.99999)
  for _,corner in {vec(-15,0,-13),vec(15,0,13),vec(-15,0,13),vec(15,0,-13)} do
   assert((f:PointToWorldSpace(corner)-Planet.Center).Magnitude>=Planet.Radius+1.3)
  end
  local pad=Placement.ground(f,Config.PadOffset)
  assert(math.abs((pad.Position-Planet.Center).Magnitude-Planet.Radius)<1e-6)
  assert(pad.UpVector:Dot((pad.Position-Planet.Center).Unit)>.99999)
  if up==Vector3.yAxis then table.insert(centers,f.Position) end
 end
end
for i=1,#centers do for j=i+1,#centers do assert((centers[i]-centers[j]).Magnitude>60) end end
Planet.SpawnDirection=Vector3.yAxis
local plate={}
local grounded=true
local root={Position=vec(0,603,0),GetAttribute=function() return grounded end}
local humanoid={Health=100}
local character={FindFirstChild=function() return root end,FindFirstChildOfClass=function() return humanoid end}
local owner={Character=character}
local plot={owner=owner,padFrame=CFrame.new(0,600,0),surface=plate,model={},entry={armed=false}}
workspace.Raycast=function() return {Instance=plate} end
assert(not Pads.step(plot,true),'A new pad must not fire under an occupied character')
root.Position=vec(4,603,0)
assert(not Pads.step(plot,true))
root.Position=vec(0,603,0)
assert(Pads.step(plot,true),'Grounded owner re-entry must fire')
for i=1,100 do assert(not Pads.step(plot,true),'Body-part/tick spam must not repeat') end
root.Position=vec(4,603,0); Pads.step(plot,true)
root.Position=vec(0,603,0); grounded=false
assert(not Pads.step(plot,true),'Airborne contact must not buy')
grounded=true; humanoid.Health=0
assert(not Pads.step(plot,true),'Dead owners must not buy')
humanoid.Health=100
owner.Character=nil
assert(not Pads.step(plot,true),'A visitor cannot substitute for the missing owner')
print('PASS: production grounded-pad controller blocks occupied initialization, repeat entry, airborne/dead characters and visitor substitution')
print('PASS: tangent foundation and reachable ground pads at 20 slot/orientation combinations; separated plots and consistent radial up')
local Factory=modules.BaseModelFactory
local parent=Instance.new("Model")
local baseFrame=CFrame.lookAt(vec(600,0,0),vec(600,0,-1),Vector3.xAxis)
local pad,surface=Factory.pad(parent,baseFrame,{UserId=1},Config.Buildings[1])
assert((surface.CFrame.Position-(baseFrame*CFrame.new(0,.38,0)).Position).Magnitude<1e-7)
assert(math.abs(surface.CFrame:VectorToWorldSpace(Vector3.xAxis):Dot(baseFrame.UpVector))>.9999)
assert(surface.Anchored and surface.CanCollide and surface.CanQuery and not surface.CanTouch)
local colliders=0
for _,definition in Config.Buildings do
 if definition.Id=="Garage" then continue end -- Separate garage factory is tested in check_robots.
 local model=Factory.stage(parent,definition,baseFrame)
 for _,part in model:GetDescendants() do
  if not part:IsA("BasePart") then continue end
  assert(part.Anchored and not part.CanTouch)
  if part.CanCollide then colliders+=1; assert(part.CanQuery and part.Transparency==1)
  else assert(not part.CanQuery) end
 end
end
assert(colliders>=20,colliders)
print('PASS: production native factory constructs all stages and pad; simple queryable colliders; anchored decor and radial pressure-disc axis')
print('NOT TESTED: native character/controller collision, real pressure plate contact, animated assembly or Studio performance')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-base-check-') as directory:
    harness=Path(directory)/'check.luau'
    harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
