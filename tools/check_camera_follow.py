"""Run the production camera against controlled orbit, obstacle and input samples."""
import argparse
import ast
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", type=Path, required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
tree = ast.parse((root / "tools/check_moon.py").read_text())
prefix = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
              and any(isinstance(t, ast.Name) and t.id == 'prefix' for t in n.targets))
parts = [prefix, (root / 'tools/gameplay_runtime.luau').read_text()]
for path in ['shared/PlanetConfig', 'shared/PlanetSurfaceUtilities', 'client/PlanetCameraController']:
    code = (root / 'src/moon' / (path + '.luau')).read_text()
    if path.startswith('client/'):
        parts.append('modules.ClientPreferences={get=function() return 1 end}')
    parts.append(f'modules.{Path(path).name}=(function()\n{code}\nend)()')
parts.append((root / 'tests/camera_follow.spec.luau').read_text())
bridge = (root / 'src/moon/client/PlanetAvatarAnimation.client.luau').read_text()
parts.append("local function runAvatar(script)\n"+bridge+"\nend")
parts.append((root / 'tests/shared_gait.spec.luau').read_text())
with tempfile.TemporaryDirectory() as directory:
    program = Path(directory) / 'camera.luau'
    program.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(program)],check=True)
