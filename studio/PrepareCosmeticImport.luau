-- Single-model alternative. Select one GameReady Model in Edit mode.
local COSMETIC_ID="PrismaticCyclone"
local stem="Dustfall_"..COSMETIC_ID
require(game.ServerScriptService.BaseRuntime.StudioMeshImport).one(stem.."_GameReady")
