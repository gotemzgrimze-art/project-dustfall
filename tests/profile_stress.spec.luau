local Clean, Grid, Dust = modules.CleaningState, modules.DustGrid, modules.DustService
local State, Ledger = modules.DustState, modules.CoinLedger
local function heap()
	collectgarbage("collect")
	return gcinfo()
end
local function cell(index)
	-- Round-robin over every chunk before advancing to its next cell.
	local chunk = (index-1)%6144+1
	local bit = math.floor((index-1)/6144)
	return Clean.decode(chunk,bit)
end
local function mask(index)
	-- Select one bit from each of eight pairs to vary the shape at fixed coverage.
	local hash = bit32.bxor(index*2654435761, bit32.rshift(index*2246822519, 11))
	local bits=0
	for pair=0,7 do bits+=2^(2*pair+bit32.extract(hash,pair,1)) end
	return bits
end
local function run(n)
	local startHeap = heap()
	local start = benchClock()
	local profile = Ledger.claim(nil,"STRESS",100,1)
	local surface = Clean.surface(profile.cleaning)
	local seed = State.new()
	for i=1,n do
		local f,x,y=cell(i)
		assert(seed:cover(f,x,y,mask(i))==8)
		local region=Clean.region(f,x,y)
		surface.regions[region]+=.5
	end
	profile.cleaning.manual=n/2
	profile.cleaning.version=2
	surface.units=n/2
	surface.partial=seed:snapshot().partial
	seed=nil
	local packedHeap=heap()-startHeap
	local encodeAt=benchClock()
	local bytes=#services.HttpService:JSONEncode(profile)
	local validateAt=benchClock()
	local saved=Clean.read(profile.cleaning)
	local restoreAt=benchClock()
	Dust.state=State.new()
	task.spawn(Dust.restore,Clean.surface(saved),Clean.eachCoverage,nil,8192)
	advance(1)
	local endAt=benchClock()
	assert(Dust.state.partialTotal==n and Dust.state.coverage==n/2)
	local restoredHeap=heap()-startHeap
	for i=1,n do
		local f,x,y=cell(i)
		assert(Dust.state:mask(f,x,y)==mask(i))
		assert(Dust.state:cover(f,x,y,mask(i))==0)
	end
	local f,x,y=cell(1)
	local repeated,added=Clean.mark(saved,{{f,x,y,nil,nil,{{f,x,y,mask(1)}}}},"Manual")
	assert(added==0 and repeated.manual==saved.manual)
	assert(bytes<modules.EconomyConfig.MaxProfileBytes)
	if n==Grid.MaxPartial then
		-- Oversized valid-format coverage must fail validation before it can replace a save.
		local id="1"
		local previous=surface.partial[id]
		local chunk=Grid.unpackPartial(surface.partial[id])
		chunk[255]=0x5555
		surface.partial[id]=Grid.packPartial(chunk)
		local ok,err=pcall(Clean.read,profile.cleaning)
		assert(not ok and string.find(tostring(err),"safe save budget",1,true))
		surface.partial[id]=previous
		local actor={kind="Manual",player={}}
		Dust.setAuthority(function() return true end)
		local target=modules.PlanetConfig.Center+Grid.direction(3,456,456)*modules.PlanetConfig.Radius
		local startCoverage=Dust.state.coverage
		local denied=Dust.sweep(target,nil,2.5,5,function() return false end,actor)
		assert(#denied==0 and Dust.state.coverage==startCoverage)
		local checks=0
		-- A full eligible footprint needs no partial slot. Rejecting one sample
		-- must still prevent a whole-cell award on that same footprint.
		local function oneCell(point)
			local f,x,y=Grid.cell((point-modules.PlanetConfig.Center).Unit)
			return f==3 and x==456 and y==456
		end
		local rejected=false
		local clipped=Dust.sweep(target,nil,2.5,1,function(point)
			if not oneCell(point) then return false end
			if not rejected then rejected=true;return false end
			return true
		end,actor)
		assert(#clipped==0 and Dust.state.coverage==startCoverage)
		local records=Dust.sweep(target,nil,2.5,1,oneCell,actor)
		print("cap untouched units",#records)
		assert(#records==1 and Dust.state:removed(3,456,456),"Eligible complete footprint blocked at capacity")
		assert(rejected and Dust.state.partialTotal==n and Dust.state.coverage==startCoverage+1)
		assert(Dust.confirm(actor.player,records,"Manual") and not Dust.confirm(actor.player,records,"Manual"))
		assert(#Dust.sweep(target,nil,2.5,1,oneCell,actor)==0)
		local updated,credit=Clean.mark(saved,records,"Manual")
		assert(credit==1 and Clean.read(Clean.merge(saved,updated)).manual==saved.manual+1)
		actor.kind="Robot"
		local robot=Dust.sweep(target,nil,2.5,1,function(point)
			checks+=1
			return true
		end,actor)
		assert(#robot==1 and checks>=16 and Dust.state.partialTotal==n)
		assert(Dust.confirm(actor.player,robot,"Robot"))
		local combined=Clean.mark(updated,robot,"Robot")
		assert(Clean.read(combined).automated==1 and Dust.state.coverage==startCoverage+2)
		-- Last row of partials in the first chunk borders untouched terrain.
		-- An isolated half-cell can finish using eight eligible neighboring
		-- samples without exceeding the saved limit, even across a rejoin.
		local seam=modules.PlanetConfig.Center+Grid.direction(1,8.5,2)*modules.PlanetConfig.Radius
		local function pair(point)
			local face,xx,yy=Grid.cell((point-modules.PlanetConfig.Center).Unit)
			return face==1 and xx==8 and (yy==1 or yy==2)
		end
		assert(Grid.pop(Dust.state:mask(1,8,1))==8 and Dust.state:mask(1,8,2)==0)
		local moved=Dust.sweep(seam,nil,3,1,pair,actor)
		assert(#moved==1 and Dust.state.partialTotal==n and Dust.state.coverage==startCoverage+3)
		assert(Dust.state:removed(1,8,1) and Grid.pop(Dust.state:mask(1,8,2))==8)
		assert(#Dust.sweep(seam,nil,3,1,pair,actor)==0)
		local carried,paid=Clean.mark(combined,moved,"Robot")
		assert(paid==1 and Clean.read(carried).automated==2)
		local restored=State.fromSnapshot(Dust.state:snapshot())
		assert(restored.partialTotal==n and restored:removed(1,8,1))
		assert(restored:mask(1,8,2)==Dust.state:mask(1,8,2))
		assert(select(2,Clean.mark(carried,moved,"Robot"))==0)
		print("PASS: exact slot recycling at capacity, one paid unit and zero on replay")
		-- Add unrelated preserved metadata to a maximal fragmented profile. Exercise
		-- Economy.open's actual UpdateAsync transform on both sides of its JSON guard.
		for i,margin in {-1024,1024} do
			local player=newPlayer(700+i,0)
			local record=table.clone(profile)
			record.base=nil
			record.sessionId=nil
			record.leaseUntil=nil
			record.Extra=""
			record.Extra=string.rep("x",modules.EconomyConfig.MaxProfileBytes+margin-#services.HttpService:JSONEncode(record))
			local key="player_"..player.UserId
			store.records[key]=record
			task.spawn(modules.EconomyService.open,player)
			advance(2)
			assert(modules.EconomyService.ready(player)==(margin<0))
			if margin<0 then
				assert(store.records[key].cleaning.manual==n/2)
			else
				assert(store.records[key]==record and record.sessionId==nil)
			end
			player.Parent=nil
		end
	end
	print(string.format("cells=%d chunks=6144 bytes=%d fixture_ms=%.1f encode_ms=%.1f validate_ms=%.1f restore_ms=%.1f packed_live_KiB=%.0f restored_live_KiB=%.0f",
		n,bytes,(encodeAt-start)*1000,(validateAt-encodeAt)*1000,(restoreAt-validateAt)*1000,(endAt-restoreAt)*1000,packedHeap,restoredHeap))
	Dust.state=State.new()
end
for _,n in {10000,50000,100000,Grid.MaxPartial} do run(n) end

local calls=0
local sample=modules.PlanetHeight.sample
modules.PlanetHeight.sample=function(dir) calls+=1;return sample(dir) end
local stats=modules.CleaningStatisticsService
local ids={}
for i=1,12 do
	local dir=Grid.direction(1+(i%6),101+i*9,202+i*3)
	local result=stats.hotspots(modules.PlanetConfig.Center+dir*modules.PlanetConfig.Radius)
	assert(#result==3)
	for _,spot in result do
		local u=(spot.Position-modules.PlanetConfig.Center).Unit
		assert(math.abs((spot.Position-modules.PlanetConfig.Center).Magnitude-sample(u))<1e-6)
		table.insert(ids,spot.Id)
	end
end
print("radar height samples",calls,"selected",table.concat(ids,","))
assert(calls==#ids,"Terrain heights should only be sampled for returned radar targets")
local state=State.new()
assert(state:cover(3,12,12,1)==1)
local chunk=Grid.address(3,12,12)
local original=state.partial[chunk]
for bit=1,14 do
	assert(state:cover(3,12,12,2^bit)==1 and state.partial[chunk]==original)
	assert(state.partialTotal==1 and state.partialCounts[chunk]==1)
end
assert(state:cover(3,12,12,2^15)==1 and state:removed(3,12,12))
assert(state.partialTotal==0 and state.partial[chunk]==nil and state.coverage==1)
print("PASS: in-place partial updates, full promotion, bounded radar samples, profile byte guards and exact restoration")
-- Restore over a preexisting mask (e.g. starter construction); observers must
-- receive only the new bits. A second restoration must emit no new delta.
Dust.state=State.new()
Dust.state:cover(3,12,12,3)
local count,delta=0,nil
local disconnect=Dust.subscribe(function(_,records,silent,restoring)
	assert(silent and restoring)
	Grid.eachChange(records,function(f,x,y,bits)
		assert(f==3 and x==12 and y==12)
		count+=1
		delta=bits
	end)
end)
local incoming=function(_,visit) visit(3,12,12,7) end
Dust.restore(nil,incoming)
Dust.restore(nil,incoming)
disconnect()
assert(count==1 and delta==4 and Dust.state.coverage==3/16)
