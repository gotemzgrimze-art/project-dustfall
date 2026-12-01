-- Select the complete GameReady component library in Edit mode.
-- For the equipment workstation, change MissionTerminalRecipe to VacuumShopRecipe below.
local recipe = require(game.ReplicatedStorage.DustfallVacuum.MissionTerminalRecipe)
require(game.ServerScriptService.BaseRuntime.StudioMeshImport).components(recipe)
