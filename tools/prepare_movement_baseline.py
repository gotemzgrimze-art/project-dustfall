"""Build an isolated copy of the original Rojo source with matching F7 instruments."""
import argparse
import io
from pathlib import Path
import subprocess
import zipfile

BASE = "96416e688be0e7fb13e46da31841010ab577c21d"
root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("destination", type=Path, help="new folder outside this checkout")
out = parser.parse_args().destination.resolve()
if out.is_relative_to(root) or out.exists():
    parser.error("Choose a new directory outside the project")
archive = subprocess.check_output(
    ["git", "archive", "--format=zip", BASE, "default.project.json", "src"], cwd=root)
out.mkdir()
with zipfile.ZipFile(io.BytesIO(archive)) as files:
    files.extractall(out)

diag = Path("src/moon/client/PlanetDiagnostics.client.luau")
(out / diag).write_bytes((root / diag).read_bytes())


def instrument(side, marker, observation):
    path = out / "src/moon" / side / "PlanetMovementController.luau"
    text = path.read_text()
    if text.count(marker) != 1:
        raise RuntimeError("Unexpected baseline " + str(path))
    path.write_text(text.replace(marker, observation + "\n" + marker))


instrument("client", "\t\tlocal wasMoving=lastMovement.Magnitude>0",
           '\t\tif studio and moving~=(lastMovement.Magnitude>0) then root:SetAttribute("StudioMoveHeld",moving) end')
instrument("client", "\t\tfocused,jumpHeld=false,false",
           '\t\tif studio and diagnosedRoot then diagnosedRoot:SetAttribute("StudioMoveHeld",false) end')
instrument("server", "\t\tif studio and now>=(state.diagnosticAt or 0) then",
           '''		if studio and state.grounded~=wasGrounded then
			state.contactChanges=(state.contactChanges or 0)+1
			root:SetAttribute("StudioContactChanges",state.contactChanges)
		end''')
print(f"Studio baseline {BASE} with F7 observations only in {out}")
