local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Definitions=require(Shared.MissionDefinitions)
local State=require(Shared.MissionState)
local Economy=require(script.Parent.EconomyService)
local Service={}
local anchors,jobs,last={},{},{}
local result,started
local function near(player)
	local anchor=anchors[player]
	local character=player.Character
	local root=character and character:FindFirstChild("HumanoidRootPart")
	local humanoid=character and character:FindFirstChildOfClass("Humanoid")
	return anchor and anchor.Parent and root and humanoid and humanoid.Health>0
		and (root.Position-anchor.Position).Magnitude<=Definitions.Range
end
function Service.register(player,anchor) anchors[player]=anchor end
function Service.open(player,anchor)
	if result and anchors[player]==anchor and near(player) then result:FireClient(player,"Open") end
end
function Service.collected(player,units) Economy.collectMission(player,units) end
function Service.request(player,action,id)
	if (action~="Accept" and action~="Claim") or typeof(id)~="string" or not Definitions.ById[id] then return end
	if jobs[player] or os.clock()-(last[player] or -math.huge)<Definitions.RequestCooldown then return end
	last[player]=os.clock()
	if not near(player) then result:FireClient(player,"VisitTerminal");return end
	local state=Economy.missions(player)
	if not state then result:FireClient(player,"Unavailable");return end
	local item=Definitions.ById[id]
	local nextMission=State.next(state)
	if state.claimed[id] then result:FireClient(player,"AlreadyClaimed",id);return end
	if not nextMission or nextMission.Id~=id then result:FireClient(player,"Locked",id);return end
	if action=="Accept" and Economy.progression(player).level<item.MinLevel then result:FireClient(player,"LevelRequired",id);return end
	if action=="Accept" and state.active then result:FireClient(player,"AlreadyActive",id);return end
	if action=="Claim" and (state.active~=id or state.progress<item.Required) then result:FireClient(player,"Incomplete",id);return end
	local job={}
	jobs[player]=job
	player:SetAttribute("MissionBusy",true)
	task.spawn(function()
		while jobs[player]==job and player.Parent==Players do
			local saved,reason=Economy.missionAction(player,action,id)
			if jobs[player]~=job or player.Parent~=Players then return end
			if saved then
				jobs[player]=nil
				player:SetAttribute("MissionBusy",false)
				result:FireClient(player,if action=="Accept" then "Accepted" else "Claimed",id,if action=="Claim" then item.Reward else 0)
				return
			end
			if reason=="SessionLost" or reason=="Closed" then result:FireClient(player,"SessionLost");return end
			if reason=="Locked" or reason=="Incomplete" or reason=="UnknownMission" or reason=="InvalidAction" or reason=="LevelRequired" then
				jobs[player]=nil
				player:SetAttribute("MissionBusy",false)
				result:FireClient(player,reason,id)
				return
			end
			result:FireClient(player,"Pending",id)
			task.wait(1) -- Retry the same durable accept/claim, never a new reward ID.
		end
	end)
end
function Service.start()
	if started then return end
	started=true
	local request=Instance.new("RemoteEvent")
	request.Name,request.Parent="MissionRequest",Shared
	result=Instance.new("RemoteEvent")
	result.Name,result.Parent="MissionResult",Shared
	request.OnServerEvent:Connect(function(player,...)
		if select("#",...)~=2 then return end
		Service.request(player,...)
	end)
	Players.PlayerRemoving:Connect(function(player) anchors[player],jobs[player],last[player]=nil,nil,nil end)
end
return Service
