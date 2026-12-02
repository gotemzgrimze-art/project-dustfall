"""Exercise owner authorization and the production dispatcher with engine doubles.
The separate persistence suite exercises real CoinLedger/EconomyService writes.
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
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(node.value) for node in tree.body if isinstance(node,ast.Assign)
            and any(isinstance(target,ast.Name) and target.id=='prefix' for target in node.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text()]
for folder,name in [('vacuum/shared','LevelConfig'),('vacuum/shared','ProgressionUnlocks'),('vacuum/shared','CosmeticDefinitions'),
                    ('vacuum/shared','EquipmentDefinitions'),('moon/shared','PlanetConfig'),
                    ('moon/shared','PlanetSurfaceUtilities'),('moon/shared','PlanetRegionGenerator'),
                    ('base/shared','BaseConfig'),('events/shared','EventDefinitions'),
                    ('admin/server','AdminConfig'),('admin/server','AdminAuthorization')]:
    parts.append(f'modules["{name}"]=(function()\n{(root/f"src/{folder}/{name}.luau").read_text()}\nend)()')
parts.append(r'''
services.ServerScriptService.EventRuntime=script.Parent
services.ServerScriptService.AdminRuntime=script.Parent
local config=modules.AdminConfig
local owner,ownerRoot=newPlayer(777,0)
local intruder,intruderRoot=newPlayer(778,0)
intruder.Name=owner.Name;intruder.DisplayName=owner.DisplayName
assert(not modules.AdminAuthorization.allowed(owner,false),"Empty allowlist granted admin")
assert(not modules.AdminAuthorization.allowed(intruder,false),"Empty allowlist granted nonowner")
config.OwnerUserIds[777]=true
assert(modules.AdminAuthorization.allowed(owner,false))
assert(not modules.AdminAuthorization.allowed(intruder,false),"Matching names granted admin")
config.AllowProductionCommands=false
assert(not modules.AdminAuthorization.allowed(owner,false))
config.AllowProductionCommands=true
config.Enabled=false
assert(not modules.AdminAuthorization.allowed(owner,false))
config.Enabled=true
local balances={[owner]=0,[intruder]=0}
local xp={[owner]=0,[intruder]=0}
local equipment={[owner]={MK1=true},[intruder]={MK1=true}}
local eventStarts=0
modules.EconomyService={
 ready=function() return true end,
 progression=function(player) return modules.LevelConfig.view(xp[player]) end,
 equipment=function(player) return {owned=equipment[player]} end,
 base=function() return {purchased={}} end,
 robots=function() return {owned={}} end,
 adminAction=function(player,opId,kind,amount)
  if kind=="CoinsAdd" then balances[player]+=amount;player:SetAttribute("Coins",balances[player]) end
  if kind=="XPAdd" then xp[player]+=amount;player:SetAttribute("TotalXP",xp[player]) end
  if kind=="VacuumGrant" then equipment[player][amount]=true end
  return {Coins=balances[player],TotalXP=xp[player]}
 end,
 adminDust=function(player,amount) player:SetAttribute("Dust",amount);return {Dust=amount} end,
 save=function() return true end,
}
modules.VacuumInventory={}
modules.EquipmentService={adminEquip=function(_,id) return {Equipped=id} end}
modules.LunarEventService={
 admin=function(_,action,id)
  if action=="Start" then eventStarts+=1 end
  return {Phase=if action=="Start" then "ACTIVE" else "WAITING",Name=id,Paused=action=="Pause",Sites={}}
 end,
 snapshot=function() return {Phase="WAITING"} end,
 start=function() end,
}
modules.BaseConstructionService={plots={},adminBuild=function(_,id) return {Building=id} end}
modules.RobotService={adminRefresh=function() return true end,adminRecall=function() return true end}
modules.CosmeticService={snapshot=function() return {Items={{Id="StarterMoon",Owned=true}},Equipped={}} end,
 equipOwned=function(_,group,id) if id=="StarterMoon" or id==nil then return {Equipped={[group]=id}} end;return nil,"NotOwned" end}
modules.CleaningStatisticsService={summary=function() return {Regions={0,0,0,0,0},Totals={1,1,1,1,1}} end}
''')
parts.append(f'modules.AdminCommandService=(function()\n{(root/"src/admin/server/AdminCommandService.luau").read_text()}\nend)()')
parts.append(r'''
local service=modules.AdminCommandService
local function query(player,command,args,id,token)
 return service.dispatch(player,{Command=command,Args=args or {},RequestId=id or 'request-001',ConfirmToken=token,UserId=777,isAdmin=true})
end
assert(service.dispatch(intruder,{Command="Capability"}).authorized==false)
assert(service.dispatch(owner,{Command="Capability"}).authorized==true)
assert(query(intruder,'CoinsAdd',{Amount=100},'request-evil').code=='Unauthorized')
assert(query(intruder,'EventStart',{EventId='DustSurge'},'request-evil2').code=='Unauthorized')
assert(query(intruder,'Teleport',{Destination='Starter'},'request-evil3').code=='Unauthorized')
assert(query(intruder,'EquipmentGrant',{EquipmentId='MK5'},'request-evil4').code=='Unauthorized')
assert(query(intruder,'CosmeticEquip',{Group='VacuumSkin',Id='StarterMoon'},'request-evil5').code=='Unauthorized')
assert(balances[intruder]==0 and eventStarts==0 and not equipment[intruder].MK5)
assert(not query(owner,'CoinsAdd',{Amount=math.huge},'request-inf').ok)
assert(not query(owner,'CoinsAdd',{Amount=-1},'request-negative').ok)
assert(not query(owner,'CoinsAdd',{Amount=1.5},'request-fraction').ok)
assert(not query(owner,'CoinsAdd',{Amount=100,Instance=owner},'request-instance').ok)
assert(not query(owner,'EquipmentGrant',{EquipmentId='PRISMATIC'},'request-pass').ok)
assert(not query(owner,'MadeUpCommand',{},'request-unknown').ok)
assert(query(owner,'CoinsAdd',{Amount=100},'request-grant').ok)
assert(balances[owner]==100)
assert(query(owner,'CoinsAdd',{Amount=100},'request-grant').ok and balances[owner]==100,"Replay duplicated Coins")
assert(query(owner,'CoinsAdd',{Amount=100},'request-too-fast').code=='RateLimited')
advance(.4)
local first=query(owner,'CoinsAdd',{Amount=10000},'request-large')
assert(first.code=='ConfirmationRequired' and first.token and balances[owner]==100)
assert(query(owner,'CoinsAdd',{Amount=10000},'request-large','forged').code=='ConfirmationRequired')
local confirmed=query(owner,'CoinsAdd',{Amount=10000},'request-large',first.token)
assert(confirmed.ok and balances[owner]==10100)
assert(query(owner,'CoinsAdd',{Amount=10000},'request-large',first.token).ok and balances[owner]==10100)
advance(.4)
assert(query(owner,'EventStart',{EventId='DustSurge'},'request-event').ok and eventStarts==1)
advance(.4)
assert(not query(owner,'EventStart',{EventId='Nonexistent'},'request-invalid-event').ok and eventStarts==1)
local list=query(owner,'EventsList',{},'request-list')
assert(list.ok and #list.data==17)
print('PASS: empty allowlist, exact UserId, matching-name rejection, published-mode switch, forged flags/IDs, malformed values, premium exclusion, server confirmation, replay and rate limits, 17 real event definitions')
print('NOT TESTED: native Roblox RemoteFunction transport, Studio GUI input or published-server permissions')
''')
with tempfile.TemporaryDirectory(prefix='dustfall-admin-check-') as directory:
    path=Path(directory)/'check.luau';path.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(path)],check=True)
