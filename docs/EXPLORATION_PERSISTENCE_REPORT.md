# Exploration and persistence delivery report

Date: 2026-12-01. Repository: `project-dustfall`, branch `main`.

**Classification: CODE COMPLETE — GAMEPLAY AND LIVE CLOUD SAVING UNVERIFIED.**

The earlier exploration request was completed first in commit `cc5abc9`. The follow-up persistence changes extend the same authoritative profile. No unrelated feature was started; Moon geometry, gravity, jumping and camera sources are unchanged.

## Delivered behavior

| Feature | Result | Method / remaining verification |
| --- | --- | --- |
| Globe, real station markers, region information | PASS in doubles | Actual map controllers, drag/pick/zoom/close and real landmark creation/removal tested. Native ViewportFrame/mesh/touch appearance NOT TESTED. |
| Radar, arc distances, one waypoint | PASS in doubles/math | Top/sides/underside, camera-relative tangent bearings, antipodal exclusion, clear/no teleport tested. Native mobile layout NOT TESTED. |
| Clean Score | PASS | Actual confirmed manual inventory and robot cargo removals; invalid/duplicate/temp/sell/construction exclusions; durable migration/rejoin. |
| Full-Moon/region percentages | PASS | Exact full population and weighted incremental totals, no dependence on currently loaded visuals. |
| Milestones | PASS | Real classified region masks, all four thresholds/rewards, repeated callbacks, lost committed responses, rejoin and invalid-region rejection. |
| Compact glass HUD integration | PASS in doubles | Existing menu and single globe button, score panel, collapsible radar, lifecycle teardown and responsive rectangle checks. Native rendering NOT TESTED. |
| 60-second autosave / dirty tracking / staggering | PASS | Production scheduler, no per-dust requests, concurrent collection, serialized saves and bounded budget failure. |
| Unsold handheld inventory persistence | PASS | Rejoin, respawn, overfull premium fallback, sales committed with Coins, lost-response/leave reconciliation. |
| Leave and shutdown | PASS in doubles | Registered callbacks, concurrent final flushing, idempotent release, honest failed-save logging; native server deadline behavior NOT TESTED. |
| Existing receipts and entitlement | PASS in doubles | Same receipt dispatcher/atomic ledger; current pass/trial checks, saved flags confer nothing. Real IDs remain unconfigured and transactions NOT TESTED. |
| Profile size | PASS | Fully cleaned current-Moon fixture: **454,209 bytes** independently serialized. Runtime native JSON guard on every candidate update. Native serialization NOT TESTED. |
| Personal planet instances / global restoration | DEPENDENCY | Existing game has one shared Moon per server. Persistent personal masks are unioned into the active surface; world and personal percentages are labeled separately. Separate owner planets/global synchronization were not created. |

The original data population is 1,572,864 cells in 6,144 chunks. All current-Moon masks fit in one atomic profile, so separate chunk DataStore keys and cross-key reconciliation are unnecessary. Dirty checkpoints serialize the bounded profile, not one request per cell. Details, exact settings, limitations and rollout steps: [Persistence guide](PERSISTENCE.md).

Construction clearances count toward the owner's restoration mask without granting resources or Clean Score, preventing unreachable completion beneath saved structures. Historical totals migrate only from reliable existing counters; historical locations are not fabricated. See [Exploration guide](LUNAR_EXPLORATION.md).

## Checks actually run

| Check | Result | Qualification |
| --- | --- | --- |
| `rojo build default.project.json -o /tmp/DustfallFinal.rbxlx` | PASS | Rojo packaging/structure only. |
| All 190 active `.luau` source files through `luau-compile` | PASS | Syntax/bytecode compilation. |
| `analyze_moon.py --include-dust --include-vacuum --include-base` | PASS for standalone diagnostics | Raw analyzer reports missing Roblox engine definitions; complete engine-aware type/API analysis NOT TESTED. |
| `check_moon.py --place /tmp/DustfallFinal.rbxlx` | PASS | Mathematical gravity/jump/camera/spawn, deterministic terrain, reduced-radius generator boundary test, built entry-script audit. No native character physics. |
| `check_persistence.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_exploration.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_robots.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_monetization.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_equipment.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_economy.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_progression.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_missions.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_gameplay.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_base.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_ui.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_vacuum.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_client_lifecycle.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_storage_feedback.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_dust.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `check_dust_visuals.py` | PASS | Headless production-code tests with explicit engine/cloud doubles. |
| `git diff --check` | PASS | No whitespace errors. |

The persistence suite also tests a final-save outage: it must return failure, retain the last durable record and lease, and log that the final save was not confirmed. An ungraceful crash or prolonged DataStore outage can still lose RAM changes since the last acknowledged checkpoint; no perfect crash-consistency claim is made.

## Files created and modified

This is the complete source/documentation/test/installer change list across both requested updates relative to `f28e034`:

| Change | File |
| --- | --- |
| Modified | [README.md](../README.md) |
| Modified | [docs/CLEANING_ROBOTS.md](../docs/CLEANING_ROBOTS.md) |
| Created | [docs/EXPLORATION_PERSISTENCE_REPORT.md](../docs/EXPLORATION_PERSISTENCE_REPORT.md) |
| Modified | [docs/LIQUID_GLASS_UI.md](../docs/LIQUID_GLASS_UI.md) |
| Modified | [docs/LUNAR_BASE.md](../docs/LUNAR_BASE.md) |
| Created | [docs/LUNAR_EXPLORATION.md](../docs/LUNAR_EXPLORATION.md) |
| Modified | [docs/LUNAR_MISSIONS.md](../docs/LUNAR_MISSIONS.md) |
| Created | [docs/PERSISTENCE.md](../docs/PERSISTENCE.md) |
| Modified | [docs/VACUUM_MK1.md](../docs/VACUUM_MK1.md) |
| Modified | [docs/VACUUM_SHOP.md](../docs/VACUUM_SHOP.md) |
| Modified | [src/base/server/BaseConstructionService.luau](../src/base/server/BaseConstructionService.luau) |
| Modified | [src/base/server/RobotService.luau](../src/base/server/RobotService.luau) |
| Modified | [src/dust/client/DustLayer.client.luau](../src/dust/client/DustLayer.client.luau) |
| Created | [src/dust/server/CleaningStatisticsService.luau](../src/dust/server/CleaningStatisticsService.luau) |
| Modified | [src/dust/server/DustLayer.server.luau](../src/dust/server/DustLayer.server.luau) |
| Modified | [src/dust/server/DustService.luau](../src/dust/server/DustService.luau) |
| Created | [src/dust/server/Exploration.server.luau](../src/dust/server/Exploration.server.luau) |
| Created | [src/dust/shared/CleaningState.luau](../src/dust/shared/CleaningState.luau) |
| Created | [src/dust/shared/CleaningSurfaceIndex.luau](../src/dust/shared/CleaningSurfaceIndex.luau) |
| Created | [src/dust/shared/MapConfig.luau](../src/dust/shared/MapConfig.luau) |
| Created | [src/dust/shared/MapLandmarks.luau](../src/dust/shared/MapLandmarks.luau) |
| Created | [src/dust/shared/SurfaceCoordinates.luau](../src/dust/shared/SurfaceCoordinates.luau) |
| Created | [src/moon/client/GlobeViewController.luau](../src/moon/client/GlobeViewController.luau) |
| Modified | [src/moon/client/HUDLayout.luau](../src/moon/client/HUDLayout.luau) |
| Modified | [src/moon/client/LiquidGlassHUD.luau](../src/moon/client/LiquidGlassHUD.luau) |
| Created | [src/moon/client/MoonMapController.luau](../src/moon/client/MoonMapController.luau) |
| Created | [src/moon/client/RadarController.luau](../src/moon/client/RadarController.luau) |
| Created | [src/moon/client/WaypointController.luau](../src/moon/client/WaypointController.luau) |
| Modified | [src/vacuum/server/CoinLedger.luau](../src/vacuum/server/CoinLedger.luau) |
| Modified | [src/vacuum/server/EconomyService.luau](../src/vacuum/server/EconomyService.luau) |
| Modified | [src/vacuum/server/EquipmentService.luau](../src/vacuum/server/EquipmentService.luau) |
| Modified | [src/vacuum/server/SellService.luau](../src/vacuum/server/SellService.luau) |
| Modified | [src/vacuum/server/Vacuum.server.luau](../src/vacuum/server/Vacuum.server.luau) |
| Modified | [src/vacuum/server/VacuumInventory.luau](../src/vacuum/server/VacuumInventory.luau) |
| Modified | [src/vacuum/shared/EconomyConfig.luau](../src/vacuum/shared/EconomyConfig.luau) |
| Modified | [src/vacuum/shared/LevelConfig.luau](../src/vacuum/shared/LevelConfig.luau) |
| Modified | [src/vacuum/shared/MissionDefinitions.luau](../src/vacuum/shared/MissionDefinitions.luau) |
| Modified | [studio/InstallLargeMoon.luau](../studio/InstallLargeMoon.luau) |
| Created | [tools/build_cleaning_index.py](../tools/build_cleaning_index.py) |
| Modified | [tools/check_economy.py](../tools/check_economy.py) |
| Modified | [tools/check_equipment.py](../tools/check_equipment.py) |
| Created | [tools/check_exploration.py](../tools/check_exploration.py) |
| Modified | [tools/check_gameplay.py](../tools/check_gameplay.py) |
| Modified | [tools/check_missions.py](../tools/check_missions.py) |
| Modified | [tools/check_monetization.py](../tools/check_monetization.py) |
| Modified | [tools/check_moon.py](../tools/check_moon.py) |
| Created | [tools/check_persistence.py](../tools/check_persistence.py) |
| Modified | [tools/check_progression.py](../tools/check_progression.py) |
| Modified | [tools/check_robots.py](../tools/check_robots.py) |
| Modified | [tools/check_ui.py](../tools/check_ui.py) |
| Modified | [tools/gameplay_runtime.luau](../tools/gameplay_runtime.luau) |

## Synchronize and accept

Use `rojo serve default.project.json` and synchronize in Edit mode with the Rojo Studio plugin; then Play. The generated `studio/InstallLargeMoon.luau` is the offline Edit-mode alternative. Do not install both copies of the runtime.

Studio is unavailable in this environment. Follow the reproducible checklists in the two guides before release: real two-client cleaning/replication, globe appearance and input, radar under the Moon, live API access, leave/rejoin across servers, normal shutdown, real pass/receipt behavior, large-mask performance and mobile safe areas.
