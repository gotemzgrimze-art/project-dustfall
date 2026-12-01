# Vacuum equipment progression

> Persistence update: [current saving behavior](PERSISTENCE.md) supersedes any older session-only dust or three-second autosave descriptions below. Handheld dust and personal cleaned-cell masks now persist; routine saves are staggered around 60 seconds.


Five equipment tiers share the existing dust ledger, inventory, Coins store,
selling service and HUD. No Moon, gravity, terrain or dust-renderer changes.

| ID | Price (Coins) | Capacity | Dust/s | Radius |
|---|---:|---:|---:|---:|
| MK1 | 0 | 30 | 5 | 2.5 |
| MK2 | 75 | 75 | 8 | 3 |
| MK3 | 300 | 150 | 12 | 3.5 |
| MK4 | 1,000 | 300 | 20 | 4 |
| MK5 | 4,000 | 650 | 35 | 5 |

`src/vacuum/shared/EquipmentDefinitions.luau` is the source of these values,
model names, nozzle positions and per-tier audio/effects settings.

## Install and play

1. Run `rojo serve default.project.json` and connect the existing Studio Rojo
   plugin. The unchanged project mappings sync every new ModuleScript.
   Alternatively run the regenerated `studio/InstallLargeMoon.luau` in the
   Command Bar in **edit mode**. Do not run an old Phase 1/2 installer afterward.
2. For saving tests, publish a **test copy** and enable Studio API access there.
   The existing `_Studio` store suffix isolates Studio from the live store.
   A failed load keeps Coins unavailable and retries; it never invents a balance
   or replaces saved data with zero. Base plots and their shops wait for a valid
   profile, while the free starter tool can still load.
3. Press Play. Each owner's outdoor workstation is to the right of their base
   entrance, on the ground. It exists before any free construction pad is used.
   It stays outside the eventual wall/roof footprint. The small machine
   footprint is cleared without awarding dust or Coins.
4. Approach **VACUUM SHOP**, press **E** (gamepad X or the native touch prompt).
   Buy at your workstation. Select **EQUIP** after purchase. The existing Tools
   navigation also opens this same menu to browse/equip owned tools anywhere.
5. Close with the existing ×, Escape, or gamepad B. It does not capture the
   camera or create another ScreenGui. Previews are released when the menu closes.
6. Hold the vacuum input, collect real surface cells, then sell using either the
   existing HUD button or the collector's E prompt. Both still pay **1:1**.

Purchasing grants ownership without auto-equipping. Equipping saves selection,
replaces the old Tool and immediately applies the chosen capacity/radius/rate.
If current dust exceeds the target capacity, the change is rejected with
**SELL DUST BEFORE EQUIPPING THIS VACUUM.** No dust is thrown away.

## Real models and import options

The existing MK1 remains in `assets/vacuum_mk1`. New MK2–MK5 assets are under
`assets/vacuum_equipment/MK2` through `MK5`, each containing:

- `Dustfall_MKn_HighDetail.glb`: separately editable source components.
- `Dustfall_MKn_GameReady.glb`: grouped optimized gameplay meshes.
- `Label.png`: original Dustfall wordmark; `Preview.png`: CPU rendering of the mesh.

MK2 has an extended nozzle/power pack; MK3 has three cyclone crowns; MK4 has
dual auxiliary motor housings/rails; MK5 adds an oversized turbine cage, enlarged
chamber and equipment lamps. All retain animated turbine/trigger/fill components.
Generated counts are recorded in `assets/vacuum_equipment/manifest.json`.
Master models are approximately 56–62k triangles and gameplay models 10.4–11.8k.
Every gameplay mesh is well below the current [20,000-triangle per-mesh limit](https://create.roblox.com/docs/art/modeling/specifications).

The client can render the real generated geometry using the existing EditableMesh
pipeline. Source meshes are cached by **equipment ID + component name**, shared
across held tools and previews, and reference-counted on failure/cleanup.
Roblox imposes [Mesh/Image API eligibility, enablement and memory requirements](https://create.roblox.com/docs/reference/engine/classes/EditableMesh).
If allocation or API permission fails, functional **provisional primitive
visuals** appear with an Output warning; these are not the final detailed meshes.

For reliable held-tool visuals without runtime EditableMesh allocation:

1. Use Studio's 3D Importer on that tier's **GameReady** GLB. Preserve node names.
2. Select the imported root Model. In `studio/PrepareVacuumImport.luau`, change
   `EQUIPMENT_ID` to the tier, then run the script in the edit-mode Command Bar.
3. It validates every named MeshPart and creates the correctly sized template
   under `ServerStorage/DustfallAssets/VacuumMK2` (or the other ID).
4. Repeat per tier. Existing templates are protected against accidental overwrite.
   Save the place and keep these templates when syncing Rojo.

The workstation has real Source/GameReady GLBs under
`assets/vacuum_equipment/shop`. To use its imported model, select it and run the
Command Bar snippet below after import. Keep its origin at local (0,0,0), as
exported; the source is 9 studs wide. Without import, the existing modular base
factory builds its detailed native-geometry recipe with functional collision.

```luau
assert(not game:GetService("RunService"):IsRunning(), "Stop Play first")
local selected=game:GetService("Selection"):Get()[1]
assert(selected and selected:IsA("Model"), "Select the imported shop Model")
local storage=game:GetService("ServerStorage")
local assets=storage:FindFirstChild("DustfallBaseAssets")
if not assets then assets=Instance.new("Folder"); assets.Name="DustfallBaseAssets"; assets.Parent=storage end
assert(not assets:FindFirstChild("VacuumShop"), "Rename the previous shop template before replacing")
local model=selected:Clone()
model.Name="VacuumShop"
model.WorldPivot=CFrame.identity
model.Parent=assets
```

Blender cannot execute in this environment. The GLBs, texture maps, previews and
runtime triangle modules **were generated** with Python/trimesh. FBX, `.blend`
and baked normal maps **were not generated**. Optional conversion of all five
tiers is provided by `blender --background --python tools/convert_vacuum_blender.py`.

## Audio

Fifteen original mono WAVs (startup, seamless loop, shutdown per tier) are in
`assets/vacuum_equipment/MK1` through `MK5`. Upload them under the experience's
owner and grant the experience access, then set `Sound.StartId`, `LoopId` and
`StopId` on each definition to those real IDs. No uploaded IDs are invented.
Until then audio hooks are **silent**; turbine, fill and suction particles work.
Motor pitch, volume and particle rate are configurable per tier. IDs remain
blank in source so an unauthorized or unrelated recording is never played.

## Persistence and security

The same `DustfallPlayerData_v1` UpdateAsync record now includes
`equipment={version=1,owned={MK1=true,...},equipped="MK1"}`. Existing Coins,
base stages, sales and unknown progression fields are retained. Existing saves
get MK1 ownership; unknown saved IDs are removed and invalid selections fall
back to MK1. Malformed profile structures are rejected rather than overwritten.

The server accepts only `(action, vacuumId)`, applies shared prices itself,
checks account readiness, ownership, live character, owner-specific shop distance
for purchases, and rate-limits requests. Equipment jobs serialize per player.
The durable ownership flag makes purchase retries safe after a committed write
loses its response. Equip operations lock collection/selling until a known
result; smaller capacities cannot race with collection to discard dust.
Session loss blocks the uncertain job and asks the player to rejoin.
No second inventory or DataStore exists. Dust remains session-only.

## Reproduction and checks

```sh
.venv/bin/python tools/build_equipment.py
.venv/bin/python tools/build_vacuum_shop.py
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-shop.rbxlx
python3 tools/check_equipment.py --luau-dir /tmp/dustfall-tools/luau
python3 tools/check_economy.py --luau-dir /tmp/dustfall-tools/luau
.venv/bin/python tools/check_equipment_assets.py
```

The headless checks execute production purchasing, persistence transformations,
Tools, mesh selection, cleaning/removal replication, selling and actual shop UI
callbacks against explicit engine/cloud doubles. They also cover exact stats,
ownership migration, insufficient Coins, duplicate/rapid requests, lost save
responses, capacity locks, selection reload, respawn uniqueness, preview cleanup,
and rates at 30/60/144 Hz. Existing gameplay/base/gravity/HUD checks are retained.

## Required Studio acceptance tests (not run here)

1. Fresh and existing profile: MK1 loads; old Coins/base progress remain.
2. Before building a floor, find the owner's shop outside the future entrance.
   Check E, native mobile prompt, gamepad X, sign readability and approach collision.
3. At 74 Coins, MK2 is unavailable. Earn/sell one dust; at 75 it is purchasable.
   Rapidly press Buy: exactly one 75-Coin debit and permanent ownership.
4. Equip each owned tier. Check hand grip, distinct detailed model, nozzle facing
   forward, camera clearance, chamber filling, effects and permitted audio.
5. Walk/clean on top, sides and bottom, inside and outside the station. Verify
   matching removed cells on a second client, higher throughput and correct cap.
6. Hold at full storage: no removal/reward. Switch down with 100 dust: reject.
   Sell via HUD and via collector E: exact Coins, empty chamber, resume cleaning.
7. Close/reopen/resize menus on desktop, portrait and landscape mobile. Test
   3D preview allocation failure, reduced transparency/motion, text wrapping,
   CoreGui overlap, scrolling, close while loading, death and respawn.
8. Rejoin and restart a real server: Coins, ownership, selected tool and all base
   stages restore; dust resets to zero; no duplicate Tools/purchase debit.
9. Four-player test: visitors cannot buy at another owner's terminal; each player
   has their own shop. Measure client/server frame time and mesh memory with
   all five previews plus several held vacuums.

Native gameplay, collision, visuals/performance and live cloud outage behavior
remain **NOT TESTED** until those checks run in Roblox Studio/live test servers.

## Changed source map

| Responsibility | Files |
|---|---|
| Definitions and UI state | New `EquipmentDefinitions.luau`, `EquipmentShopModel.luau`; existing `VacuumConfig.luau` now aliases starter defaults |
| Purchase/equip transactions | New `server/EquipmentService.luau`; extended `CoinLedger.luau`, `EconomyService.luau`, `VacuumInventory.luau` |
| Tool and cleaning integration | Updated `Vacuum.server.luau`, `VacuumModel.luau`, `CollectionBudget.luau`, `Vacuum.client.luau`, `VacuumVisuals.luau` |
| Workstation | New `VacuumShopTerminal.luau`, generated `VacuumShopRecipe.luau`; placement in `BaseConstructionService.luau`, reusable recipe support in `BaseModelFactory.luau` |
| Existing HUD | New `moon/client/EquipmentShop.luau`; updated `LiquidGlassHUD.luau`, `HUDModel.luau`, `SellButtonController.luau`; existing `SellService.luau` reports the equipment-switch lock |
| Mesh pipeline | New `build_equipment.py`, `build_vacuum_shop.py`, generated `MK2Geometry*`–`MK5Geometry*` and asset folders; extended `PrepareVacuumImport.luau` and optional Blender converter |
| Checks and distribution | New `check_equipment.py`, `check_equipment_assets.py`; extended economy/gameplay/UI/vacuum/lifecycle tests and their engine boundary double; regenerated `InstallLargeMoon.luau`; README and this guide |

Final automated run: Rojo build and Luau compilation passed; standalone analysis
reported no additional diagnostics after missing Roblox definitions were
separated. Equipment, economy, connected gameplay, base, tool lifecycle, HUD,
storage feedback, Moon mathematics/build entry points, and real asset checks
passed. Full Roblox-aware type analysis and all native acceptance tests above
remain unavailable in this environment.
