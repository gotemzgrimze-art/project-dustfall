# Dustfall Asset Import Checklist

This checklist describes the assets and import tools present on `feature/owner-admin-panel`. GLB files are source files on disk; Rojo does **not** upload or install them into a Roblox place. Studio imports and saving the place are manual. The `studio_import` fields in the manifests remain `unverified` until you perform that step.

## Prepare a batch in Edit mode

1. Follow the [pinned playtest](NEXT_STUDIO_PLAYTEST.md) in an isolated test place. Sync Rojo first. Stop Play and back up the place.
2. Use Studio’s **3D Importer** for the GameReady files below. Choose the experience’s owner, keep Y up, use one stud per authored unit and preserve separate meshes, node names, materials and hidden markers. Authorize uploads yourself. [Roblox 3D Importer](https://create.roblox.com/docs/studio/importer)
3. Name each imported **Model** exactly like its file, including the `_GameReady` suffix. The `.glb` extension is optional. Select only those root Models together in Explorer. Run the following command from [PrepareSelectedImports](../studio/PrepareSelectedImports.luau) in the **Edit** Command Bar.

```luau
require(game.ServerScriptService.BaseRuntime.StudioMeshImport).prepare()
```

4. Check each result in Output. Each source is independent. Unexpected meshes, duplicate or missing parts and existing targets are rejected. The helper restores authored dimensions and positions, removes joints and leaves the selection untouched. Move staging originals out of Workspace before Play, keeping a backup. Save the place. To replace a library, first back up and relocate all its old targets outside the template folders. Never run a second helper for an already prepared import.
5. In Play, press **F6** or **F4**, then **Assets**. The top section reports readiness. Choose **Missing** and select the report text to copy it. Use **All** and **Refresh** after equipping, opening a preview, building, deploying a robot or starting an event. Stop and restart Play after changing templates. Some previews are copied only at startup.

**Imported and valid** means the saved structure matches the recipe. The **Now** line comes from the client scene. It distinguishes an imported instance, a runtime mesh, a fallback and a preview. **Not observed** means that instance is absent from the current snapshot. It can be unequipped, unbuilt, offscreen under streaming or inactive. The inspector cannot prove mesh content permissions, material appearance or physical clearance.

The single-model scripts below remain alternatives for selecting one unnamed import. The preparation stage needs no additional plugins. The Rojo place file does not include the manually imported templates.

## Import order

Import in this order to validate shared component libraries and then optional art:

1. Vacuum tools: MK1, MK2, MK3, MK4, MK5, then PRISMATIC.
2. Base module library, robot module library, base expansion buildings.
3. Mission terminal and vacuum shop terminal.
4. Event objects (optional).
5. Cosmetics (optional; previews/appearance templates only where runtime integration supports them).

Imports are optional for functional fallbacks unless marked otherwise below. No imported asset in this list has been verified in Roblox Studio in this handoff.

## Vacuum tools — manual, optional visual templates

Run `studio/PrepareVacuumImport.luau` once for each equipment ID. Set `EQUIPMENT_ID` to the value shown; import the file and select its root first. The helper stores a Model in `ServerStorage/DustfallAssets` with the required name. Runtime code builds the Tool, Handle, nozzle, attachments, and joints; the imported mesh components supply visual geometry. This helper does not change grip or nozzle attachment positions.

| Equipment | Editable/high-detail source | Exact GameReady file to import | Required template name | Required mesh components |
|---|---|---|---|
| MK1 | `assets/vacuum_mk1/Dustfall_MK1_HighDetail.glb` | `assets/vacuum_mk1/Dustfall_MK1_GameReady.glb` | `VacuumMK1` | Geometry module's declared parts; includes `ChamberGlass`, `DustFill`, `Trigger`, `Turbine` |
| MK2 | `assets/vacuum_equipment/MK2/Dustfall_MK2_HighDetail.glb` | `assets/vacuum_equipment/MK2/Dustfall_MK2_GameReady.glb` | `VacuumMK2` | Geometry module's declared parts; includes `ChamberGlass`, `DustFill`, `Trigger`, `Turbine` |
| MK3 | `assets/vacuum_equipment/MK3/Dustfall_MK3_HighDetail.glb` | `assets/vacuum_equipment/MK3/Dustfall_MK3_GameReady.glb` | `VacuumMK3` | Geometry module's declared parts; includes `ChamberGlass`, `DustFill`, `Trigger`, `Turbine` |
| MK4 | `assets/vacuum_equipment/MK4/Dustfall_MK4_HighDetail.glb` | `assets/vacuum_equipment/MK4/Dustfall_MK4_GameReady.glb` | `VacuumMK4` | Geometry module's declared parts; includes `ChamberGlass`, `DustFill`, `Trigger`, `Turbine` |
| MK5 | `assets/vacuum_equipment/MK5/Dustfall_MK5_HighDetail.glb` | `assets/vacuum_equipment/MK5/Dustfall_MK5_GameReady.glb` | `VacuumMK5` | Geometry module's declared parts; includes `ChamberGlass`, `DustFill`, `Trigger`, `Turbine` |
| Premium PRISMATIC | `assets/prismatic_cyclone_x/Prismatic_Cyclone_X_HighDetail.glb` | `assets/prismatic_cyclone_x/Prismatic_Cyclone_X_GameReady.glb` | `VacuumPRISMATIC` | Geometry module's declared parts; includes `ChamberGlass`, `DustFill`, `Trigger`, `Turbine`, RGB elements |

Expected in Studio: imported visual shell, chamber, turbine and fill pieces appear on the corresponding Tool; the game still owns attachment placement and gameplay. Missing/invalid templates use the existing code geometry fallback. Source/high-detail GLBs and label PNGs are not the runtime template.

## Base, garage and robot — manual component libraries

Run `studio/PrepareBaseImport.luau` with the complete selected root of `assets/base_station/Dustfall_Base_Modules_GameReady.glb`. It prepares the declared modules (including `Collector`, `PurchasePad`, `SlidingDoor`, structural panels, supports, roof and windows) under `ServerStorage/DustfallBaseAssets`.

Run `studio/PrepareRobotImport.luau` with `assets/robots/Dustfall_RobotModules_GameReady.glb`. It prepares the library components `GarageDock`, `GarageDoor`, `GarageFoundation`, `GarageFrame`, `GaragePanels`, `GarageRoof`, `R1Body`, `R1Fan`, `R1Sensor`, and `R1Wheel` under `ServerStorage/DustfallBaseAssets`. `RobotService` stages robot visuals into `ReplicatedStorage/DustfallRobotAssets` at runtime. Use this modular file for runtime; standalone Garage/R1 GLBs are presentation/reference models and are not the input expected by this helper.

| Asset | Editable/source file | GameReady file | Required name/location | Required pivots / interactions | Status |
|---|---|---|---|---|
| Starter base modules |  `assets/base_station/Dustfall_Base_Modules_Source.glb`  | `assets/base_station/Dustfall_Base_Modules_GameReady.glb` | Component models in `ServerStorage/DustfallBaseAssets` | Component names as in `src/base/shared/BaseRecipes.luau`; runtime builds doors, collector and purchase pads | Optional visual import; native fallback exists |
| Garage + Sweeper component library |  `assets/robots/Dustfall_RobotModules_Source.glb`  | `assets/robots/Dustfall_RobotModules_GameReady.glb` | Components in `ServerStorage/DustfallBaseAssets`; runtime robot staging folder is `ReplicatedStorage/DustfallRobotAssets` | `RobotRecipes` and `RobotVisualFactory` component names; preserve garage door and wheel/fan/sensor pieces | Optional visual import; native fallback exists |
| Garage assembled reference |  `assets/robots/Dustfall_Garage_Source.glb`  | `assets/robots/Dustfall_Garage_GameReady.glb` | No prepared-template name | No runtime import-helper mapping; do not use instead of RobotModules | Preview/reference only |
| Lunar Sweeper R1 assembled reference |  `assets/robots/Dustfall_R1_Source.glb`  | `assets/robots/Dustfall_R1_GameReady.glb` | No prepared-template name | Runtime uses RobotModules components | Preview/reference only |

Expected in Play: the built base and garage keep their code-owned pads, doors, prompts, collision and placement. Robot navigation and collision remain code-owned. GLB visuals should sit within those proxies; actual clearance and radial-surface appearance need Studio verification.
## Base expansion buildings — manual, optional mesh assemblies

Run `studio/PrepareBaseExpansionImport.luau` once per model, selecting the matching complete GameReady GLB root and setting `modelName`. Prepared Model name and storage are shown below. Preserve `__ImportPivot` and the listed component names; `StudioMeshImport.expansion` validates the recipe and the runtime falls back if an imported template is absent.

| Building | Editable/source file | Exact GameReady file | Set `modelName` / prepared Model | Required components / functional anchor |
|---|---|---|---|
| Solar Power Station |  `assets/base_expansion/Dustfall_SolarPowerStation_Source.glb`  | `assets/base_expansion/Dustfall_SolarPowerStation_GameReady.glb` | `SolarPowerStation` in `ServerStorage/DustfallBaseAssets` | Components in `BaseExpansionImportManifest.SolarPowerStation`; `SolarPanel_Left`, `SolarPanel_Right`, `Solar_PanelPivot`, `__ImportPivot` |
| Dust Storage Silo |  `assets/base_expansion/Dustfall_DustStorageSilo_Source.glb`  | `assets/base_expansion/Dustfall_DustStorageSilo_GameReady.glb` | `DustStorageSilo` in `ServerStorage/DustfallBaseAssets` | Manifest components; `Silo_FilterRotorBlade`, `Silo_GlassChamber`, `__ImportPivot` |
| Lunar Research Laboratory |  `assets/base_expansion/Dustfall_ResearchLaboratory_Source.glb`  | `assets/base_expansion/Dustfall_ResearchLaboratory_GameReady.glb` | `ResearchLaboratory` in `ServerStorage/DustfallBaseAssets` | Manifest components; `ResearchLab_Door`, `ResearchLab_HoloTable`, `ResearchLab_Terminal`, `__ImportPivot` |
| Dust Processing Facility |  `assets/base_expansion/Dustfall_DustProcessingFacility_Source.glb`  | `assets/base_expansion/Dustfall_DustProcessingFacility_GameReady.glb` | `DustProcessingFacility` in `ServerStorage/DustfallBaseAssets` | Manifest components; `Processing_CentrifugeRotor`, `Processing_ConveyorBelt`, `Processing_Terminal`, `__ImportPivot` |

Required for visual replacement only; gameplay uses recipe-backed native geometry when absent. Runtime prompts/terminals, collision and construction logic remain code-owned. Check entrances, pads, machine clearances and animation pivots in Play mode before saving a release place.
## Shop / mission terminals — manual, optional shells

Run `studio/PrepareTerminalImport.luau` with the selected model. For the mission terminal, source `assets/mission_terminal/Dustfall_MissionTerminal_Source.glb`, import `assets/mission_terminal/Dustfall_MissionTerminal_GameReady.glb`, and use `MissionTerminalRecipe`. For the equipment shop, source `assets/vacuum_equipment/shop/Dustfall_VacuumShop_Source.glb`, import `assets/vacuum_equipment/shop/Dustfall_VacuumShop_GameReady.glb`, change the helper's recipe to `VacuumShopRecipe`, then run it. The component-library helper stores shells in `ServerStorage/DustfallBaseAssets` as `MissionTerminal` and `VacuumShop`. Runtime prompts, signs and interactions remain code-owned.

## Event objects — manual, optional visuals

For each row, import the file, select its root Model, set `modelName` in `studio/PrepareEventImport.luau` to the key below, then run it. The helper checks the entire mesh list, restores authored dimensions and uses a bottom-center pivot. It stores the model in `ServerStorage/DustfallEventAssets/<key>`. Runtime event positions, objectives, prompts, terrain alignment and dust remain server-owned. Missing imports use the event's fallback visuals.

| Event object key | Editable/source file | Exact GameReady file | Required mesh component prefix |
|---|---|---|
| `SupplyPod` |  `assets/events/Dustfall_SupplyPod_Source.glb`  | `assets/events/Dustfall_SupplyPod_GameReady.glb` | `SupplyPod__` |
| `GoldenMeteor` |  `assets/events/Dustfall_GoldenMeteor_Source.glb`  | `assets/events/Dustfall_GoldenMeteor_GameReady.glb` | `GoldenMeteor__` |
| `ResearchProbe` |  `assets/events/Dustfall_ResearchProbe_Source.glb`  | `assets/events/Dustfall_ResearchProbe_GameReady.glb` | `ResearchProbe__` |
| `SilverVein` |  `assets/events/Dustfall_SilverVein_Source.glb`  | `assets/events/Dustfall_SilverVein_GameReady.glb` | `SilverVein__` |
| `LostRover` |  `assets/events/Dustfall_LostRover_Source.glb`  | `assets/events/Dustfall_LostRover_GameReady.glb` | `LostRover__` |
| `MeteorFragment` |  `assets/events/Dustfall_MeteorFragment_Source.glb`  | `assets/events/Dustfall_MeteorFragment_GameReady.glb` | `MeteorFragment__` |
| `MiningSatellite` |  `assets/events/Dustfall_MiningSatellite_Source.glb`  | `assets/events/Dustfall_MiningSatellite_GameReady.glb` | `MiningSatellite__` |
| `AncientCore` |  `assets/events/Dustfall_AncientCore_Source.glb`  | `assets/events/Dustfall_AncientCore_GameReady.glb` | `AncientCore__` |
| `GhostTransmitter` |  `assets/events/Dustfall_GhostTransmitter_Source.glb`  | `assets/events/Dustfall_GhostTransmitter_GameReady.glb` | `GhostTransmitter__` |
| `ScanStation` |  `assets/events/Dustfall_ScanStation_Source.glb`  | `assets/events/Dustfall_ScanStation_GameReady.glb` | `ScanStation__` |
| `ResearchBeacon` |  `assets/events/Dustfall_ResearchBeacon_Source.glb`  | `assets/events/Dustfall_ResearchBeacon_GameReady.glb` | `ResearchBeacon__` |
## Cosmetics — manual and only partly runtime-substituted

`studio/PrepareCosmeticImport.luau` imports one selected GameReady cosmetic into `ServerStorage/DustfallCosmeticAssets/<CosmeticID>`. Set `COSMETIC_ID` to the catalog ID matching the file, then run. The helper checks required vacuum chamber/turbine/fill, robot wheel, or astronaut helmet/visor/pack components. Astronaut pieces and the supporter flag can replace native appearance parts. Vacuum skins, robot skins and base themes use their GLBs in shop previews. Equipped versions use color and material changes on the existing models. A prepared cosmetic model alone does **not** guarantee that runtime equipment is replaced by that mesh.

| Cosmetic ID | Editable/source file | Exact GameReady file | Expected name |
|---|---|---|
| `PrismaticCyclone` |  `assets/cosmetics/Dustfall_PrismaticCyclone_Source.glb`  | `assets/cosmetics/Dustfall_PrismaticCyclone_GameReady.glb` | `PrismaticCyclone` |
| `BlackTitanium` |  `assets/cosmetics/Dustfall_BlackTitanium_Source.glb`  | `assets/cosmetics/Dustfall_BlackTitanium_GameReady.glb` | `BlackTitanium` |
| `GoldenLunar` |  `assets/cosmetics/Dustfall_GoldenLunar_Source.glb`  | `assets/cosmetics/Dustfall_GoldenLunar_GameReady.glb` | `GoldenLunar` |
| `FrozenCrystal` |  `assets/cosmetics/Dustfall_FrozenCrystal_Source.glb`  | `assets/cosmetics/Dustfall_FrozenCrystal_GameReady.glb` | `FrozenCrystal` |
| `Meteorite` |  `assets/cosmetics/Dustfall_Meteorite_Source.glb`  | `assets/cosmetics/Dustfall_Meteorite_GameReady.glb` | `Meteorite` |
| `CyberSweeper` |  `assets/cosmetics/Dustfall_CyberSweeper_Source.glb`  | `assets/cosmetics/Dustfall_CyberSweeper_GameReady.glb` | `CyberSweeper` |
| `GoldenExplorer` |  `assets/cosmetics/Dustfall_GoldenExplorer_Source.glb`  | `assets/cosmetics/Dustfall_GoldenExplorer_GameReady.glb` | `GoldenExplorer` |
| `ArcticRover` |  `assets/cosmetics/Dustfall_ArcticRover_Source.glb`  | `assets/cosmetics/Dustfall_ArcticRover_GameReady.glb` | `ArcticRover` |
| `LuxuryObservatory` |  `assets/cosmetics/Dustfall_LuxuryObservatory_Source.glb`  | `assets/cosmetics/Dustfall_LuxuryObservatory_GameReady.glb` | `LuxuryObservatory` |
| `IndustrialBlackout` |  `assets/cosmetics/Dustfall_IndustrialBlackout_Source.glb`  | `assets/cosmetics/Dustfall_IndustrialBlackout_GameReady.glb` | `IndustrialBlackout` |
| `AdvancedResearchBlue` |  `assets/cosmetics/Dustfall_AdvancedResearchBlue_Source.glb`  | `assets/cosmetics/Dustfall_AdvancedResearchBlue_GameReady.glb` | `AdvancedResearchBlue` |
| `LunarCommander` |  `assets/cosmetics/Dustfall_LunarCommander_Source.glb`  | `assets/cosmetics/Dustfall_LunarCommander_GameReady.glb` | `LunarCommander` |
| `DeepSpaceExplorer` |  `assets/cosmetics/Dustfall_DeepSpaceExplorer_Source.glb`  | `assets/cosmetics/Dustfall_DeepSpaceExplorer_GameReady.glb` | `DeepSpaceExplorer` |
| `PrismaticAstronaut` |  `assets/cosmetics/Dustfall_PrismaticAstronaut_Source.glb`  | `assets/cosmetics/Dustfall_PrismaticAstronaut_GameReady.glb` | `PrismaticAstronaut` |
| `ResearcherAccents` |  `assets/cosmetics/Dustfall_ResearcherAccents_Source.glb`  | `assets/cosmetics/Dustfall_ResearcherAccents_GameReady.glb` | `ResearcherAccents` |
| `SupporterFlag` |  `assets/cosmetics/Dustfall_SupporterFlag_Source.glb`  | `assets/cosmetics/Dustfall_SupporterFlag_GameReady.glb` | `SupporterFlag` |

Four vacuum visual-effect packs and some free appearance variants are procedural and have no separate GLB to import. Base-theme geometry files are variants of the starter module kit, not separate full buildings. The cosmetic manifest is the source of record for components and triangle/material counts.
## Moon reference and textures

`assets/Dustfall_CartoonMoon_GameReady.glb` (36,480 triangles) and `assets/Dustfall_CartoonMoon_HighDetail.glb` are archive art/reference models, not the live Moon. The playable Moon is generated by code; do not replace it with this sphere. Texture references for vacuum labels and Moon reference art are listed in `assets/production/ImportManifest.json` and are embedded/copied with their corresponding GLBs where specified. No texture IDs need to be invented.

## Audio readiness

The [audio manifest](../assets/audio/AUDIO_MANIFEST.json) lists 30 original effects including six motor loops and construction, UI, event and robot cues. Upload the desired WAVs from `assets/audio/roblox_upload/` under the experience owner, grant the test experience access and wait for approval. In `src/moon/shared/AudioConfig.luau`, enter each returned `rbxassetid://` URI against its matching cue name. Resync in Edit mode and test the effects volume, loop start and stop, unequip and reset. Empty IDs are silent. The earlier per-tool WAVs are alternatives. The manifest provides no music track.

## Studio commands and final checks

Use the build and serve commands in [NEXT_STUDIO_PLAYTEST.md](NEXT_STUDIO_PLAYTEST.md). Run preparation helpers in the Studio Command Bar while Play is stopped. Check each expected ServerStorage template and save the place. Test clearance, animated components and sound permissions in Play.

## Scope

The automated check covers 89 local GLB files. The 41 import inputs create 69 Model templates. The other 48 files are 44 source or high-detail versions, the exploded base assembly and the standalone Moon, Garage and R1 references. The optional creator mesh `ServerStorage/LunarFormation` has no local GLB. Use a single childless, archivable MeshPart or leave the procedural rocks in place.

Run `python tools/check_studio_assets.py --luau-dir <Luau binary directory>` after changing exports. Refresh the generated event and cosmetic metadata with `python tools/studio_asset_index.py` if needed. The tests use GLB metadata and Luau doubles. Use the [release task list](RELEASE_TASKS.md) for the native checks.
