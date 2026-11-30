-- Pure, bounded state transitions. No client rewards or persistence side effects.
local Definitions=require(script.Parent.MissionDefinitions)
local State={}
function State.next(state)
	for _,item in Definitions.Ordered do if not state.claimed[item.Id] then return item end end
	return nil
end
function State.read(source)
	if source==nil then return {version=1,claimed={},progress=0} end
	assert(type(source)=="table" and source.version==1 and type(source.claimed)=="table","Invalid saved mission schema")
	local state={version=1,claimed={},progress=source.progress}
	assert(type(state.progress)=="number" and state.progress==state.progress and state.progress>=0 and state.progress%1==0,"Invalid mission progress")
	local gap=false
	for _,item in Definitions.Ordered do
		local flag=source.claimed[item.Id]
		assert(flag==nil or type(flag)=="boolean","Invalid mission claim flag")
		if flag==true then assert(not gap,"Out-of-order saved missions");state.claimed[item.Id]=true else gap=true end
	end
	local nextMission=State.next(state)
	if source.active~=nil then
		assert(nextMission and source.active==nextMission.Id,"Invalid active mission")
		state.active=source.active
		state.progress=math.min(state.progress,nextMission.Required)
	else assert(state.progress==0,"Progress without an accepted mission") end
	return state
end
function State.advance(state,kind,amount,id)
	assert(type(amount)=="number" and amount==amount and amount>=0 and amount%1==0 and amount<math.huge,"Invalid mission units")
	local result=State.read(state)
	local item=Definitions.ById[result.active]
	if item and item.Kind==kind and (id==nil or id==item.Id) then result.progress=math.min(item.Required,result.progress+amount) end
	return result
end
function State.merge(saved,snapshot)
	local result=State.read(saved)
	local item=Definitions.ById[result.active]
	if snapshot and item and item.Kind=="Collect" and result.active==snapshot.active then
		result.progress=math.max(result.progress,math.min(snapshot.progress,item.Required))
	end
	return result
end
return State
