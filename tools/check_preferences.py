"""Run settings and snapshot callbacks with simulated remotes. Requires --luau-dir."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
setup = (root / 'tools/check_persistence.py').read_text().split("parts.append(r'''", 1)[0]
exec(compile(setup, str(root / 'tools/check_persistence.py'), 'exec'))
module('moon/shared','SettingsModel')
parts.append(r'''
local newInstance=Instance.new
Instance.new=function(class)
 local value=newInstance(class)
 if class=="BindableEvent" then
  value.Event=signal()
  function value:Fire(...) self.Event:Fire(...) end
 end
 return value
end
''')
module('moon/client','ClientPreferences')
entry('dust/server','DustLayer.server')
entry('vacuum/server','Vacuum.server')
parts.append((root/'tests/preferences.spec.luau').read_text())
with tempfile.TemporaryDirectory() as temp:
    program=Path(temp)/'preferences.luau'
    program.write_text('\n'.join(parts))
    subprocess.run([str(args.luau_dir/'luau'),str(program)],check=True)
