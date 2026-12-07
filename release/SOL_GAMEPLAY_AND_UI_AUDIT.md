# Project Dustfall gameplay and UI audit

## A. Assessment

I audited the published `feature/owner-admin-panel` baseline `7d7098639eb1e1a4bef69abefbd22c6ef432feee`, including the movement and Dust V2 commits, QoL changes, and the asset checklist. The audit used a separate Git worktree. The shared checkout contained unrelated audiovisual edits.

The current radial controller has one intended physics authority. Server ownership protects interactions that use the avatar's position, but it also makes input response and animation timing depend on replication. This pass fixes avoidable input delay and routing, plus a failing custom animation handoff. Ground friction, stopping distance and pose stability still need to be measured in Studio.

The renderer builds curved trails from approved 4×4 coverage, with shoulders that taper into cleared samples. The diagonal and S-shaped previews still show small steps. The headless chunk-crossing preview has a continuous cut at the marked border. The fixtures cannot show native mesh seams under crater lighting or memory pressure on phones. See the [straight](../assets/previews/dust_v2_verification/straight.png), [curve](../assets/previews/dust_v2_verification/curved.png), [S curve](../assets/previews/dust_v2_verification/s_shape.png), [diagonal](../assets/previews/dust_v2_verification/diagonal.png), and [chunk crossing](../assets/previews/dust_v2_verification/chunk_boundary.png) renders. They depict production coverage and contours in a headless scene. No new preview was necessary because the geometry algorithm was unchanged.

### Baseline status matrix

| Area | Status | Production evidence and limits |
|---|---|---|
| Radial motion and gravity | IMPLEMENTED | `src/moon/server/PlanetMovementController.luau` creates one manager and probes radial ground before stepping it. `PlanetGravityController.luau` compensates workspace gravity and scales by assembly mass. |
| Responsiveness and jump input | PARTIAL | `src/moon/client/PlanetMovementController.luau` maps PlayerModule analog input into the tangent plane and sends release immediately. Initial movement was sampled along with holds. Button A always returned Sink. |
| Avatar motion and lifecycle | PARTIAL | `src/moon/client/PlanetAvatarAnimation.client.luau` tracks tangent speed, bridged ground/air state and optional landing clips. One synchronous failure loading a custom clip blocked the entire handoff. |
| Readability | IMPLEMENTED | `src/moon/client/GlassComponents.luau` styles buttons and nested labels, including ContextActionService touch controls. `src/base/client/Expansion.client.luau` styles the standalone terminal buttons. |
| Responsive HUD and settings | PARTIAL | `LiquidGlassHUD.luau` used a root scale without preserving safe-area dimensions, and the settings adjusters narrowed with viewport width. `ClientPreferences.luau` owns preferences for the current session, `AudioSettingsController.luau` controls sound groups, and `PlanetCameraController.luau` reads look sensitivity. Shared UI motion honors the reduced-motion preference. |
| Navigation, progression and purchases | PARTIAL | `MoonMapController:markHome` uses the existing owned-site waypoint. `ProgressionUIController` uses current unlock definitions for its compact indicator, but its details still listed speculative building entries. `EquipmentShop` compared stock capacity and rates while `EquipmentService` applied profile upgrades. `BaseConstructionService` keeps prerequisites, debounce and server-authoritative purchases. |
| Vacuum feedback | PARTIAL | `Vacuum.server.luau` derives readiness, storage and aim from server state; `ProgressionService.feedback` throttles notices. Empty sweeps wrongly implied an already-clean target. The existing budget-limited HUD hint is based on an actual approved moving sweep. |
| Dust V2 and rewards | IMPLEMENTED | `src/dust/server/DustService.luau` sweeps short, server-sampled paths and accounts for 16 approved new micro-samples per Dust. `src/dust/client/DustRenderer.luau` touches changed cells and neighboring contours. `DustContour.luau` emits roofs, tapered shoulders and skirts. `DustSurface.luau` uses the configured 0.90-stud mean and 0.60–1.15-stud bounds. |
| Permanent saves | IMPLEMENTED | `src/dust/shared/CleaningSurfaceIndex.luau`, `DustGrid.luau`, and `src/vacuum/server/{CoinLedger,EconomyService}.luau` preserve legacy cells, merge partial bits, and guard leased writes. `src/dust/server/CleaningStatisticsService.luau` prevents collection before restoration. |
| Robot and temporary events | IMPLEMENTED | `src/base/server/RobotService.luau` uses the permanent sweep with robot attribution. `src/events/server/LunarEventService.luau` controls the separate temporary ledger. |
| Startup and F7 | IMPLEMENTED | `src/moon/server/Moon.server.luau` owns avatar startup and disables legacy entry points. `src/moon/client/PlanetDiagnostics.client.luau` shows state, tangent speed, owner, recoveries, renderer and save diagnostics inside Studio. |
| Asset compatibility | PARTIAL | `studio/Prepare*Import.luau`, `src/base/server/StudioMeshImport.luau`, and the vacuum, robot, event and cosmetic runtime factories consume prepared templates or supplied fallbacks. Some cosmetics are procedural and some assets support previews only. Uploads and authorized sound IDs are manual. See [the asset import checklist](ASSET_IMPORT_CHECKLIST.md). |
| Native physics, rendering and live saves | NOT VERIFIED | Needs a Studio run on this revision. |

The UI source review covered the HUD, equipment and monetization shops, cosmetics, settings, progression, missions, base, robots, map, radar, tutorial, loading screen, admin console and touch actions. Radar glyph colors are display data. The tested shared button states keep text opaque #FFFFFF and use dark fills. The test composites the fill and its reflection over white as a conservative background and checks ordinary text at 4.5:1. It does not measure Roblox font rasterization, white balance, text wrapping, CoreGui obstruction, or actual navigation. The existing typography was retained. [WCAG 2.2 contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)

## B. Movement and UI reference comparison

| Topic | Dustfall | Reference and relevant difference | Recommendation and disposition |
|---|---|---|---|
| Acceleration, friction and braking | GroundController at 18 studs/s with 0.13 s acceleration, 0.09 s deceleration, configured friction and manual support. | The [GroundController API](https://create.roblox.com/docs/reference/engine/classes/GroundController) exposes these controls. The [CCL quick start](https://create.roblox.com/docs/characters/character-controller-library/quick-start) tunes the same controller through an opt-in avatar ability configuration. Its sample values describe an example, and effective traction also depends on contact. | Measure input-to-motion and ground-speed decay separately before changing tuning. A second avatar controller would compete for the rig. Existing manager retained. |
| Up, facing and ground contact | Radial UpDirection and terrain-relative input, filtered ray into terrain/base, manual hit position/normal/material, smoothed support plane, hysteresis on ground contact. | [ControllerManager](https://create.roblox.com/docs/reference/engine/classes/ControllerManager) and [ControllerPartSensor](https://create.roblox.com/docs/reference/engine/classes/ControllerPartSensor) support these fields. [EgoMoose](https://github.com/EgoMoose/Rbx-Gravity-Controller/tree/95e2a79) uses custom colliders and a client-render-step rotation, with a separate standing-part check. | Keep the manager path. Compare crater crest contact and support height in Studio. A collider replacement would change root clearance and nozzle pose. |
| Gravity and airborne movement | One world-relative center-of-mass VectorForce, 56 studs/s² inward, cancelling global Y gravity. AirController preserves linear momentum and limits steer force. A grounded radial impulse targets 24 studs/s outward, with short re-ground suppression. Landing caps incoming normal speed. | [VectorForce](https://create.roblox.com/docs/reference/engine/classes/VectorForce), [AirController](https://create.roblox.com/docs/reference/engine/classes/AirController.md). EgoMoose compensates Y gravity with a custom force and adds velocity along local up. | Retain the force and server jump. Check edge jumps and camera-side contacts before tuning impulses or torque. |
| Camera and movement packets | Parallel transport of camera forward, tangent projection of PlayerModule input, server move remote with hold sampling and stale-input expiry. The camera uses the replicated root. | EgoMoose drives local input/force and camera directly through player scripts. [ContextActionService](https://create.roblox.com/docs/reference/engine/classes/ContextActionService) supports passing activation to later bindings. | Send initial and release edges immediately and respect focused UI. Implemented. Camera raycast exclude filter is reused until the character changes. |
| Ownership and responsiveness | Classic `SetNetworkOwner(nil)`. Vacuum, placement, shop and station validation use the server-observed root. | [Network ownership](https://create.roblox.com/docs/physics/network-ownership) documents jitter with server-owned assemblies and low latency for owners. [Server Authority](https://create.roblox.com/docs/projects/server-authority) adds prediction, rollback and resimulation with shared `BindToSimulation` logic. | Keep server ownership for this playtest. Client-owned physics would require a separate validated position for every position-gated interaction, with speed/contact checks and explicit server teleport exemptions. Prediction needs a separate prototype with shared simulation, verified API access, and authoritative effects/rewards outside resimulation. |
| Animations and respawn | Server-created Animator, bridge uses radial state and actual tangent speed, blends idle/walk/run/jump/fall, optional landing clip. Controller and tracks are released on character replacement. | [Animator](https://create.roblox.com/docs/reference/engine/classes/Animator) documents animator creation and replication. EgoMoose drives R6/R15 Animate through its own state tracker and disconnects through Maid. [AnimationTrack](https://create.roblox.com/docs/reference/engine/classes/AnimationTrack) exposes loading/playback state including Length. | Retain compatible avatar clips and use the same rig's default after a synchronous load failure. Implemented. An asset can still fail asynchronously, so verify clip resolution in Studio. |
| UI scaling and navigation | Liquid Glass with safe insets and themed text/buttons. | Roblox [accessibility](https://create.roblox.com/docs/production/publishing/accessibility), [adaptive design](https://create.roblox.com/docs/production/publishing/adaptive-design) and [cross-platform](https://create.roblox.com/docs/projects/cross-platform) stress accessible text and actual device/input testing. | Keep an unscaled safe-area frame, fit UI scaling to it, improve settings target size, and route gamepad focus into the menu. Implemented. Native wrapping and external admin/terminal focus remain playtest items. |

EgoMoose's MIT-licensed repository includes a downloadable demo place and controller source. I inspected revision `95e2a79` and its client, collision, state and cleanup paths. I did not execute the demo or borrow code.

At 18 studs/s, 50 ms outbound delay adds approximately 0.9 studs of server travel before receiving a release, assuming full speed until receipt. If the engine then decelerates linearly over 0.09 s, it would travel about 0.81 studs more. These are separate estimates. Inbound delay affects when the stop becomes visible, and replication timing, slope friction, and controller support change the actual result. F7 samples at about 5 Hz, so use video or the trace below for response timing.

## C. Findings by priority

- **Confirmed, high:** The movement sender postponed initial input until its periodic window, while a stop reset the same server timestamp used to reject excessive move packets. Quick restarts could sit through another sample interval. Button A also fell through to an unconditional Sink even when a GUI item was selected, and could send a jump while the avatar was unready.
- **Confirmed, high:** A synchronous error from a custom avatar animation caused all successfully initialized locomotion tracks to be discarded. The bridge now retries that clip with the appropriate R6/R15 default before returning to its existing failure/retry path.
- **Confirmed, high:** Scaling the HUD's safe-area frame could place controls outside the actual viewport, and model tests reproduced overlaps on compact layouts. Settings adjusters also had proportional widths on narrow screens. Modeled fixes are covered at 12 viewport sizes and three scale requests.
- **Confirmed, high:** The equip card used stock capacity for its refusal condition. With the silo, 35 units fit the MK1's effective 39, but the card blocked the equip against 30. Comparisons also omitted the real level rate bonus. The details and Base menu contained obsolete expansion descriptions.
- **Confirmed, high:** An empty sweep could mean blocked samples, too few approved samples for one Dust, a storage/save guard, or genuine cleaned ground. Only an empty mask search with a cleared center cell now returns the already-clean reason. The feedback is deliberately conservative around half-cleared and obstructed targets.
- **Credible risk:** One radial ground probe can briefly lose support at sharp crests. Classic server ownership can make stopping feel delayed even when the ground controller brakes correctly. Asynchronous animation asset and rig failures still need engine evidence. Rojo should be synced with no second active avatar controller in the test place.
- **Performance concern:** EditableMesh faces are bounded and staged, changes update touched cells, and distant partial detail is simplified. Mesh limits can send a device to the more instance-heavy wedge fallback. At high suction rate the client still makes short-lived dust effect instances and rebuilds nearby face detail as the player moves. Profile with F7 and MicroProfiler before changing visual budgets. [Roblox EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh)
- **Persistence and integration:** Restored full masks and v2 partial coverage use the existing snapshot/merge flow, with a 180,000 partial-cell cap and a 3,500,000-byte profile guard. Fragmentation near the cap may limit fresh partial cuts, and save failures should show up in F7. Temporary events skip permanent confirmation and robots keep permanent attribution. Native DataStore behavior and uploads remain Studio checks. [Roblox Importer](https://create.roblox.com/docs/studio/importer)

## D. Production changes

| Files | Functions and behavior |
|---|---|
| `src/moon/{client,server}/PlanetMovementController.luau` | `start` sends starts and releases on transition and passes UI-focused jump input. `input` preserves the nonzero packet limit when stopping. |
| `src/moon/client/PlanetAvatarAnimation.client.luau` | `load` retries a custom clip that throws with the same rig's default, preserving successful compatible avatar clips. |
| `src/moon/client/PlanetCameraController.luau` | `step` reuses the exclusion filter across frames. |
| `src/moon/client/{HUDLayout,LiquidGlassHUD}.luau` | `fitScale`, `calculate`, and `resize` keep layout inside the safe area. Settings adjusters use larger fixed logical widths. `open` and `close` manage menu focus and back handling. Base copy now points to the active pads. |
| `src/moon/client/ProgressionUIController.luau` | `refreshNext` puts level first in the compact label. `details` lists real base unlocks. |
| `src/base/shared/BaseConfig.luau`, `src/vacuum/server/EquipmentService.luau`, `src/vacuum/shared/EquipmentShopModel.luau`, `src/moon/client/EquipmentShop.luau` | `handheldCapacity` shares the existing silo rounding. `refresh` shows actual effective capacity/rate, listens to both upgrade attributes, and gates the card on target effective capacity. Server checks use the saved profile. |
| `src/dust/server/DustService.luau`, `src/vacuum/server/Vacuum.server.luau` | `sweepPath` returns a verified clear-target outcome separately from the credited delta. The vacuum only shows the corresponding message for that outcome. |

## E. Tests

Toolchain uses Rojo 7.7.1, the Luau CLI and compiler, and Python with the repository's asset dependencies. Run from repository root with the tools on PATH. `LUAU_DIR` is the directory containing both `luau` and `luau-compile`.

```bash
rojo build default.project.json -o /tmp/DustfallAudited.rbxlx
find src studio tests -type f -name '*.luau' -print0 | xargs -0 luau-compile --null
for suite in tools/check_*.py; do
  case "$suite" in
    tools/check_moon.py) python3 "$suite" --luau-dir "$LUAU_DIR" --place /tmp/DustfallAudited.rbxlx ;;
    tools/check_release.py) python3 "$suite" --luau-dir "$LUAU_DIR" ;;
    *) if rg -q -- '--luau-dir' "$suite"; then python3 "$suite" --luau-dir "$LUAU_DIR"; else python3 "$suite"; fi ;;
  esac || exit 1
done
git diff --check
```

Rojo build, full Luau compilation under `src`, `studio`, and `tests`, and `git diff --check` passed. All **36** tracked suites passed. The list below uses the filename after `tools/check_` and before `.py`.

- **Gameplay and UI:** `admin`, `base`, `client_lifecycle`, `cosmetics`, `economy`, `equipment`, `exploration`, `gameplay`, `missions`, `monetization`, `moon`, `progression`, `qol`, `release`, `robots`, `storage_feedback`, `ui`, `vacuum`.
- **Dust, events and persistence:** `cleaning`, `dust`, `dust_visuals`, `event_runtime`, `events`, `freeform_dust`, `persistence`.
- **Assets and layout:** `base_assets`, `cosmetic_assets`, `equipment_assets`, `event_assets`, `expansion_assets`, `final_showcase`, `prismatic_assets`, `robot_assets`, `showcase_v2`, `vacuum_assets`, `visual_layout`.

A baseline monetization harness failed to load the settings dependencies in its actual HUD shell. The repaired harness drives live preference signals and the real audio controller with engine doubles. The first baseline release invocation omitted the required inherited `--luau-dir` flag. The test command above supplies it. New production-path assertions cover movement edges, gamepad focus, a rejected avatar clip, scale geometry, effective equipment stats, and empty-versus-cleared brush results.

## F. Final readiness matrix

| Requirement | Status | Evidence or remaining check |
|---|---|---|
| Radial force and single controller | PASS | `check_gameplay`, `check_moon`; assembly setup, opposite-side force, duplicate attachment and cleanup covered. |
| Natural traction, smooth stopping and slope stability | NOT TESTED | Studio at zero delay and 50 ms each way; measure stop time and distance. |
| Move start/release and jump command | PASS | Actual client sender and server input/controller tested. Floor contact and jump feel require Studio. |
| Idle/walk/run/jump/fall/landing | PARTIAL | State transitions, fallback and cleanup tested with doubles. Real R6/R15 playback and authored clips require Studio. |
| Button text and modeled contrast | PASS | Shared button states retain white opaque text over bright backing in `check_ui`. |
| Layout, settings and gamepad | PARTIAL | Modeled viewport sizes, focus callbacks and real settings/audio routing pass with doubles. Native touch reach, text clipping and focus order require Studio. |
| Dust thickness, brush geometry and budgets | PASS | Headless coverage, contour, seam/cube-corner and budget checks. |
| Dust appearance, mobile performance and extreme fragmentation | NOT TESTED | Native renderer, wedge fallback and low-memory behavior require Studio. |
| Coins, XP, Clean Score, old masks, curved reload, robots and events | PASS | Production modules with deterministic engine and DataStore doubles; live durability requires Studio. |
| Model and audio installation | PARTIAL | Asset suites validate exports and mapped components. Native imports, mesh alignment and authorized audio playback require Studio. |

## G. Studio handoff

Use the commit that added this report. The following resolves and checks out that exact revision even if the branch has advanced. Run in PowerShell from a directory without an existing `dustfall-sol-playtest` folder.

```powershell
git clone --branch feature/owner-admin-panel https://github.com/gotemzgrimze-art/project-dustfall.git dustfall-sol-playtest
Set-Location dustfall-sol-playtest
$revision = git log -1 --format=%H HEAD -- release/SOL_GAMEPLAY_AND_UI_AUDIT.md
git switch --detach $revision
git rev-parse HEAD
rojo build default.project.json --output "$env:TEMP\DustfallAudited.rbxlx"
rojo serve default.project.json --port 34872
```

Connect the Studio Rojo plugin to `localhost:34872` in the isolated test place with Play stopped. Keep Studio API access scoped to that test place and its `_Studio` profile store. Confirm `Workspace.FallenPartsDestroyHeight = -10000` and only one Moon runtime. F5 starts Play and F7 cycles Movement, Dust, Hidden. For the six radial checkpoints, set `StudioDiagnostics = true` in `src/moon/shared/PlanetConfig.luau` in your local test checkout and resync before Play. For imported art use [the asset checklist](ASSET_IMPORT_CHECKLIST.md).

1. **Movement and animation.** Set Test → Device Simulator → Network to custom 0 ms inbound/outbound, 0 jitter and 0 loss, then Apply. Repeat with 50 ms each direction. Optional third pass with 10 ms jitter and 0.2% loss each way. Test W/release, reverse, diagonal and stick magnitude, slope stops, crater rim jumps, both poles and equator, reset, and movement while vacuuming. Repeat idle/walk/run/jump/fall/landing on R15 and R6. Record time to start/stop, distance after release, incorrect animation transitions or recoveries. [Network Simulator](https://create.roblox.com/docs/studio/network-simulator)
2. **UI and purchases.** Inspect 1080p, 1440p, a small laptop, phone portrait and landscape, tablet and controller, over a bright slope and dark crater. Open every major menu. Buy/equip a vacuum and try a smaller one with the silo. Accept and claim a mission. Try Base prerequisites, H or Mark Base, all settings, gamepad focus and back, admin and physical terminals. Check white button text, touch targets, missing Coins, safe-area clipping, label wrapping, and that A activates a focused menu button without jumping.
3. **Cleaning and persistence.** Vacuum a line, S curve, diagonal, chunk crossing and fast pass with MK1. Compare a wider nozzle. Check full storage, a depleted area, aiming off terrain, region lock, robot collection and temporary event dust. Photograph the same curve before exit and after rejoin and compare inventory, XP, Clean Score and F7 save status. Inspect native EditableMesh and fallback separately in isolated test copies.
4. **Capture.** Include revision, viewport/input, avatar, nozzle, region, network settings, F7 view, the first Output error and stack, and a short video. F9 opens the Developer Console. Ctrl+Alt+F6 opens MicroProfiler on Windows. Save a frame dump when crossing the slow seam or opening the slow menu.

Run this in the **server** Studio Command Bar in Play and release W, then reverse during the five-second trace. It prints sampled position and tangent speed. Compare the timestamps with the video of the input so network delay and braking can be separated.

```lua
local p = game:GetService("Players"):GetPlayers()[1]
local root = p.Character.HumanoidRootPart
local config = require(game.ReplicatedStorage.DustfallMoon.PlanetConfig)
local start = os.clock()
local last = 0
local trace
trace = game:GetService("RunService").Heartbeat:Connect(function()
    local elapsed = os.clock() - start
    if elapsed >= 5 or not root.Parent then trace:Disconnect() return end
    if elapsed - last < 0.03 then return end
    last = elapsed
    local up = (root.Position - config.Center).Unit
    local v = root.AssemblyLinearVelocity
    print(elapsed, root.Position, (v - up * v:Dot(up)).Magnitude, root:GetAttribute("Grounded"), root:GetAttribute("PlanetMoveInput"))
end)
```
