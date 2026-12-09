"""Headless event definition, selector, temporary dust and durable reward checks.

Runs production pure Luau modules. Native terrain, prompts and rendering still need Studio.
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
parts=[prefix,'''\ngame.GetService=function() return {DustfallVacuum=script.Parent,DustfallBase=script.Parent,DustfallDust=script.Parent,DustfallEvents=script.Parent} end\n''']
for directory,name in [('events/shared','EventDefinitions'),('events/shared','EventSelector'),('events/shared','EventDustState'),('vacuum/shared','LevelConfig'),
                       ('vacuum/shared','ProgressionUnlocks'),('vacuum/shared','EquipmentDefinitions'),
                       ('vacuum/shared','EconomyConfig'),('base/shared','BaseConfig')]:
    parts.append(f'modules["{name}"]=(function()\n{(root/f"src/{directory}/{name}.luau").read_text()}\nend)()')
parts.append('''
local D,S,T=modules.EventDefinitions,modules.EventSelector,modules.EventDustState
assert(#D.Ordered==17 and D.Weights.Common==55 and D.Weights.Uncommon==30 and D.Weights.Rare==12 and D.Weights.Legendary==3)
for _,item in D.Ordered do
 assert(item.MinLevel==({1,5,12,22,35})[item.Region] or item.Rarity=="Legendary" and item.MinLevel==12)
 assert(item.Coins>0 and item.XP>0 and item.Duration>=300 and item.Sites>=1)
end
assert(#S.eligible(1)==3 and #S.eligible(12)==10 and #S.eligible(35)==17)
for i=1,100 do assert(S.choose(1,nil,function() return i/101 end).Region==1) end
assert(S.choose(12,nil,function() return .999 end).Id=="GreatMeteorStorm")
assert(S.choose(35,"GreatMeteorStorm",function() return .999 end).Id=="EclipseAnomaly")
assert(S.choose(1,"DustSurge",function() return 0 end).Id~="DustSurge")
local event={phase="ACTIVE",cleaned=0,definition={Dust=20}}
local site={remaining=20,total=20}
local patch={remaining=10}
assert(T.take(event,site,patch,7)==7 and T.take(event,site,patch,7)==3)
assert(T.take(event,site,patch,7)==0 and event.cleaned==10 and site.remaining==10)
event.phase="EXPIRED";patch.remaining=10
assert(T.take(event,site,patch,10)==0 and event.cleaned==10)
print("PASS: 17 data definitions, level eligibility, rarity normalization, repeat exclusion and legendary selection; temporary dust bounded and expired")
modules.CosmeticDefinitions={Groups={"VacuumSkin","VacuumEffect","RobotSkin","BaseTheme","Astronaut"},ById={}}
modules.MonetizationConfig={}
modules.MissionDefinitions={}
modules.MissionState={}
modules.RobotState={}
modules.RobotDefinitions={}
modules.CleaningState={}
''')
parts.append(f'modules.CoinLedger=(function()\n{(root/"src/vacuum/server/CoinLedger.luau").read_text()}\nend)()')
parts.append('''
local Ledger=modules.CoinLedger
local saved={schemaVersion=1,Coins=10,sessionId="SESSION",leaseUntil=200,progression={version=1,totalXP=0,collectionXP=0}}
local once=Ledger.eventReward(saved,"SESSION","instance-0001","SupplyPod","Complete",450,100,100)
assert(once.Coins==460 and once.progression.totalXP==100 and saved.Coins==10)
local replay=Ledger.eventReward(once,"SESSION","instance-0001","SupplyPod","Complete",450,100,101)
assert(replay.Coins==460 and replay.progression.totalXP==100 and replay.events.completed.SupplyPod==1)
assert(Ledger.eventReward(once,"SESSION","instance-0001","SupplyPod","Complete",200,100,101)==nil)
assert(Ledger.eventReward(once,"WRONG","instance-0002","SupplyPod","Complete",200,100,101)==nil)
local partial=Ledger.eventReward(once,"SESSION","instance-0003","FragmentShower","Three",1500,600,101)
assert(partial.Coins==1960 and partial.progression.totalXP==700 and not partial.events.completed.FragmentShower)
local full=Ledger.eventReward(partial,"SESSION","instance-0003","FragmentShower","Complete",500,150,102)
assert(full.Coins==2460 and full.progression.totalXP==850 and full.events.completed.FragmentShower==1)
local cosmetic=Ledger.eventReward(full,"SESSION","instance-0004","EclipseAnomaly","Complete",3000,1200,103)
assert(cosmetic.events.discoveries.EclipseDiscovery and cosmetic.events.unlocks.EclipseCosmetic)
local research=Ledger.eventReward(full,"SESSION","instance-0005","ResearchProbe","Complete",450,200,103)
assert(research.events.discoveries.ResearchProbe and research.events.unlocks.ResearchProbeData)
assert(Ledger.events(nil).version==1 and Ledger.events({version=1,grants={},discoveries={},completed={}}).unlocks)
print("PASS: atomic event grant transformation, replay/foreign-session rejection, partial-tier deltas, discovery/cosmetic migration")
''')
with tempfile.TemporaryDirectory(prefix='dustfall-events-check-') as directory:
    path=Path(directory)/'check.luau';path.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(path)],check=True)
vacuum=(root/'src/vacuum/server/Vacuum.server.luau').read_text()
start=vacuum.index('local eventAmount,eventState=Events.collect')
end=vacuum.index('Dust.sweepPath(',start)
branch=vacuum[start:end]
assert 'Inventory.collect(player,eventAmount)' in branch and 'Progression.collected(player,eventAmount)' in branch
assert 'Events.confirmCollected(player,eventAmount,eventState)' in branch and 'continue' in branch
assert 'Dust.confirm' not in branch and 'Missions.collected' not in branch
assert 'Events.collect' not in (root/'src/base/server/RobotService.luau').read_text()
print('PASS: vacuum integration credits event inventory/XP once, skips permanent dust confirmation and manual missions; robots stay on permanent dust')
