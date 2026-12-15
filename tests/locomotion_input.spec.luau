-- The preceding gameplay harness has initialized the real input and server
-- controllers. Deliberately deliver three frames in the same server tick.
do
	animationRoot:SetAttribute("PlanetControllerReady",true)
	function animationHumanoid:ChangeState() end
	raw=Vector3.zero
	sendFrame(.001)
	table.clear(sent)
	raw=vec(1,0,0)
	sendFrame(.001)
	raw=vec(-1,0,0)
	sendFrame(.001)
	raw=vec(0,0,-1)
	sendFrame(.001)
	assert(#sent==3 and sent[1][2]:Dot(sent[2][2])<-.99,"Sharp turns waited for the steady input cadence")
	for _,message in sent do movement.input(a,message[1],message[2]) end
	movement.step(1/60)
	local manager=rig.PlanetLocomotion
	assert(manager.MovingDirection:Dot(sent[3][2])>.99,"Burst discarded the latest direction")
	local before=manager.MovingDirection
	for _=1,100 do movement.input(a,"Move",before) end
	movement.input(a,"Move",-before)
	movement.step(1/60)
	assert(manager.MovingDirection:Dot(before)>.99,"Server burst cap was bypassed")
	raw=Vector3.zero
	sendFrame(.001)
	movement.input(a,sent[4][1],sent[4][2])
	movement.step(1/60)
	assert(manager.MovingDirection.Magnitude==0,"Burst cap delayed a release")
	advance(.1)
	movement.input(a,"Move",before)
	movement.step(1/60)
	assert(manager.MovingDirection.Magnitude>.99)
	advance(modules.PlanetConfig.Movement.InputTimeout+.01)
	movement.step(1/60)
	assert(manager.MovingDirection.Magnitude==0,"Lost release bypassed input timeout")
	table.clear(sent)
	raw=vec(.25,0,0)
	sendFrame(.001)
	raw=vec(.95,0,0)
	sendFrame(.001)
	assert(#sent==2 and sent[2][2].Magnitude>.9,"Fast stick travel waited behind refresh")
	raw=Vector3.zero
	sendFrame(.001)
	print("PASS: first-frame reversal and turn, bunched latest input, flood protection, release and timeout braking requests")
end
