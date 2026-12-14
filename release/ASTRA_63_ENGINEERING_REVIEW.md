# Project Dustfall engineering review

The final tested gameplay commit is [2907b6ed70a5763419a45d30c24f2b854d3a082d](https://github.com/gotemzgrimze-art/project-dustfall/commit/2907b6ed70a5763419a45d30c24f2b854d3a082d) on `feature/owner-admin-panel`. The baseline was `c881a959c77cca98b0e7bc6775ba502764336d48`. The following documentation commit pins the [Studio playtest](NEXT_STUDIO_PLAYTEST.md) to that gameplay SHA. To record the branch tip separately at handoff, use `git ls-remote origin refs/heads/feature/owner-admin-panel`.

## Findings and changes

| Reproduction | Before | Verified implementation |
|---|---|---|
| First contact on a level starter hit | Spawn put the root 2 studs above the standing offset, outside the 0.38-stud ground acquisition margin. The gameplay test moved the root to standing height before checking. | `src/moon/server/PlanetSpawnService.luau` places it 0.19 studs above the offset when the normal aligns with radial up by at least 0.99. `PlanetMovementController.configure` initializes the manual sensor and publishes ground and locomotion state before readiness. Tests now inspect the actual placement. Explicit checkpoints and tilted hits retain 2 studs of clearance. |
| Controller setup throws after collision configuration | A failed attempt could leave limbs noncolliding and the root with altered physical properties. | `PlanetMovementController.attach` restores each original collision flag and the root properties on rollback. The existing bounded retry reattaches one controller and one force. |
| Accepted jump with positive radial speed at 0.25 seconds | The 0.20-second timer switched to Fall during ascent. At 24 studs/s and 56 studs/s² the ideal apex occurs near 0.43 seconds. | `PlanetMovementController.step` tracks accepted jump intent and velocity along local up until descent, contact or checkpoint. Tests cover equatorial ascent, descent, landing, ledge departure and checkpoint interruption. Actual clip loading and blending need Studio. |
| 30 simulated minutes of snapshot errors and nil replies | The baseline client retained all 18,000 one-record batches. An in-flight request could also block face refresh. | `src/dust/client/DustLayer.client.luau` retained 1,024 records and released all of them after synchronization. A single asynchronous request allows rendering and pushed restores to proceed. The client accepts only a snapshot plus a contiguous suffix that covers the highest observed version. It suppresses obsolete effects during replay. |
| Full 180,000-partial-cell fixture, fresh brush target | The guard at 179,984 skipped all untouched cells, including eligible footprints requiring zero partial slots. The focused baseline test returned zero units. | `src/dust/server/DustService.luau` first processes existing coverage, then groups deferred samples by actual cell. All 16 distinct bits must pass the same swept path, range, region and obstruction callback. The one-unit test returned one manual unit and a separate robot pass credited one automated unit. A denied bit, replay or repeated confirmation earned zero extra credit. Profile merge and reload preserved the result. |
| Narrow touch layouts | At 320 × 480 the navigation popup overlapped Sell by 98 × 48 logical pixels. At 360 × 640 the tutorial extended 104 pixels into the action area. | `src/moon/client/HUDLayout.luau`, `LiquidGlassHUD.luau` and `ReleaseUI.luau` reserve separate rectangles. The tutorial clears Sell and Clean by 8 pixels in the second fixture. The touch button tracks the initiating finger and deactivates the tool on release, cancellation, menu opening or focus loss. R2 remains bound. |
| Final pickup and rapid motor changes | A full tank could suppress the final confirmed pulse. Start and stop sounds could overlap. | `src/vacuum/client/Vacuum.client.luau` consumes each changed collection pulse even if suction has stopped, and stops the opposite transition cue. The final-tank fixture checks a single burst and stopped motor. Sound playback still requires authorized upload IDs. |

[Touch layout comparison](../assets/previews/Touch_Layout.png) uses the production layout functions and the old tutorial placement formula. It depicts rectangle bounds. Run `python3 tools/render_touch_layout.py --luau-dir /path/to/luau` in a clone containing the baseline.

## Engineering decisions

- Roblox describes ground support, acceleration and braking as GroundController responsibilities. The controller supplies the hit frame, normal, material and part. This pass aligns spawn with that contract. It retains radial force compensation, movement tuning and the immediate respawn request. [GroundController](https://create.roblox.com/docs/reference/engine/classes/GroundController) · [ControllerPartSensor](https://create.roblox.com/docs/reference/engine/classes/ControllerPartSensor) · [ControllerManager](https://create.roblox.com/docs/reference/engine/classes/ControllerManager)
- EgoMoose's public gravity state tracker also distinguishes a requested jump from generic airborne motion using local vertical velocity. Dustfall keeps its existing server state and avatar animation bridge. [StateTracker source](https://github.com/EgoMoose/Rbx-Gravity-Controller/blob/main/src/ServerScriptService/GravityController/GravityController/StateTracker.lua)
- Release input goes out immediately, but visible braking still depends on the trip to the server, simulation and replication. Roblox documents potential jitter with explicit server ownership. Client authority would affect trusted positions for cleaning, pads and interactions. A prediction prototype needs latency traces and a reconciliation design first. No evidence yet justifies switching ownership or replacing the simulation. [Network ownership](https://create.roblox.com/docs/physics/network-ownership) · [Server authority and prediction](https://create.roblox.com/docs/projects/server-authority)
- The existing asset and audiovisual suites passed. The environment, six tool models and audio package did not need new geometry or replacement audio. No Studio mesh import or playback was performed. [Audio setup](../assets/audio/README.md)

## Test evidence

Rojo build and compilation of all 247 Luau files passed. All 42 Python check suites exited zero, including character lifecycle, gameplay, client lifecycle, player journey, equipment sessions, persistence, dust stress, robots, events, admin, assets, UI, release and monetization. The new regressions reproduced the old early fall and blocked complete footprint before the fixes. The baseline queue count was measured by loading the previous client in the same outage harness.

Run from the repository root in Bash with the project dependencies and both binaries on PATH. The batch below supplies the actual place to the Moon integration test.

```bash
set -e
rojo build default.project.json -o /tmp/Dustfall63.rbxlx
find src tests studio tools -type f -name '*.luau' -print0 | xargs -0 luau-compile --null
luau_dir=$(dirname "$(command -v luau)")
for suite in tools/check_*.py; do
    args=()
    if rg -q -- '--luau-dir' "$suite" || [[ "$suite" == tools/check_release.py ]]; then
        args+=(--luau-dir "$luau_dir")
    fi
    if [[ "$suite" == tools/check_moon.py ]]; then
        args+=(--place /tmp/Dustfall63.rbxlx)
    fi
    python3 "$suite" "${args[@]}"
done
```

- `tests/dust_resync.spec.luau` also exercises a 1,400-record batch, duplicate and fractional tails, and a pushed snapshot winning a race with a stale reply. A permanently stalled RPC still occupies its request slot. A valid pushed restore can recover the view. If missing records have been evicted, a sufficiently recent snapshot is required.
- `tools/check_dust_visuals.py` triggered a rebuild on edit 208 of a synthetic coarse leaf at 19,420 live triangles and 6,236 vertex IDs. The logical edit survived. An injected second mesh allocation failure released the first staged mesh, switched to wedges, accepted an edit and left zero descendants after teardown. Actual memory limits and fragmented-face cost depend on device and geometry.
- `tests/profile_stress.spec.luau` exercised 10,000 through 180,000 partial cells. The maximum fixture occupied 1,141,203 bytes with the test encoder. Entry 180,001 still fails validation. The limit preserves save headroom. Narrow edge-only passes on untouched ground can still stall at capacity. Finish existing partial areas or center the nozzle over fresh dust. The fallback can yield a visibly cell-shaped cut at this extreme.
- `tools/check_ui.py` exercised 27 safe-area sizes, nine scales and touch/mouse layouts. Tool activation tests used service doubles. The client lifecycle suite repeated 50 avatar replacements. The mobile diagram does not measure native text clipping, CoreGui or touch routing.

## Studio acceptance

Follow the [pinned guide](NEXT_STUDIO_PLAYTEST.md). Record F7 and Output at initial contact and reset, then compare stopping and reversal at zero delay and 50 ms each way. Check the starter cap, slopes, equator and underside with R6 and R15. Capture the first actual drop below rock if it occurs. Test Clean, Jump, Sell, tutorial and audio together on a phone. Profile a heavily fragmented region before and after losing mesh availability, crossing chunk boundaries, changing avatars and rejoining the isolated test save. Native clipping, traction, perceived pressure, animation playback, network feel, device performance and cloud persistence remain unverified.
