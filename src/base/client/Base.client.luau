local Players=game:GetService("Players")
local Shared=game:GetService("ReplicatedStorage"):WaitForChild("DustfallBase")
local Config=require(Shared.BaseConfig)
local Rules=require(Shared.BaseRules)
local player=Players.LocalPlayer
local notice=Shared:WaitForChild("BaseNotice")
local hud=require(player.PlayerScripts:WaitForChild("MoonRuntime"):WaitForChild("LiquidGlassHUD")).get()
notice.OnClientEvent:Connect(function(text) hud:notifyBase(text) end)
local bases=workspace:WaitForChild("DustfallBases")
local definitions={}
for _,definition in Config.Buildings do definitions[definition.Id]=definition end
local function refresh()
	for _,base in bases:GetChildren() do
		local mine=base:GetAttribute("OwnerUserId")==player.UserId
		local purchased={}
		for _,definition in Config.Buildings do purchased[definition.SaveKey]=base:GetAttribute(definition.SaveKey)==true end
		for _,pad in base:GetChildren() do
			local definition=definitions[pad:GetAttribute("BuildingId")]
			if definition then
				local state=Rules.color(definition,purchased,player:GetAttribute("Coins") or 0,mine,player:GetAttribute("CoinsReady")==true and not pad:GetAttribute("Busy"),player:GetAttribute("PlayerLevel") or 1)
				local color=Config.Colors[state]
				for _,part in pad:GetDescendants() do
					if part:IsA("BasePart") and part.Name:find("Green") then
						part.Color=color
						part.LocalTransparencyModifier=if state=="Green" then .035+.025*math.sin(os.clock()*3) else 0
					elseif part:IsA("TextLabel") and part.Name=="PriceLabel" then
						part.TextColor3=color
						part.Text=if not mine then "PRIVATE BASE\n"..(base:GetAttribute("OwnerName") or "Visitor") elseif (player:GetAttribute("PlayerLevel") or 1)<definition.MinLevel then "BUILD "..definition.Name.."\n"..definition.Price.." COINS\nREQUIRES LEVEL "..definition.MinLevel elseif pad:GetAttribute("Busy") then "SAVING CONSTRUCTION…" else "BUILD "..definition.Name.."\n"..(if definition.Price==0 then "FREE" else definition.Price.." COINS")..(if definition.MinLevel>1 then "\nREQUIRES LEVEL "..definition.MinLevel else "")
					end
				end
			end
		end
		for _,descendant in base:GetDescendants() do
			if descendant:IsA("ProximityPrompt") then descendant.Enabled=mine end
		end
	end
end
player:GetAttributeChangedSignal("PlayerLevel"):Connect(refresh)
player:GetAttributeChangedSignal("Coins"):Connect(refresh)
player:GetAttributeChangedSignal("CoinsReady"):Connect(refresh)
local elapsed=0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.1 then return end
	elapsed=0
	refresh()
end)
