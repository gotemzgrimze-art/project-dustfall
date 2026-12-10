"""Run a single fresh profile through production startup, progression and rejoin.

The existing gameplay harness supplies the engine/cloud doubles. Terrain contact,
device input and the real DataStore service remain outside this test.
Run with --luau-dir pointing to the Luau CLI directory.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
bootstrap = (root / 'tools/check_gameplay.py').read_text().split(
    "parts.append(r'''\nlocal a,rootA,healthA", 1
)[0]
exec(compile(bootstrap, str(root / 'tools/check_gameplay.py'), 'exec'))
for name in ('SurfaceCoordinates', 'MapLandmarks'):
    module('dust/shared', name)
module('dust/server', 'CleaningStatisticsService')
parts.append(r'''
local a=newPlayer(6107,0)
a.Character:Destroy(); a.Character=nil
store.records.player_6107=nil -- A true first profile, with no seeded Coins or progression.
Players.LocalPlayer=a
local server=Instance.new("Folder")
server.VacuumRuntime=script.Parent
server.DustRuntime=script.Parent
services.ServerScriptService=server
services.StarterPlayer={StarterPlayerScripts=Instance.new("Folder")}
modules.PlanetGenerator={build=function() return world end}
modules.PlanetLighting={apply=function() end}
local rootA
function a:LoadCharacterAsync()
 local previous=self.Character
 local character=Instance.new("Model");character.Name="Character";character.Parent=workspace
 local humanoid=Instance.new("Humanoid");humanoid.HealthChanged=signal();humanoid.Parent=character
 rootA=Instance.new("Part");rootA.Name="HumanoidRootPart";rootA.Size=vec(2,2,1);rootA.Parent=character
 for _,name in {"RightHand","RightUpperArm"} do local arm=Instance.new("Part");arm.Name=name;arm.Parent=character end
 self.Character=character
 move(self,rootA,Vector3.yAxis)
 if previous then previous:Destroy() end
 self.CharacterAdded:Fire(character)
end
local originalUpdate=store.UpdateAsync
local loadAttempts=0
function store:UpdateAsync(key,transform)
 loadAttempts+=1
 if loadAttempts<=3 then error("Injected profile storage outage") end
 return originalUpdate(self,key,transform)
end
''')
entry('dust/server', 'DustLayer.server')
entry('moon/server', 'Moon.server')
entry('dust/server', 'Exploration.server')
parts.append('function services.RunService:IsStudio() return true end')
entry('vacuum/server', 'Vacuum.server')
entry('base/server', 'Base.server')
parts.append((root / 'tests/player_journey.spec.luau').read_text())
with tempfile.TemporaryDirectory(prefix='dustfall-player-journey-') as directory:
    harness = Path(directory) / 'check.luau'
    harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir / 'luau'), str(harness)], check=True)
