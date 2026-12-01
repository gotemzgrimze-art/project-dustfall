# Lunar exploration and restoration

Status: code implemented; automated integration uses explicit engine/DataStore doubles. Native Roblox Studio gameplay, rendering, touch input, live saves and multiplayer performance are NOT TESTED.

## Use and synchronize

Run `rojo serve default.project.json`, connect the Studio Rojo plugin, synchronize, then Play. The complete offline alternative is `studio/InstallLargeMoon.luau` (Command Bar, Edit mode). Keep one installation of the runtime. No asset IDs, new plugins or terrain rebuild are needed.

The left navigation has one globe button; M also toggles the map. Escape/B or X closes it. Drag the globe with mouse/finger; wheel or +/- zooms. Select a region or real station, then Set Waypoint. Click a globe location to set a custom surface destination. Clear removes it. Waypoints guide walking and never teleport. Session-local waypoints are intentionally not saved.

Globe, Statistics and Radar tabs share the existing glass menu. A small score display sits below Coins. Desktop radar can collapse; smaller/touch screens use the Radar tab rather than another overlay. Bearings use the local tangent plane, geodesic distance and current camera heading. Opposite-hemisphere destinations use an explicit ambiguous-direction message.

## Authority and persistence

This repository currently has ONE shared Moon per server, rather than separate owner planets. Personal attributed masks persist in the EXISTING player profile. Joining imports their union into the server's real dust state and broadcasts a compact restoration snapshot. Leaving never redusts the current world. A fresh server restores the masks of joining profiles; this is not one globally synchronized all-server Moon.

The map labels shared surface cleanliness separately from YOUR restoration milestones. Other players' work affects the shared surface but cannot grant your personal milestone rewards. Owned protected construction footprints count toward personal restoration, ensuring the platform cannot prevent reaching 100%; they award no dust, XP or Clean Score. Other owners' imported masks grant no personal progress.

Clean Score is successful attributed manual + robot dust removal only. Server inventory/cargo credit confirms removal exactly once. Selling, Marketplace purchases, invalid requests, debug cleaning and construction award no score. The existing manual collection-XP counter and robot lifetime collection counter provide reliable legacy totals; older cell locations cannot be invented, so historical score is shown without fictional region restoration.

The fixed original population is **1,572,864 units**, with region totals **294,269 / 301,459 / 271,453 / 270,232 / 435,451**. These count EVERY real logical cell, not rendered parts or nearby chunks. Overall progress sums removed units over the full total; it never averages region percentages. Incremental world/region/sector counters avoid full rescans during collection. The scanner returns at most three genuinely dusty nearby sectors; a sector is an aggregate, not a precise deposit marker.

Each profile stores sparse 256-cell masks as 64 hexadecimal characters per touched chunk. Score, masks, milestones and Coins commit in the same session-locked `UpdateAsync` record. Milestone flags and 100/250/500/1,000 Coins at 25/50/75/100% commit together; unknown-outcome retries cannot double-pay. No separate DataStore or reward RemoteEvent exists. Restoration validates mask counts and geographic region allocation; malformed profiles fail closed without replacement defaults.

When changing radius, seed, generation version, spawn direction or cell resolution, regenerate `CleaningSurfaceIndex` with `python3 tools/build_cleaning_index.py --luau-dir /path/to/luau`. Use a new statistics version for incompatible classification changes. Previous surface records remain preserved; they are not mapped to guessed new coordinates.

## Rendering and existing systems

The globe samples existing terrain height and region classification into five simplified mesh sections, about 1,728 triangles. It never clones the high-detail terrain, rocks or dust. If EditableMesh fails or is unavailable, a bounded 864-wedge globe is used. Confirm appearance/performance of that fallback on target devices. Geological region tints stay distinct, locked regions darken, and shared cleanliness changes tint. Native terrain, gravity, camera and vacuum statistics are unchanged.

Station positions come from actual server-created parts (including when streamed out locally). Missing or unbuilt structures are hidden. The controller displays existing owned base/construction site, collector, equipment shop, missions and garage, plus existing other bases; it does not invent future stations.

## Automated checks and Studio acceptance

`python3 tools/check_exploration.py --luau-dir /path/to/luau` executes production state/ledger/services/UI controllers on explicit doubles. It covers all classified Starter-region cells, four reward thresholds, rejoin/response-loss safety, score exclusions, concurrent save/collection, compact reconstruction, malformed-region rejection, tangent bearings above/below the Moon, antipodal safeguards, map ray picking, M/Escape/drag/zoom, live landmark removal, waypoint clearing, fallback limits and teardown. These are not native playtests.

Before release, in a published TEST place with API access enabled:

1. Confirm no duplicate HUD/map/radar after respawn; inspect desktop and small touch screens, bright/dark regions, all five colors and labels.
2. Walk top, sides and underside. Confirm gravity/jump/camera unchanged. Open/drag/zoom/close map and continue vacuuming immediately.
3. Collect real dust; compare Score, storage, region counts and visible holes on two clients. Sell through both methods: Coins change 1:1, Score does not.
4. Select real terminals and a custom location; walk toward them. Confirm bearings/distance, behind-planet handling and Clear.
5. Build tutorial structures. Verify protected-footprint progress without resource/Score credit, real station discovery and accessible entrance.
6. Rejoin another server. Check saved holes and Score; compare personal milestones with separately labeled shared surface progress. Test a second profile and streamed stations.
7. Verify one-time milestone rewards in an isolated test fixture; never expose a production reward/debug button.
8. Test actual EditableMesh permissions and native wedge fallback, memory, frame time, network load and restoration startup time at large saved-mask sizes.

Remaining risks: live DataStore outages and shutdown deadlines, actual mesh/UI appearance, viewport picking with native safe-area offsets, mobile gestures, streaming timing and performance need Studio/live acceptance. Historical locations are unavailable. Personal worlds and cross-server shared-world synchronization are outside this update.
