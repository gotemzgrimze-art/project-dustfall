local Grid,State,Dust=modules.DustGrid,modules.DustState,modules.DustService
local Renderer=modules.DustRenderer
local actor={kind="Manual",player={}}
Dust.setAuthority(function(player) return player==actor.player end)
local microAddress=Grid.microAddress
local probes=0
function Grid.microAddress(...)
	probes+=1
	return microAddress(...)
end
print("path ticks awarded partial_cells mask_payload_bytes neighbour_probes cell_updates")
for _,name in {"straight","curved","fragmented","overlap","robot","heavy"} do
	Dust.state=State.new()
	local redraws=0
	local face={RemoveCell=function() redraws+=1;return true end}
	local view={state=State.new(),building={},faces={face,face,face,face,face,face},mesh=true,dirty={}}
	local previous
	local sampleCells={}
	local units=0
	actor.kind=if name=="robot" then "Robot" else "Manual"
	for i=1,720 do
		local x=135+(i%240)*.9
		local y=160+math.floor((i-1)/240)*8
		if name=="curved" then y+=9*math.sin(i/18)
		elseif name=="fragmented" then x=80+i*67%350;y=60+i*53%390
		elseif name=="overlap" then x=256;y=256 end
		local point=modules.PlanetConfig.Center+Grid.direction(3,x,y)*modules.PlanetConfig.Radius
		local records=Dust.sweep(point,previous,if name=="heavy" then 5 elseif name=="robot" then 4 else 2.5,
			if name=="heavy" then 7 else 2,nil,actor)
		previous=point
		if #records>0 then
			units+=#records
			Grid.eachChange(records,function(f,x,y)
				if #sampleCells<32 then table.insert(sampleCells,{f,x,y}) end
			end)
			local start=probes
			assert(Renderer.changes(view,units,records))
			view.probes=(view.probes or 0)+probes-start
		end
		if i%240==0 then
			local snap=view.state:snapshot()
			local bytes=0
			for _,packed in snap.partial do bytes+=#packed end
			for _,chunk in snap.chunks do bytes+=#chunk[1] end
			assert(State.fromSnapshot(snap).coverage==Dust.state.coverage)
			print(name,i,units,view.state.partialTotal,bytes,view.probes,redraws)
		end
	end
	local triangles,partial=0,0
	local sampled={}
	for _,cell in sampleCells do
		local f,x,y=table.unpack(cell)
		local key=x..":"..y
		local mask=view.state:mask(f,x,y)
		if sampled[key] or mask==Grid.All or mask==0 then continue end
		sampled[key]=true
		partial+=1
		local function point(u,v)
			local direction=Grid.direction(f,u,v)
			local ground=modules.PlanetConfig.Center+direction*modules.PlanetConfig.Radius
			return {ground=ground,position=ground+direction*.9}
		end
		local q={face=f,x=x,y=y,point(x,y),point(x+1,y),point(x+1,y+1),point(x,y+1)}
		modules.DustContour.draw(modules.DustContour.prepare(view.state,q),function() triangles+=1 end)
	end
	print("contour-sample",name,partial,triangles)
	assert(units>0 and (name~="overlap" or units<100))
end
