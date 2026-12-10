"""Exercise equipment recovery through the real services and a faulting DataStore double.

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
parts.append((root / 'tests/equipment_session.spec.luau').read_text())
with tempfile.TemporaryDirectory(prefix='dustfall-equipment-session-') as directory:
    harness = Path(directory) / 'check.luau'
    harness.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir / 'luau'), str(harness)], check=True)
