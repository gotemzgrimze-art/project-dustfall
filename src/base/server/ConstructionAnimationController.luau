local Tween=game:GetService("TweenService")
local Config=require(game:GetService("ReplicatedStorage").DustfallBase.BaseConfig)
local Audio={}
do
	local ok,result=pcall(function() return require(game:GetService("ReplicatedStorage").DustfallMoon.AudioConfig) end)
	if ok and type(result)=="table" then Audio=result end
end
local Animation={}
function Animation.play(model,frame,mode)
	local parts={}
	for _,part in model:GetDescendants() do if part:IsA("BasePart") then table.insert(parts,part) end end
	table.sort(parts,function(a,b) return (a:GetAttribute("AssemblyOrder") or 0)<(b:GetAttribute("AssemblyOrder") or 0) end)
	local source=parts[1]
	if source then
		local flash=Instance.new("PointLight")
		flash.Name="ConstructionActivation"
		flash.Color=Color3.fromRGB(93,212,208)
		flash.Brightness=.4
		flash.Range=12
		flash.Parent=source
		Tween:Create(flash,TweenInfo.new(1.2),{Brightness=0}):Play()
		game:GetService("Debris"):AddItem(flash,1.3)
		local dust=Instance.new("ParticleEmitter")
		dust.Name="AssemblyDust"
		dust.Texture="rbxasset://textures/particles/smoke_main.dds"
		dust.Color=ColorSequence.new(Color3.fromRGB(155,155,158))
		dust.Rate=0
		dust.Lifetime=NumberRange.new(.3,.55)
		dust.Speed=NumberRange.new(1,2)
		dust.Size=NumberSequence.new(.25)
		dust.Parent=source
		dust:Emit(10)
		game:GetService("Debris"):AddItem(dust,1.4)
	end
	local finishes={}
	for index,part in parts do
		local target,alpha,collision,query=part.CFrame,part.Transparency,part.CanCollide,part.CanQuery
		finishes[part]={target,alpha,collision,query}
		local offset=if mode=="Garage" and (part:GetAttribute("AssemblyOrder") or 0)>=4 then Vector3.new(0,4,0)
			elseif mode=="Lower" then Vector3.new(0,5,0) elseif mode=="Slide" then Vector3.new(0,-3,-2)
			elseif mode=="SolarDeploy" and part.Name:find("SolarPanel") then Vector3.new(0,-8,0)
			elseif mode=="SiloAssemble" and (part.Name:find("Silo_Glass") or part.Name:find("Silo_Tank") or part.Name:find("Silo_Filter")) then Vector3.new(0,-12,0)
			elseif mode=="LabAssemble" and part.Name:find("ResearchLab_Door") then Vector3.new(0,-8,0)
			elseif mode=="ProcessingAssemble" and part.Name:find("Processing_Centrifuge") then Vector3.new(0,-6,0)
			else Vector3.new(0,-2,0)
		local initial=target+frame:VectorToWorldSpace(offset)
		-- Both panel faces share a single mesh per material. Reveal them together
		-- once the independently hinged backing plates have reached their stops.
		local facing=mode=="SolarDeploy" and (part.Name=="Solar_BlueBlackCells" or part.Name=="Solar_ArrayEdge" or part.Name=="Solar_CellGrid")
		if facing then initial=target end
		if mode=="SolarDeploy" and part.Name:find("SolarPanel") then
			local side=if part.Name:find("Left") then -1 else 1
			local hinge=frame*CFrame.new(3.8*side,4.8,0)
			initial=hinge*CFrame.Angles(0,0,side*math.rad(58))*hinge:ToObjectSpace(target)
		end
		part.CFrame=initial
		part.Transparency=1
		part.CanCollide,part.CanQuery=false,false
		-- A bounded stagger keeps even detailed assemblies near two seconds.
		local delayTime=if facing then 1.7 else (index-1)/math.max(1,#parts)*(if mode=="Garage" then 1.8 else .9)
		task.delay(delayTime,function()
			if not part.Parent then return end
			Tween:Create(part,TweenInfo.new(if facing then .22 else .8,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),{CFrame=target,Transparency=alpha}):Play()
		end)
	end
	local soundId=if Config.ConstructionSoundId~="" then Config.ConstructionSoundId else Audio.Construction_Assembly or ""
	if soundId~="" then
		if source then local sound=Instance.new("Sound"); sound.SoundId=soundId; sound.Volume=.3; sound.Parent=source; sound:Play(); game:GetService("Debris"):AddItem(sound,6) end
	end
	task.wait(if mode=="Garage" then 3 else Config.ConstructionSeconds)
	if not model.Parent then return end
	for part,finish in finishes do
		if part.Parent then part.CFrame,part.Transparency,part.CanCollide,part.CanQuery=finish[1],finish[2],finish[3],finish[4] end
	end
end
return Animation
