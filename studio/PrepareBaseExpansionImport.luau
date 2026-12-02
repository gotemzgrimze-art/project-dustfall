-- Import one game-ready expansion GLB at a time in Edit mode.
-- In Studio Command Bar, replace the selected model with one of the names below,
-- then select the complete imported GLB root and run this script.
local modelName = "SolarPowerStation" -- DustStorageSilo, ResearchLaboratory, DustProcessingFacility
local manifest = require(game.ReplicatedStorage.DustfallBase.BaseExpansionImportManifest)
require(game.ServerScriptService.BaseRuntime.StudioMeshImport).expansion(modelName, manifest[modelName])
