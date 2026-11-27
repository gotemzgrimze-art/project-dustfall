-- Client-side product queries preserve each player's regional/personalized price.
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.MonetizationConfig)
local Catalog={}
Catalog.__index=Catalog
function Catalog.new(market) return setmetatable({market=market,cache={}},Catalog) end
function Catalog:query(id,infoType,fresh)
	if not Config.validId(id) then return {status="Unconfigured"} end
	local key=tostring(infoType)..":"..id
	local previous=self.cache[key]
	if not fresh and previous and os.clock()-previous.time<Config.CatalogCacheSeconds then return previous.value end
	local ok,info=pcall(function() return self.market:GetProductInfoAsync(id,infoType) end)
	local value={status="Unavailable"}
	if ok and typeof(info)=="table" and info.IsForSale==true and typeof(info.PriceInRobux)=="number"
		and info.PriceInRobux==info.PriceInRobux and info.PriceInRobux>=0 and info.PriceInRobux%1==0 and info.PriceInRobux<math.huge then
		value={status="Ready",price=info.PriceInRobux,name=info.Name}
	end
	self.cache[key]={time=os.clock(),value=value}
	return value
end
return Catalog
