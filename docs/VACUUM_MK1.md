# Dustfall Handheld Lunar Vacuum MK1

> Persistence update: [current saving behavior](PERSISTENCE.md) supersedes any older session-only dust or three-second autosave descriptions below. Handheld dust and personal cleaned-cell masks now persist; routine saves are staggered around 60 seconds.


This delivers actual generated triangle meshes and an equippable cleaning Tool.
Native Roblox grip, IK, mesh display, multiplayer and gameplay still require
Studio acceptance. No imported/published mesh IDs or animation IDs are invented.

## What was generated and executed

`tools/build_vacuum.py` was executed using NumPy, trimesh and Pillow. The master
GLB contains **51,360 nondegenerate triangles in 84 editable mesh objects**.
The game GLB contains **9,632 triangles in ten material/animation groups**; the
largest group is 3,488 triangles. Both reload successfully in the mesh validator.

The original design includes spun motor housing, a lofted ergonomic grip and
trigger, real rear vent gaps, screw heads, panel/ring details, transparent tubular
chamber walls, a pleated filter, curved turbine blades, and a genuinely hollow
flared nozzle. Original Dustfall lettering has its own diffuse texture. This is
not a high-poly claim based on primitive Roblox Parts.

| File in assets/vacuum_mk1 | Contents |
| --- | --- |
| Dustfall_MK1_HighDetail.glb | Editable master with separate mechanical objects, smooth normals and materials |
| Dustfall_MK1_GameReady.glb | Ten groups, optimized for actual gameplay |
| Dustfall_MK1_Label.png | Original wordmark diffuse texture, also embedded in GLB |
| Dustfall_MK1_Preview.png | CPU render of actual game-model geometry, empty chamber |
| Dustfall_MK1_HighDetail_Preview.png | CPU render of actual master geometry |
| manifest.json | Measured triangle counts and generated/unavailable formats |

Blender was not installed in the environment. **FBX, .blend files and baked
normal maps were not generated.** The GLBs and procedural source are actual
artifacts, not instructions-only placeholders. Optional Blender conversion:

```bash
.venv/bin/python -m pip install -r requirements-vacuum.txt
.venv/bin/python tools/build_vacuum.py
blender --background --python tools/convert_vacuum_blender.py
```

The final command requires a separate Blender installation and was not executed
here. It imports each generated GLB and saves .blend and FBX files. FBX material
fidelity and conversion also need validation in Blender/Studio.

## Studio installation — choose the visual route

Synchronize `default.project.json` with Rojo in **Edit mode**. No Moon rebake is
required. The project adds DustfallVacuum shared modules, VacuumRuntime server
and client folders, and preserves user-imported ServerStorage assets.

### Recommended production route: import the actual game GLB

1. Import `assets/vacuum_mk1/Dustfall_MK1_GameReady.glb` through Studio's 3D Importer.
   Keep objects separate and retain their names. Do not import the master as the
   gameplay Tool. Standard importer controls may say glTF for the GLB format.
2. Select the imported Model in Explorer while still in Edit mode.
3. Run the complete `studio/PrepareVacuumImport.luau` in the Command Bar. It checks
   for all ten expected MeshParts, normalizes sizes/positions from generated data,
   and clones the template into `ServerStorage/DustfallAssets/VacuumMK1`.
4. Save the place. The script refuses to overwrite an existing template; rename
   that old template first when intentionally replacing it.
5. Remove the extra demonstration import from Workspace if desired. The template
   belongs in ServerStorage and is cloned into each issued Tool at runtime.
6. Play and inspect the assembled Tool before testing cleaning. If imported axes
   differ, correct the import orientation and repeat preparation. Verify the nozzle
   visually agrees with the Handle/VacuumNozzle attachment's forward direction.

These are real user-owned import results, not asset IDs created by this agent.
The game groups respect Roblox's documented per-mesh triangle limits:
[Roblox model specifications](https://create.roblox.com/docs/parts/models) and
[3D Importer](https://create.roblox.com/docs/studio/importer).

### Automatic runtime route

If no complete imported template exists, clients build the **same optimized mesh
triangles and normals** using EditableMesh. Enable Allow Mesh / Image APIs in
Experience Settings > Security, subject to Roblox's requirements. Ten component
sources are cached and reused across players' MeshParts to limit duplication.

Generated mesh data is split into component ModuleScripts below Studio's source
string limits; it is not one oversized code dump. A capability or allocation failure
switches to an explicitly named/logged primitive fallback. That fallback remains
functional but **does not meet the premium mesh appearance requirement**. Use the
imported GLB route for predictable production visuals, especially with several
players and the existing editable dust renderer sharing client memory budgets.

A small fallback device appears while actual runtime meshes load. Smooth mesh
creation and replacement are not claimed to have been visually verified here.
No optional API is assumed to be available merely because source compiles.

## Gameplay and controls

- Every spawn receives the free **Dustfall Handheld Lunar Vacuum MK1** in Backpack.
- Equip normally from the Roblox toolbar; hold the standard Tool activation input
  (left mouse or touch) to clean. Release, unequip, die or lose focus to stop.
- Radius: 2.5 studs measured from the authoritative nozzle. Rate: at most five
  one-unit cells/second. Capacity: 30; full storage stops suction.
- Use **Sell Dust** in the glass HUD or your constructed collector. Exactly one
  dust earns one Coin through the same persistent backend. The old R-discard
  shortcut has been removed. See [base and Coins setup](LUNAR_BASE.md).
- Studio F cleaning is an opt-in debugging shortcut, disabled by default. It
  bypasses storage; use the vacuum when checking rate/capacity and selling.

The existing Liquid Glass HUD reads actual server Dust/DustCapacity attributes
and the equipped Tool name. Its storage meter now has real inventory data and
turns orange at full capacity. Coins reflect confirmed saved transactions.

## Animation, grip and physics

The imported Tool uses massless, unanchored, noncolliding MeshParts attached to
an invisible Handle. Moving parts have named Motor6Ds. Runtime meshes and temporary
fallbacks are client-only anchored visuals without constraints to the character,
and cannot anchor the player's physics assembly. All visuals have collision,
touch and query disabled.

The grip target is relative to HumanoidRootPart, including a modest downward
nozzle tilt. Server grip placement and R15 hand IK use this same local frame,
so the device follows orientation around the spherical Moon. R6 uses a restored
shoulder-pose adjustment. Tool posing does not set global up, root velocity,
planetary gravity or camera properties. R15/R6 comfort and scaling need Studio tests.

Turbine speed ramps while suction is active, the trigger presses/retracts, and
the chamber's single fill mesh rises smoothly from its bottom as actual inventory
increases. At 30/30, dust covers most of the chamber while the upper filter/turbine
remain visible. There are no hundreds of physical dust particles inside the Tool.

Small nozzle particles supplement the existing collected-cell puffs. Status
indicators use restrained cyan Neon. No unlicensed or invented sound ID is used;
set VacuumConfig.SuctionSoundId only to an authorized asset if audio is wanted.

## Server authority and integration

The client sends only hold/stop intent. The server checks the exact issued
Tool, its equipped Character, alive Humanoid, nozzle/root distance, current capacity,
intent timeout, timing budget, nozzle-forward direction and native terrain sightline.
Clients cannot supply target cells, resource amounts or inventory values.

The existing DustService remains the single resource ledger. Its added subscribe
hook broadcasts successful removals from both the vacuum and existing debug cleaner
through the same DustChanges event. An optional eligibility predicate applies the
nozzle's strict range and occlusion checks before removal. No-yield resource and
inventory updates ensure a cell is credited once. Collection credit is capped at
one accrued unit, preventing bursts after lag or remote spam.

Inventory survives character resets in the same server and resets when leaving.
Coins and construction now persist through the shared player profile; stored dust
remains session-only. There is no battery drain or equipment shop. The current
Moon is shared, with separate owner-restricted base plots.

## Source layout

| Studio location | Repository files |
| --- | --- |
| ReplicatedStorage/DustfallVacuum | src/vacuum/shared/VacuumConfig, CollectionBudget, MK1Geometry index and ten generated component modules |
| ServerScriptService/VacuumRuntime | src/vacuum/server/Vacuum, VacuumModel, VacuumInventory |
| StarterPlayerScripts/VacuumRuntime | src/vacuum/client/Vacuum, VacuumVisuals |

The server waits for the existing dust initialization. New VacuumIntent lives
under DustfallVacuum. Geometry, camera, Moon movement, lighting and dust rendering
algorithms are unchanged. The optional full installer is regenerated, but Rojo
is recommended rather than pasting its increasingly large generated source.

## Verification

```bash
.venv/bin/python tools/check_vacuum_assets.py
python3 tools/check_vacuum.py --luau-dir /path/to/luau
python3 tools/check_dust.py --luau-dir /path/to/luau
python3 tools/check_ui.py --luau-dir /path/to/luau
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-mk1.rbxlx
python3 tools/check_moon.py --luau-dir /path/to/luau --place /tmp/dustfall-mk1.rbxlx
```

Asset checks reload both GLBs, verify real/nondegenerate triangle counts,
transparent material, wordmark texture and the open nozzle aperture. Luau checks
exercise actual inventory/budget modules and nozzle-frame mathematics across six
axes and arbitrary orientations. Existing dust tests check filter rejection and
one broadcast per successful transaction. Compilation/build checks do not execute
Roblox Tool, IK, animation, imported materials or native collision.

## Required Studio acceptance — not yet executed

1. Spawn/reset repeatedly: exactly one free Tool, inventory retained on reset,
   no duplicate visuals, events or sounds, and no errors in Output.
2. Equip imported meshes first, then test runtime mesh creation separately.
   Check size/orientation, chamber transparency, readable logo and nozzle alignment.
3. Hold activation while walking: a narrow path clears, particles appear, storage
   rises at no more than 5/s, chamber fills, rotor turns and trigger moves.
4. Release, unequip and switch windows: suction stops. Full 30/30 also stops
   collection. Selling empties the chamber, awards exact Coins and resumes cleaning.
5. Walk/jump at the top, sides, bottom and crater slopes with the Tool equipped.
   No collisions, root anchoring, changed gravity or camera interference.
6. Test two clients on one cell; ensure only one inventory receives its unit and
   both see the same removed dust. Observe each other's tool animations/fill.
7. Spam hold events and try unequipped/dead/out-of-range cleaning. No unauthorized
   collection, capacity overflow or catch-up bursts should occur.
8. Test R15, R6 and scaled rigs, mouse/touch input, multiplayer latency and lower
   graphics/memory budgets. R6 pose, import orientation and live IK remain risks.

No direct Roblox Studio connection was available here. The code and exported
assets are validated automatically, but in-engine functionality and visual polish
must not be described as successfully playtested until these checks run.
