# Long-session performance and persistence

Baseline: `450d6e4f4a4f449e8e6188cf36e91250cafdf169` on `feature/owner-admin-panel`. Tests use the standalone Luau VM, production modules, and the repository's Roblox service doubles. Native Studio, real DataStore latency, mobile FPS and GPU memory were not measured.

## Fragmented profiles

Each fixture places partial coverage across all 6,144 chunks of the Moon before placing a second cell in any chunk. Every cell has eight of sixteen bits set, with deterministic variation in the mask. Thus the maximum fixture contains 180,000 distinct partially cleaned cells and 90,000 units of permanent cleaning. The fixtures exercise the state that a long session can accumulate. They do not simulate the time a player would spend earning it. The existing six-route brush stress test covers the actual manual and robot sweep paths.

Medians from three fresh processes per revision on the same host. Times are milliseconds. JSON size includes a complete representative ledger profile, encoded by the headless HTTP-service double. The packed and restored heap columns show additional live Luau KiB after forced GC relative to that fixture's starting heap. Restored heap includes the live world, source profile and validated copy. It excludes native objects, transient peaks and network buffers. Both revisions had the same median heap and serialized sizes.

| Partial cells | Profile bytes | JSON encode before → after | Validate before → after | Restore before → after | Packed heap KiB | Restored heap KiB |
|---:|---:|---:|---:|---:|---:|---:|
| 10,000 | 121,194 | 7.3 → 7.5 | 22.1 → 14.5 | 49.6 → 33.3 | 636 | 1,820 |
| 50,000 | 361,198 | 14.4 → 14.5 | 70.8 → 41.8 | 228.2 → 172.1 | 890 | 2,779 |
| 100,000 | 661,203 | 27.4 → 30.6 | 134.0 → 85.8 | 448.2 → 326.7 | 1,288 | 3,817 |
| 180,000 | 1,141,203 | 43.1 → 40.6 | 226.8 → 154.5 | 738.1 → 543.3 | 1,690 | 5,755 |

Validation runs `CleaningState.read` with its untrusted-input checks. Restoration runs `DustService.restore` into a fresh world with a coroutine scheduler and independent comparison of every restored mask. This excludes the separate regional recount, native frame scheduling, downloads and rendering. Encoding time varied in both directions. No encoder change was made.

* **Validation and restoration.** `DustGrid.eachPartial` streams six-character records without allocating a lookup table for every chunk visited by the reader. The reader retains sorted-key, mask-range, complete-cell overlap and total-count checks. `DustState.cover` resolves the chunk address once and returns its previous mask. Restoration uses that mask to publish exactly the newly added bits. An incremental partial update reuses the chunk table until its last partial entry is removed.
* **Rewards and limits.** Replaying all masks added zero coverage at every scale. The persistent mark path also returned zero additional manual score for an overlap. Restoring over an existing mask delivered only the difference, once. The production save validator accepted 180,000 entries and rejected 180,001. A sweep over untouched cells at capacity returned zero Dust. The existing live guard begins reserving space at 179,984 partial cells, so this limit can become visible to a player with exceptionally fragmented progress.
* **Byte limit.** Separately, the maximum fixture was padded with preserved metadata to approximately 1 KiB below and above the production 3,500,000-byte guard. The actual Economy.open/UpdateAsync transform admitted the smaller profile and refused the larger write, preserving the previous stored record. Real profiles can contain additional equipment, purchases and milestones. The 1.14 MB result is specific to this fixture.

## Runtime and mobile

| Production path | Evidence and decision |
|---|---|
| Radar and map summary | `CleaningStatisticsService.hotspots` now samples crater height after ranking and discarding candidates. Twelve queries returned the same 36 hotspot IDs in the same order. Height evaluations fell from 303 to 36. The angular scan still visits 1,536 directions per query. |
| Client startup and idle work | `DustLayer.client` releases the startup snapshot references after installing the renderer, skips cosmetic settings lookup for silent changes and starts its four-wakeups-per-second debug task and focus remote only for enabled Studio debugging. |
| Wedge fallback | `DustBackend.wedges` builds the same oriented wedge halves directly. This removes three temporary Lua descriptor tables per nondegenerate input triangle. In a 50-cycle partial-hole rebuild test both versions produced 121 fixture wedges per cycle and zero retained descendants after teardown. This change reduces short-lived allocations. It does not reduce the native instance count. |
| Equipped tool and respawn | Fifty consecutive simulated avatar replacements exercised the production vacuum client's binding and cleanup. Each activation sent one start intent. Sounds, nozzle lights, particle anchors and visual folders were removed after unequip. This test uses a visual-factory double. |
| Camera, robot, effects and adaptive quality | Camera collision rays follow the current avatar. Robot Heartbeat processing uses the configured tick. Vacuum maintenance samples equipped tools every 0.2 seconds, while cosmetic animation follows client simulation. Auto already uses saved graphics quality or the touch-device fallback. Low reduces particle bursts and suppresses nozzle illumination. There was no device trace to justify changing these rates, decoration density or shadow settings. |

### Risks for the next Studio run

1. Use an isolated Studio save. Compare Low and Auto for 30 minutes on a low-memory phone, covering a fragmented area and repeatedly returning to it. Record frame-time percentiles, instance counts and Lua, graphics and mesh memory after warm-up, at 10-minute intervals, and after leaving the area. Compare the EditableMesh and fallback paths. In-place face removals retain some unused vertices until a mesh batch is replaced. Fragmentation can exceed the planner's soft leaf target.
2. Reset 50 times while equipping, vacuuming and opening menus. Check live Sound, ParticleEmitter, tool, connection and model counts after collection. Compare memory after warm-up with memory after the final teardown. The doubles verify ownership and cleanup logic but cannot establish engine-level memory stability.
3. Test delayed startup snapshots and failed resyncs with Network Simulator. The client queues deltas until a valid snapshot arrives. Prolonged snapshot failure can grow this queue. A bound would need a version-aware resync policy to preserve all approved changes.
4. With the diagnostics overlay, capture restoration and time-to-playable on a heavily fragmented isolated profile. Check radial spawn collision, robot credit, event-dust isolation and ordinary selling after reconnect. Capture the real profile byte count and any DataStore failure.

## Reproduction

Run from the repository root with the project Python dependencies, Rojo and Luau installed. Substitute your Luau binary directory.

```sh
rojo build default.project.json -o /tmp/DustfallStress.rbxlx
find src tests -type f -name '*.luau' -print0 | xargs -0 luau-compile --null
python3 tools/check_profile_stress.py --luau-dir /path/to/luau
python3 tools/check_dust_stress.py --luau-dir /path/to/luau
python3 tools/check_dust_visuals.py --luau-dir /path/to/luau
python3 tools/check_client_lifecycle.py --luau-dir /path/to/luau
```

For a baseline comparison, run the same fixtures against the baseline production modules and compare the printed measurements. The final regression assertions for bounded radar sampling and in-place partial updates intentionally distinguish the optimized version.

### Verification result

Rojo built the place, all 234 Luau files under `src` and `tests` compiled, and all 42 automated suites passed across the full run and one corrected invocation. The batch runner initially omitted the required `--luau-dir` argument for the new profile stress suite. It exited during argument parsing. The explicit command above then ran the complete suite successfully. The other 41 suites passed in the batch, including persistence, equipment sessions, respawns, robots, events, player journey and visual topology.
