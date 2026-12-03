# Project Dustfall visual upgrade v2

## Production geometry

The Research Laboratory now has a twelve-sided panoramic shell, a six-stud entrance opening with parked door leaves, a stepped circular roof, an observatory crown, telescope, antenna, visible workstations, holographic globe table, and sample chamber. Its gameplay export has 5,028 triangles and seven materials.

The Dust Processing Facility now exposes its centrifuge chamber and rotor, filter towers, pump bodies, coupled pipes, rollers, guards, output vessels, and processing display. Its gameplay export has 7,344 triangles and seven materials. The rotor, conveyor, and terminal retain their named components.

The Silo's opaque central core was narrowed so its glass chamber and internal filter details are visible. The Solar Station, starter base, Garage, and collection terminal retain their existing production geometry. Their original showcase images were reviewed before selecting the lab and plant for major reconstruction.

The six vacuum exports have real geometry changes. MK1 gains a compact shell spine. MK2 has a streamlined backbone. MK3 adds paired cyclone pods. MK4 adds swept armor and impact guards. MK5 adds external power cells and illuminated collars. Prismatic Cyclone X gains a separate floating RGB halo with titanium backing and armor mounts. The gameplay tessellation was reduced to accommodate these additions within the existing 12,000-triangle budget.

| Vacuum | Gameplay triangles |
| --- | ---: |
| MK1 | 7,408 |
| MK2 | 8,272 |
| MK3 | 9,904 |
| MK4 | 8,872 |
| MK5 | 10,768 |
| Prismatic Cyclone X | 11,536 |

## Files and reproduction

- The complete previous asset and generator state is preserved by Git tag `assets-before-visual-v2`, at commit `9a722740cba566eedd9859d253e2c275182e5e0f`. The original 64-image showcase is retained under `assets/previews/final_3d_showcase/`.
- Lab and plant geometry is authored in `tools/expansion_quality.py`, called by `tools/build_expansion_assets.py`. Source and gameplay GLBs are in `assets/base_expansion/`, with updated JSON and Luau import manifests.
- Vacuum sources are `tools/build_vacuum.py`, `tools/build_equipment.py`, and `tools/build_prismatic.py`. Their exports remain under `assets/vacuum_mk1/`, `assets/vacuum_equipment/`, and `assets/prismatic_cyclone_x/`. The generators also update the existing Luau runtime mesh data.
- `tools/build_cosmetic_assets.py` regenerates the existing cosmetic collection against the revised equipment geometry. Cosmetic source and gameplay GLBs and manifests remain under `assets/cosmetics/`.
- `tools/render_showcase_v2.py` uses the existing CPU renderer and actual production GLBs. It creates `assets/previews/final_3d_showcase_v2/INDEX.md`, PNGs, comparison sheets, and the showcase ZIP. The before/after sheet loads the previous GLBs directly from the preserved Git tag and uses the same camera and lighting for both versions.
- Source assets are reproducible Python geometry and source GLBs. Blender source files were unavailable in this environment.

## Layout and integration

The Solar Station is now at base-local `(0, 0, 48)`, clearing the slot-one Garage. The Silo is at `(27, 0, -35)`, clearing the alternate Garage position. `BaseConfig.luau` controls these placements and the existing spherical grounding utility is still used. Saved ownership reconstructs at the corrected positions without another purchase.

`tools/check_visual_layout.py` tests actual exported bounds, both Garage orientations, and both pad disks. This is a conservative tangent-plane check. Crater slope clearance and routes across the curved surface still need Studio inspection.

New expansion imports carry `VisualRevision = 2`. `BaseModelFactory.luau` uses panoramic wall collision proxies for the new laboratory and equipment collision proxies for the open plant when these revised templates are installed. The processing prompt moved to the front processing terminal. Existing templates retain their previous collision path until the replacement imports are installed.

## Studio import actions

1. Back up existing templates in `ServerStorage/DustfallBaseAssets` and import the updated `assets/base_expansion/Dustfall_*_GameReady.glb` files through the existing `studio/PrepareBaseExpansionImport.luau` helper.
2. Preserve model and component names from `BaseExpansionImportManifest.luau`, the local origin, and unit scale. Confirm the imported models carry `VisualRevision = 2`.
3. Reimport changed vacuum and cosmetic exports using the existing equipment and cosmetic import guides. Preserve grip, nozzle, turbine, and dust-fill metadata. Existing generated runtime vacuum meshes also contain the revised geometry.
4. Check the lab doorway, archive prompt, processing terminal, both pads, Garage exit, and the relocated Solar and Silo footprints on actual terrain. Inspect native glass, collision proxies, rotor animation, and third-person tool fit.
5. Review the astronaut accessories on R6, R15, and the avatar scales supported by the game. The showcase uses a representative R6 mannequin and the runtime accessory dimensions. Body colors in those previews are illustrative.

Roblox Studio imports, physics, live gameplay, native animation, Marketplace behavior, and device performance remain unverified. The static effects sheet identifies the four runtime ParticleEmitter packs. Animated particle appearance needs an in-engine review.

## Executed verification

- All 32 pre-existing `tools/check_*.py` suites passed with `.venv/bin/python` and `--luau-dir /tmp/dustfall-tools/luau`. This includes economy, equipment, vacuum, gameplay, base, robots, cosmetics, persistence, missions, events, progression, monetization, UI, and asset validation.
- `tools/check_visual_layout.py` passed for both Garage orientations and both purchase pads.
- `tools/check_showcase_v2.py` passed for all 65 PNGs at 1920 by 1080, index links, and byte-identical archived image contents. The original 64-image package also passed.
- Rojo built `default.project.json` successfully to `/tmp/dustfall-visual-v2.rbxlx`. All `src/` Luau files compiled successfully. Python compilation and `git diff --check` passed.
- The initial equipment export exceeded its existing triangle budget. Reduced curve tessellation resolved it, and all final equipment validation passed. A centrifuge-glass seam was welded after the closed-mesh check caught it.
- Two render runs stopped before finishing their packages. Saved images were retained, the renderer gained explicit resume and packaging options, and the completed archive was checked afterward. Comparison-sheet aspect distortion was corrected.
- The before/after comparison, final assembled layout, and representative astronaut sheet were visually inspected in this environment. Studio imports, physics, movement, live gameplay, purchase behavior, native particle animation, and mobile performance were not tested.

Use `tools/render_showcase_v2.py` for a fresh render, `--resume` to recover an interrupted render with unchanged inputs, and `--package-only` to rebuild sheets and the archive from existing images. Delete the affected generated v2 images before resuming after an input mesh change.
