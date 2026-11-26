# Gameplay logic audit

Status: **CODE CHECKS PASS — NATIVE GAMEPLAY UNVERIFIED**.

The audit covers the active Rojo mappings (Moon, Dust, Vacuum and Base), their
shared configuration, runtime startup/lifecycle, generated assets and test tools.
Archived src/server, src/client and src/shared prototypes remain inactive. No
new economy, building stages, planets or progression features were added.

Roblox Studio and a supported native testing connector were unavailable. Tests
execute production Luau modules and entry scripts against explicit engine,
signal, scheduler, raycast, mesh and DataStore doubles. They verify code paths
and state transitions, not native rendering, physics, input or cloud persistence.

## Defects repaired

| Defect / effect | Repair / affected files |
| --- | --- |
| Fractional collection credit was discarded at tick boundaries, reducing the configured 5/s rate at common frame rates | CollectionBudget carries fractional progress after a successful unit, while idle/stall credit remains bounded. Regression covers 30/60/144 Hz. |
| Vacuum terrain-only rays could ignore station walls/floors | Vacuum.server includes physical base collision in probe/occlusion rays, requires a lunar terrain hit, and retains the actual nozzle's 2.5-stud limit. |
| Fixed root-relative grip could leave a scaled avatar's nozzle beyond ground range | PlanetSurfaceUtilities.characterOffset is shared by movement and VacuumModel; ground offset refreshes for rig changes and the grip follows foot height. Tested at 0.5x/1x/1.5x on top, side and bottom. |
| Repeated startup/attachment could leave multiple locomotion managers and radial forces on a character | Moon/Vacuum player initialization is idempotent; movement attachment removes its prior owned manager, sensor, force and attachment before recreating them. |
| A transient initial avatar-load failure could leave a player without a character indefinitely while CharacterAutoLoads is disabled | Moon retries failed loads while the player still needs that character; character/tool initialization waits are bounded. |
| Imported DustFill used its already-shrunken Size on re-equip, compounding the shrink | VacuumVisuals reads original dimensions from generated metadata. Five half-filled recreations preserve the same height. |
| An obsolete async visual failure could clear a newer generation token; failed loading visuals could block retries | Vacuum.client checks generation identity before cleanup, removes failed placeholders, and retries with backoff. |
| Release/focus loss/unequip/death could leave local suction effects active until server/heartbeat updates | Input immediately stops local effects; client gates suction by current equip/alive/held/storage state and disposes dead/unequipped visuals in PreSimulation. |
| An imported tool could capture an incomplete set of replicated components | VacuumVisuals waits for required imported parts with a bounded timeout; initialization failures use the guarded retry path. |
| A failed partial runtime mesh build retained orphaned EditableMesh sources | VacuumVisuals tracks source leases, preserving other tools' live sources while releasing unused partial builds after failure. |
| Fine-cell removal unnecessarily rebuilt an entire planetary face on every collection | DustRenderer.changes removes the leaf directly; only failed/missing visuals request rebuilding. |
| Coarse dust leaves were not mapped to cleanable cells, delaying visible removal | DustVisualIndex indexes all leaves and subdivides the containing leaf to remove one cell, for both editable meshes and wedge fallback. |
| One dust mesh could exceed the supported 20,000-triangle limit | DustBackend batches at most 900 initial leaves per mesh, with reserved topology space and vertex/triangle guards. |
| Exceeding a face detail budget retained old dust and could paint over confirmed cleaned paths | DustPlanner treats the budget as a target for optional distant detail; exact removed-cell holes are always retained and batched. |
| Cleaning during async face creation could resurrect a coarse patch | Replacements reconcile all affected cells with the latest state before swapping visuals. |
| A failed or rate-limited initial snapshot aborted the dust client; missing deltas could silently diverge | DustLayer retries snapshots, queues events during resync, and DustRenderer detects version gaps rather than skipping missing batches. Duplicate events remain idempotent. |
| A dust observer exception could abort the call after resource removal but before inventory credit | DustService isolates observer errors. The connected test injects a failing observer and verifies removal and credit still agree. Observers must not yield. |
| Animated colliders were noncolliding but still queryable, allowing false ground hits | ConstructionAnimationController disables/restores both collision and query; movement rays respect physical collision and supply the sensed material. |
| A stale door-close callback could restore collision during a newer transition | BaseConstructionService checks a door-transition token before restoring collision. |
| Collector key relied on the engine default; a hold delay conflicted with tap-to-sell, and server range allowed an extra stud | Collector explicitly uses E with zero hold delay and validates the configured prompt range, enabled state, owner and live character before the shared SellService call. |
| A saved string flag could be treated as built during restoration but unbuilt by purchase rules | CoinLedger rejects malformed flag/level types; restoration tests exact boolean true. Invalid saved data is not overwritten with defaults. |
| Base menu rows did not update while the menu remained open | LiquidGlassHUD refreshes its existing summary on saved-stage attribute changes. |
| Studio debug cleaning bypassed inventory and could be mistaken for normal cleaning | The existing F/debug path is disabled by default and can be explicitly enabled for diagnostics. Construction clearance still intentionally grants no resources. |
| Diagnostic “Collected 0” could be mistaken for the real inventory | Grounded/airborne status is shown in the main caption; explicit debug counts remain in Settings, separate from Dust storage. |

The Moon geometry, radius/center, five regions, lighting, sky, gravity strength,
jump velocity, camera and building assets were preserved. Physics changes are
limited to keeping surface sensing consistent with real colliders and rig height.

## Verification results

PASS below means the stated automated method passed. It does not imply a Studio
playtest or successful production DataStore request.

| Feature | Method | Result / limit |
| --- | --- | --- |
| Equip → hold → nozzle validation → dust removal → inventory | Actual Vacuum.server, Vacuum.client, VacuumModel, DustService and VacuumInventory with boundary doubles | PASS |
| Two viewers receive the same dust removals | Actual server broadcast entry and DustRenderer.changes applied to two independent snapshots | PASS |
| Competing cleaners cannot award one resource twice | Two server players target the same area; total credited units equal authoritative unique removals | PASS |
| 2.5-stud range and base occlusion | Actual nozzle/probe calculations and injected obstruction | PASS; native collision unverified |
| Five units/s, 30 capacity, release/full stop, continued cleaning | Actual script loop plus rate regressions at 30/60/144 Hz | PASS; tick granularity allows less than one unit of scheduling delay |
| Chamber, HUD and inventory agree | Actual visual update, repeated imported-model recreation and HUD data projection | PASS; rendered appearance unverified |
| E collector and UI use one backend | Actual collector constructor/Triggered callback and SellButtonController call the same SellService | PASS; native E input unverified |
| 10/0 → 0/10; 20/50 → 0/70; 30/100 → 0/130; 0/100 → 0/100 | Actual inventory, selling, economy and ledger modules | PASS |
| Duplicate clicks, save-response loss, failed load, session ownership | Production services with fault-injected DataStore callbacks | PASS; live DataStore unverified |
| Saved construction and Coins coexist | Interleaved sale/build writes, retries and stage restoration | PASS |
| Pads, prerequisites and owner restrictions | Actual pad controller and base rules with grounded/raycast fixtures | PASS; native stepping unverified |
| Red/green owner colors update immediately | Actual Base.client reacts to Coins attribute signals | PASS; native GUI/pad appearance unverified |
| Assembly colliders, restoration, E terminal wiring | Actual factory/service/animation code with scheduled tween doubles | PASS; native tween appearance unverified |
| Dust holes survive replacement and fragmented state | Actual planner, index and mesh/fallback backend; simulated mesh limits | PASS |
| Late join, duplicate events and a missing event batch | Real snapshot/state/renderer logic; snapshot replay after gap detection | PASS; native network testing unverified |
| Radial gravity, jumping, coordinates, terrain and camera transforms | Existing actual-module math regressions: six axes, 500 arbitrary vectors, translated center and complete polar camera loop | PASS; native character physics unverified |
| One movement controller/force per character | Repeated actual attach/remove with instance doubles; ground material sensing | PASS; native solver behavior unverified |
| Glass layout, real balances and accessibility policy | Existing HUD model/layout/theme tests at ten mouse/touch viewport sizes | PASS; native text/input/respawn presentation unverified |
| Rojo project/build and active entry scripts | Build rbxlx and audit mapped Script/LocalScript entries | PASS; exactly eight active runtime entries |
| Luau compilation / standalone lint | Official Luau CLI; known missing Roblox definitions reported separately | PASS for compilation/filtered lint; full Roblox-aware analysis NOT TESTED |
| Model assets | Exported vacuum/base GLB validators | PASS for geometry/material data; Studio import appearance NOT TESTED |
| Suction/construction sound | Play/Stop lifecycle tested with an explicit fixture URI | Real audio NOT CONFIGURED; production sound IDs remain empty |

## Reproduce

```bash
python3 tools/check_gameplay.py --luau-dir /path/to/luau
python3 tools/check_client_lifecycle.py --luau-dir /path/to/luau
python3 tools/check_dust_visuals.py --luau-dir /path/to/luau
python3 tools/check_dust.py --luau-dir /path/to/luau
python3 tools/check_vacuum.py --luau-dir /path/to/luau
python3 tools/check_economy.py --luau-dir /path/to/luau
python3 tools/check_base.py --luau-dir /path/to/luau
python3 tools/check_ui.py --luau-dir /path/to/luau
.venv/bin/python tools/check_vacuum_assets.py
.venv/bin/python tools/check_base_assets.py
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-audited.rbxlx
python3 tools/check_moon.py --luau-dir /path/to/luau --place /tmp/dustfall-audited.rbxlx
python3 tools/analyze_moon.py --luau-dir /path/to/luau --include-dust --include-vacuum --include-base
```

tools/gameplay_runtime.luau is a test fixture, not a game script or a replacement
Roblox engine. The connected tests execute the actual entry scripts; only their
external engine/cloud boundaries are doubled. No test fixture is Rojo-mapped.

## Remaining native acceptance

1. Synchronize Rojo in Edit mode and enable API access in a published test place.
   Keep debug cleaning disabled. Confirm one MK1 and one glass HUD on each spawn.
2. Build the four free stages by stepping off/on each pad. Inspect assembly, ramp,
   doors, indoor jumping, owner/visitor permissions and E-prompt visibility.
3. Equip and hold LMB while walking through dusty terrain. Check a narrow visible
   path, 0→30 storage, chamber fill and full stop; release/unequip/reset repeatedly.
4. Sell at the collector with E, then with the UI. Confirm exactly one Coin per
   unit, an empty chamber/HUD and immediate continued cleaning. Try both at once.
5. Run two native clients on the same deposits; join late and respawn. Check that
   both see the same holes without repainting, stale dust or duplicate tools.
6. Walk/jump through craters and around the top, sides and bottom, including with
   R6/R15 and scaled characters. Inspect native grip/IK, ground sensing and camera.
7. Rejoin a real server after sales/builds and during pending saves. Confirm saved
   Coins/stages return and failed loads never overwrite them with defaults.
8. Profile long cleaning sessions and four bases on PC/mobile. Exact fragmented
   holes can exceed the optional detail target and increase geometry/memory cost.
   Editable API allocation and the wedge fallback's higher instance count require
   native measurement; the headless tests cannot establish acceptable frame rate.
9. Supply owned/licensed asset IDs in VacuumConfig.SuctionSoundId and
   BaseConfig.ConstructionSoundId if audio is required, then verify actual playback.

Official API references used during inspection:
[EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh),
[ProximityPrompt](https://create.roblox.com/docs/reference/engine/classes/ProximityPrompt),
[ControllerPartSensor](https://create.roblox.com/docs/reference/engine/classes/ControllerPartSensor).
