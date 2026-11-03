# Project Dustfall

A Roblox Luau game.

## Phase 2 cleaning prototype

Use [the Phase 2 installation and test guide](docs/PHASE2.md) and
`studio/InstallPhase2.luau` for the current complete prototype. It adds starter
dust, a free handheld vacuum, a storage/Credits HUD and a test selling station
to the existing Phase 1 movement scene. The older Phase 1 installer remains
available as a movement-only snapshot. Studio playtesting is required.

## Phase 1 prototype

Start with [the Studio installation and playtest guide](docs/PHASE1.md).
Paste `studio/InstallPhase1.luau` into Studio's Command Bar in Edit mode in a
fresh Baseplate, then press Play. It installs modular scripts and generates two
spherical test worlds with radial movement, a local-up camera and charged jumps.
Studio playtest validation is still required before advancing to Phase 2.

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
