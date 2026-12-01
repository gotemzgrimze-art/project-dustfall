# Modular lunar base and Coins integration

> Persistence update: [current saving behavior](PERSISTENCE.md) supersedes any older session-only dust or three-second autosave descriptions below. Handheld dust and personal cleaned-cell masks now persist; routine saves are staggered around 60 seconds.


The [Robot Garage and R1](CLEANING_ROBOTS.md) now extend this base with a fifth,
paid construction stage: Level 30, 3,000 Coins, after the Dust Collector. The four
original tutorial stages remain free.

The active game has one existing 600-stud-radius shared Moon. This revision adds
four separate owner-specific construction plots on its smooth starter cap. It
does not create personal planets or change lunar terrain, gravity strength,
camera, sky or lighting. Plot slots are allocated per server; the saved base
belongs to the player's UserId and reconstructs on their assigned slot on rejoin.

## Install and play

1. Stop Play. Run `rojo serve default.project.json` and synchronize in **Edit mode**.
   The existing mappings now also install DustfallBase and BaseRuntime folders.
   No Moon rebake is needed. Keep existing imported vacuum assets.
2. Publish a **test place**. Enable Studio Access to API Services in its Security
   settings to test persistence. Studio uses `DustfallPlayerData_v1_Studio`;
   published servers use `DustfallPlayerData_v1`. Both Coins and base progress
   occupy the same `player_<UserId>` record. There is no second base DataStore.
3. Play. Wait for the existing Moon/dust initialization and successful profile
   loading. New players start at 0 Coins and 0/30 dust. A pad labelled
   **BUILD FLOOR / FREE** appears at their plot near the spawn area.
   Configure the experience's player limit as four for this four-plot version.
4. Walk onto the circular green disc. After assembly, **leave the circle**, then
   step back on it to buy the next free stage. Repeat for Walls, Roof and Collector.
   Staying on the circle never purchases consecutive stages.
5. Use the entrance ramp. Doors open for approaching owners and visitors.
   The finished collector offers a selling ProximityPrompt to its owner.
   Construction itself has no prompts, click actions or purchase remotes.
6. Collect actual lunar dust with the MK1. The HUD and chamber fill to 30; suction
   stops at capacity. Use **Sell Dust** anywhere or the constructed collector.
   Both call the same SellService. Exactly 24 dust adds 24 Coins and clears storage.

If API access fails, Coins show unavailable and construction/selling remain
disabled while loading retries. Existing saved data is never replaced with default
balances after an error. The vacuum can still initialize and collect up to capacity.
Unsold dust survives character reset but resets on leaving; Coins and buildings persist.

## Actual generated mesh assets

Run `.venv/bin/python tools/build_base.py` with the existing numpy/trimesh/Pillow
environment. This command was executed and produced:

| File under assets/base_station | Contents |
| --- | --- |
| Dustfall_Base_Modules_Source.glb | Higher-detail reusable source library: 35,844 triangles |
| Dustfall_Base_Modules_GameReady.glb | Optimized 20-component library: 8,836 triangles across material groups |
| Dustfall_Base_Assembly_Exploded.glb | Assembled reference with roof raised to expose the interior |
| Dustfall_Base_Preview.png | CPU depth-buffer render of actual assembly geometry |
| manifest.json | Measured triangle counts, component list and available formats |

Counts above describe one copy of each library module, not the entire repeated
station. The library includes reinforced plates/edges, pistons, columns, walls,
rounded corners, window frames/glass, entrance jambs, sliding doors, roof panels,
beams/gables, vents, antenna, lights, pipes, mechanical panels, collector and pad.
Materials use the white/navy/cyan/orange palette. The collector has an actual
ring intake, internal filter, translucent chamber, ventilation and status panels.
Original Dustfall branding is added in Studio by the collector's label.

Blender was unavailable. No .blend, FBX or normal-map bake is claimed. These are
real Python-generated triangle meshes; the native fallback is separately identified.
To use the rounded mesh library in-game:

1. Import **Dustfall_Base_Modules_GameReady.glb** with Studio's 3D Importer.
   Keep separate objects and exact names; do not use the exploded assembly as a template.
2. Select the resulting complete Model. Run `studio/PrepareBaseImport.luau` in
   the Command Bar in Edit mode. It checks every expected mesh, normalizes the
   generated bounds and prepares `ServerStorage/DustfallBaseAssets` templates.
3. Save the place. Factory clones use those templates automatically. Rojo preserves
   imported ServerStorage instances. Check axes, scale, glass and normals in Play.

Without imported templates, the factory assembles working native Roblox geometry
from the same recipes: cylindrical supports, segmented rings, layered panels,
glazed windows and a segmented roof/gable silhouette. This fallback has less
rounded detail than the GLBs; it is not described as imported high-detail mesh art.
No uploaded mesh or sound IDs have been invented. Insert a licensed sound ID in
BaseConfig.ConstructionSoundId to enable the existing construction audio hook.

## Source placement

| Roblox location | Files / responsibility |
| --- | --- |
| ReplicatedStorage/DustfallBase | BaseConfig: stage definitions, four zero prices, dependencies, plot/pad dimensions and palette; BaseRules: availability, colors and re-entry; generated BaseRecipes: reusable geometry/assembly recipes |
| ServerScriptService/BaseRuntime | Base: lifecycle; BasePlacementUtils: radial frames/surface raycasts; BaseModelFactory: reusable assets/colliders; PurchasePadController: grounded owner entry; BaseConstructionService: purchase locks/assembly/collector/doors; ConstructionAnimationController: reusable anchored tweens |
| StarterPlayerScripts/BaseRuntime | Base: local owner/visitor pad colors, pulse, price labels and existing-HUD notifications |
| ServerScriptService/VacuumRuntime | EconomyService/CoinLedger: shared versioned profile and atomic transactions; SellService: one backend for both selling methods; VacuumInventory: capacity/sale locking |
| StarterPlayerScripts/MoonRuntime | Existing LiquidGlassHUD/Theme/Layout/Model/GlassComponents; SellButtonController integrates zero-argument selling intent |

Only the terrain-only ground-ray filter in PlanetMovementController was extended
to recognize base colliders and ramps. Radial forces, character orientation,
jump calculation, input, camera and planet generation remain intact.

## Transactions, permissions and construction

The server polls the owner's live character at 20 Hz. The root must be over the
disc, alive, grounded and raycasting onto that plate. Visitors never substitute
for the owner. Per-pad arming and per-plot transaction locks reject tick spam and
new pads appearing beneath an occupied character. Colors use actual local Coins
and owner permissions; the server independently rechecks price/dependencies.

Purchases use UpdateAsync on the existing profile under its session lease. The
saved stage flag is an idempotency key: retries after a committed-but-lost response
never debit again. Coins and construction flags change in one persistent update.
Construction begins only after confirmation; a crash after saving reconstructs
the purchased stage on rejoin. Saved fields include base.version, ownerId,
purchased.{FloorBuilt,WallsBuilt,RoofBuilt,DustCollectorBuilt}, levels and expansions.
Restored stages assemble immediately without replaying tweens.

Selling similarly commits a session/sequence receipt before consuming locked dust.
Both interfaces share that lock and rate limit. UpdateAsync callbacks preserve
the other system's fields. An uncertain save keeps the request pending rather
than creating a second award. Session loss fails closed and requests a rejoin.

Foundation height samples actual lunar terrain. Telescoping supports reach the
ground; the entrance ramp joins the tangent floor to the surface. Major parts use
simple colliders, while decorative geometry is anchored/noncolliding/nonqueryable.
Construction clears bounded dust footprints through the existing logical dust
ledger, broadcasts silently, and never calls inventory or grants Coins. Permanent
terrain is untouched. Surrounding dust remains cleanable.

BaseConfig.FutureBuildings holds the proposed 250/500/1,000/3,000/5,000 prices as
disabled planning data. Add a complete live Buildings definition with Id, Name,
Price, Prerequisites, Model, Position, Animation, SaveKey and Message, plus a model
recipe/function, to extend the same system. Paid progression is not enabled here.

## Verification and Studio acceptance

```bash
.venv/bin/python tools/check_base_assets.py
python3 tools/check_base.py --luau-dir /path/to/luau
python3 tools/check_economy.py --luau-dir /path/to/luau
python3 tools/check_dust.py --luau-dir /path/to/luau
python3 tools/check_vacuum.py --luau-dir /path/to/luau
python3 tools/check_ui.py --luau-dir /path/to/luau
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-base.rbxlx
python3 tools/check_moon.py --luau-dir /path/to/luau --place /tmp/dustfall-base.rbxlx
python3 tools/analyze_moon.py --luau-dir /path/to/luau --include-dust --include-vacuum --include-base
```

Headless tests exercise actual production modules with explicit engine/DataStore
doubles. They do not constitute Roblox gameplay testing. Studio was unavailable.

| Automated check | Result |
| --- | --- |
| Grounded owner entry, repeat/airborne/dead/visitor rejection | PASS with character/raycast doubles |
| Foundation/pad coordinates on top, bottom and arbitrary radial axes | PASS at 20 slot/orientation combinations |
| Production model factory and collision flags | PASS with instance doubles; all four stages and pressure disc |
| Free prerequisites, persistent stage flags/levels, paid debit/retry rules | PASS using actual ledger/economy modules |
| Overlapping sale/build writes, committed-response loss and failed loads | PASS with DataStore doubles; existing fields preserved |
| Generated GLB geometry, material transparency and fallback part budget | PASS after export/reload |
| Moon/dust/vacuum/HUD regressions and Luau compilation | PASS in headless checks |

The standalone analyzer lacks Roblox engine definitions. Known missing-global
diagnostics are reported separately; passing filtered lint is not a complete
Roblox-aware type/API check. DataStore design follows the official
[shared-record and UpdateAsync guidance](https://create.roblox.com/docs/cloud-services/data-stores/best-practices).

| Required Studio check | Expected result |
| --- | --- |
| Fresh profile, four step-on purchases | Four FREE stages, Coins unchanged; each finishes in about two seconds |
| Stand still through construction / jump onto plate | No automatic next purchase; airborne contacts rejected |
| Two clients, cross onto each other's pads | Private grey visitor pads; owner-only purchases; shared visible station |
| Simultaneous HUD and collector sales / rapid repeats | One inventory payout; 1:1 Coins; chamber and HUD empty together |
| Walk ramp, floor, door and roof; jump indoors | Stable ground detection, no invisible wall in doorway, safe headroom |
| Reset/rejoin/server stop after each stage | One restored station, no assembly replay, no charge or lost Coins |
| Disable API access / interrupt pending saves | No fabricated balance/default overwrite; pending or unavailable UI |
| Bright terrain / Dark Side / four complete stations / mobile | Readable materials and pads; measure frame time, replication and memory |

Native touch/ground contact, animation quality, import orientation, doorway
collision, real cross-server persistence and mobile performance remain unverified.
