local Replicated=game:GetService("ReplicatedStorage")
local Model=require(Replicated.DustfallMoon.SettingsModel)
local Preferences={}
local values={}
local pending={}
local started=false
local send
local changed=Instance.new("BindableEvent")
Preferences.Changed=changed.Event
local synced=Instance.new("BindableEvent")
Preferences.Synced=synced.Event
function Preferences.pending() return next(pending)~=nil end
for key,definition in Model.Definitions do values[key]=definition.Default end

function Preferences.get(key) return values[key] end
function Preferences.set(key,value)
	local normalized=Model.normalize(key,value)
	if normalized==nil or values[key]==normalized then return false end
	values[key]=normalized
	pending[key]=normalized
	if send then send() end
	changed:Fire(key,normalized)
	return true
end
function Preferences.adjust(key,direction)
	local value=Model.adjust(key,values[key],direction)
	return if value~=nil then Preferences.set(key,value) else false
end

-- Start once with the HUD. Do not wait on the profile from the camera or
-- input code. Edits made while restoring take precedence over stale replies.
function Preferences.start()
	if started then return end
	started=true
	local player=game:GetService("Players").LocalPlayer
	task.spawn(function()
		local remote=Replicated:WaitForChild("DustfallVacuum"):WaitForChild("PlayerPreferences")
		local loaded,busy=false,false
		send=function()
			if busy or (loaded and not next(pending)) or not player:GetAttribute("CoinsReady") then return end
			busy=true
			task.delay(if loaded then .35 else 0,function()
				local patch=if loaded then table.clone(pending) else nil
				local ok,saved=pcall(function() return remote:InvokeServer(patch) end)
				if ok and type(saved)=="table" then
					loaded=true
					for key,value in Model.read(saved) do
						if patch and pending[key]==patch[key] then pending[key]=nil end
						if pending[key]==nil and values[key]~=value then
							values[key]=value
							changed:Fire(key,value)
						end
					end
					synced:Fire()
				else
					task.wait(3)
				end
				busy=false
				if player.Parent then send() end
			end)
		end
		player:GetAttributeChangedSignal("CoinsReady"):Connect(send)
		send()
	end)
end

return Preferences
