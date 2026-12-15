local Music=require("../src/moon/client/AmbientMusic")
local Tuning=require("../src/moon/shared/WalkTuning")
local function testMusic()
	local made,live={},0
	local function create(uri)
		live+=1
		assert(live<=2,"Unbounded soundtrack")
		local sound={uri=uri,IsLoaded=false,TimeLength=30,TimePosition=0}
		function sound:Play()
			assert(self.IsLoaded and not self.IsPlaying)
			self.IsPlaying=true
		end
		function sound:Destroy()
			assert(not self.destroyed)
			self.destroyed=true
			live-=1
		end
		table.insert(made,sound)
		return sound
	end
	local function fixture(index) return "rbxassetid://"..index end
	assert(not Music.new({"invalid",""},create).step(0) and live==0)
	local list=Music.new({fixture(1),fixture(1),fixture(2),fixture(3)},create)
	list.step(0)
	list.step(13)
	assert(made[1].destroyed and live==0,"Failed asset blocked the queue")
	list.step(.1)
	local first=made[2]
	assert(first.uri==fixture(2) and first.Volume==0)
	first.IsLoaded=true
	list.step(2)
	assert(first.IsPlaying and first.Volume==Music.Volume)
	first.TimePosition=15
	list.step(.1)
	local second=made[3]
	second.IsLoaded=true
	list.step(.1)
	assert(not second.IsPlaying,"Preload played early")
	first.TimePosition=26
	list.step(2)
	assert(first.Volume>0 and second.Volume>0 and first.Volume+second.Volume<=Music.Volume)
	first.TimePosition=28
	list.step(2)
	assert(first.destroyed and second.Volume==Music.Volume)
	second.TimePosition=17
	list.step(.1)
	assert(made[4].uri==fixture(2))
	list.step(13)
	assert(second.Looped and live==1)
	list.stop()
	list.stop()
	assert(not list.step(1) and live==0)
	print("PASS: soundtrack deduplication, silent loading, denied asset skip, crossfade, rotation, single loop and cleanup")
end
testMusic()

local config={Movement={},Camera={}}
for _,row in Tuning.rows do
	local section=if row[1]=="Response" then config.Camera else config.Movement
	section[row[1]]=(row[3]+row[4])*.5
end
local defaults=Tuning.read(config)
for _,preset in {"Quick","Soft"} do
	local values=Tuning.change(defaults,defaults,preset)
	assert(math.abs(values.JumpVelocity^2/values.Gravity-defaults.JumpVelocity^2/defaults.Gravity)<1e-5)
	local manager,ground={},{}
	for _,row in Tuning.rows do
		for _=1,100 do values=Tuning.change(values,defaults,row[1],1) end
		assert(values[row[1]]==row[4])
		for _=1,100 do values=Tuning.change(values,defaults,row[1],-1) end
		assert(values[row[1]]==row[3])
	end
	Tuning.apply(config,values,manager,ground)
	assert(ground.Friction==values.GroundFriction and manager.BaseMoveSpeed==values.WalkSpeed)
	assert(ground.AccelerationTime==values.GroundAccelerationTime and ground.DecelerationTime==values.GroundDecelerationTime)
	assert(config.Camera.Response==values.Response and config.Movement.Gravity==values.Gravity)
	assert(Tuning.export(values):find("Response = "..values.Response,1,true))
	Tuning.apply(config,Tuning.change(values,defaults,"Reset"),manager,ground)
	for k,v in defaults do assert(Tuning.read(config)[k]==v) end
end
assert(not Tuning.change(defaults,defaults,"Other",1))
assert(not Tuning.change(defaults,defaults,"Gravity",math.huge))
print("PASS: bounded Studio tuning, jump height across presets, live controller application, camera, export and full reset")
