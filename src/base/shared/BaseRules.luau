local Rules={}
function Rules.available(definition,purchased)
	for _,key in definition.Prerequisites do if purchased[key]~=true then return false end end
	return purchased[definition.SaveKey]~=true
end
function Rules.color(definition,purchased,coins,allowed,ready,level)
	if (level or 1)<(definition.MinLevel or 1) or not allowed or not ready or not Rules.available(definition,purchased) then return "Grey" end
	return if definition.Price<=coins then "Green" else "Red"
end
-- Edge-triggered purchase: a newly enabled pad must see the owner outside first.
function Rules.entry(state,inside,eligible)
	if not inside then state.armed=true; return false end
	if state.armed then state.armed=false; return eligible end
	return false
end
return Rules
