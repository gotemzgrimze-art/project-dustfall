-- Single-model alternative. Select one GameReady Model in Edit mode.
local EQUIPMENT_ID="MK1"
local stem=if EQUIPMENT_ID=="PRISMATIC" then "Prismatic_Cyclone_X" else "Dustfall_"..EQUIPMENT_ID
require(game.ServerScriptService.BaseRuntime.StudioMeshImport).one(stem.."_GameReady")
