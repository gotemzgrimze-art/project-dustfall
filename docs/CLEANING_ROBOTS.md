# Robot Garage and Lunar Sweeper R1

> Persistence update: [current saving behavior](PERSISTENCE.md) supersedes any older session-only dust or three-second autosave descriptions below. Handheld dust and personal cleaned-cell masks now persist; routine saves are staggered around 60 seconds.


The fifth station upgrade is now a live Robot Garage. It reuses the existing
owner-only circular pads, durable construction purchases, radial base placement,
Coins profile and assembly animations. One permanent R1 can autonomously collect
real dust near its garage, return, unload for 1 Coin per Dust and recharge.

**Status: CODE COMPLETE — NATIVE GAMEPLAY UNVERIFIED.** Roblox Studio is not
available in this environment. The automated navigation boundary uses an analytic
sphere and oriented building-box ray intersections, not Roblox voxel collision.

## Install and play

1. Stop Play, run `rojo serve default.project.json` and sync. New source folders
   are already covered by the existing Rojo mappings. Restart Play.
2. Use the existing published test place and Studio DataStore access settings.
   Keep the existing `DustfallPlayerData_v1` store and Studio suffix.
3. Complete the four existing FREE tutorial stages. At Level 30, step onto the
   green **ROBOT GARAGE / 3000 COINS / REQUIRES LEVEL 30** pad. The garage assembles
   over three seconds on the outer side of the current base plot.
4. Approach its mechanical door; it opens for characters even before robot
   ownership. Walk inside, approach the maintenance screen and press
   **E — MANAGE ROBOTS** (gamepad X / native touch prompt).
5. Buy the R1 for **2,000 Coins**. It appears at the dock. Select **DEPLOY** in the
   existing Liquid Glass Robots menu. Use **RECALL** to send it home.
6. Watch its real tank, battery, activity, lifetime cleaned and delivered Coins.
   The ordinary Coins HUD updates after confirmed dock deliveries. The handheld
   vacuum's inventory, XP and manual contracts remain separate.

The existing Robots navigation entry also opens the same menu. Robot purchases
require the owner to be near their terminal; Deploy/Recall can be issued through
that menu elsewhere while the owner is alive and the profile session is ready.
There is no new permanent HUD icon or overlay.

## Configuration and limits

`src/base/shared/RobotDefinitions.luau` defines the R1:

| Setting | Initial value |
|---|---:|
| Robot price | 2,000 Coins |
| Minimum level | 30 |
| Collection rate | 6 Dust/second |
| Nozzle radius | 4 studs |
| Cargo capacity | 60 Dust |
| Movement speed | 12 studs/second |
| Battery capacity | 100 units |
| Travel drain | 0.35 units/second of travel |
| Cleaning drain | 0.55 units/second |
| Base return reserve | 20 units, plus estimated route cost |
| Charging speed | 10 units/second |
| Operating radius | 64 studs around the garage |
| Navigation lattice | 8-stud spacing, lazily sampled |
| Maximum terrain slope | 35 degrees |
| Server movement update | Approximately 10 Hz |

Battery drain, reserve, charging, speed, range, collection and timing settings are
editable. Active travel/cleaning time depends on the route and configured drains;
the robot does not use an arbitrary wall-clock income timer. Returning has a
conservative route-based reserve. Waiting for an obstacle to clear consumes no
battery. Battery/activity/deployment reset at the dock on rejoin; ownership,
cargo and lifetime counters persist. Charging is free.

The garage's 3,000-Coin price, prerequisites and save key live in the existing
`BaseConfig.Buildings`; level 30 comes from the shared progression requirements.
Storage, Solar, Workshop and Factory remain future definitions without live pads.
The first four stages are still free and available at Level 1.

## Navigation and physical representation

- Garage placement uses the plot's local frame and actual terrain raycasts, on
  the outer side of each slot. A sampled tangent foundation, fitted pistons,
  ramp, floor and simple wall/roof/door colliders support characters and the rover.
- The rover uses server-controlled **kinematic surface motion**. It advances in
  small bounded steps and never teleports to a cleaning target or docking point.
  An invisible anchored proxy replicates pose/activity/cargo/battery. Decorative
  meshes are client-rendered from the same proxy on every client; they do not
  push characters or use unanchored wheel physics.
- Ground rays include actual terrain and the garage's floor/ramp, excluding its
  roof. Local up follows the ground normal. Slope and intermediate-ground probes
  reject unsafe segments. Three lateral clearance strips at two heights check
  terrain and constructed obstacles before movement.
- A bounded lazy spherical lattice supplies A* detours when a direct segment is
  blocked. Positions are converted through the planet center and radial surface
  rays; the local lattice is a sampling coordinate frame, not a flat ground map.
  Top, sides, underside, translated centers and arbitrary orientations are covered
  by headless navigation tests.
- Targets inspect existing dust cell availability and the owner's actual region
  eligibility. Failed targets have a cooldown. No eligible dust means a waiting
  search; blocked movement stops, replans, and eventually stays **STUCK** with
  cargo held. A slow retry resumes when a safe route exists. Recovery does not
  change position, manufacture cargo, delete cargo, or pay Coins.
- This version operates locally, not across the entire 1,200-stud Moon. Native
  voxel steps, crater contact, route cost and four-player performance must still
  be checked in Studio. Permanently enclosed routes may require an obstruction
  to be removed; the code cannot guarantee a path through solid buildings.

States include IDLE, DEPLOYING, SEARCHING, TRAVELING, CLEANING, RETURNING,
UNLOADING, CHARGING, RECOVERING and STUCK. A lost profile connection displays
PAUSED and stops collecting/moving while keeping known cargo visible.

## Resource authority and durable delivery

The R1 calls the existing server `DustService.cleanAt`. Its internal adapter
checks the actual actor state/pose, operating range, nozzle distance, line of
sight, per-step rate budget, remaining capacity and the owner's region unlock.
The original dust ledger removes a cell once and sends the existing visual
replication delta. There is no second dust representation or passive Coins grant.

The existing player profile adds:

```text
robots = {
  version = 1,
  owned = {
    R1 = { level = 1, collected = cumulative_integer, delivered = cumulative_integer }
  }
}
```

Cargo is `collected - delivered`, constrained to 0–60. The level field reserves
room for future upgrades; upgrades are not implemented. Saved unknown profile
fields, equipment, base progress, progression, missions and Robux receipts remain
intact. An absent robots field migrates to no owned robots, without resetting
anything else. Invalid robot counters block loading instead of overwriting saves.

Collection increments the owner's **robot** counter only after actual removal.
It never touches handheld storage, collection XP, manual collection missions or
manual selling missions. Snapshots merge the absolute collected counter using
`max`, so retries and collection during another yielding save cannot add it twice.

Unloading starts only at the real dock after the transfer delay. It captures an
absolute collected total and commits Coins plus the delivered counter together in
the same existing profile `UpdateAsync`. A replay credits only the previously
undelivered difference. Uncertain writes retry that same total and keep the tank
held until confirmation. Ordinary selling, receipts and purchases use the same
profile/session lock; no competing currency or DataStore is introduced.

Robot cargo shares the current three-second batched profile writes and clean
logout/shutdown flush. **An abrupt crash or persistent save outage can lose
collection since the last successful save.** Saving is not crash-proof. Already
committed deliveries and their counters survive lost responses and reconnection
without double payment. On rejoin, saved cargo is restored at the garage and
unloaded through the normal online dock sequence. No offline cleaning or Coins
simulation occurs. Robot updates stop when the owner leaves.

## Generated 3D assets and import

Actual original meshes were generated with Python/trimesh. Blender is not
installed; no `.blend`, FBX, baked texture maps or uploaded Roblox IDs are claimed.
The palette uses material colors. Mesh vertices, triangle areas and per-mesh
budgets were checked from the files themselves.

| Export | Source triangles | Gameplay triangles |
|---|---:|---:|
| Assembled Lunar Sweeper R1 | 30,304 | 8,912 |
| Assembled Robot Garage | 31,648 | 8,112 |
| Reusable modules, one copy each | 49,792 | 13,184 |

Files in `assets/robots`:

- `Dustfall_R1_Source.glb`, `Dustfall_R1_GameReady.glb`
- `Dustfall_Garage_Source.glb`, `Dustfall_Garage_GameReady.glb`
- `Dustfall_RobotModules_Source.glb`, `Dustfall_RobotModules_GameReady.glb`
- `manifest.json`

The module export separates body, wheel, sensor, fan, foundation, supports, panels,
roof, door and charging dock. The assembled R1 contains six separate wheel nodes.
The transparent chamber is exposed in a separate housing bay; runtime dust fill
is a lightweight contained visual. Imported models preserve rounded/beveled mesh
geometry. The native fallback is **provisional geometry**, not a claim that the
finished meshes have already been imported into Roblox.

Rebuild with Python 3 plus numpy, trimesh and Pillow: `python tools/build_robots.py`.
Validate with `python tools/check_robot_assets.py`. These commands were executed
here using the repository `.venv/bin/python`.

To enable the rounded meshes in Studio:

1. Import **Dustfall_RobotModules_GameReady.glb**, preserving node names and their
   shared origin. Check importer scale: the foundation is 22 × 18 studs and the
   R1 chassis is approximately 3.5 × 4.1 studs. Correct scale during import if needed.
2. Select its imported root Model. Run `studio/PrepareRobotImport.luau` in the
   edit-mode Command Bar. It validates every component before cloning templates
   into `ServerStorage/DustfallBaseAssets`. Existing templates are never replaced
   silently. Keep material/color grouping and set glass transparency as needed.
3. Restart Play. Server-side garage assembly uses those templates. R1 component
   templates replicate once to `ReplicatedStorage/DustfallRobotAssets`; world
   visuals and management previews reuse them.

Do not import a single assembled rover as the animated component template; the
module export is needed for separate wheels/sensor/fan. The assembled exports
are convenient standalone assets for inspection and editing.

Wheels, sensor, suction fan, chamber fill, status and charging indicators have
lightweight client effects. A short hose/particle transfer connects the tank to
the docking port during unloading. Motor/suction/unload sound hooks are wired, but
`RobotDefinitions.R1.Sound` IDs are empty because no uploaded, verified usable
robot audio is available. Configure only real owned/licensed audio. The default
is silent; fake audio IDs are not supplied.

## Checks actually run

All passed:

- `python3 tools/check_robots.py --luau-dir /tmp/dustfall-tools/luau`: production
  pad/constructor/navigation/machine/dust/economy/UI/effect code with explicit
  engine/DataStore/audio/render doubles. Includes a complete 60-Dust trip and
  payment; price/level/owner gates; once-only purchases; two committed-response
  loss sequences; cargo collected during an in-flight save; rejoin recovery;
  inventory/XP/mission isolation; detours; low battery; stable stuck/retry;
  six-axis/translated-center motion; real UI requests; visual fill and cleanup.
- `.venv/bin/python tools/check_robot_assets.py`: all six real GLBs, 43 reusable
  meshes, six assembled wheels, finite/nondegenerate geometry and mesh budgets.
- `check_equipment.py`, `check_economy.py`, `check_progression.py`,
  `check_missions.py`, `check_gameplay.py`, `check_monetization.py`, `check_base.py`,
  `check_ui.py`, `check_vacuum.py`, `check_client_lifecycle.py`,
  `check_storage_feedback.py`, `check_dust.py`, `check_dust_visuals.py`,
  `check_moon.py`, each with `--luau-dir /tmp/dustfall-tools/luau`.
- Rojo build of `default.project.json` to `/tmp/dustfall-robots.rbxlx`.
- Luau compilation, including the import helper and regenerated Studio installer.
- `analyze_moon.py --include-base --include-vacuum --include-dust`: no additional
  standalone diagnostics. Missing Roblox engine definitions prevent complete
  Roblox-aware type/API validation; that part remains **NOT TESTED**.

Verified defects fixed during integration: optional assembly-order attributes
could crash the new garage animation; a garage without an owned robot needed
character-based door opening; blocked returns needed a stable STUCK state;
paused profiles needed to retain visible cargo and stop suction effects.

**NOT TESTED in Roblox Studio:** actual driving and wheel/voxel/crater contact,
character access/collision, real E/touch behavior, imported model scale/materials,
UI text/mobile readability, animation appearance, audio playback, streaming,
live cloud saves and multiplayer/network performance. No successful native
playtest or real Marketplace transaction is claimed.

Studio acceptance:

1. Below Level 30, confirm a grey pad; at Level 30 check red at 2,999 and green
   at 3,000 Coins. Visitors must not purchase. Re-entry/spam must charge once.
2. Build, enter the garage before robot ownership, press E and buy once. Compare
   Coins before/after: exactly 3,000 + 2,000 spent, one actor at the dock.
3. Deploy. Observe door clearance, wheel contact and an actual clean trail. Check
   tank cap 60, return, unloading, +60 Coins, empty tank and automatic charging.
4. Keep 10 Dust in the handheld vacuum: robot deliveries must leave it untouched.
   XP and manual contracts must not advance from robot work or deliveries.
5. Recall mid-trip, test low battery and blocked routes, then clear the obstruction.
   Cargo must remain held; recovery must not teleport or grant income.
6. Rejoin with saved cargo. Confirm the station/R1 restore once, dock unloading
   pays only saved undelivered cargo and no offline Coins are invented.
7. Inspect all four plots and two clients, desktop/mobile UI, simultaneous manual
   cleaning, the existing equipment/Robux shops and top/side/bottom movement.

## Every changed file

- `README.md`
- `assets/robots/Dustfall_Garage_GameReady.glb`
- `assets/robots/Dustfall_Garage_Source.glb`
- `assets/robots/Dustfall_R1_GameReady.glb`
- `assets/robots/Dustfall_R1_Source.glb`
- `assets/robots/Dustfall_RobotModules_GameReady.glb`
- `assets/robots/Dustfall_RobotModules_Source.glb`
- `assets/robots/manifest.json`
- `docs/CLEANING_ROBOTS.md`
- `docs/LUNAR_BASE.md`
- `docs/PLAYER_PROGRESSION.md`
- `src/base/client/Base.client.luau`
- `src/base/client/RobotEffects.client.luau`
- `src/base/server/BaseConstructionService.luau`
- `src/base/server/BaseModelFactory.luau`
- `src/base/server/ConstructionAnimationController.luau`
- `src/base/server/RobotGarage.luau`
- `src/base/server/RobotMachine.luau`
- `src/base/server/RobotNavigation.luau`
- `src/base/server/RobotService.luau`
- `src/base/shared/BaseConfig.luau`
- `src/base/shared/RobotDefinitions.luau`
- `src/base/shared/RobotRecipes.luau`
- `src/base/shared/RobotState.luau`
- `src/base/shared/RobotVisualFactory.luau`
- `src/moon/client/LiquidGlassHUD.luau`
- `src/moon/client/ProgressionUIController.luau`
- `src/moon/client/RobotUIController.luau`
- `src/vacuum/server/CoinLedger.luau`
- `src/vacuum/server/EconomyService.luau`
- `src/vacuum/shared/ProgressionUnlocks.luau`
- `studio/InstallLargeMoon.luau`
- `studio/PrepareRobotImport.luau`
- `tools/build_moon_installer.py`
- `tools/build_robots.py`
- `tools/check_base.py`
- `tools/check_economy.py`
- `tools/check_equipment.py`
- `tools/check_gameplay.py`
- `tools/check_missions.py`
- `tools/check_monetization.py`
- `tools/check_progression.py`
- `tools/check_robot_assets.py`
- `tools/check_robots.py`
