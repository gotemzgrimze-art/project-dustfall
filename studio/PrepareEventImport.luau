-- Single-model alternative. Select one GameReady Model in Edit mode.
local modelName="SupplyPod"
local stem="Dustfall_"..modelName
require(game.ServerScriptService.BaseRuntime.StudioMeshImport).one(stem.."_GameReady")
