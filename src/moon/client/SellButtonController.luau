-- The client sends intent only. Inventory and rewards never travel to the server.
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallVacuum")
local Controller={}

function Controller.start(hud)
	task.spawn(function()
		local request=Shared:WaitForChild("SellDust")
		local result=Shared:WaitForChild("SaleResult")
		if not hud.gui.Parent then return end
		hud.sellConnected=true
		local lastClick=-math.huge
		local function sell()
			if not hud.sellEnabled or os.clock()-lastClick<.75 then return false end
			lastClick=os.clock()
			hud.sellPending=true
			hud:refresh()
			request:FireServer()
			return true
		end
		hud.requestDustSale=sell
		table.insert(hud.connections,hud.sell.Activated:Connect(sell))
		table.insert(hud.connections,result.OnClientEvent:Connect(function(status,amount)
			hud.sellPending=status=="Pending" or status=="SessionLost"
			if status=="Sold" then
				local cue=hud.audio and hud.audio.play("Dust_Sale")
				if hud.storageFeedback then hud.storageFeedback:sold() end
				hud:notifySale(string.format("+%d COINS",amount),true,cue)
			elseif status=="Pending" then hud:notifySale("Saving sale…",false)
			elseif status=="SessionLost" then hud:notifySale("Please rejoin",false)
			elseif status=="Unavailable" then hud:notifySale("Coins reconnecting",false)
			elseif status=="EquipmentChanging" then hud:notifySale("Finish switching vacuum first",false)
			elseif status=="Empty" then hud:notifySale("No dust to sell",false) end
			if hud.audio and (status=="Empty" or status=="Unavailable" or status=="SessionLost") then hud.audio.play("UI_Error") end
			hud:refresh()
		end))
		hud:refresh()
	end)
end

return Controller
