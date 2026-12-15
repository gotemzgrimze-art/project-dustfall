-- Studio experiments only. The server accepts a named preset or one bounded step.
local Tuning={}
Tuning.rows={
	{"Gravity","Gravity",36,80,2},
	{"WalkSpeed","Walk speed",12,24,1},
	{"JumpVelocity","Jump speed",17,28,.5},
	{"GroundFriction","Friction",.5,4,.25},
	{"GroundAccelerationTime","Start (s)",.04,.3,.01},
	{"GroundDecelerationTime","Stop (s)",.03,.25,.01},
	{"Response","Camera response",6,32,2},
}
function Tuning.read(config)
	local values={}
	for _,row in Tuning.rows do
		local key=row[1]
		values[key]=if key=="Response" then config.Camera.Response else config.Movement[key]
	end
	return values
end

function Tuning.change(current,defaults,key,step)
	if key=="Reset" then return table.clone(defaults) end
	if key=="Quick" or key=="Soft" then
		local nextValues=table.clone(defaults)
		local quick=key=="Quick"
		nextValues.GroundAccelerationTime=if quick then .07 else .14
		nextValues.GroundDecelerationTime=if quick then .05 else .10
		nextValues.Response=if quick then 22 else 12
		nextValues.Gravity=if quick then 58 else 46
		nextValues.JumpVelocity=defaults.JumpVelocity*math.sqrt(nextValues.Gravity/defaults.Gravity)
		return nextValues
	end
	if step~=1 and step~=-1 then return nil end
	for _,row in Tuning.rows do
		if row[1]==key then
			local result=table.clone(current)
			result[key]=math.clamp(current[key]+step*row[5],row[3],row[4])
			return result
		end
	end
	return nil
end

function Tuning.apply(config,values,manager,ground)
	for _,row in Tuning.rows do
		local key=row[1]
		if key=="Response" then config.Camera.Response=values[key] else config.Movement[key]=values[key] end
	end
	if manager then
		manager.BaseMoveSpeed=values.WalkSpeed
		ground.AccelerationTime=values.GroundAccelerationTime
		ground.DecelerationTime=values.GroundDecelerationTime
		ground.Friction=values.GroundFriction
	end
end

function Tuning.export(values)
	local lines={"Movement = {"}
	for _,row in Tuning.rows do
		local key=row[1]
		if key~="Response" then table.insert(lines,string.format("    %s = %.7g,",key,values[key])) end
	end
	return table.concat(lines,"\n")..string.format("\n},\nCamera = { Response = %g },",values.Response)
end
return Tuning
