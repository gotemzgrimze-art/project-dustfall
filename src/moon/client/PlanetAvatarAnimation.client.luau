local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon")
local Config=require(Shared:WaitForChild("PlanetConfig"))
local runStride=Config.Movement.WalkSpeed
local Surface=require(Shared:WaitForChild("PlanetSurfaceUtilities"))
local player=Players.LocalPlayer

local fallback={
	R15={Idle=507766666,Walk=507777826,Run=507767714,Jump=507765000,Fall=507767968},
	R6={Idle=180435571,Walk=180426354,Run=180426354,Jump=125750702,Fall=180436148},
}
local current
local retryAnimator,retryAt
local function discard(tracks,clips)
	for _,track in tracks do track:Stop(0);track:Destroy() end
	for _,clip in clips do clip:Destroy() end
end
local function release()
	if not current then return end
	discard(current.tracks,current.clips)
	if current.enabled and current.animate.Parent then current.animate.Enabled=true end
	current=nil
end

local function load(character,humanoid,animator)
	local animate=character:FindFirstChild("Animate")
	local rig=fallback[humanoid.RigType.Name] or fallback.R15
	local tracks,clips={},{}
	local walkId,sharedGait
	for _,name in {"Idle","Walk","Run","Jump","Fall","Land"} do
		local folder=animate and animate:FindFirstChild(string.lower(name))
		local animation=folder and folder:FindFirstChildWhichIsA("Animation",true)
		local defaultId=rig[name] and "rbxassetid://"..rig[name]
		local id=animation and animation.AnimationId
		if not id or id=="" then id=defaultId end
		if not id or id=="" then continue end
		local clip=Instance.new("Animation")
		clip.AnimationId=id
		local ok,track=pcall(animator.LoadAnimation,animator,clip)
		if not ok and defaultId and id~=defaultId then
			clip.AnimationId=defaultId
			ok,track=pcall(animator.LoadAnimation,animator,clip)
		end
		if ok then
			-- R6 and some avatar packs use the same cycle for walking and
			-- running. Keep its phase as the speed crosses the run threshold.
			if name=="Walk" then walkId=clip.AnimationId end
			if name=="Run" and walkId==clip.AnimationId then
				track:Destroy()
				clip:Destroy()
				sharedGait=true
				continue
			end
			table.insert(clips,clip)
			track.Priority=if name=="Idle" then Enum.AnimationPriority.Idle else Enum.AnimationPriority.Movement
			track.Looped=name~="Jump" and name~="Land"
			tracks[name]=track
		else
			clip:Destroy()
			if name~="Land" then
				discard(tracks,clips)
				retryAnimator,retryAt=animator,os.clock()+2
				return
			end
		end
	end
	retryAnimator,retryAt=nil,nil
	local enabled=animate and animate:IsA("LocalScript") and animate.Enabled
	if enabled then
		animate.Enabled=false
		for _,track in animator:GetPlayingAnimationTracks() do
			if track.Priority==Enum.AnimationPriority.Core then track:Stop(0.12) end
		end
	end
	current={character=character,animator=animator,tracks=tracks,clips=clips,sharedGait=sharedGait,animate=animate,enabled=enabled}
end

local update=Run.Heartbeat:Connect(function()
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	local animator=humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not root or not root:GetAttribute("PlanetControllerReady") or not animator or humanoid.Health<=0 then
		release()
		retryAnimator,retryAt=nil,nil
		return
	end
	if not current or current.character~=character or current.animator~=animator or current.animate~=character:FindFirstChild("Animate") then
		release()
		if retryAnimator==animator and os.clock()<retryAt then return end
		load(character,humanoid,animator)
		if not current then return end
	end
	local speed=Surface.tangent(root.AssemblyLinearVelocity,Surface.up(root.Position)).Magnitude
	local motion=root:GetAttribute("PlanetMotion") or (if root:GetAttribute("Grounded") then "Running" else "Freefall")
	local now=os.clock()
	if motion=="Running" and current.motion=="Freefall" and current.tracks.Land then current.landUntil=now+0.16 end
	current.motion=motion
	local threshold=Config.Movement.WalkAnimationSpeed
	-- Hysteresis prevents a track restart when slope speed oscillates around
	-- the idle/walk or walk/run transition.
	local idleLimit=if current.name=="Idle" then 0.75 else 0.45
	local runLimit=if current.name=="Run" then threshold-0.8 else threshold+0.8
	local name=if motion=="Jumping" then "Jump" elseif motion=="Freefall" then "Fall"
		elseif (current.landUntil or 0)>now and speed<threshold then "Land"
		elseif speed<idleLimit then "Idle" elseif speed<runLimit then "Walk" else "Run"
	local track=current.tracks[if current.sharedGait and name=="Run" then "Walk" else name]
	current.name=name
	if current.playing~=track then
		if current.playing then current.playing:Stop(0.13) end
		current.playing=track
		if track then track:Play(0.13) end
	end
	if track and (name=="Walk" or name=="Run") then
		-- The clip stride is fixed even when Studio changes the controller speed.
		local reference=if name=="Walk" and not current.sharedGait then Config.Movement.WalkAnimationSpeed else runStride
		track:AdjustSpeed(math.clamp(speed/reference,0.25,1.6))
	end
	if Run:IsStudio() and root:GetAttribute("PlanetAnimation")~=name then root:SetAttribute("PlanetAnimation",name) end
end)
script.Destroying:Once(function() update:Disconnect();release() end)
