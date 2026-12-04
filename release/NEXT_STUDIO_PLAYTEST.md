# Next Studio playtest

Use branch `feature/owner-admin-panel` and gameplay commit `8a1a5d2b39667f3aa6bf60b3251f8dcc83c11183`. This handoff follows that commit on the same branch. The gameplay tree starts from audit commit `3d97ead`.

## Open the test build

From the repository folder:

```powershell
git switch feature/owner-admin-panel
git switch --detach 8a1a5d2b39667f3aa6bf60b3251f8dcc83c11183
git log -1 --oneline
rojo build default.project.json --output Dustfall-PreStudio.rbxlx
```

Open `Dustfall-PreStudio.rbxlx` in Roblox Studio and press **F5** for a clean build and runtime check. For the full cleaning and rejoin test, synchronize into an existing isolated test experience that has Studio API access:

```powershell
rojo serve default.project.json --port 34872
```

With Play stopped, open that test place and connect the Rojo plugin to `localhost:34872`. Then press **F5**. Choose one install path and check that the place has a single Moon runtime. A local, unpublished place may block DataStore calls and keep the profile from becoming ready. The real save test requires the separate test place and its `_Studio` DataStore suffix. If Studio reports a profile or API error, save the Output and use the isolated test place for the persistence steps.

Press **F7** inside Play to cycle **Movement → Dust → Hidden**. The overlay works in Studio without editing configuration. To enable the existing six checkpoint buttons in the Settings menu, set `StudioDiagnostics = true` in `src/moon/shared/PlanetConfig.luau` and rebuild or resync before Play. The checkpoints include top, sides and bottom.

## 1. Move and stop

- Use a flat area first. Hold **W** for two seconds, release, then reverse direction. Repeat diagonally. Alt-tab while holding movement and check that the avatar stops after focus is lost. With a controller, try a partial stick input.
- Repeat near a crater rim and at the bottom checkpoint. Jump uphill and land on a lower slope. Reset once and repeat the release test.
- Expected behavior is that input drops to zero on release, tangent speed falls promptly, the avatar stays upright relative to the Moon and jumping points outward. Capture any extended coast, snap, repeated Grounded changes, hard bounce or sinking.
- Compare the same run with zero added delay and **50 ms inbound plus 50 ms outbound**, then optionally add jitter. In Studio, use **Test → Device Simulator → Network**, set the values and select **Apply**. Record the settings and measured ping. The F7 movement readout shows sampled input and speed, so a short screen recording with the key release visible is more useful for timing than the overlay alone. [Roblox Network Simulator](https://create.roblox.com/docs/studio/network-simulator)

## 2. Check animations

Stand still, move with a partial stick if available, walk at full input, jump and land. Turn while vacuuming and reset during suction. Repeat with compatible R6 and R15 avatars if available. Expected behavior is idle at rest, walk/run at the corresponding speed, jump and fall in the air, then a transition back to grounded motion. Old tracks should disappear on reset. Keep any animation asset or Animator errors from Output.

## 3. Clean a curve and a chunk crossing

Equip MK1. Make one slow S curve, one diagonal and one full-speed line. Repeat with a wider intake if available. Keep F7 on the dust page for the active chunk, coverage and renderer mode. Use a path long enough for the chunk number to change.

The slow paths should expose rock and have a visible sloped grey shoulder. At full speed the vacuum should tend to clear along the center first. The existing HUD can show **Slow down for a wider clean** when a moving pass uses its whole rate budget. Existing waypoint and other notices take priority. Check the seam from both directions. Check that revisiting a depleted strip awards nothing and that a full tank stops new rock exposure. Compare the native view with the [five technical previews](../assets/previews/dust_v2_verification/).

For a second visual pass, test the wedge fallback in an isolated copy where Roblox Mesh / Image APIs are unavailable. F7 should show the fallback mode. Record any uncovered seams, bright geometry, sinking boots or unexpectedly long redraws.

## 4. Save and reload the same trail

Use the same isolated test experience, account and Studio test store. Record Coins, stored Dust, Clean Score and the location of a distinctive curve across a chunk border. Stop Play and allow the save to finish, then start Play again. Return to the same location. The cut should match and the scores and inventory should reload. If this test profile already has an older square clearing, confirm it is still present. Recheck overlapping passes, then sell and verify the usual 1:1 Coins conversion. An old empty strip should not award Dust or XP again.

## 5. Capture a useful bug report

- Include the gameplay commit, play mode, avatar rig, vacuum tier, region/checkpoint, renderer mode, network settings, and the brief action that reproduced it.
- Open **View → Output** in Studio. Copy the first error, full stack trace and preceding warnings from the relevant client or server. **F9** opens the Developer Console for runtime logs and network data. [Roblox debugging](https://create.roblox.com/docs/studio/debugging)
- Open MicroProfiler with **Ctrl+Alt+F6** on Windows. Capture a short baseline while stationary, then the same interval while turning or cleaning across a chunk boundary. Save a frame dump for large spikes. A Developer Console or Device Simulator capture on a smaller viewport helps separate graphics issues from latency. [Roblox MicroProfiler network capture](https://create.roblox.com/docs/performance-optimization/microprofiler/network)

## Scope of the changes and limits

The server still owns the character assembly through `SetNetworkOwner(nil)`. Classic server-owned physics waits for input to reach the server and the resulting motion to replicate. At 30 input samples per second, steady input has a client sample interval of roughly 33 ms in addition to networking and replication. Release is sent immediately. This can still feel late or uneven at higher latency. Assigning character physics to the client would make the position used by vacuum, pad and interaction checks client-controlled. Roblox's supported prediction and rollback mode requires shared simulation and configuration changes beyond toggling ownership. This pass fixes duplicate focus-release packets and clears stale local input when the avatar becomes unavailable. Locomotion, gravity, character ownership and animation control remain on the current architecture. [Roblox network ownership](https://create.roblox.com/docs/physics/network-ownership) · [Roblox Server Authority](https://create.roblox.com/docs/projects/server-authority)

The new renderer uses the existing 4×4 coverage masks to taper dust shoulders inside approved cleared samples. Mean and configured bounds remain **0.90**, **0.60** and **1.15 studs**. Fast passes prioritize coverage along the stroke before widening it, with the same server budget. Some microcell steps can still be seen close up, old square clearings retain their saved footprint, and movement faster than available suction can still leave narrower paths or gaps. Native movement feel, animation playback, terrain shading, mobile memory and live persistence need this Studio test.

### Automated results

Rojo 7.7.1 built the isolated gameplay snapshot to `/tmp/dustfall-prestudio.rbxlx`. All active Luau files compiled and all 35 repository suites passed on that snapshot. The geometry preview suite also produced all five PNGs. An early preview run exposed a multiple-return error in the new contour's triangle clipping. That error was fixed before regeneration and the final suite. There were no failures in the final run, and native Studio gameplay was not run.

The final suites cover real movement input release and ownership setup, avatar transitions and respawn, one-credit fast straight and diagonal passes, an open one-sample throat, shared-edge vertex agreement, spherical coverage and legacy masks, capacity and rewards, durable save reconstruction, robot collection and event dust.
