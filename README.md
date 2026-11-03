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

## Night-space environment

`src/server/SpaceEnvironment.server.luau` configures a permanent starry night,
subtle blue ambient lighting, thin distance haze, color grading, and restrained
bloom. Roblox's decorative celestial bodies are disabled so they do not compete
with the playable Cartoon Moon.

The repository includes `default.project.json` for Rojo. Run `rojo serve` from
the repository and connect Roblox Studio with the Rojo plugin, or copy the
environment script into `ServerScriptService` manually.
