-- UI projection only; all prices and ownership are rechecked by the server.
local Shop={}
function Shop.card(item,owned,equipped,coins,ready,busy,dust,level)
	local label,action,enabled
	if busy then label="SAVING…"
	elseif not ready then label="COINS CONNECTING…"
	elseif equipped==item.Id then label="EQUIPPED"
	elseif owned then
		if dust>item.Capacity then label="SELL DUST FIRST"
		else label,action,enabled="EQUIP","Equip",true end
	elseif (level or 1)<(item.MinLevel or 1) then label="UNLOCKS AT LEVEL "..item.MinLevel
	elseif coins<item.Price then label="NOT ENOUGH COINS"
	else label,action,enabled=string.format("BUY — %d COINS",item.Price),"Buy",true end
	return {label=label,action=action,enabled=enabled==true,
		status=if owned then "OWNED" elseif item.Price==0 then "FREE" else string.format("%d COINS",item.Price)}
end
return Shop
