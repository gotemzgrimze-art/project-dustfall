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
	elseif coins<item.Price then label=string.format("NEED %d MORE COINS",item.Price-coins)
	else label,action,enabled=string.format("BUY — %d COINS",item.Price),"Buy",true end
	return {label=label,action=action,enabled=enabled==true,
		missingCoins=math.max(0,item.Price-coins),requiredLevel=item.MinLevel or 1,
		status=if owned then "OWNED" elseif item.Price==0 then "FREE" else string.format("PRICE · %d COINS",item.Price)}
end
function Shop.stats(item,capacity,strength)
	local stats=table.clone(item)
	stats.Capacity=capacity
	stats.Rate=item.Rate*strength
	return stats
end
function Shop.compare(selected,equipped)
	if not selected then return "SELECT A VACUUM TO COMPARE" end
	if not equipped then return "EQUIPPED VACUUM DATA UNAVAILABLE" end
	local function change(a,b) return if b>=a then string.format("+%g",b-a) else string.format("%g",b-a) end
	return string.format("EQUIPPED %s → SELECTED %s\nCAPACITY %d → %d (%s) · RATE %g → %g (%s / S)\nRADIUS %g → %g STUDS (%s)\nPRICE %s · REQUIRED LEVEL %d",
		equipped.Id,selected.Id,equipped.Capacity,selected.Capacity,change(equipped.Capacity,selected.Capacity),
		equipped.Rate,selected.Rate,change(equipped.Rate,selected.Rate),equipped.Radius,selected.Radius,
		change(equipped.Radius,selected.Radius),if selected.Premium then "PASS" else string.format("%d COINS",selected.Price),selected.MinLevel or 1)
end
-- Logical pixels beneath the shared HUD scale. Both the live menu and
-- layout verification consume these rectangles.
function Shop.layout(width)
	local wide=width>=414
	local split=if wide then math.floor(width*.48) else 12
	local bottom=if wide then 184 else 283
	return {
		height=bottom+84,
		name={12,6,width-24,46},
		preview={8,54,if wide then split-14 else width-16,if wide then 126 else 142},
		stats={split,if wide then 58 else 196,width-split-8,if wide then 114 else 84},
		state={12,bottom,width-24,20},
		action={12,bottom+25,width-24,48},
	}
end
return Shop
