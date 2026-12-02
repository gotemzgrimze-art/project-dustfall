# Cosmetic update release report

## Implemented and code checked

- One existing Shop icon still opens the consolidated Shop. It now contains Featured, Vacuum Skins, Vacuum Effects, Robot Skins, Base Themes, Astronaut and Supporter tabs alongside the existing Coins, Premium Vacuums, Codes and More tabs.
- The cosmetic catalog has five paid vacuum finishes, four paid suction effects, three robot finishes, three base themes, three paid suits and a Supporter set. Six free/earnable choices are also defined: Starter Moon, Silver Cleaner, Cyan Flow, Meteor Trail, Legendary Explorer and Researcher Accents.
- The server verifies permanent Pass ownership for the requesting player before equip, using the detailed `Owned` result when supported and excluding active trials. The four new IDs remain `0`, so their purchase buttons are disabled. Cosmetic selections save through the existing leased player profile; access is rechecked on use. Unknown saved cosmetic IDs are dropped without blocking an older account from loading.
- Vacuum material colors and bounded suction particles are applied without touching cleaning statistics. Robot visuals and base colors change locally without changing navigation or collision. Suit accessories use noncolliding welds and restore after character load; imported suit meshes are used when Studio templates exist. The Supporter set includes a verified nameplate and a small base flag that can be equipped alongside a base theme.
- Sixteen actual source/gameplay GLB pairs and sixteen previews were exported. Their triangle counts, materials and nodes are recorded in `assets/cosmetics/manifest.json`. The preview images are rendered from those meshes. The Studio helper prepares imports in `ServerStorage/DustfallCosmeticAssets`; one requested preview at a time is replicated to the Shop for at most 20 seconds.
- Owner admin commands can inspect verified cosmetic status, equip an already owned item and reset a cosmetic group. Server authorization remains in the central owner-only dispatcher.

## Not complete for a public paid release

- **No new Pass IDs are configured.** The four cosmetic bundles cannot be purchased yet. No live Roblox purchase, Pass check, personalized offer or rejoin was tested.
- **No cosmetic GLB has been imported into Roblox Studio.** Gameplay uses the established equipment/robot/base geometry with appearance changes. Imported GLBs provide Shop previews; only imported suit parts are also used directly as gameplay character accessories. The additional MK5 skin accent meshes in the exported GLBs are not yet adapted to all five playable vacuum tier models.
- Base theme exports currently cover the original station model. The runtime color system also colors named parts in the four expansion buildings, but imported expansion meshes with different naming/material setups still need native Studio inspection.
- No separate original cosmetic sounds were uploaded. Existing sound hooks remain; no SoundId was invented. Mobile UI, third-person visual quality, R6/R15 suit fit, native transparency, actual import scale, Marketplace behavior and device performance are **NOT TESTED**.
- The existing Prismatic Cyclone X is a separate, gameplay-advantaged Pass definition. Its statistics were preserved pending an owner decision and a sales check. Existing Coin packs also remain unchanged.

## Checks performed

- `/tmp/dustfall-tools/rojo/rojo build default.project.json -o /tmp/dustfall-cosmetics-final.rbxlx` passed after the final edits; all active `src/*.luau` files compiled with `luau-compile` (12 KLOC). `git diff --check` passed.
- `tools/check_cosmetics.py` passed with isolated Marketplace and RemoteFunction doubles: verified ownership, unauthorized equip, malformed IDs, rate limit, earned unlocks, saved selections, failed ownership query, unchanged capacity/Coins and temporary preview loading.
- `tools/check_cosmetic_assets.py` passed all 16 GLB pairs for existence, finite geometry, normals, materials, separated moving pieces and preview files.
- The full `tools/check_*.py` sweep ran 31 suites after the two-lane construction-pad fix. The sweep runner omitted `--luau-dir` for `check_release.py`, so its first invocation failed at argument parsing; rerunning that suite with the required argument passed. **All 31 suites pass when invoked with their required arguments.** `check_gameplay.py` now verifies the Solar expansion pad can purchase at Level 5 while Garage remains available; `check_robots.py` verifies the Garage lane remains independent.
- No Roblox Studio, published server, live DataStore or Marketplace gameplay test was performed.

## Manual Creator Hub and Studio actions

Follow [`COSMETIC_IMPORT_GUIDE.md`](COSMETIC_IMPORT_GUIDE.md) and [`COSMETIC_PRODUCT_SETUP.md`](COSMETIC_PRODUCT_SETUP.md). Import the 16 optimized GLBs, inspect and save the resulting MeshParts, configure four real Passes with IDs and prices, and run a published test purchase/rejoin. Do not advertise unconfigured paid products.

## Files in this cosmetic delivery

- **Created:** `src/vacuum/shared/CosmeticDefinitions.luau`, `src/vacuum/server/CosmeticPassConfig.luau`, `src/vacuum/server/CosmeticService.luau`, `src/moon/client/CosmeticShop.luau`, `src/moon/client/AstronautCosmetics.client.luau`, `src/base/client/BaseCosmetics.client.luau`, `studio/PrepareCosmeticImport.luau`, `tools/build_cosmetic_assets.py`, `tools/check_cosmetic_assets.py`, `tools/check_cosmetics.py`, `assets/cosmetics/` and the four `COSMETIC_*.md` documents.
- **Modified for cosmetics:** `src/vacuum/server/CoinLedger.luau`, `src/vacuum/server/EconomyService.luau`, `src/vacuum/server/Vacuum.server.luau`, `src/vacuum/client/Vacuum.client.luau`, `src/vacuum/client/VacuumVisuals.luau`, `src/base/server/RobotService.luau`, `src/base/shared/RobotVisualFactory.luau`, `src/base/client/RobotEffects.client.luau`, `src/moon/client/MonetizationShop.luau`, `src/admin/server/AdminCommandService.luau`, `src/admin/client/Admin.client.luau`, plus regression fixtures in `tools/check_*.py`.
- The worktree also contains the earlier unfinished base-expansion files and edits. They were preserved; they are not part of a finished cosmetic import.
