"""Run six sustained production brush workloads. Accepts --luau-dir like check_gameplay."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
bootstrap = (root / "tools/check_gameplay.py").read_text().split("parts.append(r'''\nlocal a,rootA,healthA", 1)[0]
exec(compile(bootstrap, str(root / "tools/check_gameplay.py"), "exec"))
parts.append((root / "tests/dust_stress.spec.luau").read_text())
with tempfile.TemporaryDirectory() as temp:
    program = Path(temp) / "stress.luau"
    program.write_text("\n".join(parts))
    subprocess.run([str(args.luau_dir / "luau"), str(program)], check=True)
