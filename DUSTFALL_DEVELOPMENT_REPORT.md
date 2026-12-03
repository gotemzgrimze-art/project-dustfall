# Project Dustfall development report

This follow-up to the [previous audit](LAST_THREE_PROMPTS_AUDIT.md) records the Garage regression fix, the two local implementation commits, and the final 3D showcase.

## Garage and Base Expansion

The construction service previously selected the first unfinished building for a single pad. Adding the expansion buildings to that sequence meant that the Garage pad disappeared behind the expansion chain.

The four free starter builds and the Robot Garage now use the original pad sequence. After the starter base is complete, a second pad offers the next expansion building independently. The server continues to validate levels, prerequisites, ownership, and Coin balance before purchasing either type of building. Saved ownership uses the existing profile.

| Building | Level | Coins | Prerequisites and benefit |
| --- | ---: | ---: | --- |
| Solar Power Station | 5 | 500 | Four free starter builds. Powers the expansion and unlocks its construction chain. |
| Dust Storage Silo | 10 | 1,500 | Solar station. Adds 30% handheld vacuum capacity, rounded up. |
| Lunar Research Laboratory | 15 | 3,000 | Solar station and silo. Shows saved discoveries. |
| Dust Processing Facility | 20 | 6,000 | Research lab. Offers repeatable contracts that count verified Dust sales. |
| Robot Garage | 30 | 3,000 | Dust Collector. Keeps its own purchase path. |

The fix is in `src/base/shared/BaseConfig.luau` and `src/base/server/BaseConstructionService.luau`. The regression suites in `tools/check_gameplay.py` and `tools/check_robots.py` passed, including the Level 5 Solar purchase and the independent Garage pad.

## Cosmetic Monetization

The local implementation includes the cosmetic catalog, Shop tabs, server ownership checks, saved equip selections, free unlocks, and runtime appearance updates. It includes 16 source and gameplay GLB pairs and the import and setup documents. The four proposed cosmetic Pass IDs are still `0`, so those bundles are unavailable for purchase. The existing Prismatic Cyclone X and Coin pack offers retain their prior configuration.

The main implementation is in `src/vacuum/shared/CosmeticDefinitions.luau`, `src/vacuum/server/CosmeticService.luau`, and `src/moon/client/CosmeticShop.luau`. The local `COSMETIC_RELEASE_REPORT.md` captures the import, artwork, and storefront details.

## Final 3D showcase

The showcase renderer produced **64 PNGs at 1920 × 1080** from the project's gameplay GLBs. It covers all six vacuums, the seven requested buildings, Lunar Sweeper R1, and the available cosmetic model variants. The major models have front, rear, and close-up views. The scene renderer uses embedded GLB material colors.

All items below are in the local repository at `assets/previews/final_3d_showcase/`.

| File | Contents |
| --- | --- |
| `INDEX.md` | List of all images with links |
| `Vacuum_Lineup.png` | Six original vacuums |
| `Vacuum_Skins.png` | Five vacuum skins |
| `Robot_Skins.png` | Lunar Sweeper variants |
| `Astronaut_Suits.png` | Three astronaut accessory sets |
| `Base_Buildings.png` | Seven building models |
| `Base_Themes.png` | Three base theme variants |
| `Complete_Moon_Base.png` | Assembled building layout from authored offsets |
| `Vacuum_Effects_Reference.png` | Static equipment reference for four Roblox particle effects |
| `Dustfall_Final_3D_Showcase.zip` | Downloadable bundle containing the 64 PNGs and index once the showcase commit is published |

I corrected cylinder orientation in `tools/build_expansion_assets.py` and regenerated the four expansion buildings' source and gameplay GLBs, previews, and manifests. The Solar foundation now lies flat and the silo tank is upright.

## Verification

- Rojo built `default.project.json` successfully and every Luau file under `src/` compiled.
- All **32 automated suites passed** using the project Python environment and Luau tools. The sweep included Base, Economy, Gameplay, Robots, Cosmetics, Persistence, all asset checks, and the new showcase check.
- The showcase check confirmed the exact image roster, image dimensions, index links, and ZIP integrity.
- Roblox Studio import, live gameplay, Marketplace purchases, and device performance were **not tested**. Animated vacuum particles still need Studio review. The assembled base uses tangent-plane placement offsets and shows a possible Solar Station and Garage clearance issue to check in Studio.

## Local commits

| Commit | Contents |
| --- | --- |
| `2c158d79a12e46d22bbee39e9894b37de7baa16c` | Base Expansion and Cosmetic Monetization source and assets, including the independent construction pads |
| `9a722740cba566eedd9859d253e2c275182e5e0f` | Corrected expansion GLBs, renderer, showcase validator, PNGs, index, and ZIP |

This GitHub branch publishes the report. The two implementation commits and showcase files are saved in the local repository.
