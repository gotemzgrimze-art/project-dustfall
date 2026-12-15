# Large Moon: setup and acceptance tests

## Findings and changes

The old code created two smooth 110-stud spheres. Holding Space past 0.3 seconds
changed a normal jump into a 65–95 stud/second launch, while gravity weakened at
altitude. Its fixed-length ground ray and custom support spring were additional
stability risks. Lighting combined low ambient values, negative exposure and a
dark grade. These are code findings; the reported Studio failures were not
directly reproduced in this environment.

The new active project loads only `src/moon`, preserving older source separately.
One native smooth-terrain Moon replaces both spheres. Gravity is constant and
inward in every movement state. Space triggers a normal jump on press, once,
without charging. Native GroundController/AirController replace the support spring
and AlignOrientation. A manual sensor supplies planetary terrain contacts, avoiding
the default world-down sensor. Slope movement is projected onto the actual ground
normal. Humanoid automatic physics evaluation and autorotation are disabled.

## Rojo setup

1. Back up your Studio place and stop Play. Generation replaces terrain inside
   the voxel-aligned cube enclosing the Moon and its previously recorded bounds.
   It does not clear the entire Terrain. Five lunar material colors apply globally.
2. Run `rojo serve default.project.json` from the repository, connect the free
   Rojo plugin and synchronize in Edit mode.
3. In Explorer, the active locations must match the table below. Disable old
   `Movement`, `Cleaning`, `SpaceEnvironment`, `VacuumController`, `CleaningHUD`
   entry points and `DustfallPrototypeScripts` folders if any remain unmanaged.
   The new entry points also disable those exact legacy names as a safeguard.
   Do not run previous Phase 1/2 installers over this revision.
4. Remove any manually imported small Moon visual. Arbitrary imported models
   cannot be identified safely by the generator. The old GLBs are not imported.
5. Prefer baking terrain in Edit mode, saving the place, then pressing Play.

| Studio location | Repository directory |
| --- | --- |
| ReplicatedStorage/DustfallMoon | src/moon/shared |
| ServerScriptService/MoonRuntime | src/moon/server |
| StarterPlayer/StarterPlayerScripts/MoonRuntime | src/moon/client |

Use the [pinned Rojo procedure](../release/NEXT_STUDIO_PLAYTEST.md). The offline installers are historical snapshots.

## Bake and run

After syncing, paste the complete `studio/BakeMoon.luau` into Studio's Command
Bar in **Edit mode**. Wait for `Dustfall Moon ready` in Output, then save the place.
Do not start Play during a bake. First generation may take several minutes and
yields frequently. No Blender, mesh import, uploaded assets or paid plugins are
required. `rojo build default.project.json -o Dustfall.rbxlx` builds source only;
the resulting place still needs baking or runtime generation.

`Workspace.Terrain` holds the collision/visual surface; native terrain cannot be
parented inside a planet Model. `Workspace.DustfallMoonWorld` holds rocks and
metadata. Inspect Ready, Progress, GenerationSeconds and WrittenChunks attributes.
The Model and Terrain store matching generation signatures. Play reuses a valid
bake; otherwise it generates before loading characters, with a progress HUD.

The bake uses fresh cloned dependencies to avoid stale Edit-mode require caches.
Radius, center, seed, crater counts and cap/bounds changes invalidate its signature.
When changing procedural algorithms or region geography, increment
PlanetConfig.GenerationVersion and rebake. Palette changes apply without a rebuild.
After manual terrain edits/clears, increment the version and rebake as needed;
the signature does not detect manual edits. Generated bounds are owned by this
workflow, so back up any hand-authored terrain inside them.

## Configuration and modules

`PlanetConfig` defines radius 600, configurable center/seed, starter direction,
terrain/chunk settings, gravity 70, speed 24, jump velocity 28, camera and diagnostics.
No active system depends on the old 110-stud radius. Very small radii need retuning
because native terrain resolution remains 4 studs.

- Shared: PlanetSurfaceUtilities, PlanetRegionGenerator, CraterGenerator and
  PlanetHeight define the planetary coordinate system and deterministic surface.
- Server: PlanetGenerator writes terrain and scenery; PlanetLighting applies
  PlanetLightingConfig; PlanetSpawnService places characters using real terrain
  rays; PlanetGravityController applies radial forces; PlanetMovementController
  coordinates native controllers. Moon.server is the single server entry point.
- Client: PlanetCameraController transports a local-up camera with obstruction
  checks; PlanetMovementController handles input; Moon.client starts them and
  shows a compact region/grounded HUD.

See `default.project.json` for the full list of runtime mappings.

## Generated Moon

There are 16 major, 64 medium and 220 small crater profiles with recessed bowls,
raised rims, smooth transitions and deterministic spacing. Major crater radii
are roughly 51–93 studs. Highlands, hills and small surface variation modify actual
voxel occupancy, so visuals and collision share the same shape. The protected
starter cap extends roughly 114 studs from the pole.

The generator fills a spherical core and writes bounded 24×24×24 voxel chunks
around it. Native terrain supplies rendering LOD and material texture. Up to 320
rock placement samples are filtered by region; these small decorations are anchored
and noncolliding. Large hills and crater walls are collidable terrain.

Region definitions include name, progression level, directional anchor, area bias,
palette/material, roughness, crater density and rock density. Smooth noise warps
their boundaries. Native terrain permits one material per voxel, so boundaries
blend with coherent small material patches across a broad transition; this is not
custom per-vertex texture painting. Sampled area shares are about 18.5%, 19.1%,
18.8%, 18.3% and 25.2%. The Dark Side anchors opposite the starter hemisphere.

## Gravity, camera and lighting details

Global gravity is zero; VectorForce applies constant center-directed acceleration
every simulation step. Native controllers use smoothed radial UpDirection and
terrain-raycast contacts. Root collision remains enabled; limbs/accessories do not
compete with the controller. R6 and R15 offsets are computed from rig dimensions.
If the center ray loses support during walking, opposing footprint probes check for a consistent floor. The jump impulse uses radial up. With acceleration 52 and launch speed 23.1, the ideal level-ground apex is 5.13 studs and flight time is 0.888 seconds. See the [native comparison protocol](../release/LOCOMOTION_COMPARISON.md).

Spawning waits for terrain, raycasts inward from outside the Moon, aligns the
root, clears residual velocity and places it slightly above the hit. A hidden,
noncolliding spawn reference gives the engine a safe initial location. The default
Baseplate, SpawnLocation and known old generated scene are removed on startup.
The global kill plane is below the entire sphere.

The camera supports right-drag, wheel zoom, gamepad and touch, and checks terrain
obstruction along the requested viewing axis after smoothing the focus. Increased ambient illumination keeps both
hemispheres readable while retaining directional shadows. Existing Sky and all
six skybox textures are preserved; the previous star setup is created only if no
Sky exists. LightingStyle=Soft is attempted with a guarded write; use Studio's
Properties panel if your engine reports a restricted write.

Server-owned simulation preserves positional authority. The avatar bridge selects compatible locomotion clips and keeps a shared walk/run cycle in phase. Measure latency and foot contact in Studio.
All geology is static. Future loose props need their own radial-gravity registration;
arbitrary dropped physics objects are not yet supported.

Deep penetration or extreme altitude triggers emergency recovery with an Output
warning and root RecoveryCount attribute. Repeated recovery is a failed stability
test, not successful normal walking.

## Repository validation

```bash
python3 tools/build_moon_installer.py
python3 tools/check_moon.py --luau-dir /path/to/luau/binaries
rojo build default.project.json -o /tmp/dustfall-large-moon.rbxlx
```

The checks compile active Luau, execute actual geometry/gravity modules with
vector test doubles, check region connectivity, sample 12,000 surface directions,
and verify ballistic return at six directions. The actual voxel writer also runs
at a reduced test radius with fake engine IO to verify array sizes, occupancies,
alignment and cache reuse. These are not Roblox rendering/collision tests.

Measured mathematical results: all 300 crater profiles placed; sampled radii
583.56–619.05 studs; maximum sampled slope 27.69°, below the controller's 48°
limit. Sampling does not prove every native voxel slope is traversable.

## Studio acceptance checklist — still unverified

Keep Output and Developer Console open. Start with default R15.

1. World: exactly one Moon, no extra planet, dust, vacuum, economy HUD or terminal.
   Orbit the baked scene in Edit mode to confirm the entire sphere and five regions.
2. Spawn/reset five times: no clipping, spinning or falling away. Exactly one
   PlanetLocomotion manager and RadialGravity force exist per character.
3. Lighting: confirm Sky textures are unchanged and both hemispheres are readable.
   Inspect crater shading and Dark Side navigation on low/high graphics settings.
4. Use Studio-only Start/+X/−X/+Z/−Z/Bottom checkpoint buttons to test walking,
   turning, stopping and ten jumps at each direction. These are diagnostic
   shortcuts; the server ignores checkpoint requests outside Studio.
5. Tap and hold Space separately. Both trigger one modest jump on press, return
   promptly and never charge/repeat. Test slopes, crater floors and the underside.
6. Walk a full great-circle route and return to start. Cross all five regions,
   multiple crater rims and hills. No persistent sliding, bouncing or recoveries.
7. Inspect crater collision: feet follow depressed interiors and raised rims.
   Check chunk seams and voxel edges. Record the position/seed of snags or holes.
8. Orbit/zoom while moving near poles and slopes. Reset and use checkpoints. No
   abrupt flips, excessive lag or terrain clipping.
9. Test 2–4 clients and simulated latency. Repeat spawn, jumping, reset, opposite
   hemisphere visibility and character interaction.
10. Repeat with R6/scaled avatars and mobile/gamepad. Unusual proportions may
    require additional ground-offset tuning.
11. Try Center=(140,-270,830) and Radius=720, rebake, then repeat top/bottom spawn
    and jump tests. Restore the intended production values afterward.
12. Record generation time, client/server frame time, memory and replication load.
    Confirm a saved matching bake skips generation. Test streaming behavior and
    mobile graphics before setting production performance budgets.

Set StudioDiagnostics=false after acceptance. Do not resume cleaning development
until movement and collision tests pass. Report the first Output error, rig, seed,
position and failed step. Studio was unavailable here: native collision, controller
stability, camera feel, visual quality and final performance remain unverified.
