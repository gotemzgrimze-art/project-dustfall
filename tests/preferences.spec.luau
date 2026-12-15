local player=newPlayer(105,72)
local key="player_105"
local Economy,Prefs=modules.EconomyService,modules.ClientPreferences
local remote=Replicated.DustfallVacuum.PlayerPreferences
Players.LocalPlayer=player
local old=store.records[key]
old.settings={EffectsVolume=.5,MusicVolume=10,Opaque=true,EffectsQuality="fake"}
old.unrelated="keep"
assert(not remote.OnServerInvoke(player,{Opaque=false}))
local sent=0
function remote:InvokeServer(patch)
	sent+=1
	local reply=self.OnServerInvoke(player,patch)
	task.wait(.15)
	return reply
end
Prefs.start()
Prefs.start()
advance(.2)
assert(sent==0)
Players.PlayerAdded:Fire(player)
advance(.05)
Prefs.set("Opaque",false) -- stored true, local default false
Prefs.set("ReducedMotion",true)
Prefs.set("EffectsVolume",.2)
advance(.18)
assert(Prefs.get("MusicVolume")==.8 and Prefs.get("EffectsQuality")=="Auto")
assert(Prefs.get("Opaque")==true and Prefs.get("EffectsVolume")==.2)
for i=1,10 do Prefs.set("MusicVolume",i/10) end
Prefs.set("EffectsQuality","Low")
local writes=store.writes
advance(.8)
assert(sent==2 and store.writes==writes and player:GetAttribute("SettingsPending") and not Prefs.pending())
for _,patch in {{Coins=999},{Opaque=1},{UIScale=9},{MusicVolume=0/0},{EffectsQuality="auto"},{Opaque=false,Coins=1},false} do
	advance(.3)
	assert(remote.OnServerInvoke(player,patch)==nil)
end
assert(not remote.OnServerInvoke(player,{Opaque=false},123))
local update=store.UpdateAsync
function store:UpdateAsync(id,fn)
	task.wait(.5)
	return update(self,id,fn)
end
advance(.25)
task.spawn(Economy.save,player)
advance(.1)
assert(player:GetAttribute("SaveStatus")=="Saving")
assert(not remote.OnServerInvoke(player,{Opaque=true},false))
assert(remote.OnServerInvoke(player,{Opaque=false,UIScale=1.15}))
advance(.5)
assert(store.records[key].settings.Opaque and player:GetAttribute("SettingsPending"))
assert(store.records[key].settings.ReducedMotion and store.records[key].settings.EffectsQuality=="Low")
assert(store.records[key].settings.MusicVolume==1 and store.records[key].settings.EffectsVolume==.2)
store.UpdateAsync=update
advance(62)
assert(not player:GetAttribute("SettingsPending") and store.records[key].settings.Opaque==false)
assert(player:GetAttribute("SaveStatus")=="Saved" and store.records[key].unrelated=="keep")
assert(remote.OnServerInvoke(player,{NextUnlockVisible=false}))
assert(Economy.close(player))
assert(not remote.OnServerInvoke(player,{Opaque=true}))
local record=store.records[key]
local rejoin=newPlayer(105,0)
store.records[key]=record
modules.VacuumInventory.add(rejoin)
Economy.open(rejoin)
local prefs=remote.OnServerInvoke(rejoin)
assert(not prefs.NextUnlockVisible and prefs.ReducedMotion and math.abs(prefs.UIScale-1.15)<1e-5)
assert(rejoin:GetAttribute("Coins")==72)
local fresh=newPlayer(106,0)
modules.VacuumInventory.add(fresh)
Economy.open(fresh)
assert(remote.OnServerInvoke(fresh).NextUnlockVisible and not store.records.player_106.settings)
local policy=modules.EconomyConfig
local originalMax=policy.MaxProfileBytes
advance(.3)
assert(remote.OnServerInvoke(fresh,{MusicVolume=.4}))
local legacy=store.records.player_106
policy.MaxProfileBytes=#services.HttpService:JSONEncode(legacy)+80
assert(Economy.save(fresh))
assert(not store.records.player_106.settings and fresh:GetAttribute("SettingsPending"))
policy.MaxProfileBytes=originalMax
assert(Economy.save(fresh))
assert(store.records.player_106.settings.MusicVolume==.4 and not fresh:GetAttribute("SettingsPending"))
print("PASS: optional settings deferred at byte guard without blocking the leased profile")
print("PASS: defaults, delayed hydration, coalescing, rejected patches, in-flight edits, autosave, close and rejoin")
local shared=Replicated.DustfallDust
local restored=Instance.new("RemoteEvent")
restored.Name,restored.Parent="DustRestored",shared
local invoke=shared.DustSnapshot.OnServerInvoke
assert(not invoke(rejoin,1))
assert(invoke(rejoin))
shared.DustChanges.OnServerEvent:Fire(rejoin)
assert(#restored.messages==0)
advance(5.1)
shared.DustChanges.OnServerEvent:Fire(rejoin,{})
assert(#restored.messages==0)
shared.DustChanges.OnServerEvent:Fire(rejoin)
assert(#restored.messages==1 and restored.messages[1].player==rejoin)
assert(not invoke(rejoin))
print("PASS: snapshot RPC and push share throttling, reject payloads, reply only to sender")
