-- The level is always derived from cumulative XP; it is never saved separately.
local Levels={MaxLevel=50,BaseXP=100,StepXP=35,MaxXP=1000000000000,SaveInterval=3,StrengthPerLevel=.01,MaxStrengthBonus=.40}
function Levels.required(level) return Levels.BaseXP+Levels.StepXP*(level-1) end
function Levels.threshold(level)
	local steps=level-1
	return steps*Levels.BaseXP+Levels.StepXP*steps*(steps-1)/2
end
function Levels.valid(value)
	return type(value)=="number" and value==value and value>=0 and value%1==0 and value<=Levels.MaxXP
end
function Levels.read(source)
	if source==nil then return {version=1,totalXP=0,collectionXP=0} end
	assert(type(source)=="table" and source.version==1 and Levels.valid(source.totalXP)
		and Levels.valid(source.collectionXP) and source.totalXP>=source.collectionXP,"Invalid saved progression; refusing reset")
	return table.clone(source)
end
function Levels.level(total)
	assert(Levels.valid(total),"Invalid total XP")
	local level=1
	while level<Levels.MaxLevel and total>=Levels.threshold(level+1) do level+=1 end
	return level
end
function Levels.view(total)
	local level=Levels.level(total)
	local maximum=level==Levels.MaxLevel
	return {level=level,current=if maximum then 0 else total-Levels.threshold(level),
		required=if maximum then 0 else Levels.required(level),maximum=maximum,
		strength=1+math.min((level-1)*Levels.StrengthPerLevel,Levels.MaxStrengthBonus)}
end
function Levels.collect(source,units)
	assert(Levels.valid(units),"Invalid server XP award")
	local state=Levels.read(source)
	local amount=math.min(units,Levels.MaxXP-state.totalXP)
	state.totalXP+=amount;state.collectionXP+=amount
	return state
end
function Levels.reward(source,units)
	assert(Levels.valid(units),"Invalid mission XP")
	local state=Levels.read(source)
	state.totalXP=math.min(Levels.MaxXP,state.totalXP+units)
	return state
end
-- Absolute lifetime collection counters let retries merge without re-awarding XP.
-- Mission XP is committed with the claim flag and never taken from this snapshot.
function Levels.merge(saved,snapshot)
	local state=Levels.read(saved)
	if not snapshot then return state end
	local incoming=Levels.read(snapshot)
	return Levels.collect(state,math.max(0,incoming.collectionXP-state.collectionXP))
end
return Levels
