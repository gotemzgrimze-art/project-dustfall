-- Replace ONLY with IDs created under this experience in Creator Hub.
-- Zero means unconfigured. Proposed prices are setup guidance, NEVER UI prices.
local Config={
	CoinPacks={
		{Key="Small",Name="Small Coin Pack",ProductId=0,Coins=500,ProposedRobux=49},
		{Key="Medium",Name="Medium Coin Pack",ProductId=0,Coins=2500,ProposedRobux=149},
		{Key="Large",Name="Large Coin Pack",ProductId=0,Coins=6500,ProposedRobux=299},
	},
	Prismatic={Key="Prismatic",Name="PRISMATIC CYCLONE X",GamePassId=0,EquipmentId="PRISMATIC",ProposedRobux=399},
	EntitlementRefreshSeconds=5,
	CatalogCacheSeconds=30,
}
function Config.validId(id) return typeof(id)=="number" and id==id and id>0 and id%1==0 and id<9007199254740992 end
function Config.product(id)
	if not Config.validId(id) then return nil end
	local found
	for _,pack in Config.CoinPacks do
		if pack.ProductId==id then
			if found then return nil end -- Ambiguous configuration must never fulfill a purchase.
			found=pack
		end
	end
	return found
end
return Config
