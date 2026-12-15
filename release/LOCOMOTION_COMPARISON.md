# Spherical locomotion playtest

Use the [current Studio checkout](NEXT_STUDIO_PLAYTEST.md) for the candidate. The original build is `96416e688be0e7fb13e46da31841010ab577c21d`. The candidate keeps character physics on the server. Cleaning, construction, equipment and reward checks still use the server's character position.

## Reproduced before and after

These numbers come from running the Luau controllers with scripted inputs, velocities, surface normals and camera positions. The harness does not simulate the native constraint solver.

| Scenario | Original | Candidate |
| --- | --- | --- |
| Slope normal (0.6, 0.8, 0), two 144 Hz updates then an uphill velocity tangent to the new surface | Grounded became false | Stayed grounded |
| Positive X then negative X in one server tick on that slope | Still requested positive X | Requested negative X |
| 60 Hz lateral reversal at 18 studs/s, peak unintended lateral look component | 0.05027 | Below 0.000001 |
| Same camera trace, alternating 0.2 stud radial disturbance, settled focus amplitude | 0.100 studs | 0.0142 studs |

The previous sender could wait for a periodic update on reversal and the receiver dropped nonzero updates arriving within 20 ms. Sharp turns now send immediately. A four-message burst allowance retains the sustained 50/s server acceptance limit. Releases bypass that budget. The controller requests 0.10 s acceleration and 0.07 s braking, previously 0.13 and 0.09 s. These are targets. Ground friction, the solver and network delay determine the observed stop.

Ordinary contact uses one radial ray. If a previously supported rig loses the center hit or encounters an unwalkable normal, up to two opposing pairs inside the root footprint check for the same walkable support plane. One-sided hits, mismatched parts and planes differing by over 0.16 studs are rejected. The movement projection and sensor use the same filtered normal. A velocity aligned to the new floor can retain support while the filter catches up. A jump or true separation can still leave it.

The candidate reduces radial acceleration from 56 to 52 studs/s² and launch velocity from 24 to 23.1 studs/s. Ideal level-ground apex changes from 5.14 to 5.13 studs and flight from 0.857 to 0.888 seconds. A 48/22.22 alternative would stay airborne about 0.926 seconds. Check slope grip and landing carefully before keeping the tuning. No extra downward impulse is used to brake.

The camera now filters the follow point with lag capped at 0.65 studs tangent and 0.55 studs radial. Aim updates immediately. One obstruction ray shortens the boom, then it eases out. R6 or custom packs that share a walk and run clip retain the playing track across the threshold. Distinct R15 clips still transition separately.

## Run both builds

Use the same test place, avatar, equipment, camera zoom and frame cap. Leave the debug checkpoints off for timing runs. Stop Play, disconnect Rojo and end any previous serve process with Ctrl+C before switching builds. In the candidate checkout, run the following once in PowerShell with Python and Git available. The destination must be new.

```powershell
python tools/prepare_movement_baseline.py ../dustfall-walk-original
if ($LASTEXITCODE -ne 0) { throw "Baseline preparation failed" }
rojo build ../dustfall-walk-original/default.project.json -o "$env:TEMP\Dustfall-Original.rbxlx"
if ($LASTEXITCODE -ne 0) { throw "Baseline build failed" }
rojo serve ../dustfall-walk-original/default.project.json --port 34872
```

The helper exports the pinned Git source into a separate directory, adds the same F7 display and instruments held input and ground transitions. It never switches controller code in a live session. Connect the plugin in Edit mode. Verify the original displays gravity 56. After both original runs, stop Play and the server, reconnect using the candidate serve command in the playtest guide and verify gravity 52.

1. Use Studio's network simulator with zero added delay, then 50 ms inbound and 50 ms outbound. Record actual ping. The latter adds about 100 ms of round trip travel before scheduling and replication. Use the same settings in both builds.
2. On the level cap, open F7 Movement and stand still. Without turning the camera, hold W for one second, release for two, and repeat five times on clear ground. Save Output lines starting with `[Dustfall walk]`. Record median onset, stop time, stop path and any idle drift. Compare camera Δv during steady straight walking at matching frame rates.
3. Reverse W to S rapidly, strafe, sweep a crater lip both ways and stand still on a slope for ten seconds. Count unexpected contact changes. Jump, check the apex and landing, then run while vacuuming. Repeat on the underside with the optional Studio checkpoints. Reset, test R6 and R15, and check touch and gamepad input. Record clipping, foot sliding, duplicate tools or controllers, and F7 recoveries.
4. Save a screen recording with F7 visible if any issue recurs. Capture a profiler trace and Output warnings. A stable camera can still accompany unstable contact. Inspect radial speed, height error and contact changes separately.

| Studio pass | Onset ms | Stop ms / studs | Contact changes | Camera Δv RMS |
| --- | --- | --- | --- | --- |
| Original, zero | Pending | Pending | Pending | Pending |
| Candidate, zero | Pending | Pending | Pending | Pending |
| Original, 50 ms each way | Pending | Pending | Pending | Pending |
| Candidate, 50 ms each way | Pending | Pending | Pending | Pending |

F7 samples the client replica on Heartbeat. Onset measures from observing held input at rest to 0.02 studs of tangent path. Stop measures from release to both tangent and observed speeds below 0.5 studs/s for 100 ms, excluding that confirmation window from time. Measurement precision depends on frame interval. Contact changes count server transitions since attach. Height error is sampled ground distance minus rig offset. Gravity is the configured inward acceleration. Camera Δv is the RMS change in world camera velocity between frames over the display interval. Turns, obstructions and deliberate acceleration also change it. Use it as a comparison under matched conditions.

## Ownership decision

[Roblox network ownership](https://create.roblox.com/docs/physics/network-ownership) warns that explicit server ownership can cause visible jitter. The candidate addresses avoidable delays and bad contact decisions. The round trip remains. Switching ownership alone would expose position-based interactions to client simulation. That option needs independent server movement history, collision and teleport validation, and interaction checks against the accepted position.

If the delayed run remains poor despite stable contact and the zero-delay run feels good, prototype [Roblox server authority with prediction](https://create.roblox.com/docs/projects/server-authority) in a separate place. It needs shared simulation, synchronized inputs and replay-safe state. The current server PreSimulation callback uses wall-clock timing and performs side effects. Moving it directly into rollback simulation would risk repeated actions. Keep progression outside replay and compare corrections and latency before any rollout.
