"""Offline preflight. Use --strict for a fully configured release candidate."""
import argparse
import json
from pathlib import Path
import re
import struct
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--luau-dir', type=Path, help='directory containing luau, defaults to PATH')
parser.add_argument('--strict', action='store_true', help='also fail on disabled offers, silent cues or missing owner setup')
parser.add_argument('--max-players', type=int, help='value observed in Studio or Creator Hub')
args = parser.parse_args()


def require(condition, message):
    if not condition:
        raise SystemExit('ERROR: ' + message)


def strings(value):
    if isinstance(value, dict):
        for child in value.values():
            yield from strings(child)
    elif isinstance(value, list):
        for child in value:
            yield from strings(child)
    elif isinstance(value, str):
        yield value


tree = json.loads((root / 'default.project.json').read_text())['tree']
require(tree['ServerScriptService']['AdminRuntime']['$path'] == 'src/admin/server',
        'AdminConfig must remain server-only')
for service, node in tree.items():
    if service != 'ServerScriptService':
        for mapping in strings(node):
            if mapping.startswith('src'):
                path = (root / mapping).resolve()
                admin = root / 'src/admin/server'
                require(not admin.is_relative_to(path) and not path.is_relative_to(admin),
                        f'Admin runtime exposed in {service}')
require(tree['ServerStorage'].get('$ignoreUnknownInstances'), 'Rojo could remove imported templates')
require(args.max_players in (None, 1), 'set Max Players to 1 before release')

for entry in ['StudioWalk.server','StudioWalk.client']:
    folder = 'server' if entry.endswith('.server') else 'client'
    source = (root / 'src/moon' / folder / (entry+'.luau')).read_text()
    require(source.lstrip().startswith('if not game:GetService("RunService"):IsStudio() then return end'),
            f'{entry} missing Studio gate')
print('Studio gate present on tuning and asset inspection entry points')
assets = root / 'assets'
files = set()
for manifest in assets.rglob('*.json'):
    if 'manifest' in manifest.name.lower():
        files.update(s for s in strings(json.loads(manifest.read_text()))
                     if s.startswith('assets/') and s.lower().endswith(('.glb', '.png', '.jpg', '.wav')))
guide = (root / 'release/ASSET_IMPORT_CHECKLIST.md').read_text()
files.update(re.findall(r'((?:assets|studio)/[\w./-]+\.(?:glb|luau|wav))', guide))
for item in sorted(files):
    path = (root / item).resolve()
    require(path.is_relative_to(root) and path.is_file() and path.stat().st_size > 0, 'missing ' + item)
    if item.endswith('.glb'):
        with path.open('rb') as stream:
            require(stream.read(12) == struct.pack('<4sII', b'glTF', 2, path.stat().st_size),
                    'invalid GLB header ' + item)
for path in assets.rglob('*GameReady.glb'):
    require(path.relative_to(root).as_posix() in files, 'unreferenced export ' + str(path))
cues = json.loads((assets / 'audio/AUDIO_MANIFEST.json').read_text())['assets']
names = [entry['name'] for entry in cues]
require(names and len(set(names)) == len(names), 'missing or duplicate audio entries')
for entry in cues:
    require(entry['upload'] in files and entry['master'] in files, 'invalid audio paths ' + entry['name'])
print(f'Checked {len(files)} local references, including {len(names)} audio pairs', flush=True)

# Run the shipped configuration tables, including computed equipment IDs.
# These constructor doubles only stand in for unused transforms and colors.
parts = ['''
local modules={}
local script={Parent=setmetatable({}, {__index=function(_,name) return name end})}
local game={GetService=function() return {DustfallVacuum=script.Parent} end}
local function require(name) return assert(modules[name],name) end
local Vector3={new=function() return 1 end,zero=0}
local Color3={fromRGB=Vector3.new}
local CFrame={new=Vector3.new,Angles=Vector3.new}
''']
for folder, modules in {
    'vacuum/shared': ['EconomyConfig', 'MonetizationConfig', 'CosmeticDefinitions', 'ProgressionUnlocks',
                      'EquipmentDefinitions', 'MissionDefinitions', 'VacuumConfig'],
    'vacuum/server': ['CosmeticPassConfig'],
    'admin/server': ['AdminConfig', 'AdminAuthorization'],
    'moon/shared': ['AudioConfig'],
    'moon/client': ['AmbientMusic'],
    'base/shared': ['BaseConfig', 'RobotDefinitions'],
}.items():
    for module in modules:
        source = (root / 'src' / folder / (module + '.luau')).read_text()
        parts.append(f'modules.{module}=(function()\n{source}\nend)()')
parts.append('local cueNames={' + ','.join(map(json.dumps, names)) + '}')
parts.append('local strict=' + str(args.strict).lower())
parts.append((root / 'tools/release_config.luau').read_text())
with tempfile.TemporaryDirectory() as temp:
    program = Path(temp) / 'preflight.luau'
    program.write_text('\n'.join(parts))
    binary = str(args.luau_dir / 'luau') if args.luau_dir else 'luau'
    result = subprocess.run([binary, str(program)])
    if result.returncode:
        raise SystemExit(result.returncode)
if args.max_players is None:
    print('MANUAL: verify game.Players.MaxPlayers == 1, then pass --max-players 1')
    require(not args.strict, 'Max Players was not supplied')
print('MANUAL: use Studio F6 > Assets for installed models and startup failures. Check media permissions, mesh APIs and isolated Studio API access.')
print('PASS: offline configuration checks. Uploads, permissions and live server settings require Studio.')
