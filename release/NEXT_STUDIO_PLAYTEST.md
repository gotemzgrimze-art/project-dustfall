# Next Studio playtest

This handoff pins the tested gameplay source on `feature/owner-admin-panel`. The Sol audit and player journey report retain their historical test results and link here for the current checkout.

Keep this page open on GitHub while checking out the gameplay revision. Start with the pinned gameplay commit below. The [locomotion comparison](LOCOMOTION_COMPARISON.md) describes a historical baseline. The default gravity for this playtest is 52. See the [release integration notes](RELEASE_INTEGRATION.md) and [import checklist](ASSET_IMPORT_CHECKLIST.md) for asset setup.

Follow the [remaining release tasks](RELEASE_TASKS.md) for setup and manual release gates. Keep your synced test place private.

## Open the test build

Run these commands in PowerShell from a folder where `dustfall-studio-playtest` does not already exist.

```powershell
git clone --branch feature/owner-admin-panel https://github.com/gotemzgrimze-art/project-dustfall.git dustfall-studio-playtest
Set-Location dustfall-studio-playtest
$revision = "0120d29d74c9f8d999525ec8a82ef96a9d6d0693"
git switch --detach $revision
if ($LASTEXITCODE -ne 0 -or (git rev-parse HEAD) -ne $revision) { throw "Wrong gameplay revision" }
if (git status --porcelain) { throw "Expected a clean checkout" }
git rev-parse HEAD | Tee-Object -FilePath "$env:TEMP\Dustfall-tested-commit.txt"
rojo build default.project.json --output "$env:TEMP\Dustfall-PreStudio.rbxlx"
if ($LASTEXITCODE -ne 0) { throw "Rojo build failed" }
rojo serve default.project.json --port 34872
```

Build and serve from the checkout above. Open an isolated Studio test place with Studio API access enabled. With Play stopped, connect the Rojo plugin to `localhost:34872`, confirm one Moon runtime and `Workspace.FallenPartsDestroyHeight = -10000`, then press **F5**. The runtime uses `DustfallPlayerData_v1_Studio` in Studio. Use the synced test place for gameplay. The generated file is the build check. Copy the SHA from `$env:TEMP\Dustfall-tested-commit.txt` into your results. Use the Rojo workflow for this revision. Archived installers and bundled place snapshots can contain older scripts.

Use a separate published test experience. Set Max Players to 1, enable Studio API access only there, and use a single player. Before adding optional assets run `python tools/check_release_config.py` with Luau on PATH. Confirm the unconfigured items are intentional. Use the linked checklist to import optional art while Play is stopped. Keep Studio DataStores isolated.

In Play, press **F6** or **F4** and choose **Assets**. Use **Missing** to select and copy missing or invalid templates. Use **All** and **Refresh** after equipping the MK1, opening shop previews, visiting terminals or building. An installed template can be unused. The Now line describes observed geometry. Stop Play for the [batch import](ASSET_IMPORT_CHECKLIST.md#prepare-a-batch-in-edit-mode) and save the place before restarting. Use **Back** to return to the walk tuning panel.

Press **F7** inside Play to cycle **Movement → Dust → Hidden**. The overlay works in Studio without editing configuration. For optional top, side and bottom checkpoints, run a separate explicitly labeled pass with `StudioDiagnostics = true` in `src/moon/shared/PlanetConfig.luau`. Build and serve that pass from the same modified checkout and record both the SHA and the local config change.

## Retro Lunar Workshop

- On first join, check the cream loading card, Moon and tutorial. Resize from phone portrait to landscape, then tablet and desktop. Check for clipped headings or overlap with the Roblox top bar.
- Open each menu on bright and dark terrain. Check white button labels in normal, selected, disabled, pressed and gamepad focus states. Try Settings → Stronger outlines and reduced motion. Read the map legend, mission rewards, cosmetic availability and equipment comparisons at each scale.
- Approach a terminal. Test the displayed key, gamepad button and touch prompt separately. Confirm one interaction, walk away and reset. Check that the prompt disappears and returns once. Check research and processing scroll areas on a phone.
- Build the floor and reopen Base. The preview takes a snapshot when opened. Very dense plots (over 420 visible anchored parts) keep the text overview. Check a new build after reopening, then close the menu and inspect PlayerGui for a leftover WorkshopPlot.
- Capture a screenshot, viewport size, input device and interface scale for any clipping. Report font fallback, unreadable controls and model framing separately.

## Quality and feel pass

- In single-player Studio Play press **F4** or **F6** in the game window for live tuning. Try F4 if Studio consumes F6. Close hides the panel and leaves the applied values in place. **Reset** restores the starting settings. Ending Play discards all changes. There is no tuning remote in published servers.
- Begin with Reset. Walk diagonally up a crater, release, reverse, jump, then repeat while cleaning. Check the same route using Quick and Soft. Both presets match the baseline theoretical jump height by changing launch speed with gravity. Use + and − for individual adjustments. The text box reflects server-applied values. Copy the fields using Ctrl+A and Ctrl+C while focused. Keep them with your F7 video and network settings. These fields are a partial configuration. Preserve the other PlanetConfig fields.
- Open **Vacuums** at the workstation. Compare the thumbnails and large preview with the held tools. Check the nozzle is visible, the displayed improvements match the current loadout and the next action updates after a purchase or equip. Repeat at 80%, 100% and 120% scale with a phone, laptop and gamepad. Read the base menu, step on a pad and verify price, missing requirements, benefit and one completion message.
- Vacuum while moving. Watch for fragments missing the nozzle, puffs hiding cut edges or effects persisting after unequipping. Fill the chamber, sell, and check for a single reward cue with authorized effects configured.
- [Equipment layout](../assets/previews/workshop/Equipment.png) and [icon sheet](../assets/previews/workshop/Icons.png) are technical previews. Run `python tools/preview_quality.py` with Luau and luau-compile on PATH, Pillow, NumPy and DejaVu Sans on Linux to reproduce. The card data, preview cameras and mesh vertices come from the equipment harness. Typography, shading and GUI compositing are approximations.

### Optional soundtrack test

The default playlist is empty. Upload your original ambient tracks, grant the test experience audio access, and put the resulting quoted `rbxassetid://` URIs in order inside `Music.Tracks` (the `Tracks={}` field of `src/moon/client/AmbientMusic.luau`). Rebuild and serve the same edited checkout and record that local change. Configure sound effects separately in `src/moon/shared/AudioConfig.luau`.

After preference sync, one playable track loops. Multiple tracks rotate with an eased overlap up to four seconds. An unresolved track is skipped after twelve seconds for that session. Check the transition through a reset, turn music down while keeping effects audible, rejoin with music muted and check that no initial note plays. Check actual experience permissions and Output if silent. The current build has no authorized music or effects IDs configured.

## 1. Time reset and recovery

On the first spawn and after each reset, record the first visible frame and F7 ground distance, motion and recovery count. With a nearly level starter hit, expect contact from the first controller frame and no initial drop animation. Record any dip below rock, sustained sliding or extra recovery. The dust itself is a visual layer. Repeat with a saved base and R6 and R15 avatars.

- Reset using the Roblox menu, then separately trigger an ordinary death from the **server** Command Bar during Play with `game:GetService("Players"):GetPlayers()[1].Character:FindFirstChildOfClass("Humanoid").Health = 0`. Run each case twice. Filter **View → Output** for `[Dustfall respawn` and capture the server and client lines for the same UserId. The trace measures the request, CharacterAdded, the engine return, rig readiness, radial attachment, first camera/input frame, vacuum restoration and observed playability. The client samples final readiness in the existing UI loop, so a small interval is expected between readiness and the final line. The intentional death delay is zero. Measure the first playable frame against the 2–3 second target on a healthy connection.
- On reset, repeat once during vacuuming and once while equipping an owned upgrade. Verify one vacuum, one movement controller, one gravity force, responsive camera/input and current equipment. Record Coins, Dust, XP and one distinct cleared trail before reset, then confirm all four afterward. A legitimate equipment transaction may finish while the character is absent.
- Compare reset and death logs stage by stage. Roblox's reset can invalidate cached avatar appearance, so an engine loading interval can differ from ordinary death. Keep the full timing log when either case is slow. [Roblox Player loading order](https://create.roblox.com/docs/reference/engine/classes/Player#LoadCharacterAsync)
- Simulated bad rigs and replaced DataStore leases are covered by the headless suites. Use the isolated test profile for a normal purchase, save and rejoin. Record any stuck pending indicator, duplicate charge or unexpected rejoin message with the preceding Output lines.

## 2. Move and stop

Run the [original and candidate protocol](LOCOMOTION_COMPARISON.md) for five starts and stops at each latency. Save the client Output lines matching `[Dustfall walk]`. F7 now includes observed movement onset, stopping time and path, radial speed, contact transitions, standing height error and camera velocity variation. The tests exercised these calculations with scripted samples. Native measurements remain pending.

- Confirm Workspace → FallenPartsDestroyHeight is -10000 after syncing. Use a flat area first. Hold **W** for two seconds, release, then reverse direction. Repeat diagonally. Alt-tab while holding movement and check that the avatar stops after focus is lost. With a controller, try a partial stick input.
- Repeat near a crater rim and at the bottom checkpoint. Jump uphill and land on a lower slope. Reset once and repeat the release test.
- Expected behavior is that input drops to zero on release, tangent speed falls promptly, the avatar stays upright relative to the Moon and jumping points outward. Capture any extended coast, snap, repeated Grounded changes, hard bounce or sinking.
- Compare the same run with zero added delay and **50 ms inbound plus 50 ms outbound**, then optionally add jitter. In Studio, use **Test → Device Simulator → Network**, set the values and select **Apply**. Record the settings and measured ping. F7 shows sampled input and speed, physics owner, recovery count, and client frame interval. Record the key release and the stop together to measure response time. [Roblox Network Simulator](https://create.roblox.com/docs/studio/network-simulator)

## 3. Check animations

Jump at the equator and at the starter cap. Compare the F7 state to the apex, then descend, land and walk off an uphill ledge. The ascent state should persist while moving outward after a jump. A ledge departure alone should show freefall. Check the actual clips as well as the state names.

Stand still, move with a partial stick if available, walk at full input, jump and land. Turn while vacuuming and reset during suction. Repeat with compatible R6 and R15 avatars if available. Expected behavior is idle at rest, walk/run at the corresponding speed, jump and fall in the air, then a transition back to grounded motion. Old tracks should disappear on reset. Keep any animation asset or Animator errors from Output. Check that a delayed avatar animation load recovers and that switching cameras while moving does not leave stale input.

## 4. Clean a curve and a chunk crossing

Equip MK1. Make one slow S curve, one diagonal and one full-speed line. Repeat with a wider intake if available. Keep F7 on the dust page for the active chunk, coverage and renderer mode. Use a path long enough for the chunk number to change.

The slow paths should expose rock and have a visible sloped grey shoulder. At full speed the vacuum should tend to clear along the center first. The existing HUD can show **Slow down for a wider clean** when a moving pass uses its whole rate budget. Existing waypoint and other notices take priority. Check the seam from both directions. Check that revisiting a depleted strip awards nothing and that a full tank stops new rock exposure. Compare the native view with the [five technical previews](../assets/previews/dust_v2_verification/).

For a second visual pass, test the wedge fallback in an isolated copy where Roblox Mesh / Image APIs are unavailable. F7 should show the fallback mode. Record any uncovered seams, bright geometry, sinking boots or unexpectedly long redraws.

## 5. Save and reload the same trail

Open Settings and change volume, UI scale, camera sensitivity, motion, opacity, quality, simplified effects and unlock visibility. Check the immediate response. Wait for Settings pending to clear and the last save time to update. Rejoin and check the choices. Repeat while vacuuming. Check Output for snapshot retries and the fragmented face warning. Where the warning appears, walk across the area and inspect close detail, distant transitions and memory on both the mesh and fallback paths.

Use the same isolated test experience, account and Studio test store. Record Coins, stored Dust, Clean Score and the location of a distinctive curve across a chunk border. Check F7 Dust for the last save status and profile size. Stop Play, allow the save to finish, then start Play again. Return to the same location. The cut should match and the scores and inventory should reload. If this test profile already has an older square clearing, confirm it is still present. Recheck overlapping passes, then sell and verify the usual 1:1 Coins conversion. An old empty strip should not award Dust or XP again.

## 6. Verify mobile controls and synchronization

- In Device Emulator and on a phone, try portrait and landscape at minimum, default and maximum UI scale. Expand navigation, collapse the tutorial, hold Clean, drag off the button and release. Repeat with a second finger steering. Verify Sell, Jump and Roblox controls remain reachable and changing focus stops suction. Fill the final storage slot and check for one last collection effect.
- During sustained vacuuming, add network delay, cross a chunk boundary and reset. Restore normal network settings and compare the visible trail to a rejoin. Capture any repeated snapshot warning, stalled redraw or duplicated feedback. Use the isolated save only. The [engineering review](ASTRA_63_ENGINEERING_REVIEW.md) lists the headless failure cases and residual limits.

## 7. Capture a useful bug report

- Include the gameplay commit, play mode, avatar rig, vacuum tier, region/checkpoint, renderer mode, network settings, and the brief action that reproduced it.
- Open **View → Output** in Studio. Copy the first error, full stack trace and preceding warnings from the relevant client or server. **F9** opens the Developer Console for runtime logs and network data. [Roblox debugging](https://create.roblox.com/docs/studio/debugging)
- Open MicroProfiler with **Ctrl+Alt+F6** on Windows. Capture a short baseline while stationary, then the same interval while turning or cleaning across a chunk boundary. Save a frame dump for large spikes. A Developer Console or Device Simulator capture on a smaller viewport helps separate graphics issues from latency. [Roblox MicroProfiler network capture](https://create.roblox.com/docs/performance-optimization/microprofiler/network)

## Scope of the changes and limits

The server still owns the character assembly through `SetNetworkOwner(nil)`. Classic server-owned physics waits for input to reach the server and the resulting motion to replicate. At 30 input samples per second, steady input has a client sample interval of roughly 33 ms in addition to networking and replication. Release is sent immediately. This can still feel late or uneven at higher latency. Assigning character physics to the client would make the position used by vacuum, pad and interaction checks client-controlled. Roblox's supported prediction and rollback mode requires shared simulation and configuration changes beyond toggling ownership. The production controller sends input release on focus loss and clears stale input when the avatar becomes unavailable. [Roblox network ownership](https://create.roblox.com/docs/physics/network-ownership) · [Roblox Server Authority](https://create.roblox.com/docs/projects/server-authority)

The renderer uses the existing 4×4 coverage masks to taper dust shoulders inside approved cleared samples. Mean and configured bounds remain **0.90**, **0.60** and **1.15 studs**. Fast passes prioritize coverage along the stroke before widening it, with the same server budget. Some microcell steps can still be seen close up, old square clearings retain their saved footprint, and movement faster than available suction can still leave narrower paths or gaps. Native movement feel, animation playback, terrain shading, mobile memory and live persistence need this Studio test.

### Automated coverage

Rojo built the pinned gameplay revision. All 269 Luau files under src, tests, studio and tools compiled. All 46 automated suites passed. The Studio asset suite checked 89 local GLBs, matched 824 component names and bounds across 41 import inputs, prepared 69 template Models with service doubles and exercised all six Tool factories through the shared vacuum loader. It also checked missing and duplicate imports, broken templates and fallback detection. No real assets were uploaded or imported in this run.

Native physics, device layouts, imported material appearance, audio rights, player data and platform settings still require a real playtest. Save the Missing report, a screenshot of any visual discrepancy, both Output logs and the SHA from the command above.
