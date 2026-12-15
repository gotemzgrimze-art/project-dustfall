local SoundService=game:GetService("SoundService")
local Preferences=require(script.Parent.ClientPreferences)
local Controller={}
local function soundGroup(name)
	local group=SoundService:FindFirstChild(name)
	if not group then group=Instance.new("SoundGroup");group.Name=name;group.Parent=SoundService end
	return group
end
local music=soundGroup("DustfallLocalMusic")
local effects=soundGroup("DustfallLocalEffects")
local function category(sound)
	local declared=sound:GetAttribute("DustfallAudioType")
	if declared=="Music" then return music end
	if declared=="Effects" then return effects end
	local name=string.lower(sound.Name)
	return if name:find("music") or name:find("ambience") or name:find("ambient") then music else effects
end
local function register(instance)
	if instance:IsA("Sound") then instance.SoundGroup=category(instance) end
end
function Controller.start()
	if Controller.started then return end
	Controller.started=true
	for _,instance in game:GetDescendants() do register(instance) end
	game.DescendantAdded:Connect(register)
	local function update()
		music.Volume=Preferences.get("MusicVolume")
		effects.Volume=Preferences.get("EffectsVolume")
	end
	Preferences.Changed:Connect(update)
	update()
	-- Restore a saved mute before the first note, including slow joins.
	local playlist=require(script.Parent.AmbientMusic)
	Preferences.Synced:Once(function() playlist.start(music) end)
end
return Controller
