"""Exercise real cosmetic server authorization with isolated Marketplace doubles."""
import argparse, ast, subprocess, tempfile
from pathlib import Path

parser=argparse.ArgumentParser();parser.add_argument('--luau-dir',type=Path,required=True);args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
tree=ast.parse((root/'tools/check_moon.py').read_text())
prefix=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign)
            and any(isinstance(t,ast.Name) and t.id=='prefix' for t in n.targets))
parts=[prefix,(root/'tools/gameplay_runtime.luau').read_text()]
def module(folder,name):
 parts.append(f'modules["{name}"]=(function()\n'+(root/f'src/{folder}/{name}.luau').read_text()+'\nend)()')
module('vacuum/shared','CosmeticDefinitions')
module('vacuum/server','CosmeticPassConfig')
parts.append(r'''
local profiles={}
local Economy={}
function Economy.ready(player) return profiles[player]~=nil end
function Economy.cosmetics(player) return {equipped=table.clone(profiles[player].equipped)} end
function Economy.cosmeticEquip(player,group,id)
 local profile=profiles[player]
 if not profile then return nil,"Unavailable" end
 profile.equipped[group]=id;profile.saves+=1
 return Economy.cosmetics(player)
end
function Economy.cleaning(player) return {manual=profiles[player].manual,automated=0} end
function Economy.progression(player) return {level=profiles[player].level} end
function Economy.events(player) return {discoveries=profiles[player].discoveries} end
modules.EconomyService=Economy
local tick=0
local os={clock=function() return tick end}
local Market=services.MarketplaceService
local allowed={}
function Market:UserOwnsGamePassAsync(userId,passId)
 if self.failPass then error("Test ownership outage") end
 return allowed[userId] and allowed[userId][passId]==true or false
end
function Market:GetPassOwnershipAsync(player,passId)
 if self.failPass then error("Test ownership outage") end
 local bought=allowed[player.UserId] and allowed[player.UserId][passId]==true or false
 return {Owned=bought,Active=bought or self.trial==true}
end
''')
module('vacuum/server','CosmeticService')
parts.append(r'''
local Service=modules.CosmeticService
local Catalog=modules.CosmeticDefinitions
local Passes=modules.CosmeticPassConfig
local owner=newPlayer(41,100);local stranger=newPlayer(42,100)
profiles[owner]={equipped={},saves=0,manual=0,level=1,discoveries={}}
profiles[stranger]={equipped={},saves=0,manual=0,level=1,discoveries={}}
owner:SetAttribute("DustCapacity",30)
owner:SetAttribute("Coins",100)
Service.start();advance(.1)
local remote=Replicated.DustfallVacuum.CosmeticRequest
assert(remote and type(remote.OnServerInvoke)=="function")
local initial=remote.OnServerInvoke(owner,"Get")
assert(initial and initial.Bundles.VacuumStyle.Status=="Unconfigured")
assert(initial.Bundles.VacuumStyle.PassId==0)
local storage=services.ServerStorage
local folder=Instance.new("Folder");folder.Name="DustfallCosmeticAssets";folder.Parent=storage
local template=Instance.new("Model");template.Name="LunarCommander";template.Parent=folder
tick+=.4
local shown=remote.OnServerInvoke(owner,"Preview","Astronaut","LunarCommander")
assert(shown and Replicated.DustfallCosmeticPreview:FindFirstChild("LunarCommander"))
tick+=.4
assert(remote.OnServerInvoke(owner,"Preview","Astronaut","UnknownItem")==nil)
local paid,reason=remote.OnServerInvoke(stranger,"Equip","VacuumSkin","PrismaticCyclone",41,true)
assert(paid==nil and reason=="NotOwned" and profiles[stranger].saves==0)
tick+=.4
paid,reason=remote.OnServerInvoke(owner,"Equip","VacuumSkin","BlackTitanium")
assert(paid==nil and reason=="NotOwned" and profiles[owner].saves==0)
tick+=.4
local free=remote.OnServerInvoke(owner,"Equip","VacuumSkin","StarterMoon")
assert(free and profiles[owner].equipped.VacuumSkin=="StarterMoon" and owner:GetAttribute("CosmeticActiveVacuumSkin")=="StarterMoon")
assert(owner:GetAttribute("DustCapacity")==30 and owner:GetAttribute("Coins")==100)
assert(remote.OnServerInvoke(owner,"Equip","VacuumSkin","StarterMoon")==nil,"Rate limit missing")
tick+=.4
local malformed=remote.OnServerInvoke(owner,"Equip",{},"BlackTitanium")
assert(malformed==nil)
Passes.VacuumStyle=9001
Market.trial=true
tick+=.4
paid,reason=remote.OnServerInvoke(owner,"Equip","VacuumSkin","BlackTitanium")
assert(paid==nil and reason=="NotOwned","Free trial granted permanent Pass cosmetics")
Market.trial=false
allowed[owner.UserId]={[9001]=true}
tick+=.4
local confirmed=remote.OnServerInvoke(owner,"Equip","VacuumSkin","BlackTitanium")
assert(confirmed and owner:GetAttribute("CosmeticActiveVacuumSkin")=="BlackTitanium")
assert(profiles[owner].saves==2 and owner:GetAttribute("DustCapacity")==30)
tick+=.4
local blocked=remote.OnServerInvoke(stranger,"Equip","VacuumSkin","BlackTitanium",owner.UserId)
assert(blocked==nil and profiles[stranger].saves==0)
Market.failPass=true;Service.refresh(owner,true)
assert(owner:GetAttribute("CosmeticActiveVacuumSkin")==nil and profiles[owner].equipped.VacuumSkin=="BlackTitanium")
Market.failPass=false;Service.refresh(owner,true)
assert(owner:GetAttribute("CosmeticActiveVacuumSkin")=="BlackTitanium")
profiles[owner].manual=1000;profiles[owner].level=20;profiles[owner].discoveries.GoldenImpact=true
tick+=.4
local earned=remote.OnServerInvoke(owner,"Get")
local owned={};for _,entry in earned.Items do owned[entry.Id]=entry.Owned end
assert(owned.SilverCleaner and owned.ResearcherAccents and owned.MeteorTrail)
assert(not owned.LegendaryExplorer and not owned.GoldenExplorer)
Passes.Architecture=9002;Passes.Supporter=9003
allowed[owner.UserId][9002]=true;allowed[owner.UserId][9003]=true
tick+=.4
assert(remote.OnServerInvoke(owner,"Equip","BaseTheme","LuxuryObservatory"))
tick+=.4
assert(remote.OnServerInvoke(owner,"Equip","BaseDecor","SupporterFlag"))
assert(owner:GetAttribute("CosmeticActiveBaseTheme")=="LuxuryObservatory" and owner:GetAttribute("CosmeticActiveBaseDecor")=="SupporterFlag")
tick+=.4
local reset=remote.OnServerInvoke(owner,"Reset","VacuumSkin")
assert(reset and profiles[owner].equipped.VacuumSkin==nil and owner:GetAttribute("CosmeticActiveVacuumSkin")==nil)
print("PASS: unconfigured bundles disabled, real Player ownership query, trials excluded, forged ID ignored, unauthorized equip rejected, input validation and rate limit")
print("PASS: free progression unlocks, saved selection updates, separate supporter flag and base theme slots, failed verification fails closed without erasing preference, reset, no Coin/capacity changes")
print("NOT TESTED: live Marketplace Pass ownership caching, Roblox remotes, Studio appearance, native purchase prompts")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-cosmetic-check-') as directory:
 path=Path(directory)/'check.luau';path.write_text('\n'.join(parts))
 subprocess.run([str(args.luau_dir/'luau'),str(path)],check=True)
