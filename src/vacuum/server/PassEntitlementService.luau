local Players=game:GetService("Players")
local Market=game:GetService("MarketplaceService")
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.MonetizationConfig)
local Service={}
local records={}
local started=false

local function publish(player,state)
	if player.Parent~=Players then return end
	player:SetAttribute("PrismaticActive",state.active==true)
	player:SetAttribute("PrismaticOwned",state.owned==true)
	player:SetAttribute("PrismaticStatus",state.status)
end
function Service.allowed(player)
	local state=records[player]
	return state~=nil and state.active==true and os.clock()<state.validUntil
		and (not state.endsAt or os.time()<state.endsAt)
end
function Service.revoked(player)
	local state=records[player]
	if state and state.endsAt and os.time()>=state.endsAt then return true end
	return state~=nil and not state.checking and state.active~=true
end
function Service.check(player)
	if player.Parent~=Players then return false end
	local state=records[player]
	if not state then state={active=false,owned=false,validUntil=0,lastAttempt=-math.huge};records[player]=state end
	if state.checking then
		while state.checking and records[player]==state and player.Parent==Players do task.wait(.05) end
		return Service.allowed(player)
	end
	if not Config.validId(Config.Prismatic.GamePassId) then
		state.active,state.owned,state.validUntil,state.status=false,false,0,"Unconfigured"
		publish(player,state)
		return false
	end
	state.checking,state.lastAttempt=true,os.clock()
	state.status="Checking"
	publish(player,state)
	local hasExtended,extended=pcall(function() return Market.GetPassOwnershipAsync end)
 local ok,ownership=false,nil
 if hasExtended and typeof(extended)=="function" then ok,ownership=pcall(extended,Market,player,Config.Prismatic.GamePassId) end
 -- Some test/engine environments expose richer current trial status. The
 -- documented standard engine API remains the required production fallback.
 if not ok then
  local verified,owned=pcall(function() return Market:UserOwnsGamePassAsync(player.UserId,Config.Prismatic.GamePassId) end)
  ok=verified and typeof(owned)=="boolean"
  ownership=if ok then {Owned=owned,Active=owned} else nil
 end
	if records[player]~=state or player.Parent~=Players then state.checking=false;return false end
	state.checking=false
	if ok and typeof(ownership)=="table" and typeof(ownership.Owned)=="boolean" and typeof(ownership.Active)=="boolean" then
		state.active,state.owned=ownership.Active,ownership.Owned
		state.endsAt=nil
		if typeof(ownership.EndTime)=="DateTime" then state.endsAt=ownership.EndTime.UnixTimestamp
		elseif typeof(ownership.EndTime)=="number" then state.endsAt=ownership.EndTime end
		state.validUntil=os.clock()+Config.EntitlementRefreshSeconds
		if state.endsAt and os.time()>=state.endsAt then state.active=false end
		state.status=if state.owned and state.active then "Owned" elseif state.active then "Trial" else "Inactive"
	else
		-- No benefit survives an unverifiable entitlement. Never substitute saved ownership.
		state.active,state.owned,state.validUntil,state.status=false,false,0,"Unavailable"
	end
	publish(player,state)
	return Service.allowed(player)
end
function Service.refreshIfDue(player)
	local state=records[player]
	if not state or (not state.checking and os.clock()-state.lastAttempt>=Config.EntitlementRefreshSeconds) then
		task.spawn(Service.check,player)
	end
end
function Service.remove(player) records[player]=nil end
function Service.start()
	if started then return end
	started=true
	Market.PromptGamePassPurchaseFinished:Connect(function(player,id,success)
		if id==Config.Prismatic.GamePassId and success then task.spawn(Service.check,player) end
	end)
	Players.PlayerRemoving:Connect(Service.remove)
end
return Service
