# Project Dustfall pre-Studio gameplay polish

The latest polish is on `feature/owner-admin-panel`, based on the Movement and Dust V2 audit at `3d97ead`. The [gameplay changes and preview renders](../assets/previews/dust_v2_verification/) are in commit [`8a1a5d2`](https://github.com/gotemzgrimze-art/project-dustfall/commit/8a1a5d2). The [Studio playtest guide](NEXT_STUDIO_PLAYTEST.md) was added in [`22b2b94`](https://github.com/gotemzgrimze-art/project-dustfall/commit/22b2b94).

## What changed

| Area | Result |
|---|---|
| Movement input | Focus loss sends one immediate stop. An unavailable avatar clears stale local input. |
| Network ownership | The server still owns character physics through `SetNetworkOwner(nil)`. This can add visible latency. Client ownership would require additional validation because the vacuum and interaction checks rely on server-side character position. The Studio guide describes how to measure the current behavior. |
| Dust edges | Partial clearings now taper down to the rock inside the authorized coverage. The cut looks smoother in the technical renders, though small steps remain close up. The 4×4 save masks and mean depth of 0.90 studs remain in use. |
| Fast passes | The server spreads available coverage along a stroke before widening it. The HUD can suggest slowing down when a moving pass exhausts its budget. Fast passes can still narrow or leave gaps when suction cannot keep up. |

## Technical previews

These images compare the old whole-cell brush with the current production coverage and contour implementation. They were generated headlessly and show geometry rather than Studio rendering.

[Straight](../assets/previews/dust_v2_verification/straight.png) · [Curved](../assets/previews/dust_v2_verification/curved.png) · [S-shaped](../assets/previews/dust_v2_verification/s_shape.png) · [Diagonal](../assets/previews/dust_v2_verification/diagonal.png) · [Chunk crossing](../assets/previews/dust_v2_verification/chunk_boundary.png)

![Old and current S-shaped vacuum trails](../assets/previews/dust_v2_verification/s_shape.png)

## Verification and next playtest

Rojo 7.7.1 built the isolated gameplay tree, all active Luau source compiled, and **35 of 35 automated suites passed**. The checks include movement input release, single-credit fast passes, matching contour vertices at a chunk seam, v1/v2 save reconstruction, robot cleaning and separate event dust. An early contour generation error was corrected before the final run.

**Roblox Studio gameplay remains untested.** Follow the [Studio playtest guide](NEXT_STUDIO_PLAYTEST.md) to compare stopping and reversing with and without simulated latency, check avatar animations, test slow and fast strokes across a chunk boundary, and confirm the trail and Clean Score survive rejoining. Press **F7** to cycle diagnostics during the test.
