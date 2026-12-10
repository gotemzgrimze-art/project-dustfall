"""Exercise the production Moon entry point and controller across avatar failures.

The virtual timer measures Dustfall's scheduling. Native Roblox avatar timings
remain a Studio check. Run with --luau-dir pointing to the Luau CLI directory.
"""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
bootstrap = (root / "tools/check_gameplay.py").read_text().split(
    "parts.append(r'''\nlocal a,rootA,healthA", 1
)[0]
exec(compile(bootstrap, str(root / "tools/check_gameplay.py"), "exec"))
parts.append(r'''
local studioTrace={}
local nativePrint=print
local function print(message)
    if message:sub(1,17)=="[Dustfall respawn" then table.insert(studioTrace,message)
    else nativePrint(message) end
end
function services.RunService:IsStudio() return studioTest end
services.ServerScriptService = Instance.new("Folder")
services.StarterPlayer = {StarterPlayerScripts = Instance.new("Folder")}
local generationCount = 0
modules.PlanetGenerator = {build = function()
    generationCount += 1
    return world
end}
modules.PlanetLighting = {apply = function() end}
''')
# The mode must be a lexical local for the production entry and its doubles.
mode_index = len(parts) - 1
entry("moon/server", "Moon.server")
parts.append((root / "tests/character_lifecycle.spec.luau").read_text())
with tempfile.TemporaryDirectory(prefix="dustfall-character-lifecycle-") as directory:
    harness = Path(directory) / "check.luau"
    for studio in (False, True):
        mode = f"local studioTest={str(studio).lower()}"
        harness.write_text("\n".join([*parts[:mode_index], mode, *parts[mode_index:]]))
        subprocess.run([str(args.luau_dir / "luau"), str(harness)], check=True)
