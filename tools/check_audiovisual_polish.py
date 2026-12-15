"""Focused asset and integration checks; native Roblox playback remains untested."""
import json
import re
from pathlib import Path
import wave

import numpy as np

root = Path(__file__).resolve().parents[1]
manifest = json.loads((root / "assets/audio/AUDIO_MANIFEST.json").read_text())
assets = manifest["assets"]
assert len(assets) == 30 and len({entry["name"] for entry in assets}) == 30
config = (root / "src/moon/shared/AudioConfig.luau").read_text()
for entry in assets:
    name = entry["name"]
    assert re.search(rf'\b{re.escape(name)}\s*=\s*"(?:rbxassetid://[1-9]\d*)?"',config), name
    for kind, rate in (("master", 48000), ("upload", 24000)):
        path = root / entry[kind]
        assert path.is_file() and path.stat().st_size > 1000, path
        with wave.open(str(path), "rb") as source:
            assert source.getframerate() == rate
            assert source.getnchannels() == 1 and source.getsampwidth() == 2
            samples = np.frombuffer(source.readframes(source.getnframes()), dtype="<i2")
        assert np.max(np.abs(samples.astype(np.int32))) <= 32767
        assert np.max(np.abs(samples.astype(np.int32))) > 2000
        if entry["loop"]:
            diff = np.max(np.abs(np.diff(samples.astype(np.int32))))
            seam = abs(int(samples[0]) - int(samples[-1]))
            assert seam <= diff * 1.4, (name, seam, diff)

vacuum = (root / "src/vacuum/client/Vacuum.client.luau").read_text()
dust = (root / "src/dust/client/DustLayer.client.luau").read_text()
theme = (root / "src/moon/client/LiquidGlassTheme.luau").read_text()
events = (root / "src/events/client/Events.client.luau").read_text()
construction = (root / "src/base/server/ConstructionAnimationController.luau").read_text()
assert "VacuumNozzleGlow" in vacuum and "nozzleLight:Destroy()" in vacuum
assert "model.emitter.Enabled=false" in vacuum and "model.sound:Stop()" in vacuum
assert "ConfirmedDustFragment" in dust and "Renderer.changes" in dust and "emitted<limit" in dust
assert "setEffectsQuality" in theme and 'qualityName=="Low"' in theme
assert 'state.Phase=="ACTIVE"' in events and 'quality=="Low"' in events
assert 'AddItem(flash,1.3)' in construction and 'AddItem(dust,1.4)' in construction
assert "Award" not in (root / "src/moon/client/AudioFeedback.luau").read_text()
print("PASS: 30 original mono sounds in master/upload forms, seamless loops, upload IDs intentionally unset")
print("PASS: bounded confirmed-dust visuals, vacuum cleanup, quality policy, event and assembly cleanup hooks")
print("NOT TESTED: Roblox playback, visual quality, Studio FPS, mobile safe areas")
