"""Exercise production profile and restoration code using the persistence suite's service doubles.

Usage: python3 tools/check_profile_stress.py --luau-dir /path/to/luau
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
setup = (root / "tools/check_persistence.py").read_text().split("parts.append(r'''", 1)[0]
exec(compile(setup, str(root / "tools/check_persistence.py"), "exec"))
parts.insert(0, "local benchClock=os.clock")
parts.append((root / "tests/profile_stress.spec.luau").read_text())
with tempfile.TemporaryDirectory() as temp:
    program = Path(temp) / "profile_stress.luau"
    program.write_text("\n".join(parts))
    subprocess.run([str(args.luau_dir / "luau"), str(program)], check=True)
