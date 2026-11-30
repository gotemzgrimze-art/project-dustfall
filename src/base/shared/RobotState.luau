-- Durable ownership and absolute counters. Activity/battery are session-only.
local Definitions=require(script.Parent.RobotDefinitions)
local State={}
local function integer(n,max)
	return type(n)=="number" and n==n and n>=0 and n%1==0 and n<=max
end
function State.read(source)
	if source==nil then return {version=1,owned={}} end
	assert(type(source)=="table" and source.version==1 and type(source.owned)=="table","Invalid saved robots; refusing reset")
	local state=table.clone(source)
	state.owned=table.clone(source.owned)
	local item=source.owned.R1
	if item then
		assert(type(item)=="table" and integer(item.level,100) and item.level>=1
			and integer(item.collected,Definitions.R1.MaxCounter) and integer(item.delivered,Definitions.R1.MaxCounter)
			and item.collected>=item.delivered and item.collected-item.delivered<=Definitions.R1.Capacity,"Invalid robot cargo/counters")
		state.owned.R1=table.clone(item)
	end
	return state
end
function State.collect(source,units)
	local state=State.read(source)
	local item=state.owned.R1
	assert(item and integer(units,Definitions.R1.Capacity),"Invalid robot collection")
	assert(item.collected-item.delivered+units<=Definitions.R1.Capacity and item.collected<=Definitions.R1.MaxCounter-units,"Robot overflow")
	item.collected+=units
	return state
end
function State.merge(saved,snapshot)
	local state=State.read(saved)
	if not snapshot then return state end
	local incoming=State.read(snapshot).owned.R1
	local item=state.owned.R1
	if item and incoming then item.collected=math.max(item.collected,incoming.collected) end
	return State.read(state)
end
return State
