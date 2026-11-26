# Full-Moon removable dust

This adds visual dust and session cleaning data to the existing 600-stud Moon.
No Moon terrain, crater, radius, movement, gravity, camera, lighting or Sky source
is changed. Permanent terrain is the authoritative lunar collision surface;
constructed bases have their own colliders, and dust has no collision.
No vacuum models, inventory economy, shops or automation are added.

## Architecture

The logical grid is a six-face cube projected onto the sphere. Each face has
512×512 cells, grouped into 16×16-cell chunks. All 1,572,864 cells start dusty
without allocating per-cell objects. Only edited chunks allocate 32-byte removal
bitmaps. Chunk counters support adaptive subdivision. Duplicate removal returns
false, and a cell remains removed for the lifetime of the server. There is no
regeneration or cross-server saving yet.

At the center of a cube face, cells are approximately 2.34 studs across; near
corners they are smaller. Directional mapping has no pole singularity, covers
the underside and all five regions, and gives shared directions at face seams.

Each client renders all six faces, using adaptive quadtree leaves. Nearby leaves
reach individual cleanable cells. Distant untouched leaves merge into coarse
quads; partly cleaned leaves subdivide so a small clean path does not become a
whole erased chunk. Fully clean leaves disappear. Incoming server events remove
already-rendered geometry immediately, subdividing coarse leaves around a small
hole when necessary. Initial full coverage appears progressively while the six
faces are constructed; inspect the face count in Settings diagnostics.

Native terrain rays supply vertex positions and normals. Dust top vertices are
offset along those normals by a deterministic depth around 0.65 studs, clamped to
0.4–1.0. Distant streaming misses use the existing analytic cratered height field
and are resampled when approached. Seven subtle neutral-grey shades surround
#99989A. Sand material, zero reflectance, no shadows and no collision/query/touch
produce a shallow coating rather than large physical blocks.

## Renderer selection and requirements

The preferred backend creates client EditableMesh faces and MeshParts through
AssetService. Mesh vertices are deduplicated. Each face targets 4,500 quads for
optional detail; exact cleaning holes can require more. Geometry is split into
bounded mesh batches of 900 initial quads (9,000 triangles including skirts),
with reserved capacity for incremental subdivision and API-limit checks.
All visual parts have CanCollide/CanTouch/CanQuery=false,
so the existing movement and camera raycasts ignore them.

EditableImage masking was evaluated but is not used. Roblox limits displayed
EditableImage updates and imposes editable-asset budgets; texture masks alone also
do not provide terrain-following dust geometry for native Terrain. Both mesh and
image APIs require the experience's Mesh/Image APIs security setting. See
[EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh)
and [EditableImage](https://create.roblox.com/docs/reference/engine/classes/EditableImage).

Enable **Allow Mesh / Image APIs** in Studio Experience Settings > Security (or
the corresponding Creator Dashboard setting), subject to Roblox's requirements.
The client probes creation and catches allocation/display failures instead of
assuming access. No external mesh assets or ownership permissions are required
for constructing empty meshes, but experience security and memory budgets apply.

When those APIs fail, built-in thin WedgeParts form segmented surface triangles.
This fallback needs no uploads or Editable APIs. It uses a smaller near-detail
radius and targets 850 quads per face. Exact fragmented holes can exceed that
target and increase instance count. Swapping a face briefly holds its old and
new representation. This fallback is more expensive in instance count and has
coarser distant detail; Settings diagnostics label it explicitly. It is not the preferred
production/mobile renderer.

## Explicit limitations requiring Studio validation

- Full logical coverage is verified, but native visual continuity is not. Coarse
  triangles interpolate between terrain samples; steep voxel/crater curvature can
  create floating edges, penetration or cracks. Near refinement and mesh skirts
  reduce this, but the fallback has no skirts and worse distant conformity.
- A depth clamp on sampled vertices is not proof that every interpolated point
  has that same clearance above native Terrain. Ankle-depth appearance needs
  actual avatars and native terrain in Studio.
- Extremely fragmented cleaning can exceed the optional detail target. Exact
  holes remain represented and mesh batches stay below their API limits, but
  total geometry/instance cost grows. The warning requires native profiling;
  the headless audit does not establish acceptable production/mobile performance.
- Dynamic EditableMesh budgets may force fallback even after a successful initial
  probe. Full-size allocation, frame time, streaming and rebuild latency are not
  measurable here. High detail must be verified on low-end/mobile hardware.
- This is session-local, shared-Moon cleaning. There is no planet ownership service
  in the current game. Owner permissions and persistence are future integration.

## Installation and files

Use the existing `rojo serve default.project.json` workflow, synchronize in Edit
mode and Play. Existing baked terrain is reused; **no terrain rebake is required
for this dust change**. The optional InstallLargeMoon installer now packages both
the Moon and dust source; regenerate with `python3 tools/build_moon_installer.py`.

| Studio path | Repository path / responsibility |
| --- | --- |
| ReplicatedStorage/DustfallDust | src/dust/shared: DustConfig, DustGrid, DustState, DustSurface, DustPlanner |
| ServerScriptService/DustRuntime | src/dust/server: DustService and DustLayer server entry |
| StarterPlayer/StarterPlayerScripts/DustRuntime | src/dust/client: DustBackend, DustRenderer and DustLayer client entry |

Dust initialization waits for DustfallMoonWorld.Ready. Runtime remotes are
DustChanges, DustSnapshot and DebugClean under ReplicatedStorage/DustfallDust.
Visuals appear in the client-only Workspace.LocalMoonDust folder. The server
sends compact snapshot state once, then removal deltas. Subscription precedes
snapshot retrieval, with version filtering to close the initialization race.

## Debug cleaning

Debug cleaning is **disabled by default**. Set DustConfig.DebugEnabled=true for
this diagnostic only. In Studio, hold **F** while walking toward dust. A mobile debug action button is
also registered. The server raycasts the permanent surface ahead of the character
and removes at most five cells/second within a 2.5-stud radius. It checks alive
character, physical proximity and hold-intent expiry. Clients cannot choose cell
IDs, amounts or rewards. One no-yield state transaction prevents duplicate removal.

DebugDustCollected is a server-set test count, separate from vacuum inventory.
The MK1 already uses DustService.cleanAt and awards only actual removed cells.
Debug cleaning intentionally bypasses inventory and is rejected outside Studio.
Use the vacuum when verifying the gameplay loop. Cleaning reveals the original
surface; particle puffs are client-only and have no collision.

## Automated verification and Studio checklist

```bash
python3 tools/build_moon_installer.py
python3 tools/check_dust.py --luau-dir /path/to/luau
rojo build default.project.json -o /tmp/dustfall-with-dust.rbxlx
python3 tools/check_moon.py --luau-dir /path/to/luau --place /tmp/dustfall-with-dust.rbxlx
```

The dust checks execute actual grid, bitmap, surface, planner and server removal
modules with vector/terrain test doubles. They verify 32,856 cell roundtrips,
cube-edge directions and winding, depth bounds, duplicate rejection, compact
snapshot roundtrips, complete face partitions with clean holes, near/fallback
budgets and six-face coverage on the existing cratered height field. These do
not execute Roblox mesh rendering, native rays, input, physics or multiplayer.

Studio acceptance remains required:

1. Wait for 6/6 rendered faces. Inspect all five regions, top, sides, underside,
   crater interiors/rims and hills. Look for exposed gaps and hovering dust.
2. Check ankle coverage on R15/R6, standing and walking. Confirm dust has all
   collision/query/touch flags off and original terrain remains unchanged.
3. Hold F while moving. Verify a narrow clean path, local particle feedback,
   unchanged neighboring dust, and no repaint after face rebuild/respawn/travel.
4. Test cube-face seams, crater slopes, and repeated region traversal. Revisit a
   distant cleaned area; it should remain clean for all clients in the session.
5. Two clients clean the same cell; only one server removal/count increment.
   Join after cleaning and verify the snapshot matches existing clients.
6. Disable Mesh/Image APIs to test the labelled fallback. Re-enable for preferred
   rendering. Record warnings, frame time, memory, instance counts and rebuild time.
7. Repeat Phase 1 movement/camera checks. No dust geometry should affect ground
   rays, jump physics or camera obstruction. No sky or lighting settings should change.

Do not declare the visual success criteria complete until these tests pass.
