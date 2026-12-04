# Movement repair and Dust V2

The old controller used server-owned radial physics with a single ground probe, a relatively wide contact margin, and no complete bridge from radial contact to avatar animation. Its movement packets arrived at up to 20 Hz. A lost release could leave movement active for 0.45 seconds. The old place already set global gravity to zero. Double gravity was therefore a risk if the setting changed, rather than an established cause of the reported Studio behavior.

## Movement

The server still owns one ControllerManager and one radial VectorForce per character. The client sends an immediate release and samples active keyboard, touch, and stick movement up to 30 Hz. The server's stale-input cutoff is 0.22 seconds. Grounded movement uses a 0.13-second acceleration ramp and 0.09-second braking ramp, and the ground probe uses separate enter and exit margins. Gravity drops from 70 to 56 studs/s² and the force cancels configured global gravity. Jump impulses use radial up, and the target walk speed is 18 studs/s. These values are in `PlanetConfig.luau`.

The motion bridge uses grounded status, radial jump phase, and measured tangent speed. It plays the avatar's available idle, walk, run, jump and fall clips through its Animator. Landing blends into locomotion, with a dedicated clip if the avatar provides one. Tracks are reused until the character changes. The server publishes motion phases and emits the Humanoid landing transition. Native rig, controller, and animation behavior still need Studio checks.

## Dust

- Visual depth changes from 0.65 studs on average to 0.90, with configured bounds of 0.60–1.15 studs. Moon terrain remains the collision surface.
- A server brush traces between recent validated nozzle hits. It clips candidates to a bounded swept radius, checks region and nozzle reach, and confirms terrain line of sight. Losing the hit, switching to event deposits, or ending suction drops the stroke history.
- Each original cube-face cell contains a 4×4 sample mask. Sixteen new samples are required to remove one Dust unit and grant the existing rewards. Overlap cannot collect the same sample twice. The narrow center of a fast pass is collected before its edges. Moving faster than the vacuum's throughput can complete can leave gaps or a narrower trail.
- The client redraws affected leaves and their partial neighbors with rounded corners and visible sidewalls. Close contours use EditableMesh when available or wedge geometry when allocation or capability checks fail. Distant partial cells use a simplified dust surface until approached. Legacy fully cleared cells retain their existing footprint. At close zoom, the sample resolution remains finite and some edge steps may be visible.
- Long-lived state remains sparse. A fully covered cell compacts into its old bitmap bit. V2 stores only partial cells as six printable hex characters per entry, inside the same profile and guarded save transaction. V1 profiles load with their existing masks, scores and milestones, and acquire V2 coverage data on their first partial update.
- Saved counts and the map use fractional region coverage on the original region index. Clean Score and the inventory still count whole approved Dust. The robot uses the same coverage state and its existing cargo and score hooks. Event deposits use their separate ledger.
- New fragmentation is bounded at about 180,000 partial cells. Near that limit, a brush can finish existing partial cells but cannot open new ones. The worst-case mask text and keys are under 1.6 MB before the rest of the profile and its 3.5 MB overall limit. An isolated patch of fewer than sixteen eligible samples cannot pay a whole Dust on its own.

## Verification

Rojo built the isolated repair to `/tmp/dustfall-movement-dust-v2.rbxlx` and the active source compiled with Luau. The built place includes one Moon and one dust entry per context, alongside the new animation and diagnostic clients. All 35 automated suites passed in the isolated repair. The gameplay suite was rerun after extending it to exercise avatar track reuse and cleanup. The headless geometry test covers curved sweeps, radius differences, overlap, face crossings, capacity and save encoding. The renderer test exercises both mesh and wedge contour updates. These checks use test doubles for Roblox physics, graphics and Animator behavior.

## Studio checks

1. Rebuild with Rojo. Use **F7** in a Studio playtest to cycle movement, dust, and hidden diagnostics. For the existing checkpoint buttons, enable `StudioDiagnostics` in `PlanetConfig.luau` before building.
2. Walk, stop, turn and jump with R6 and R15. Check walk/run blending, vacuum pose, respawn, frame stability over crater edges, and the underside. Try partial thumbstick input and touch controls.
3. Make slow diagonal turns and full-speed passes with MK1 and a wider vacuum. Compare the cut edge, storage and rock exposure. Cross a nearby face or chunk boundary, then leave and rejoin. Compare the saved trail, carried Dust and Clean Score with the pre-rejoin values.
4. Check both normal EditableMesh mode and wedge fallback. Profile the camera at a heavily cleaned base and near a contour. Use Studio's isolate-data settings when testing against an older test profile and work through a robot return cycle and one event.
5. Inspect the [geometry comparison](DUST_V2_COMPARISON.png). It is rendered from the production brush coverage and contour triangles in the Luau harness.

Roblox references consulted [ControllerManager](https://create.roblox.com/docs/reference/engine/classes/ControllerManager), [GroundController](https://create.roblox.com/docs/reference/engine/classes/GroundController), [Humanoid](https://create.roblox.com/docs/reference/engine/classes/Humanoid), [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh).
