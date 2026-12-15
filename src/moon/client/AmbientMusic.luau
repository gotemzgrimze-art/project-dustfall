-- Add creator-owned Roblox audio URIs here in playback order.
-- Empty playlists allocate no Sounds and start no timers.
local Music={Tracks={},Volume=.32,Crossfade=4}
local function release(slot)
	if slot then slot.sound:Destroy() end
end

function Music.new(tracks,create)
	local list,seen={},{}
	for _,uri in tracks do
		if type(uri)=="string" and uri:match("^rbxassetid://[1-9]%d*$") and not seen[uri] then
			seen[uri]=true
			table.insert(list,uri)
		end
	end
	local index,current,nextTrack,fade,closed=0,nil,nil,0,false
	local playlist={}
	local function play(slot)
		slot.sound.Looped=#list==1
		slot.sound:Play()
		slot.started=true
	end
	function playlist.step(dt)
		if closed or #list==0 then return false end
		local left=if current then current.sound.TimeLength-current.sound.TimePosition else 0
		if current and not current.sound.IsPlaying then
			release(current)
			current=nil
		end
		if current and #list==1 then return true end
		if not nextTrack and left<=Music.Crossfade+15 then
			index=index%#list+1
			nextTrack={sound=create(list[index]),age=0}
			nextTrack.sound.Volume=0
		end
		if nextTrack and not nextTrack.started then
			local sound=nextTrack.sound
			nextTrack.age+=dt
			if sound.IsLoaded and sound.TimeLength>0 then
				if not current or left<=math.min(Music.Crossfade,current.sound.TimeLength/3,sound.TimeLength/3) then
					fade=0
					nextTrack.duration=math.max(.1,math.min(Music.Crossfade,sound.TimeLength/3,if current then left else 2))
					play(nextTrack)
				end
			elseif nextTrack.age>12 then
				-- Quarantine inaccessible tracks for this session. Never spam load requests.
				release(nextTrack)
				nextTrack=nil
				table.remove(list,index)
				index-=1
				if current and #list==1 then current.sound.Looped=true end
			end
		end
		if nextTrack and nextTrack.started then
			fade=math.min(1,fade+dt/nextTrack.duration)
			local blend=fade*fade*(3-2*fade)
			nextTrack.sound.Volume=Music.Volume*blend
			if current then current.sound.Volume=Music.Volume*(1-blend) end
			if fade>=1 then
				release(current)
				current,nextTrack=nextTrack,nil
			end
		end
		return #list>0
	end
	function playlist.stop()
		if closed then return end
		closed=true
		release(current)
		release(nextTrack)
	end
	return playlist
end

function Music.start(group)
	if Music.active or #Music.Tracks==0 then return end
	local playlist=Music.new(Music.Tracks,function(uri)
		local sound=Instance.new("Sound")
		sound.Name="DustfallAmbient"
		sound:SetAttribute("DustfallAudioType","Music")
		sound.Volume,sound.SoundGroup,sound.SoundId=0,group,uri
		sound.Parent=game:GetService("SoundService")
		return sound
	end)
	Music.active=playlist
	script.Destroying:Once(playlist.stop)
	task.spawn(function()
		local dt=0
		while playlist.step(dt) do dt=task.wait(.1) end
	end)
end
return Music
