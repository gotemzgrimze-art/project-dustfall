# Environment and experience playtest

Tested gameplay revision **63f5d3a640bbd4c636dd7e9c6da5ccdeb01759c2** on `feature/owner-admin-panel`. The handoff commit adds documentation. Its full SHA is available in the [history of this report](https://github.com/gotemzgrimze-art/project-dustfall/commits/feature/owner-admin-panel/release/ENVIRONMENT_AND_EXPERIENCE_UPDATE.md).

## World and first impressions

PlanetGenerator dresses the existing raycast locations with paired fractured wedges or a single imported outcrop. Seeded bearings, width and mineral tint vary across the surface. The five height-to-width ratios are 0.38 in Starter Grounds, 0.26 in Dust Plains, 0.62 in Crater Fields, 0.90 in Meteor Highlands and 0.55 on the Dark Side. A local color correction eases between regional tints every time the region changes, with a small brightness lift on the dark hemisphere. The original crater silhouettes and spawn cap supply the terrain and clear walking space. Larger backed signs identify the two starter workstations beside the existing construction pad. The decoration version can refresh an already baked world independently of its terrain signature.

The reduced-radius generator fixture placed 235 outcrops with 470 noncollidable fallback wedges. Replacing the fallback with the template produced 235 clones and zero additional voxel writes. A two-piece fallback costs more instances than the old one-ball fallback. Profile this on a low-memory device.

[Five fallback silhouettes reconstructed from production wedge transforms](../assets/previews/environment/Regional_Outcrops.png). The orthographic technical preview uses normalized width for comparison. Generate it by capturing stdout from `tools/check_moon.py` and running `python tools/render_geology.py LOG OUTPUT.png`.

## One optional artist asset

Deliver one joined Y-up rock mesh, nominally 6 × 4 × 7 studs, with a level ground contact patch centered in X/Z. Use an asymmetric broken shoulder, two offset strata, one deep fracture and broad bevels that read from third-person distance. Aim for 300–900 triangles, clean outward normals and one opaque neutral-grey material. Keep crevice shading subtle enough for regional tinting. Bake scale/rotation and keep the silhouette distinct from either side. The runtime changes aspect ratio and rotates about local surface up.

1. Import your GLB or FBX in the isolated Studio place. Select the resulting **MeshPart**, move it out of the importer wrapper, and name it **LunarFormation**.
2. Put the single childless, Archivable MeshPart directly at **ServerStorage/LunarFormation**. Use opaque geometry with a neutral color or neutral built-in texture. Apply any material details to the mesh itself. Runtime slate material, regional Color and bottom-center PivotOffset are assigned to each clone.
3. Save the template in the test place, sync the Rojo project, then Play. Inspect a slope and the underside. Outcrops should sit at the surface, allow movement and vacuum rays through, and leave the starter cap clear. A missing/incompatible template uses the wedge fallback. No custom mesh was uploaded in this update.

## Sustained dust workloads

The production sweeper, state masks, snapshot round trip and client renderer ran for 720 brush ticks per route. Counts below compare the previous renderer on the same trace with this revision. Repeated microcell deltas within a batch now share one coarse-cell neighbor search after the final masks have been applied.

| Route | Awarded units | Partial cells | Packed mask bytes | Neighbor address calls, before → after |
|---|---:|---:|---:|---:|
| Straight | 1,440 | 838 | 6,372 | 54,096 → 34,968 |
| Curved | 1,405 | 1,137 | 7,846 | 52,520 → 34,568 |
| Scattered | 1,440 | 2,880 | 17,280 | 46,080 → 23,040 |
| Stationary overlap | 3 | 4 | 24 | 96 → 64 |
| Robot brush | 1,440 | 892 | 6,696 | 51,800 → 33,656 |
| Heavy brush | 3,111 | 1,340 | 9,384 | 176,568 → 71,440 |

Awarded units, final packed sizes and cell update counts matched for all six routes. At 240, 480 and 720 scattered ticks, partial cells grew to 960, 1,920 and 2,880, while mask payload grew to 5,760, 11,520 and 17,280 bytes. These sizes exclude table overhead, keys, profile JSON and the rest of the save. The heavy test models a replenished storage budget. Separate player-journey tests cover selling, full storage and real equipped capacities. The robot workload exercises its brush and accounting boundary. The robot suite covers navigation and delivery.

The stress suite also counts production contour triangles for a sample of final partial cells. The mesh backend reserves capacity below 19,500 triangles and 58,000 vertices per mesh. In wedge fallback each emitted triangle can require two wedge instances. Engine heap, GPU buffers, replication bytes, frame time and real long-session behavior need MicroProfiler/device measurements. The stress run measures finite workloads. The existing renderer can exceed its detail target for sufficiently fragmented coverage.

## Effects and sound

The tool motor follows suction intent accepted by the server. Intake dust bursts follow a separate confirmed permanent/event collection pulse. Start and stop, tier-specific motor tone, fill smoothing, RGB lights and spin use the equipped model. Mesh-record vectors are cached during animation. Low quality limits dust effects and nozzle lights. Reduced motion suppresses turbine rotation in equipped visuals and event arrivals. Robot outlet alignment only runs during unloading, idle geometry can skip identical updates, and the robot simulation keeps its existing 0.1-second tick. Render quality and sound are client presentation settings.

Integrated the existing unpublished Dustfall synthesis work. There are 30 original sound designs, each with a 48 kHz master and 24 kHz mono upload WAV. The six motors have distinct synthesis and equipment pitch. Other cues cover pickup, full storage, sales, equipment, levels, assembly, terminals, robot machinery, lunar arrivals and reward/UI feedback. Mission claims use the confirmed reward cue. Existing local SoundGroups apply the Settings volume. Files, generated waveform preview, configurations and tested loop seams are listed in the [audio manifest and upload guide](../assets/audio/README.md). Upload only to the owning experience or authorized creator, grant the experience access, and enter each approved rbxassetid in `src/moon/shared/AudioConfig.luau`.

## Verification and Studio handoff

Rojo built `default.project.json` into a 3.2 MiB place. Luau compiled the source tree successfully (25 KLOC). All 41 `tools/check_*.py` suites exited zero, including asset validation, geology integration, character and client lifecycle, equipment session recovery, player journey, robots, audio and dust stress. The fragmented sample emitted 776 triangles across 16 sampled partial cells, which can require up to 1,552 wedges in that sample. The six upload motor loops measure −8.4 to −8.3 dBFS RMS and −3.9 dBFS peak before runtime volume and mixing. Real perceived loudness and native playback remain Studio checks.

Use [the pinned Studio setup](NEXT_STUDIO_PLAYTEST.md). Check visibility of the terminals and dust at normal camera distance, sample each region, and compare Auto and Low on a small device. Perform a 20-minute cleaning session on both mesh and wedge paths. Record instance count, graphics/physics memory, redraw spikes and network traffic before cleaning, after crossing a highly fragmented area and after respawn. Test sound loudness and loops after uploads, including silence on release, unequip and reset. Repeat the existing spawn, no-clipping, grounding and latency checks. Native Roblox rendering, physics, cloud behavior, mobile FPS and authorized audio playback remain unverified.
