"""Run actual MK1 inventory/budget modules and root-relative nozzle mathematics."""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
sources=sorted((root/'src/vacuum').rglob('*.luau'))
subprocess.run([str(args.luau_dir/'luau-compile'),'--null',*map(str,sources)],check=True)
syntax=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(n.value) for n in syntax.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,'''game.GetService=function() return {DustfallVacuum=script.Parent} end
local vectorFrame=CFrame.new
CFrame.new=function(x,y,z) return vectorFrame(if type(x)=="number" then vec(x,y or 0,z or 0) else x) end
''']
for name,directory in [('ProgressionUnlocks','shared'),('EquipmentDefinitions','shared'),('VacuumConfig','shared'),('CollectionBudget','shared'),('VacuumInventory','server')]:
    source=(root/f'src/vacuum/{directory}/{name}.luau').read_text()
    parts.append(f'modules["{name}"]=(function()\n{source}\nend)()')
parts.append(r'''
local Config=modules.VacuumConfig
local Budget=modules.CollectionBudget
local Inventory=modules.VacuumInventory
local function player()
 return {attrs={},SetAttribute=function(self,k,v) self.attrs[k]=v end}
end
local a,b=player(),player()
Inventory.add(a);Inventory.add(b)
assert(a.attrs.Dust==0 and a.attrs.DustCapacity==30 and Inventory.room(a)==30)
Inventory.collect(a,12)
Inventory.add(a)
assert(a.attrs.Dust==12 and b.attrs.Dust==0)
Inventory.collect(a,18)
assert(Inventory.room(a)==0 and a.attrs.Dust==30)
assert(not pcall(Inventory.collect,a,1))
assert(not pcall(Inventory.collect,a,-1))
assert(not pcall(Inventory.collect,a,.5))
local quantity=Inventory.beginSale(a)
assert(quantity==30 and a.attrs.SellingDust and Inventory.room(a)==0)
assert(Inventory.beginSale(a)==nil and not pcall(Inventory.collect,a,1))
Inventory.finishSale(a,quantity)
assert(a.attrs.Dust==0 and Inventory.room(a)==30)
Inventory.remove(a)
assert(Inventory.room(a)==0)
local tokens,count=0,0
for i=1,60 do
 tokens=Budget.advance(tokens,.1,5,true)
 if tokens>=1 then tokens-=1;count+=1 end
end
assert(count==30)
assert(Budget.advance(0,10,5,true)==1)
assert(Budget.advance(1,.1,5,false)==0)
for _,fps in {30,60,144} do
 local stored,credit,elapsed=0,0,0
 for i=1,fps*6 do
  elapsed+=1/fps
  if elapsed>=Config.Tick then
   credit=Budget.advance(credit,elapsed,Config.Rate,true)
   elapsed=0
   if credit>=1 then credit-=1; stored+=1 end
  end
 end
 assert(stored>=29 and stored<=30,"Frame-rate rounding reduced configured collection speed")
end
print('PASS: actual server inventory capacity, invalid transactions, sale lock/reset, player isolation and 5/s bounded collection budget')
for _,axis in {Vector3.xAxis,-Vector3.xAxis,Vector3.yAxis,-Vector3.yAxis,Vector3.zAxis,-Vector3.zAxis,vec(1,2,3).Unit,vec(-2,-3,1).Unit} do
 local seed=if math.abs(axis.Y)<.9 then Vector3.yAxis else Vector3.zAxis
 local forward=axis:Cross(seed).Unit
 local root=CFrame.lookAt(axis*603,axis*603+forward,axis)
 local nozzle=root*Config.HoldOffset*Config.NozzleOffset
 assert((nozzle.Position-root.Position).Magnitude<Config.MaxNozzleDistance)
 assert(nozzle.LookVector:Dot(forward)>.85)
 assert(nozzle.LookVector:Dot(axis)<0)
 local d=(nozzle.LookVector*1.1-axis*2).Unit
 local offset=nozzle.Position
 local bb=offset:Dot(d)
 local discriminant=bb*bb-(offset:Dot(offset)-600^2)
 assert(discriminant>0)
 local distance=-bb-math.sqrt(discriminant)
 assert(distance>0 and distance<Config.Radius,'nozzle probe cannot reach level lunar surface')
end
print('PASS: forward/downward nozzle and ground probe reach on six axes and arbitrary planetary orientations')
print('NOT TESTED: native Tool, IK, animation, remote events or character physics')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-vacuum-check-') as directory:
    harness=Path(directory)/'check.luau'
    harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(harness)],check=True)
