local player,root,humanoid=newPlayer(84,0)
Players.LocalPlayer=player
root.Position=Vector3.yAxis*603
root:SetAttribute("PlanetControllerReady",true)
root:SetAttribute("PlanetMotion","Running")
humanoid.RigType={Name="R6"}
Enum.AnimationPriority=enum()
local animator=Instance.new("Animator")
animator.Parent=humanoid
local tracks={}
function animator:LoadAnimation(clip)
	local track={plays=0}
	function track:Play() self.plays+=1 end
	function track:Stop() self.stopped=true end
	function track:Destroy() self.destroyed=true end
	function track:AdjustSpeed(speed) self.speed=speed end
	table.insert(tracks,track)
	return track
end
local avatar=Instance.new("LocalScript")
runAvatar(avatar)
local function moveAt(speed)
	root.AssemblyLinearVelocity=Vector3.xAxis*speed
	services.RunService.Heartbeat:Fire(1/60)
end
moveAt(8)
local gait=tracks[2]
local previous=gait.speed
for _,speed in {9,10,12,15,18} do
	moveAt(speed)
	assert(gait.speed>previous and not gait.stopped and gait.plays==1)
	previous=gait.speed
end
moveAt(6)
assert(not gait.stopped and gait.plays==1)
moveAt(0)
assert(gait.stopped and tracks[1].plays==1)
avatar:Destroy()
for _,track in tracks do assert(track.destroyed) end
print("PASS: R6 shared walk/run cycle stays in phase with continuous rate, stops for idle and tears down")
