# Project Dustfall

Coding agents must follow [AGENTS.md](AGENTS.md) before changing this project.

The [creator-approved game bible](docs/GAME_BIBLE.md) is the authority for future design decisions. Read it before proposing changes to gameplay, art, progression or multiplayer.

Start with the [pinned Studio playtest](release/NEXT_STUDIO_PLAYTEST.md) on `feature/owner-admin-panel`. Use the [asset checklist](release/ASSET_IMPORT_CHECKLIST.md) for optional model and audio installation. The [release integration notes](release/RELEASE_INTEGRATION.md) explain the configuration checks. Archived installers and historical reports may describe earlier builds.

The [pre-launch readiness report](LAUNCH_READINESS_REPORT.txt) describes the live
solo admission safeguard, saved optional tutorial, real-state loading feedback,
touch/controller cleaning input and hidden unconfigured paid offers. Existing
established profiles skip the new-user guide during migration. Nothing is
automatically published; native Studio/cloud acceptance remains outstanding.
[Publishing copy and original artwork specifications](release/PUBLISHING_COPY.txt)
and a [balance review](release/BALANCE_REVIEW.txt) are included.

[Earlier delivery report: exploration and persistent progress](docs/EXPLORATION_PERSISTENCE_REPORT.md) — complete file list, actual checks and remaining Studio acceptance.

The [autosave and persistent progress update](docs/PERSISTENCE.md) extends the
existing profile with staggered 60-second autosaves, saved handheld dust,
session-safe leave/shutdown flushing, request-budget checks and measured profile
size limits. Cleaned-cell masks, score, XP, cargo and inventory share one atomic
record. Native Studio/live shutdown and DataStore acceptance remain unverified.

The [lunar exploration update](docs/LUNAR_EXPLORATION.md) adds a rotatable globe,
spherical radar and waypoints, permanent Clean Score, exact dust percentages and
one-time restoration milestones. Saved personal cleaning masks reconstruct into
the current shared Moon. Headless checks pass; native Studio acceptance remains
unverified.

The [Robot Garage and Lunar Sweeper R1](docs/CLEANING_ROBOTS.md) add a Level 30
3,000-Coin garage pad, a permanent 2,000-Coin autonomous rover, surface-aware
local navigation, real dust/cargo accounting, dock-only 1:1 delivery and charging.
The Robots menu uses the existing workshop window. Six actual GLBs and an
import helper are provided; native visuals remain provisional until mesh import.
Headless tests pass; actual Studio driving, appearance and performance remain
unverified.

The [player progression system](docs/PLAYER_PROGRESSION.md) adds permanent
collection XP, Levels 1–50, up to +40% cleaning speed, region/equipment/mission
level gates, and a compact workshop XP display with progression details.
Existing legitimate equipment and buildings are retained. Future mission tiers
and paid buildings are labeled as future content. Automated checks pass; native
Studio gameplay and live saving still require verification.

The [Lunar Contracts feature](docs/LUNAR_MISSIONS.md) adds an outside mission
terminal (E), four sequential collect/deliver jobs, a compact workshop menu,
persisted progress and once-only Coin rewards. Real dust removals and confirmed
sales drive progress in the existing profile; no separate economy is created.
Studio acceptance is still required; automated checks use explicit engine doubles.

The [Robux storefront and Prismatic vacuum](docs/MONETIZATION.md) add one compact
bag icon, Coins/Premium/Codes/More tabs, durable Developer Product receipt grants
inside the existing Coins profile, and live pass/trial checks for a new RGB
vacuum. **Marketplace IDs are unconfigured**; buttons remain disabled until the
three Developer Products and one pass are created in Creator Hub. Actual Robux
purchases and native Studio gameplay have not been tested.

The [five-tier vacuum shop](docs/VACUUM_SHOP.md) adds an owner-specific outdoor
workstation (E), workshop equipment cards/3D previews, fixed-price purchases,
saved ownership/selection, and shared cleaning at 5–35 dust/s with 30–650 storage.
MK2–MK5 have generated source/gameplay GLBs; original motor WAVs need uploading
before audio IDs can be configured. Automated integration and asset checks are
provided; native Studio gameplay, appearance and performance remain unverified.

See the [gameplay logic audit](docs/GAMEPLAY_AUDIT.md) for verified fixes and the
remaining Studio acceptance checks. Headless integration now exercises the actual
vacuum scripts, two dust replicas, collector E callback, HUD selling controller,
capacity, construction and shared persistence. This is not a native playtest.

The [modular lunar base](docs/LUNAR_BASE.md) now adds owner-only circular step-on
pads for FREE Floor, Walls, Roof and Dust Collector stages, animated assembly,
saved construction progress and 20 original reusable GLB components. Synchronize
with Rojo, enable Studio DataStore access in a published test place, and import
the gameplay modules for the rounded mesh appearance. Native geometry is available
before import. The collector and HUD share persistent **Coins**, exactly
**1 Dust = 1 Coin**. In-engine acceptance remains unverified.

The free [Handheld Lunar Vacuum MK1](docs/VACUUM_MK1.md) now connects the real dust
ledger to a 30-unit inventory, animated chamber and server-validated Tool input.
The [asset handoff](docs/ASSET_HANDOFF.md) lists the source and gameplay GLBs,
mesh previews, triangle budgets and Studio installation steps. Import the game model for production visuals, or enable runtime mesh APIs.
Native Tool/IK/gameplay acceptance still requires Roblox Studio.

The active HUD uses [Retro Lunar Workshop](docs/GAME_BIBLE.md#retro-lunar-workshop), with shared
components, responsive menus and accessibility policies. Its Sell Dust button,
Coins balance and storage meter read authoritative server state.

## Active build: one large Moon

The active build now also includes [full-Moon removable dust](docs/FULL_MOON_DUST.md).
It adds sparse authoritative cleaning data and adaptive client visuals. The Studio
hold-F debug bypass is now opt-in (`DustConfig.DebugEnabled=false` by default),
so normal cleaning always fills inventory. All six vacuums use this same ledger. Preferred mesh
rendering needs Mesh/Image APIs; a labelled coarse wedge fallback is provided.
Native visual quality, seams and performance still require Studio acceptance.

The active Rojo project loads `src/moon`, `src/dust`, `src/vacuum`, `src/base`, `src/events` and `src/admin`: a 600-stud-radius Moon with
recessed terrain craters, five regions, radial gravity, normal jumping, a planetary
camera and brighter lighting. Use the [Studio guide](release/NEXT_STUDIO_PLAYTEST.md) for the current Rojo build and sync procedure. Terrain generates before the first spawn unless already baked.

Validation: `python3 tools/check_moon.py --luau-dir /path/to/luau/binaries` and
`rojo build default.project.json -o /tmp/dustfall-large-moon.rbxlx`.
Native collision, controller stability and visual quality still need Studio tests.

**The sections below describe archived work.** Old `src/server`, `src/client`,
`src/shared`, Phase 1/2 installers and the small GLB assets remain saved but are
not active. Do not run the older installers over the current build. Their
Credits currency, selling station and additional planets are not part of the active game.

## Phase 2 cleaning prototype

Use [the Phase 2 installation and test guide](docs/PHASE2.md) and
`studio/InstallPhase2.luau` for the current complete prototype. It adds starter
dust, a free handheld vacuum, a storage/Credits HUD and a test selling station
to the existing Phase 1 movement scene. The older Phase 1 installer remains
available as a movement-only snapshot. Studio playtesting is required.

## Phase 1 prototype

Start with [the Studio installation and playtest guide](docs/PHASE1.md).
Paste `studio/InstallPhase1.luau` into Studio's Command Bar in Edit mode in a
fresh Baseplate, then press Play. It installs modular scripts and generates two
spherical test worlds with radial movement, a local-up camera and charged jumps.
Studio playtest validation is still required before advancing to Phase 2.

## Cartoon Moon asset

The Roblox-ready model is `assets/Dustfall_CartoonMoon_GameReady.glb`.

In Roblox Studio, open the 3D Importer, import that GLB, set the resulting
`MeshPart` to `Anchored = true`, and initially position its center at
`(0, 0, 0)`. The Moon is approximately 220 studs in diameter and its smooth
buildable cap points toward +Y. Cleanable dust should be implemented as a
separate layer rather than baked into the Moon texture.

To regenerate all Moon assets:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements-moon.txt
.venv/bin/python rebuild_moon.py
```

## Night-space environment

`src/server/SpaceEnvironment.server.luau` configures a permanent starry night,
subtle blue ambient lighting, thin distance haze, color grading, and restrained
bloom. Roblox's decorative celestial bodies are disabled so they do not compete
with the playable Cartoon Moon.

The repository includes `default.project.json` for Rojo. Run `rojo serve` from
the repository and connect Roblox Studio with the Rojo plugin, or copy the
environment script into `ServerScriptService` manually.
