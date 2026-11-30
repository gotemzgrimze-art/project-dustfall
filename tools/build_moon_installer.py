"""Optional offline installer for the active large-Moon Rojo source only."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def quote(text):
    marks = "="
    while "]" + marks + "]" in text:
        marks += "="
    return "[" + marks + "[" + text + "]" + marks + "]"


lines = [
    '-- Generated from src/moon. Run in Studio Command Bar in EDIT mode.',
    'assert(not game:GetService("RunService"):IsRunning(), "Stop Play first")',
    'local baseplate=workspace:FindFirstChild("Baseplate")',
    'if baseplate then baseplate:Destroy() end',
    'local function folder(parent,name)',
    ' local object=parent:FindFirstChild(name)',
    ' if not object then object=Instance.new("Folder"); object.Name=name; object.Parent=parent end',
    ' return object',
    'end',
    'local server=game:GetService("ServerScriptService")',
    'local client=game:GetService("StarterPlayer").StarterPlayerScripts',
    'for _, container in {server,client} do',
    ' for _, name in {"Movement","Cleaning","SpaceEnvironment","VacuumController","CleaningHUD","DustfallPrototypeScripts"} do',
    '  local old=container:FindFirstChild(name)',
    '  if old then',
    '   if old:IsA("BaseScript") then old.Enabled=false end',
    '   for _, child in old:GetDescendants() do if child:IsA("BaseScript") then child.Enabled=false end end',
    '  end',
    ' end',
    'end',
    'local shared=folder(game:GetService("ReplicatedStorage"),"DustfallMoon")',
    'server=folder(server,"MoonRuntime")',
    'client=folder(client,"MoonRuntime")',
    'local function install(parent,class,name,source)',
    ' local old=parent:FindFirstChild(name); if old then old:Destroy() end',
    ' local object=Instance.new(class); object.Name=name; object.Source=source; object.Parent=parent',
    'end',
]
for directory, parent in [("shared", "shared"), ("server", "server"), ("client", "client")]:
    for path in sorted((ROOT / "src/moon" / directory).glob("*.luau")):
        name = path.stem
        kind = "ModuleScript"
        if name.endswith(".server"):
            name, kind = name.removesuffix(".server"), "Script"
        elif name.endswith(".client"):
            name, kind = name.removesuffix(".client"), "LocalScript"
        lines.append(f'install({parent},"{kind}","{name}",{quote(path.read_text())})')
lines.extend([
    'local dustshared=folder(game:GetService("ReplicatedStorage"),"DustfallDust")',
    'local dustserver=folder(game:GetService("ServerScriptService"),"DustRuntime")',
    'local dustclient=folder(game:GetService("StarterPlayer").StarterPlayerScripts,"DustRuntime")',
])
for directory, parent in [("shared", "dustshared"), ("server", "dustserver"), ("client", "dustclient")]:
    for path in sorted((ROOT / "src/dust" / directory).glob("*.luau")):
        name, kind = path.stem, "ModuleScript"
        if name.endswith(".server"):
            name, kind = name.removesuffix(".server"), "Script"
        elif name.endswith(".client"):
            name, kind = name.removesuffix(".client"), "LocalScript"
        lines.append(f'install({parent},"{kind}","{name}",{quote(path.read_text())})')
lines.extend([
    'local vacuumshared=folder(game:GetService("ReplicatedStorage"),"DustfallVacuum")',
    'local vacuumserver=folder(game:GetService("ServerScriptService"),"VacuumRuntime")',
    'local vacuumclient=folder(game:GetService("StarterPlayer").StarterPlayerScripts,"VacuumRuntime")',
])
for directory,parent in [("shared","vacuumshared"),("server","vacuumserver"),("client","vacuumclient")]:
    for path in sorted((ROOT/"src/vacuum"/directory).glob("*.luau")):
        name,kind=path.stem,"ModuleScript"
        if name.endswith(".server"):
            name,kind=name.removesuffix(".server"),"Script"
        elif name.endswith(".client"):
            name,kind=name.removesuffix(".client"),"LocalScript"
        lines.append(f'install({parent},"{kind}","{name}",{quote(path.read_text())})')
lines.extend([
    'local baseshared=folder(game:GetService("ReplicatedStorage"),"DustfallBase")',
    'local baseserver=folder(game:GetService("ServerScriptService"),"BaseRuntime")',
    'local baseclient=folder(game:GetService("StarterPlayer").StarterPlayerScripts,"BaseRuntime")',
])
for directory,parent in [("shared","baseshared"),("server","baseserver"),("client","baseclient")]:
    for path in sorted((ROOT/"src/base"/directory).glob("*.luau")):
        name,kind=path.stem,"ModuleScript"
        if name.endswith(".server"):
            name,kind=name.removesuffix(".server"),"Script"
        elif name.endswith(".client"):
            name,kind=name.removesuffix(".client"),"LocalScript"
        lines.append(f'install({parent},"{kind}","{name}",{quote(path.read_text())})')
lines.append('print("Moon, dust, equipment, Coins, base, storefront, Lunar Contracts, player progression and the Robot Garage/R1 installed. Configure real Marketplace IDs before enabling purchases. BakeMoon is optional.")')
output = ROOT / "studio/InstallLargeMoon.luau"
output.write_text("\n".join(lines) + "\n")
print(output)
