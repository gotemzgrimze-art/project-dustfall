"""Pack source into a free, offline Roblox Studio Command Bar installer.

Run python3 tools/build_studio_installer.py after changing any Luau source.
Source remains in modular Script/ModuleScript/LocalScript instances in Studio.
"""
from pathlib import Path
import argparse

parser = argparse.ArgumentParser()
parser.add_argument("--phase", choices=("1", "2"), default="2")
phase = parser.parse_args().phase

ROOT = Path(__file__).resolve().parents[1]


def quote(text):
    equals = "="
    while "]" + equals + "]" in text:
        equals += "="
    return "[" + equals + "[" + text + "]" + equals + "]"


lines = [
    '-- GENERATED: run in Studio Command Bar in EDIT mode, in a fresh Baseplate.',
    'assert(not game:GetService("RunService"):IsRunning(), "Stop play mode before installing")',
    'local function folder(parent, name)',
    ' local object = parent:FindFirstChild(name)',
    ' if not object then object = Instance.new("Folder"); object.Name = name; object.Parent = parent end',
    ' return object',
    'end',
    'local shared = folder(game:GetService("ReplicatedStorage"), "Dustfall")',
    'local server = folder(game:GetService("ServerScriptService"), "DustfallPrototypeScripts")',
    'local client = folder(game:GetService("StarterPlayer").StarterPlayerScripts, "DustfallPrototypeScripts")',
    'local function install(parent, class, name, source)',
    ' local old = parent:FindFirstChild(name); if old then old:Destroy() end',
    ' local object = Instance.new(class); object.Name = name; object.Source = source; object.Parent = parent',
    'end',
]
move_input = (ROOT / "src/moon/client/PlanetMoveInput.luau").read_text()
lines.append(f'install(client, "ModuleScript", "PlanetMoveInput", {quote(move_input)})')
for directory, parent in [("shared", "shared"), ("server", "server"), ("client", "client")]:
    for path in sorted((ROOT / "src" / directory).glob("*.luau")):
        name = path.stem
        kind = "ModuleScript"
        if name.endswith(".server"):
            name, kind = name.removesuffix(".server"), "Script"
        elif name.endswith(".client"):
            name, kind = name.removesuffix(".client"), "LocalScript"
        lines.append(f'install({parent}, "{kind}", "{name}", {quote(path.read_text())})')
lines.extend([
    '-- Remove only the two stock template objects, after the code is installed.',
    'for _, name in {"Baseplate", "SpawnLocation"} do',
    ' local object = workspace:FindFirstChild(name); if object then object:Destroy() end',
    'end',
    f'print("Dustfall Phase {phase} installed. Press Play; planets generate at runtime.")',
])
output = ROOT / "studio" / f"InstallPhase{phase}.luau"
output.parent.mkdir(exist_ok=True)
output.write_text("\n".join(lines) + "\n")
print(output)
