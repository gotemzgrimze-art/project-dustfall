# Phase 1 verification — 2026-11-04

Decision: **CODE COMPLETE — GAMEPLAY UNVERIFIED**.

The repository and built Rojo place were inspected. No Roblox Studio executable,
running Studio process or Roblox testing connector was available. No in-engine
gameplay, screenshots, native collision or performance results are claimed.
The math tests run actual project modules with explicitly limited test doubles.

| Feature | Method | Result | Findings / fixes |
| --- | --- | --- | --- |
| Single large Moon / central coordinates | Active Rojo mapping, config and build audit | PASS | Radius=600, central Center; old prototypes excluded. Built place has only server Moon and client Moon entry scripts. |
| Luau syntax | Official Luau 0.745 compiler, all 15 active files and both Studio scripts | PASS | No compilation errors. |
| Standalone Luau analyzer | Raw luau-analyze | FAIL | Exit 1: 197 diagnostics for missing Roblox globals/types. These are environment limitations, not established game defects. |
| Additional standalone lint/type findings | Explicit classification of raw analyzer diagnostics | PASS | No other diagnostics after the region fix. No globals were replaced with any to conceal diagnostics. |
| Full Roblox-aware type/API analysis | Studio analyzer | NOT TESTED | Standalone CLI lacks engine definitions; no Studio access. Controller APIs checked against official Roblox documentation. |
| Rojo project build | Official Rojo 7.7.1 build to rbxlx | PASS | Source-only place builds successfully. |
| Five zones | 12,000 directions, connected-component test on wrapped grid | PASS | Five distinct configured materials/colors; sampled shares 18.5%, 19.1%, 18.8%, 18.3%, 25.2%. |
| Starter/Dark Side coordinates | Rotated SpawnDirection regression test | PASS | Found global-Y region anchors. Fixed PlanetRegionGenerator to rotate them with the configured starter direction. |
| Craters and contours | Actual procedural modules, 300 profiles, height/slope samples | PASS | Recessed profiles; sampled radii 583.56–619.05; max sampled slope 27.69°. Not exhaustive voxel traversal. |
| Determinism | Reconstruct actual crater module and compare directions/depths and 100 height samples | PASS | Identical outputs for unchanged seed/config. |
| Radial gravity / tangent movement math | Six axes, 500 arbitrary positions, translated center | PASS | Acceleration always inward at configured 70 studs/s²; tangent vectors orthogonal to local up. |
| Normal jump math | Integrate actual gravity module at all six axes | PASS | Outward initial 28 stud/s velocity, inward acceleration, return; 5–6 stud measured mathematical apex. Native character landing not simulated. |
| Spawn placement | Actual Spawn.place with analytic hit and rigid-frame test doubles, eight directions, translated center and nonzero model pivot | PASS | Surface-relative position, aligned up, cleared velocities. Actual Terrain ray intersections not verified. |
| Camera orientation math | Actual Camera.step through 1,201 positions on a full polar loop using rigid-frame test doubles | PASS | Finite orthonormal frames; no mathematical pole inversion. Native obstruction/rendering not simulated. |
| Terrain writer / collision data configuration | Actual generator at reduced radius with fake engine IO | PASS | 53 aligned chunks, valid array sizes/occupancies, 11,312 fractional cells, cache reuse. Major geometry uses native terrain rather than an independent smooth collider. |
| Rock configuration | Actual decoration construction with fake instances | PASS | Eight test rocks created; anchored, CanCollide/CanTouch/CanQuery=false. |
| Lighting configuration / sky preservation | Source audit | PASS | Ambient illumination for both hemispheres; retained shadows; no writes to existing six skybox textures. Guarded LightingStyle write. |
| Actual lighting/readability and original place appearance | Engine rendering | NOT TESTED | Cannot inspect the user's live Studio place or judge visibility from settings alone. |
| Walking, underside traversal, jump/landing stability | Roblox character controllers | NOT TESTED | Native ControllerManager, terrain contact and avatar behavior need engine tests. |
| Camera clipping, mobile controls, multiplayer and performance | In-engine playtests | NOT TESTED | No Studio workflow available here. Full-size native generation timing/memory not measured. |
| Building collision | Not in current Phase 1 | NOT TESTED | Buildings are intentionally absent; no new building system added. |

## Changes

- `src/moon/shared/PlanetRegionGenerator.luau`: rotate geographical anchors with
  SpawnDirection; fixes the verified global-axis dependency and unused Config import.
- `src/moon/shared/PlanetConfig.luau`: GenerationVersion=2 invalidates old bakes
  that may contain incorrectly oriented regions. Rebake after synchronizing.
- `tools/check_moon.py`: additional arbitrary-vector, determinism, spawn, camera,
  rotated-zone and rock-property tests; optional built-place entry-point audit.
- `tools/analyze_moon.py`: reproducible raw-analysis reporting with an explicit
  distinction between missing engine definitions and unexpected diagnostics.
- `studio/InstallLargeMoon.luau`: regenerated from the corrected source.

No dust, tools, shops, other planets, automation or economy work was performed.

## Reproduce

```bash
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-verified.rbxlx
python3 tools/check_moon.py --luau-dir /path/to/luau --place /tmp/dustfall-verified.rbxlx
python3 tools/analyze_moon.py --luau-dir /path/to/luau
luau-compile --null studio/InstallLargeMoon.luau studio/BakeMoon.luau
```

The analyzer helper reports the raw analyzer's nonzero result and missing-engine
diagnostics; its PASS refers only to absence of additional standalone findings.
It does not provide a full Roblox-aware typecheck.

## Remaining acceptance work

Use the Studio checklist in `docs/LARGE_MOON.md` when engine access becomes
available. Native controller stability, repeated landing, crater collision,
extreme avatar scales, multiplayer latency, camera obstruction, both-hemisphere
readability and full-size terrain performance remain material risks. Animation
integration is still limited. Keep an eye on RecoveryCount/Output: repeated
emergency recovery is a failed movement test, not a substitute for stable gravity.

Mathematical and test-double results do not make Phase 1 fully tested or finished.
