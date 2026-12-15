local Camera,Surface,Config=modules.PlanetCameraController,modules.PlanetSurfaceUtilities,modules.PlanetConfig
local input=services.UserInputService
for _,name in {"InputEnded","InputChanged","TouchStarted","TouchMoved","TouchEnded"} do input[name]=signal() end
Enum.UserInputType,Enum.MouseBehavior=enum(),enum()
workspace.CurrentCamera={ViewportSize=Vector2.new(800,600)}
local cam=workspace.CurrentCamera
Camera.start()
local wall,rays=nil,0
function workspace:Raycast(origin,direction,params)
	rays+=1
	if wall and direction.Magnitude>=wall then
		return {Position=origin+direction.Unit*wall,Normal=vec(.8,.6,0)}
	end
end
local function rig()
	local p=Config.Center+Vector3.yAxis*603
	return {Position=p,CFrame=Surface.frame(p,Vector3.yAxis),Parent={}}
end
local function boom() return (cam.Focus.Position-cam.CFrame.Position).Magnitude end
for _,hz in {30,60,144} do
	local root=rig()
	local worstDrift,peakStep,peakLag=0,0,0
	for i=0,hz*2 do
		-- Strafe around the pole, reversing after a second. The intended
		-- heading is parallel to -Z throughout. Inject radial step noise.
		local angle=math.min(i,hz*2-i)*18/(hz*603)
		local up=vec(math.sin(angle),math.cos(angle),0)
		root.Position=Config.Center+up*(603+(i%2)*.2)
		Camera.step(root,1/hz)
		local drift=math.abs(cam.CFrame.LookVector:Dot(vec(up.Y,-up.X,0)))
		worstDrift=math.max(worstDrift,drift)
		local delta=cam.Focus.Position-root.Position-up*1.4
		if i>hz/2 then peakStep=math.max(peakStep,math.abs(delta:Dot(up)+(i%2)*.2-.1)) end
		peakLag=math.max(peakLag,Surface.tangent(delta,up).Magnitude)
	end
	print("strafe Hz",hz,"max lateral look component",worstDrift,"max tangent lag",peakLag,"settled radial amplitude",peakStep)
	assert(worstDrift<1e-6 and peakLag<.65 and peakStep<.04)
end
local root=rig()
Camera.step(root,1/60)
local function heading() return Surface.forward(cam.CFrame.LookVector,Vector3.yAxis) end
local original=heading()
input.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton2},false)
input.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Delta=vec(100,0,0)},false)
Camera.step(root,1/60)
assert(math.abs(original:Dot(heading())-math.cos(.45))<1e-6,"Yaw lagged behind the mouse")
local after=heading()
wall=4
for _=1,60 do
	Camera.step(root,1/144)
	assert(math.abs(boom()-3.4)<1e-6 and (after-heading()).Magnitude<1e-6,"Wall caused zoom or heading oscillation")
end
wall=nil
Camera.step(root,1/60)
assert(boom()>3.4 and boom()<Config.Camera.Distance)
local touch={Position=vec(500,250,0),Delta=vec(100,0,0)}
input.TouchStarted:Fire(touch,false)
input.WindowFocusReleased:Fire()
input.TouchMoved:Fire(touch)
Camera.step(root,1/60)
assert((after-heading()).Magnitude<1e-6,"Stale drag after focus loss")
local old=rays
root=rig()
Camera.step(root,1/60)
assert(rays==old+1 and math.abs(boom()-Config.Camera.Distance)<1e-6)
assert((original-heading()).Magnitude<1e-6)
input.GamepadEnabled=true
local stick=vec(.151,0,0)
function input:GetGamepadState() return {{KeyCode=Enum.KeyCode.Thumbstick2,Position=stick}} end
local direction=heading()
Camera.step(root,1/60)
assert((direction-heading()).Magnitude<.0001,"Stick velocity jumped at the dead zone")
direction=heading()
stick=vec(1,0,0)
Camera.step(root,1/60)
assert(math.abs(direction:Dot(heading())-math.cos(2/60))<1e-6,"Full stick lost its original turn rate")
input.GamepadEnabled=false
print("PASS: fine aim and full stick travel")
print("PASS: strafe, immediate yaw, slanted obstruction, focus recovery and new rig camera reset")
