# Project Dustfall

A Roblox Luau game.

## Cartoon Moon asset

The Roblox-ready model is `assets/Dustfall_CartoonMoon_GameReady.glb`.

In Roblox Studio, open the 3D Importer, import that GLB, set the resulting
`MeshPart` to `Anchored = true`, and initially position its center at
`(0, 0, 0)`. The Moon is approximately 220 studs in diameter and its smooth
buildable cap points toward +Y. Cleanable dust should be implemented as a
separate layer rather than baked into the Moon texture.

To regenerate all Moon assets:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements-moon.txt
.venv/bin/python rebuild_moon.py
```
