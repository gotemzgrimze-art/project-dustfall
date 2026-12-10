-- All players see local decorative meshes driven by the same server proxy poses.
local Replicated=game:GetService("ReplicatedStorage")
local Shared=Replicated:WaitForChild("DustfallBase")
local Visuals=require(Shared.RobotVisualFactory)
local Config=require(Shared.RobotDefinitions).R1
local Audio={}
do
	local ok,result=pcall(function() return require(Replicated.DustfallMoon.AudioConfig) end)
	if ok and type(result)=="table" then Audio=result end
end
local Run=game:GetService("RunService")
local Players=game:GetService("Players")
local folder=workspace:WaitForChild("DustfallRobots")
local entries={}
local quality="Medium"
local qualityAt=0
local function effectQuality()
	if os.clock()-qualityAt<1 then return quality end
	qualityAt=os.clock()
	local moon=Players.LocalPlayer.PlayerScripts:FindFirstChild("MoonRuntime")
	local theme=moon and moon:FindFirstChild("LiquidGlassTheme")
	if theme then local ok,value=pcall(function() return require(theme).preferences().quality end);if ok and value then quality=value end end
	return quality
end
local function garageFor(proxy)
	local bases=workspace:FindFirstChild("DustfallBases")
	local name=proxy:GetAttribute("BaseName")
	local base=bases and name and bases:FindFirstChild(name)
	return base and base:FindFirstChild("Garage")
end
local function add(proxy)
	if entries[proxy] or proxy:GetAttribute("RobotId")~="R1" then return end
	local visual=Visuals.create(proxy)
	local nozzle=Instance.new("Part")
	nozzle.Name,nozzle.Size,nozzle.Transparency="RobotEffectsAnchor",Vector3.one*.1,1
	nozzle.Anchored,nozzle.CanCollide,nozzle.CanTouch,nozzle.CanQuery=true,false,false,false
	nozzle.Parent=visual.model
	local emitter=Instance.new("ParticleEmitter")
	emitter.Name,emitter.Texture="Suction","rbxasset://textures/particles/smoke_main.dds"
	emitter.Rate,emitter.Lifetime,emitter.Speed=8,NumberRange.new(.15,.25),NumberRange.new(1,2)
	emitter.Size=NumberSequence.new(.12)
	emitter.Color=ColorSequence.new(Color3.fromRGB(153,152,154))
	emitter.EmissionDirection,emitter.Enabled,emitter.Parent=Enum.NormalId.Back,false,nozzle
	local outlet=Instance.new("Part")
	outlet.Name,outlet.Size,outlet.Transparency="RobotTransfer",Vector3.one*.1,1
	outlet.Anchored,outlet.CanCollide,outlet.CanTouch,outlet.CanQuery=true,false,false,false
	outlet.Parent=visual.model
	local attachment=Instance.new("Attachment");attachment.Parent=outlet
	local tube=Instance.new("Beam")
	tube.Name,tube.Width0,tube.Width1,tube.FaceCamera="UnloadingHose",.16,.16,true
	tube.Color,tube.Transparency=ColorSequence.new(Color3.fromRGB(143,159,173)),NumberSequence.new(.15)
	tube.CurveSize0,tube.CurveSize1,tube.Attachment0=.6,.6,attachment
	tube.Enabled,tube.Parent=false,outlet
	local transfer=emitter:Clone()
	transfer.Name,transfer.EmissionDirection,transfer.Rate="TransferDust",Enum.NormalId.Front,10
	transfer.Lifetime,transfer.Parent=NumberRange.new(.4),outlet
	local sounds={}
	for name,id in {MotorId=if Config.Sound.MotorId~="" then Config.Sound.MotorId else Audio.Robot_Motor or "",
		SuctionId=Config.Sound.SuctionId,UnloadId=if Config.Sound.UnloadId~="" then Config.Sound.UnloadId else Audio.Processing_Machinery or "",
		ChargeId=Audio.Robot_Charging or ""} do
		if id~="" then
			local sound=Instance.new("Sound")
			sound.Name,sound.SoundId,sound.Volume,sound.Looped=name,id,.12,true
			sound.RollOffMaxDistance=45
			sound.Parent=nozzle
			sounds[name]=sound
		end
	end
	entries[proxy]={visual=visual,nozzle=nozzle,emitter=emitter,outlet=outlet,tube=tube,transfer=transfer,sounds=sounds,pose=proxy:GetAttribute("Pose")}
end
local function remove(proxy)
	local entry=entries[proxy]
	if entry then
		if entry.portAttachment then entry.portAttachment:Destroy() end
		entry.visual.model:Destroy();entries[proxy]=nil
	end
end
local added=folder.ChildAdded:Connect(add)
local removed=folder.ChildRemoved:Connect(remove)
for _,proxy in folder:GetChildren() do add(proxy) end
local render=Run.RenderStepped:Connect(function(dt)
	local setting=effectQuality()
	for proxy,entry in entries do
		local target=proxy:GetAttribute("Pose")
		if not target or not proxy.Parent then continue end
		entry.pose=if entry.pose then entry.pose:Lerp(target,1-math.exp(-18*dt)) else target
		local activity=proxy:GetAttribute("Activity") or "IDLE"
		local speed=proxy:GetAttribute("Speed") or 0
		Visuals.update(entry.visual,entry.pose,dt,speed,(proxy:GetAttribute("Cargo") or 0)/Config.Capacity,activity)
		Visuals.applySkin(entry.visual,proxy:GetAttribute("CosmeticRobotSkin"))
		local garage=garageFor(proxy)
  local indicator=garage and garage:FindFirstChild("ChargingIndicator")
  if indicator then indicator.LocalTransparencyModifier=if activity=="CHARGING" and setting~="Low" then .15+.15*math.sin(os.clock()*2) else 0 end
		local port=garage and garage:FindFirstChild("GarageUnloadingPort")
		if port and (not entry.portAttachment or not entry.portAttachment.Parent) then
			if entry.portAttachment then entry.portAttachment:Destroy() end
			entry.portAttachment=Instance.new("Attachment")
			entry.portAttachment.Parent=port
			entry.tube.Attachment1=entry.portAttachment
		end
		entry.tube.Enabled=activity=="UNLOADING" and port~=nil
		entry.transfer.Enabled=entry.tube.Enabled and setting~="Low"
		if entry.tube.Enabled then
			local origin=entry.pose:PointToWorldSpace(Vector3.new(.75,1.7,.45))
			entry.outlet.CFrame=CFrame.lookAt(origin,port.Position,entry.pose.UpVector)
			entry.transfer.Speed=NumberRange.new((port.Position-origin).Magnitude/.4)
		end
  entry.nozzle.CFrame=entry.pose*CFrame.new(0,.9,-2.95)
		entry.emitter.Rate=if setting=="Low" then 2 elseif setting=="High" then 8 else 5
		entry.emitter.Enabled=activity=="CLEANING"
		for name,sound in entry.sounds do
		local active=if name=="MotorId" then speed>.1 elseif name=="SuctionId" then activity=="CLEANING" elseif name=="ChargeId" then activity=="CHARGING" else activity=="UNLOADING"
			if active and not sound.IsPlaying then sound:Play() elseif not active and sound.IsPlaying then sound:Stop() end
		end
	end
end)

script.Destroying:Once(function()
 added:Disconnect();removed:Disconnect();render:Disconnect()
 for proxy in entries do remove(proxy) end
end)
