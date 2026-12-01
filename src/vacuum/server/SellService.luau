local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage").DustfallVacuum
local Config=require(Shared.EconomyConfig)
local Inventory=require(script.Parent.VacuumInventory)
local Economy=require(script.Parent.EconomyService)
local Sell={}
local jobs={}
local lastRequest={}
local request,result

function Sell.remove(player)
	if jobs[player] then jobs[player].cancelled=true end
	jobs[player],lastRequest[player]=nil,nil
	Economy.freeze(player) -- Capture inventory before Vacuum removes its live record.
	task.spawn(Economy.close,player)
end

function Sell.request(player)
		if not result then return end
		if jobs[player] then return end
		local now=os.clock()
		if now-(lastRequest[player] or -math.huge)<Config.RequestCooldown then result:FireClient(player,"RateLimited",0); return end
		lastRequest[player]=now
		if not Economy.ready(player) then result:FireClient(player,"Unavailable",0); return end
		if Inventory.isChanging(player) then result:FireClient(player,"EquipmentChanging",0); return end
		local quantity=Inventory.beginSale(player)
		if not quantity then result:FireClient(player,"Empty",0); return end
		local transaction=Economy.transaction(player,quantity)
		if not transaction then
			Inventory.cancelSale(player)
			result:FireClient(player,"Unavailable",0)
			return
		end
		local job={quantity=quantity,transaction=transaction}
		jobs[player]=job
		task.spawn(function()
			while not job.cancelled and player.Parent==Players do
				local balance,reason=Economy.commit(player,transaction)
				if balance~=nil then
					if not job.cancelled then
						Inventory.finishSale(player,quantity)
						jobs[player]=nil
						result:FireClient(player,"Sold",quantity*Config.DUST_TO_COIN_RATE)
					end
					return
				end
				if reason=="Closed" then return end
				if reason=="SessionLost" or reason=="SequenceMismatch" then
					result:FireClient(player,"SessionLost",0)
					return -- Keep dust locked; never retry with a new sale ID.
				end
				result:FireClient(player,"Pending",0)
				task.wait(Config.RetrySeconds)
			end
		end)
end

function Sell.start()
	request=Instance.new("RemoteEvent")
	request.Name,request.Parent="SellDust",Shared
	result=Instance.new("RemoteEvent")
	result.Name,result.Parent="SaleResult",Shared
	request.OnServerEvent:Connect(function(player,...)
		if select("#",...)~=0 then return end
		Sell.request(player)
	end)
end

return Sell
