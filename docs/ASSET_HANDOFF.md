# Dustfall mesh handoff

[Exact filenames, source and gameplay triangle counts, material and embedded-image counts, dimensions in studs, original label PNGs, Studio template names and every gameplay MeshPart name](../assets/production/ImportManifest.json)

## What is ready

The production families below have editable Python generators and source GLBs, optimized gameplay GLBs and runtime consumers. All use the original Dustfall palette. Vacuum labels embed their texture in the GLB. Station and robot meshes use material colors and modeled relief. Animated parts use Luau transforms. There are no baked skeletal clips. Studio import, moderation, device frame time and visual acceptance are outstanding for every family.

| Family | Geometry and materials | Animation and integration |
|---|---|---|
| MK1 | Rolled orange nozzle gasket, transfer manifold, pleated filter, compact motor and open rear grille | VacuumMK1, trigger, turbine, translucent shell and independent fill |
| MK2 | Wider chamber, longer intake, latched rear power pack | VacuumMK2, same Tool and fill contract |
| MK3 | Three raised cyclone outlets and cyan collection collar | VacuumMK3, same Tool and fill contract |
| MK4 | Twin auxiliary motor housings and reinforcement rails | VacuumMK4, same Tool and fill contract |
| MK5 | Oversized turbine cage, bridge handle, side lamps and wide mouth | VacuumMK5, same Tool and fill contract |
| Prismatic Cyclone X | Six curved armor petals, titanium manifold, oversized chamber, wide duct and separate colored optics | VacuumPRISMATIC, rear rotor, trigger, fill and three RGB channels. Client updates color on existing geometry |
| Station modules and collector | 20 reusable components. Reinforced floor, supports, windows, curved gables, roof vents, doors, ring intake, exposed pipe and translucent collection tank | BaseModelFactory places and animates components. FloorCollision carries StationOrigin, EntranceCenter, PortExpansion and StarboardExpansion sockets. The existing interaction anchor is CollectorControl |
| Robot garage | Foundation, framed panels, exterior louver banks, roof, mast, dock and separate garage shutter | RobotGarage places the six Garage components. Door collision and charging hardware are created at runtime |
| Lunar Sweeper R1 | Six treaded wheels, dark chassis, fenders, separate scanning head and intake impeller | RobotVisualFactory pivots the shared wheel template at six axle positions, drives the sensor and fan, and scales its local fill |
| Shop workstation | Screen projects forward of the enclosure, with raised diagnostic bars. Metal plinth, brand sign and equipment cradle | VacuumShop template consumed by VacuumShopTerminal. ShopControl owns the interaction |
| Mission console | Rounded white and navy display enclosure, separate mast, tracking ring and feed | MissionTerminal template consumed by MissionTerminal. Signs, prompt and ownership come from the existing server |
| Cartoon Moon archive | High-detail GLB, lower-detail GLB, textured OBJ, MTL, PNG and ZIP predate the current terrain | Reference only. Keep the running 600-stud procedural Moon |

The robot directory contains the component library used for installation plus assembled R1 and garage exports for inspection. The base directory also contains an exploded assembly for review. The JSON manifest identifies all 27 GLBs. The Blender conversion helper is optional. Blender was unavailable here. The delivered editable masters are GLB plus the generating Python code. No FBX, native .blend or baked normal maps were produced.

## Install in Studio

1. Sync the Rojo project in an edit session. Choose the experience owner or group for mesh and texture uploads.
2. Use **File → Import** on the gameplay GLBs listed in the manifest. Keep objects separate, use the authored Y-up orientation and keep mesh transforms unrotated. The preparation scripts place each primitive from generated bounds in studs. Retain original node and mesh names. Resolve importer warnings before installing.
3. For each handheld, select the complete imported model, set EQUIPMENT_ID in **studio/PrepareVacuumImport.luau** and run its contents in the edit-mode Command Bar. Use MK1 through MK5 or PRISMATIC. The checked template goes in ServerStorage/DustfallAssets. The handle origin is the grip and the nozzle points toward local negative Z.
4. For Dustfall_Base_Modules_GameReady.glb run **studio/PrepareBaseImport.luau**. For Dustfall_RobotModules_GameReady.glb run **studio/PrepareRobotImport.luau**. For each terminal run **studio/PrepareTerminalImport.luau**, choosing MissionTerminalRecipe or VacuumShopRecipe as indicated. These helpers populate ServerStorage/DustfallBaseAssets and reject duplicate/missing meshes and existing component names before installation. Back up an older template before replacement.
5. Move the original imported staging models out of Workspace after inspection. Save the place with its prepared ServerStorage templates. Rojo preserves unknown ServerStorage children. A fresh offline Rojo build contains scripts and procedural vacuum mesh data. Studio-installed asset IDs live in the saved place.
6. Start Play. Inspect each Tool and its shop preview. Confirm the hand contact, open intake direction, turbine motion, RGB idle/active transition, glass sorting, wordmark and empty/half/full tank at normal third-person distance. Compare the visual intake to the VacuumNozzle attachment while cleaning a slope and the underside.
7. Assemble all four starter stages. Check door and roof clearance, sign readability, sales prompt, independent shutter travel, dock position, rover tread contact and fan rotation. Repeat the visual and frame-time checks on a lower-end device with a shop preview open. World signs, animated doors, dynamic status, wordmarks and lighting need native review.

## Reproduce and review

Use the existing Python environment with requirements-vacuum.txt. Generate with tools/build_vacuum.py, build_equipment.py, build_prismatic.py, build_base.py, build_robots.py, build_vacuum_shop.py and build_mission_terminal.py. Run tools/build_moon_installer.py after changing generated Luau. Run tools/catalog_assets.py and tools/render_asset_collection.py from that environment to regenerate the manifest and review sheets. Run the five check_*_assets.py suites and the gameplay, base and robot integration checks.

[Vacuum collection](../assets/production/VacuumLineup.png) · [Side profile, active RGB phase and filter detail](../assets/production/VacuumDetail.png) · [Station, garage, rover and machinery](../assets/production/StationAndRover.png)

The filter close-up uses the source chamber assembly. All other CPU views use the gameplay triangles, a directional studio light and material factors. Assembly positions come from the construction recipe. The RGB view samples an operating color phase. In-engine GUI signage, texture filtering, native transparency and shadow behavior require Studio review.

[Roblox model specifications](https://create.roblox.com/docs/art/modeling/specifications) · [Studio importer and glTF hierarchy](https://create.roblox.com/docs/studio/importer)

## Verification of this delivery

- Rojo built the place. The Luau compiler accepted all 204 source and Studio scripts. The standalone analyzer reported only missing Roblox engine definitions. Full Studio-aware analysis remains pending.
- The catalog opened all 27 GLBs. For production gameplay meshes it checked finite geometry, nondegenerate faces, authored normals, watertight topology and consistent winding after welding position seams, identity node transforms and the 20,000-triangle per-mesh budget. It compared exported mesh names, centers and extents to the Luau import records and checked embedded image references.
- All five existing asset suites passed for the starter vacuum, equipment collection, Prismatic, base and robot libraries.
- Eighteen headless suites passed for Moon, dust, dust visuals, vacuum, equipment, economy, missions, base, robots, gameplay, client lifecycle, UI, storage feedback, progression, monetization, persistence, exploration and release. Added scenarios exercised nested glTF node names, duplicate import rejection, terminal factory lookup and independent preview fill animation.
- All three review sheets were rendered from the actual geometry and visually inspected. No native Roblox Studio import, gameplay session, asset upload or device performance measurement was performed.
