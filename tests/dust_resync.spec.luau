-- Run DustLayer.client against simulated transport and time. Capture the real
-- renderer and omit face allocation here (covered by the visual tests).
local player=newPlayer(71,0)
Players.LocalPlayer=player
local function child(parent,name,class)
	local object=Instance.new(class or "Folder")
	object.Name,object.Parent=name,parent
	return object
end
local shared=Replicated.DustfallDust
local changes=child(shared,"DustChanges","RemoteEvent")
local restored=child(shared,"DustRestored","RemoteEvent")
local snapshot=child(shared,"DustSnapshot","RemoteFunction")
child(shared,"DebugClean","RemoteEvent")
local runtime=child(child(player,"PlayerScripts"),"MoonRuntime")
runtime.properties.LiquidGlassHUD="LiquidGlassHUD"
local frames=0
local hud={gui={Parent=true},SetDustDiagnostics=function() frames+=1 end}
modules.LiquidGlassHUD={get=function() return hud end}
local view
local create=Renderer.new
Renderer.new=function(state)
	assert(not view,"A racing snapshot created another renderer")
	view=create(state)
	return view
end
Renderer.face=function() return true end
local requests,lastRequest,inFlight=0,-math.huge,false
local protocolViolation=false
local response,delay=nil,.05
function snapshot:InvokeServer()
	if inFlight or os.clock()-lastRequest<5 then protocolViolation=true end
	requests+=1
	lastRequest,inFlight=os.clock(),true
	local reply=response
	task.wait(delay)
	inFlight=false
	if not reply and requests%2==0 then error("Injected snapshot outage") end
	return reply
end

local server=State.new()
local weak=setmetatable({},{__mode="k"})
local function deliver(count)
	local records={}
	for _=1,count do
		local n=server.version
		local x,y=n%512,math.floor(n/512)
		assert(server:remove(3,x,y))
		table.insert(records,{3,x,y})
	end
	weak[records]=count
	changes:FireAllClients(server.version,records,true)
	return records
end
local function retained()
	collectgarbage("collect")
	local count=0
	for _,n in weak do count+=n end
	return count
end
local function assertSynced()
	assert(view and view.state.version==server.version and view.state.coverage==server.coverage)
	for id,chunk in server.chunks do
		assert(buffer.tostring(view.state.chunks[id])==buffer.tostring(chunk))
	end
	for id,chunk in server.partial do
		assert(modules.DustGrid.packPartial(view.state.partial[id])==modules.DustGrid.packPartial(chunk))
	end
end

task.spawn(runDustClient)
advance(.2)
local stale=server:snapshot()
for _=1,1800 do
	for _=1,10 do deliver(1) end
	advance(1)
end
assert(not view and requests>300)
local live=retained()
assert(live>0 and live<=1024,"Failed startup retained an unbounded queue")
restored:FireAllClients(stale)
restored:FireAllClients({version=math.huge,chunks={}})
restored:FireAllClients({version=server.version})
assert(not view,"Stale push skipped evicted versions")
-- Force eviction during the RPC. Its reply must still join the whole suffix.
response,delay=server:snapshot(),10
advance(6)
assert(inFlight)
local duplicate=deliver(7)
changes:FireAllClients(server.version,duplicate,true)
duplicate=nil
for _=1,40 do deliver(3) end
advance(11)
assertSynced()
assert(retained()==0)
print("PASS: 30 simulated minutes, 18000 startup deltas, retained records",live,"after recovery",retained())

-- Miss one batch, then exceed the record budget in a single silent update.
local before=view.state
assert(server:remove(3,server.version%512,math.floor(server.version/512)))
local gap=server:snapshot()
deliver(1400)
assert(retained()==0,"Oversized batch bypassed the record limit")
restored:FireAllClients(gap)
assert(view.state==before)
response,delay=nil,.05
for _=1,60 do deliver(25);advance(1) end
assert(view.state==before and retained()<=1024)
response,delay=gap,15
advance(7)
assert(inFlight)
local checkpoint=server:snapshot()
local later=deliver(3)
local version=server.version
server:cover(1,45,99,0x000f)
server:cover(1,46,99,0xfff0)
server.version+=1
changes:FireAllClients(server.version,{{1,45,99,0,Vector3.zero,{{1,45,99,0x000f},{1,46,99,0xfff0}}}},false)
changes:FireAllClients(version,later,true)
local rendered=frames
advance(2)
assert(frames>rendered,"A slow snapshot blocked the render loop")
restored:FireAllClients(checkpoint)
assertSynced()
deliver(1)
advance(16)
assertSynced()
restored:FireAllClients(stale)
assertSynced()
local settled=requests
advance(12)
assert(requests==settled and not protocolViolation)
print("PASS: oversized batch, failed resync, duplicate and fractional tail, push beats stale RPC, retries stop")

-- The single RPC never resolves within this test. A rate-limited restore
-- push must still recover the view without accumulating RPC threads.
local pushed=0
changes.OnServerEvent:Connect(function(sender,...)
	assert(sender==player and select("#",...)==0 and inFlight)
	pushed+=1
	if pushed==2 then restored:FireAllClients(server:snapshot()) end
end)
response,delay=nil,3600
assert(server:remove(3,server.version%512,math.floor(server.version/512)))
deliver(1)
advance(35)
assertSynced()
advance(30)
assert(pushed==2 and requests==settled+1 and inFlight and not protocolViolation)
print("PASS: stalled RPC recovered via restore push, one dropped push, retries stopped")
