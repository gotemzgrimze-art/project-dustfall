local vacuum=Replicated.DustfallVacuum
local Base,Economy,Inventory=modules.BaseConstructionService,modules.EconomyService,modules.VacuumInventory
local Definitions,Levels,Unlocks=modules.EquipmentDefinitions,modules.LevelConfig,modules.ProgressionUnlocks
local missions=modules.MissionDefinitions
local saveKey="player_6107"
local function fire(remote,...)
	remote.OnServerEvent:Fire(a,...)
end

-- The real entry points run together against a delayed first profile.
advance(.1)
local starter=a.Backpack:FindFirstChildOfClass("Tool")
assert(world:GetAttribute("Ready") and rootA:GetAttribute("PlanetControllerReady") and starter)
assert(not a:GetAttribute("CoinsReady") and not a:GetAttribute("CleaningReady") and store.records[saveKey]==nil)
equip(a,starter)
fire(vacuum.VacuumIntent,true)
fire(vacuum.SellDust)
frames(.4)
assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==nil and a:GetAttribute("TotalXP")==nil)
assert(not Base.plots[a].model)
local firstCharacter=a.Character
firstCharacter.Humanoid.Health=0
advance(.85)
assert(a.Character~=firstCharacter and rootA:GetAttribute("PlanetControllerReady"),"Reset during profile load left the avatar unusable")
assert(not a:GetAttribute("CoinsReady") and not a:GetAttribute("CleaningReady") and store.records[saveKey]==nil)
assert(a.Character:GetAttribute("StudioAvatarVacuumAt")==nil,"Provisional MK1 reported a loaded profile")
starter=a.Backpack:FindFirstChildOfClass("Tool") or a.Character:FindFirstChildOfClass("Tool")
assert(starter and starter:GetAttribute("EquipmentId")==Definitions.Starter)
if starter.Parent~=a.Character then equip(a,starter) end
advance(8)
store.UpdateAsync=originalUpdate
assert(a:GetAttribute("CoinsReady") and a:GetAttribute("CleaningReady") and loadAttempts>3)
assert(a:GetAttribute("Coins")==0 and a:GetAttribute("Dust")==0 and a:GetAttribute("TotalXP")==0 and a:GetAttribute("PlayerLevel")==1)
assert(a:GetAttribute("VacuumOwned_MK1") and a.Character:FindFirstChildOfClass("Tool")==starter,"Profile recovery replaced the already equipped starter")
assert(a.Character:GetAttribute("StudioAvatarVacuumId")==Definitions.Starter and type(a.Character:GetAttribute("StudioAvatarVacuumAt"))=="number")
assert(a:GetAttribute("MissionCurrent")==missions.Ordered[1].Id)
local plot=Base.plots[a]
assert(plot.model and plot.definition.Id=="Floor" and plot.model:FindFirstChild("MissionControl",true))

-- Exercise the actual mission request at the outdoor terminal, before building.
local missionControl=plot.model:FindFirstChild("MissionControl",true)
local first,delivery=missions.Ordered[1],missions.Ordered[2]
local function mission(action,id)
	rootA.CFrame=missionControl.CFrame
	fire(vacuum.MissionRequest,action,id)
	advance(.55)
end
mission("Accept",first.Id)
assert(a:GetAttribute("MissionActive")==first.Id and a:GetAttribute("MissionProgress")==0)

local lane=0
local testedSuctionReset=false
local function fill()
	lane+=1
	local function position(i) move(a,rootA,vec(.11+i*.00022,1,-.09-lane*.012).Unit) end
	position(0)
	fire(vacuum.VacuumIntent,true,"malformed")
	frames(.15)
	assert(a:GetAttribute("Dust")==0)
	for i=1,1400 do
		position(i)
		if i%8==1 then fire(vacuum.VacuumIntent,true) end
		frames(1/60)
		local carried=a:GetAttribute("Dust")
		if not testedSuctionReset and carried>0 and starter:GetAttribute("SuctionActive") then
			local oldCharacter,oldTool=a.Character,starter
			local xp=a:GetAttribute("TotalXP")
			local score=a:GetAttribute("CleanScore")
			local balance=a:GetAttribute("Coins")
			local session=store.records[saveKey].sessionId
			local dustVersion=modules.DustService.state.version
			oldCharacter.Humanoid.Health=0
			frames(.8)
			assert(a.Character~=oldCharacter and rootA:GetAttribute("PlanetControllerReady"))
			assert(not oldTool.Parent and not oldTool:GetAttribute("SuctionActive"))
			assert(a:GetAttribute("Dust")==carried and a:GetAttribute("TotalXP")==xp
				and a:GetAttribute("CleanScore")==score and a:GetAttribute("Coins")==balance)
			assert(store.records[saveKey].sessionId==session and modules.DustService.state.version==dustVersion)
			local toolCount=0
			for _,container in {a.Character,a.Backpack} do
				for _,item in container:GetChildren() do
					if item:IsA("Tool") then toolCount+=1;starter=item end
				end
			end
			assert(toolCount==1 and starter:GetAttribute("EquipmentId")==Definitions.Starter)
			if starter.Parent~=a.Character then equip(a,starter) end
			testedSuctionReset=true
		end
		if carried==a:GetAttribute("DustCapacity") then break end
	end
	fire(vacuum.VacuumIntent,false)
	assert(a:GetAttribute("Dust")==a:GetAttribute("DustCapacity"),"Starter route failed to fill storage")
end
fill()
assert(testedSuctionReset,"The fixture never reset while the actual vacuum was active")
local firstAmount=a:GetAttribute("Dust")
assert(a:GetAttribute("TotalXP")==firstAmount and a:GetAttribute("CleanScore")==firstAmount)
assert(a:GetAttribute("TutorialStep")==3 and a:GetAttribute("MissionProgress")==first.Required)
local function sell()
	local before,amount=a:GetAttribute("Coins"),a:GetAttribute("Dust")
	fire(vacuum.SellDust,amount) -- A quantity from the client is rejected.
	assert(a:GetAttribute("Coins")==before and a:GetAttribute("Dust")==amount)
	for _=1,8 do fire(vacuum.SellDust) end
	advance(.8)
	assert(a:GetAttribute("Dust")==0 and a:GetAttribute("Coins")==before+amount)
end
sell()
assert(a:GetAttribute("TutorialStep")==4)
mission("Claim",first.Id)
local balance=a:GetAttribute("Coins")
assert(balance==firstAmount+first.Reward and a:GetAttribute("TotalXP")==firstAmount+first.XPReward)
mission("Claim",first.Id)
assert(a:GetAttribute("Coins")==balance)
mission("Accept",delivery.Id)
fill();sell()
assert(a:GetAttribute("MissionProgress")==delivery.Required)
mission("Claim",delivery.Id)
print("PASS: real reset during profile loading and active suction retains one vacuum, inventory, XP, Coins, session and cleaned surface, then completes first-session sales and missions")

-- The ray double reports actual pad contact only when the fixture stands on
-- that pad. Use the real Base poll, edge latch, ledger and animation.
local originalRay=workspace.Raycast
local standingOn
function workspace:Raycast(origin,delta,params)
	if standingOn and math.abs(delta.Magnitude-8)<1e-6 then
		return {Position=standingOn.Position,Normal=standingOn.CFrame.UpVector,Instance=standingOn,Material=Enum.Material.Metal}
	end
	return originalRay(self,origin,delta,params)
end
local function stepOnto(laneRecord)
	rootA:SetAttribute("Grounded",true)
	rootA.CFrame=laneRecord.padFrame*CFrame.new(5,3,0)
	Base.step(.05)
	standingOn=laneRecord.surface
	rootA.CFrame=laneRecord.padFrame*CFrame.new(0,3,0)
	Base.step(.05)
	standingOn=nil
end
for _,definition in modules.BaseConfig.Buildings do
	if definition.Price~=0 then continue end
	assert(plot.definition==definition)
	stepOnto(plot)
	advance(3.5)
	assert(a:GetAttribute(definition.SaveKey) and store.records[saveKey].base.purchased[definition.SaveKey])
end
assert(a:GetAttribute("TutorialStep")==5 and plot.definition.Id=="Garage" and plot.expansion.definition.Id=="Solar")
fire(vacuum.TutorialAction,"Complete")
advance(.2)
assert(a:GetAttribute("TutorialStep")==6)

local mk2=Definitions.ById.MK2
local shop=plot.model:FindFirstChild("ShopControl",true)
rootA.CFrame=shop.CFrame
fire(vacuum.EquipmentRequest,"Buy",mk2.Id)
advance(.4)
assert(not a:GetAttribute("VacuumOwned_MK2") and a:GetAttribute("PlayerLevel")<mk2.MinLevel)
while a:GetAttribute("PlayerLevel")<mk2.MinLevel do fill();sell() end
rootA.CFrame=shop.CFrame
balance=a:GetAttribute("Coins")
for _=1,8 do fire(vacuum.EquipmentRequest,"Buy",mk2.Id) end
advance(.4)
assert(a:GetAttribute("Coins")==balance-mk2.Price and a:GetAttribute("VacuumOwned_MK2"))
assert(a:GetAttribute("EquippedVacuumId")==Definitions.Starter)

-- Delay the committed switch across an avatar reset. The current avatar must
-- receive one selected tool and retain the same balance.
function store:UpdateAsync(key,transform)
	task.wait(.5)
	return originalUpdate(self,key,transform)
end
fire(vacuum.EquipmentRequest,"Equip",mk2.Id)
advance(.05)
assert(a:GetAttribute("EquipmentChanging"))
local swappingCharacter=a.Character
swappingCharacter.Humanoid.Health=0
advance(.85)
assert(a.Character~=swappingCharacter and rootA:GetAttribute("PlanetControllerReady"))
store.UpdateAsync=originalUpdate
assert(a.Character:FindFirstChildOfClass("Tool"):GetAttribute("EquipmentId")==mk2.Id)
assert(not a.Backpack:FindFirstChildOfClass("Tool") and a:GetAttribute("DustCapacity")==mk2.Capacity)
assert(not a:GetAttribute("EquipmentChanging") and a:GetAttribute("Coins")==balance-mk2.Price)
assert(a.Character:GetAttribute("StudioAvatarVacuumId")==mk2.Id and type(a.Character:GetAttribute("StudioAvatarVacuumAt"))=="number")
assert(modules.ProgressionService.rate(a,mk2.Rate)>modules.ProgressionService.rate(a,Definitions.ById.MK1.Rate))
assert(not modules.ProgressionService.region(a,modules.PlanetRegionGenerator.Definitions[2].Direction*600))
print("PASS: actual floor/pad/tutorial sequence and natural Level 3 unlock fund one MK2 purchase; delayed equip reaches the reset avatar")

-- Later fixtures advance only the player’s earned resource inputs. They avoid
-- simulating thousands of brush passes while retaining the real pad, region,
-- sale and storage transactions under test.
local function reachLevel(level)
	Economy.collectXP(a,Levels.threshold(level)-a:GetAttribute("TotalXP"))
	assert(a:GetAttribute("PlayerLevel")==level)
end
local function earnCoins(amount)
	while amount>0 do
		local dust=math.min(amount,Inventory.room(a))
		assert(dust>0)
		Inventory.collect(a,dust)
		sell()
		amount-=dust
	end
end
for index=2,#Unlocks.Regions do
	local point=modules.PlanetRegionGenerator.Definitions[index].Direction*600
	local level=Unlocks.Regions[index]
	reachLevel(level-1)
	local allowed,region,required=modules.ProgressionService.region(a,point)
	assert(not allowed and region==index and required==level)
	reachLevel(level)
	assert(modules.ProgressionService.region(a,point))
end
local solar=plot.expansion.definition
earnCoins(solar.Price)
balance=a:GetAttribute("Coins")
stepOnto(plot.expansion)
advance(3.5)
assert(a:GetAttribute("SolarBuilt") and a:GetAttribute("Coins")==balance-solar.Price)
local silo=plot.expansion.definition
earnCoins(silo.Price)
balance=a:GetAttribute("Coins")
stepOnto(plot.expansion)
advance(.1)
assert(store.records[saveKey].base.purchased.DustSiloBuilt and not a:GetAttribute("DustSiloBuilt"))
Inventory.collect(a,7)
function store:UpdateAsync(key,transform)
	task.wait(3)
	return originalUpdate(self,key,transform)
end
fire(vacuum.SellDust)
advance(2.2)
local capacity=modules.BaseConfig.handheldCapacity(mk2.Capacity,true)
assert(a:GetAttribute("DustSiloBuilt") and a:GetAttribute("SellingDust") and a:GetAttribute("DustCapacity")==capacity)
assert(Inventory.room(a)==0 and not Inventory.isFull(a),"Locked storage was mistaken for a physically full tank")
advance(1)
store.UpdateAsync=originalUpdate
assert(a:GetAttribute("Coins")==balance-silo.Price+7 and a:GetAttribute("Dust")==0)
print("PASS: all five region gates use live level; Solar and Silo charge once, and silo capacity increases even while a sale is locked")

local garage=plot.definition
local robotDef=modules.RobotDefinitions.R1
earnCoins(garage.Price+robotDef.Price)
balance=a:GetAttribute("Coins")
stepOnto(plot)
advance(4)
local robotService=modules.RobotService
local record=robotService.records[a]
assert(record and a:GetAttribute("GarageBuilt") and a:GetAttribute("Coins")==balance-garage.Price)
rootA.CFrame=record.garage.prompt.Parent.CFrame
local robotRequest=Replicated.DustfallBase.RobotRequest
for _=1,8 do fire(robotRequest,"Buy") end
advance(.5)
assert(record.robot and a:GetAttribute("RobotOwned_R1") and a:GetAttribute("Coins")==balance-garage.Price-robotDef.Price)
local beforeRobotXP=a:GetAttribute("TotalXP")
fire(robotRequest,"Deploy")
for _=1,600 do
	frames(.1)
	if (a:GetAttribute("RobotLifetime") or 0)>0 then break end
end
assert(a:GetAttribute("RobotLifetime")>0 and a:GetAttribute("RobotCleanScore")>0 and a:GetAttribute("TotalXP")==beforeRobotXP)
print("PASS: Garage purchase, exactly one R1 debit and real robot cleaning feed stored cargo and permanent score without manual XP")

Inventory.collect(a,14)
local dust=modules.DustService
local chunkId,chunk=next(dust.state.partial)
assert(chunk,"Expected saved partial vacuum coverage")
local bit,mask=next(chunk)
local face,x,y=modules.CleaningState.decode(chunkId,bit)
local oldXP,oldCoins,oldScore=a:GetAttribute("TotalXP"),a:GetAttribute("Coins"),a:GetAttribute("CleanScore")
Players.PlayerRemoving:Fire(a);a.Parent=nil
advance(.5)
local persisted=store.records[saveKey]
assert(not persisted.sessionId and persisted.inventory.collected-persisted.inventory.sold==14)
dust.state=modules.DustState.new() -- Isolate actual snapshot reconstruction from prior in-memory coverage.
local returning=newPlayer(6107,0)
store.records[saveKey]=persisted
Players.LocalPlayer=returning
function returning:LoadCharacterAsync() end -- The boundary already supplied a replacement character.
Players.PlayerAdded:Fire(returning)
advance(1)
assert(returning:GetAttribute("Coins")==oldCoins and returning:GetAttribute("TotalXP")==oldXP and returning:GetAttribute("CleanScore")==oldScore)
assert(returning:GetAttribute("Dust")==14 and returning:GetAttribute("DustCapacity")==capacity and returning:GetAttribute("EquippedVacuumId")==mk2.Id)
assert(returning:GetAttribute("DustSiloBuilt") and returning:GetAttribute("MissionClaimed_"..first.Id) and returning:GetAttribute("TutorialStep")==6)
assert(returning.Backpack:FindFirstChildOfClass("Tool"):GetAttribute("EquipmentId")==mk2.Id)
assert(returning:GetAttribute("RobotOwned_R1") and returning:GetAttribute("GarageBuilt") and dust.state:mask(face,x,y)==mask)
print("PASS: close/rejoin restores the same dust mask, Coins, XP, Clean Score, mission claims, MK2, silo, robot and carried Dust")

-- Simulate a definitive lost lease after rejoin. Do not keep the client in
-- a phantom equip operation or change a different server's record.
local displaced=table.clone(store.records[saveKey])
displaced.sessionId="fixture-other-server"
store.records[saveKey]=displaced
vacuum.EquipmentRequest.OnServerEvent:Fire(returning,"Equip",Definitions.Starter)
advance(.5)
assert(returning:GetAttribute("CoinsReady")==false and not returning:GetAttribute("EquipmentChanging")
	and returning:GetAttribute("EquipmentBusy")==false and returning:GetAttribute("EquippedVacuumId")==mk2.Id)
assert(store.records[saveKey]==displaced and returning:GetAttribute("Dust")==14)
print("PASS: a definitive lost equip session clears pending state without touching the other lease or carried storage")

-- A previously valid full Prismatic load must remain saveable even if the
-- player rejoins without premium access and therefore has a smaller tool.
local largest=modules.BaseConfig.handheldCapacity(Definitions.ById.PRISMATIC.Capacity,true)
local ledger=modules.CoinLedger
local old=ledger.claim({Coins=0,inventory={version=1,collected=largest,sold=0}},"fixture",100,10)
local checkpoint=ledger.inventoryProgress(old,"fixture",{version=1,collected=largest,sold=0})
assert(checkpoint.inventory.collected==largest)
local sold=ledger.sell(checkpoint,"fixture",1,largest,101)
assert(sold.Coins==largest and ledger.sell(sold,"fixture",1,largest,102).Coins==largest)
assert(not pcall(ledger.inventory,{inventory={version=1,collected=largest+1,sold=0}}))
print("PASS: maximum legitimate carried load survives claim/save/sale and malformed larger storage is rejected")
print("NOT TESTED: native movement, pad contacts, Roblox UI and live DataStore, Marketplace or network.")
