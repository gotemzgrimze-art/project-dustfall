-- Production gravity and contact sampler, with synthetic collision planes.
do
	local Gravity=modules.Gravity
	local oldRay=workspace.Raycast
	local oldGravity=workspace.Gravity
	local filter=RaycastParams.new()
	for _,up in {Vector3.xAxis,-Vector3.xAxis,Vector3.yAxis,-Vector3.yAxis,Vector3.zAxis,-Vector3.zAxis} do
		local position=Config.Center+up*(Config.Radius+3)
		local root={Position=position,CFrame=Surface.frame(position,up),Size=vec(2,2,1),
			AssemblyMass=13,AssemblyLinearVelocity=Vector3.zero}
		local forward=root.CFrame.LookVector
		local side=forward:Cross(up)
		local normal=(up+side*.3).Unit
		local floor=position-up*3
		local mode,calls="valid",0
		function workspace:Raycast(origin,delta,params)
			calls+=1
			assert(params==filter and (delta+up*3.66).Magnitude<1e-6)
			local offset=origin-position
			local x,z=offset:Dot(side),offset:Dot(forward)
			assert(math.abs(x)<1 and math.abs(z)<.5)
			local centerHit=offset.Magnitude<1e-6
			if centerHit and mode~="valid" and mode~="steep" and mode~="wall" then return nil end
			if mode=="ledge" and x<=0 then return nil end
			if mode=="secondPair" and math.abs(z)<.1 then return nil end
			local depth=(floor-origin):Dot(normal)/delta:Dot(normal)
			local point=origin+delta*depth
			local hitNormal=normal
			if centerHit and mode~="valid" then
				hitNormal=side
				if mode=="wall" then point+=up end
			end
			if mode=="step" and x+z>0 then point+=up*.45 end
			return {Position=point,Normal=hitNormal,Material=Enum.Material.Rock,
				Instance=if mode=="mixed" and x+z>0 then root else workspace.Terrain}
		end
		local function sample(kind,grounded)
			mode,calls=kind,0
			local hit=Gravity.sample(root,up,3.66,filter,grounded)
			assert(calls<=5)
			return hit
		end
		assert(sample("valid",true) and calls==1)
		assert(not sample("gap",false) and calls==1)
		for _,kind in {"gap","steep","secondPair"} do
			local result=sample(kind,true)
			assert(result and (result.Position-floor).Magnitude<1e-6)
			assert((result.Normal-normal).Magnitude<1e-6 and result.Instance==workspace.Terrain)
		end
		assert(not sample("ledge",true))
		assert(not sample("step",true))
		assert(not sample("mixed",true))
		assert(sample("wall",true).Normal:Dot(up)<.01)
		workspace.Gravity=196.2
		local force={}
		Gravity.step(root,force)
		local net=force.Force/root.AssemblyMass-Vector3.yAxis*workspace.Gravity
		assert((net+up*Config.Movement.Gravity).Magnitude<1e-6)
		assert(root.AssemblyLinearVelocity.Magnitude==0)
	end
	workspace.Raycast,workspace.Gravity=oldRay,oldGravity
	print("PASS: six-axis support across small seams, single-ray ordinary contact, no airborne, ledge, step, mixed-part or wall bridging, global compensation")
	local movement=Config.Movement
	for _,pair in {{56,24},{movement.Gravity,movement.JumpVelocity},{48,math.sqrt(48/56)*24}} do
		local g,v=pair[1],pair[2]
		print(string.format("Ideal ballistics g=%.1f launch=%.2f peak=%.3f flight=%.3f",g,v,v*v/(2*g),2*v/g))
	end
end
