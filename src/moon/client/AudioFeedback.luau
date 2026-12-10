-- Cosmetic sound playback. Server decisions and rewards never depend on this.
local SoundService=game:GetService("SoundService")
local Debris=game:GetService("Debris")
local Config=require(game:GetService("ReplicatedStorage").DustfallMoon.AudioConfig)
local Audio={}
local recent={}

function Audio.id(name)
 local id=Config[name]
 return if type(id)=="string" then id else ""
end

function Audio.play(name,parent,volume)
 local id=Audio.id(name)
 if id=="" then return nil end
 local now=os.clock()
 if now-(recent[name] or -math.huge)<.12 then return nil end
 recent[name]=now
 local sound=Instance.new("Sound")
 sound.Name="Dustfall_"..name
 sound.SoundId=id
 sound.Volume=volume or .24
 sound.RollOffMaxDistance=if parent then 75 else 10000
 sound.Parent=parent or SoundService
 sound:Play()
 Debris:AddItem(sound,5)
 return sound
end

return Audio
