local Config=require(script.Parent.AdminConfig)
local Authorization={}
function Authorization.allowed(player,inStudio)
 if not Config.Enabled or not player or type(player.IsA)~="function" or not player:IsA("Player") then return false end
 local id=player.UserId
 if type(id)~="number" or id%1~=0 or id<=0 then return false end
 if inStudio and Config.EnableStudioTestMode and Config.StudioTestUserIds[id]==true then return true end
 return Config.OwnerUserIds[id]==true and (inStudio or Config.AllowProductionCommands)
end
return Authorization
