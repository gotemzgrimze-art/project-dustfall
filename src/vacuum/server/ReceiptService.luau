local Players=game:GetService("Players")
local Market=game:GetService("MarketplaceService")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Config=require(Shared.MonetizationConfig)
local Economy=require(script.Parent.EconomyService)
local Service={}
local inFlight,notified={},{ }
local notice,started

function Service.process(receipt)
	local retry=Enum.ProductPurchaseDecision.NotProcessedYet
	if typeof(receipt)~="table" or not Config.product(receipt.ProductId)
		or not Config.validId(receipt.PlayerId)
		or typeof(receipt.PurchaseId)~="string" or #receipt.PurchaseId==0 or #receipt.PurchaseId>256 then return retry end
	local player=Players:GetPlayerByUserId(receipt.PlayerId)
	if not player or inFlight[receipt.PurchaseId] then return retry end
	inFlight[receipt.PurchaseId]=true
	local ok,quantity=pcall(function()
		local deadline=os.clock()+30
		repeat
			if player.Parent~=Players then return nil end
			if Economy.ready(player) then
				local coins,reason=Economy.receipt(player,receipt.PurchaseId,receipt.ProductId)
				if coins then return coins end
				if reason=="SessionLost" or reason=="Closed" or reason=="UnknownProduct" then return nil end
			end
			task.wait(.5)
		until os.clock()>=deadline
		return nil
	end)
	inFlight[receipt.PurchaseId]=nil
	if not ok or not quantity then return retry end
	if notice and player.Parent==Players and not notified[receipt.PurchaseId] then
		notified[receipt.PurchaseId]={userId=player.UserId,coins=quantity}
		notice:FireClient(player,"CoinsGranted",quantity,receipt.PurchaseId)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end
function Service.start()
	if started then return end
	started=true
	-- Sole receipt callback, installed before planet generation/profile initialization yields.
	Market.ProcessReceipt=Service.process
	notice=Instance.new("RemoteEvent")
	notice.Name,notice.Parent="MonetizationNotice",Shared
	local ready=Instance.new("RemoteEvent")
	ready.Name,ready.Parent="MonetizationReady",Shared
	local last={}
	ready.OnServerEvent:Connect(function(player,...)
		if select("#",...)~=0 or os.clock()-(last[player] or -math.huge)<5 then return end
		last[player]=os.clock()
		for id,grant in notified do
			if grant.userId==player.UserId then notice:FireClient(player,"CoinsGranted",grant.coins,id) end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player]=nil
		for id,grant in notified do if grant.userId==player.UserId then notified[id]=nil end end
	end)
end
return Service
