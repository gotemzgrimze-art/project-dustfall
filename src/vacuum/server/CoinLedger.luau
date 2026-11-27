-- Pure DataStore transformations. No callback mutates the input, yields,
-- assigns defaults to failed reads, or overwrites unknown future player fields.
local Config=require(game:GetService("ReplicatedStorage").DustfallVacuum.EconomyConfig)
local Equipment=require(game:GetService("ReplicatedStorage").DustfallVacuum.EquipmentDefinitions)
local Ledger={}
assert(Config.DUST_TO_COIN_RATE==1,"This economy requires exactly 1 Dust = 1 Coin")

local function integer(value)
	return type(value)=="number" and value==value and value>=0 and value%1==0 and value<=Config.MaxCoins
end

local function read(value)
	if value==nil then return {schemaVersion=1,Coins=0,saleSequence=0,saleAmount=0} end
	assert(type(value)=="table" and integer(value.Coins),"Invalid saved Coins data; refusing default overwrite")
	assert(value.schemaVersion==nil or value.schemaVersion==1,"Unsupported saved data schema")
	local record=table.clone(value)
	record.schemaVersion=1
	record.saleSequence=record.saleSequence or 0
	record.saleAmount=record.saleAmount or 0
	assert(integer(record.saleSequence) and integer(record.saleAmount),"Invalid transaction sequence")
	if record.sessionId~=nil then
		assert(type(record.sessionId)=="string" and integer(record.leaseUntil),"Invalid saved session lock")
	end
	return record
end

function Ledger.base(value,owner)
	local source=value.base
	if source==nil then return {version=1,ownerId=owner,purchased={},levels={},expansions={}} end
	assert(type(source)=="table" and source.version==1 and source.ownerId==owner,"Invalid base ownership/schema")
	assert(type(source.purchased)=="table" and type(source.levels)=="table" and type(source.expansions)=="table","Invalid saved base")
	for key,value in source.purchased do assert(type(key)=="string" and type(value)=="boolean","Invalid saved construction flag") end
	for key,value in source.levels do assert(type(key)=="string" and integer(value),"Invalid saved building level") end
	local base=table.clone(source)
	base.purchased,base.levels,base.expansions=table.clone(source.purchased),table.clone(source.levels),table.clone(source.expansions)
	return base
end

function Ledger.equipment(value)
	local source=value.equipment
	if source~=nil then assert(type(source)=="table" and source.version==1 and type(source.owned)=="table","Invalid saved equipment") end
	local owned={[Equipment.Starter]=true}
	for id in Equipment.ById do if source and source.owned[id]==true then owned[id]=true end end
	local equipped=if source and owned[source.equipped] then source.equipped else Equipment.Starter
	return {version=1,owned=owned,equipped=equipped}
end

function Ledger.equip(value,session,id,buy,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local definition=Equipment.ById[id]
	if not definition then return nil,"UnknownEquipment" end
	local equipment=Ledger.equipment(record)
	if buy then
		if not equipment.owned[id] then
			if record.Coins<definition.Price then return nil,"InsufficientCoins" end
			record.Coins-=definition.Price
			equipment.owned[id]=true
		end -- Ownership is the durable idempotency key, including response-loss retries.
	else
		if not equipment.owned[id] then return nil,"NotOwned" end
		equipment.equipped=id
	end
	record.equipment=equipment
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.claim(value,session,now,owner)
	local record=read(value)
	if record.sessionId and record.sessionId~=session and record.leaseUntil>now then return nil,"SessionBusy" end
	if record.sessionId~=session then record.saleSequence,record.saleAmount=0,0 end
	record.sessionId,record.leaseUntil=session,now+Config.LeaseSeconds
	if owner then record.base=Ledger.base(record,owner) end
	record.equipment=Ledger.equipment(record)
	return record
end

function Ledger.build(value,session,owner,definition,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	local base=Ledger.base(record,owner)
	-- Purchase flag is the idempotency key, so unknown-outcome retries never charge twice.
	if base.purchased[definition.SaveKey]~=true then
		for _,key in definition.Prerequisites do if base.purchased[key]~=true then return nil,"Prerequisite" end end
		assert(integer(definition.Price),"Invalid server building price")
		if record.Coins<definition.Price then return nil,"InsufficientCoins" end
		record.Coins-=definition.Price
		base.purchased[definition.SaveKey]=true
		base.levels[definition.Id]=1
	end
	record.base=base
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.renew(value,session,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.sell(value,session,sequence,dust,now)
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	assert(integer(sequence) and sequence>0 and integer(dust) and dust>0,"Invalid server sale")
	if sequence==record.saleSequence then
		assert(record.saleAmount==dust,"Sale retry amount changed")
	elseif sequence==record.saleSequence+1 then
		local amount=dust*Config.DUST_TO_COIN_RATE
		assert(record.Coins<=Config.MaxCoins-amount,"Coins overflow")
		record.Coins+=amount
		record.saleSequence,record.saleAmount=sequence,dust
	else return nil,"SequenceMismatch" end
	-- UpdateAsync rechecks ownership atomically, including after an expired lease.
	-- If a new server claimed first, the callback above rejects the old owner.
	record.leaseUntil=now+Config.LeaseSeconds
	return record
end

function Ledger.release(value,session)
	if value==nil then return nil end
	local record=read(value)
	if record.sessionId~=session then return nil,"SessionLost" end
	record.sessionId,record.leaseUntil=nil,nil
	return record
end

return Ledger
