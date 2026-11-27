"""Report standalone Luau lint separately from missing Roblox engine definitions.

This does not substitute globals with any or claim complete Roblox type checking.
"""
import argparse
from collections import Counter
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", type=Path, required=True)
parser.add_argument("--include-dust", action="store_true")
parser.add_argument("--include-vacuum", action="store_true")
parser.add_argument("--include-base", action="store_true")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
sources = sorted((root / "src/moon").rglob("*.luau"))
if args.include_dust:
    sources += sorted((root / "src/dust").rglob("*.luau"))
if args.include_vacuum:
    sources += sorted((root / "src/vacuum").rglob("*.luau"))
if args.include_base:
    sources += sorted((root / "src/base").rglob("*.luau"))
result = subprocess.run([str(args.luau_dir / "luau-analyze"), *map(str, sources)], capture_output=True, text=True)
known = {"game", "workspace", "script", "Vector3", "Color3", "CFrame", "Enum", "Instance", "RaycastParams", "Region3", "Random", "PhysicalProperties", "UDim", "UDim2", "task", "warn"}
known.update({"Content", "ColorSequence", "NumberSequence", "NumberRange"})
known.update({"ColorSequenceKeypoint", "NumberSequenceKeypoint", "Vector2", "UserSettings"})
known.add("TweenInfo")
missing = Counter()
unexpected = []
for line in (result.stdout + result.stderr).splitlines():
    if not line.strip():
        continue
    match = re.search(r"Unknown global '([^']+)'", line)
    if match and match[1] in known:
        missing[match[1]] += 1
    elif "UnknownType: Unknown type 'Vector3'" in line or "UnknownType: Unknown type 'DateTime'" in line:
        missing["Roblox engine type"] += 1
    else:
        unexpected.append(line)
print(f"Raw luau-analyze exit: {result.returncode}; missing-Roblox-definition diagnostics: {sum(missing.values())}")
print("Missing definitions:", ", ".join(sorted(missing)))
for line in unexpected:
    print(line)
if unexpected or (result.returncode and not missing):
    raise SystemExit(1)
print("PASS: no additional standalone lint/type diagnostics")
if missing:
    print("NOT TESTED: full Roblox-aware type/API analysis (engine definitions unavailable in this analyzer)")
