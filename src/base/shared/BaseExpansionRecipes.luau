-- Readable native fallbacks for imported expansion assemblies. The GLB import
-- templates replace these silhouettes when present in ServerStorage.
local colors={White={232,237,240},Navy={50,78,100},Dark={37,44,56},Cyan={93,212,208},Orange={246,184,93},Metal={142,160,174},Glass={169,201,218},Panel={30,49,69},Grey={104,113,120}}
local c={}
local function part(model,size,position,color,shape,rotation,alpha)
	local size3={size[1],size[2],size[3]}
	table.insert(c[model],{shape=shape or "Panel",size=size3,position=position,color=color,rotation=rotation or {0,0,0},alpha=alpha or 0})
end
c.SolarPowerStation={}
part("SolarPowerStation",{13,.8,11},{0,.4,0},"Navy");part("SolarPowerStation",{11,.28,9},{0,.95,0},"White")
part("SolarPowerStation",{3,7,3},{0,4,0},"Navy","Cylinder");part("SolarPowerStation",{2.3,5.8,2.3},{0,4.8,0},"White","Cylinder")
part("SolarPowerStation",{3,.35,3},{0,8,0},"Metal","Cylinder");part("SolarPowerStation",{2,1.8,2},{0,8.8,0},"Cyan","Cylinder")
for side in {-1,1} do
	local x=side*9;part("SolarPowerStation",{10,.5,7},{x,6,0},"Navy",nil,{0,0,side*18})
	part("SolarPowerStation",{9.5,.15,6.5},{x,6.35,0},"Panel",nil,{0,0,side*18})
	part("SolarPowerStation",{.12,.06,6.3},{x-2.5,6.45,0},"Cyan",nil,{0,0,side*18})
	part("SolarPowerStation",{.12,.06,6.3},{x,6.45,0},"Cyan",nil,{0,0,side*18})
	part("SolarPowerStation",{.12,.06,6.3},{x+2.5,6.45,0},"Cyan",nil,{0,0,side*18})
	for z in {-2,0,2} do part("SolarPowerStation",{9.3,.055,.07},{x,6.46,z},"Metal",nil,{0,0,side*18}) end
	part("SolarPowerStation",{7,.42,.5},{side*6.5,5,0},"Metal",nil,{0,0,-side*14})
	part("SolarPowerStation",{6,.2,.25},{side*5,4.3,0},"Orange")
end
part("SolarPowerStation",{2.4,1.4,.2},{0,4.5,-1.4},"Dark");part("SolarPowerStation",{2,.12,.08},{0,4.92,-1.54},"Cyan")
for x in {-5,5} do part("SolarPowerStation",{1.2,1.1,1.2},{x,1.8,0},"Metal","Cylinder");part("SolarPowerStation",{.16,3,.16},{x,3,0},"Navy","Cylinder") end

c.DustStorageSilo={}
part("DustStorageSilo",{15,.9,15},{0,.45,0},"Navy","Cylinder");part("DustStorageSilo",{10,19,10},{0,10.8,0},"Navy","Cylinder")
part("DustStorageSilo",{9.2,17.5,9.2},{0,11.1,0},"Glass","Cylinder",nil,.42)
for y in {2,3.2,17.8,19} do part("DustStorageSilo",{11.5,.55,11.5},{0,y,0},"Metal","Cylinder");part("DustStorageSilo",{11.6,.13,11.6},{0,y+.3,0},"Orange","Cylinder") end
part("DustStorageSilo",{9,1.8,9},{0,20.6,0},"White","Cylinder");part("DustStorageSilo",{4,2.4,4},{0,22,0},"Navy","Cylinder")
for a=0,315,45 do local t=math.rad(a);local x,z=6.6*math.cos(t),6.6*math.sin(t)
	part("DustStorageSilo",{1.1,15,1.1},{x,8,z},"Metal","Cylinder");part("DustStorageSilo",{.16,12,.16},{x,8,z},"Orange","Cylinder")
end
part("DustStorageSilo",{2.6,1.8,.2},{0,13,-5.05},"Dark");part("DustStorageSilo",{2.2,.12,.07},{0,13.35,-5.18},"Cyan")
for x in {-1.55,1.55} do part("DustStorageSilo",{.28,5,.28},{x,11,-5.1},"Orange","Cylinder") end

c.ResearchLaboratory={}
part("ResearchLaboratory",{30,.9,25},{0,.45,0},"Navy");part("ResearchLaboratory",{27,12,1.1},{0,7,11.2},"Navy")
part("ResearchLaboratory",{1.1,12,22},{-13.1,7,0},"Navy");part("ResearchLaboratory",{1.1,12,22},{13.1,7,0},"Navy")
for x in {-9.5,9.5} do part("ResearchLaboratory",{1,11,8},{x,7,-11},"White") end
part("ResearchLaboratory",{9,1,1.2},{0,12.5,-11},"White");part("ResearchLaboratory",{9.4,10.8,.65},{0,6.5,-11.4},"Metal")
part("ResearchLaboratory",{4.4,8.7,.3},{0,6.5,-11},"White");part("ResearchLaboratory",{2.2,5.8,.12},{0,7,-11.2},"Glass",nil,nil,.35)
for x in {-9,-3,3,9} do part("ResearchLaboratory",{4.8,6.4,.42},{x,7.6,10.15},"White");part("ResearchLaboratory",{4.15,5.6,.16},{x,7.6,9.9},"Glass",nil,nil,.35);part("ResearchLaboratory",{.14,5.5,.1},{x,7.6,9.79},"Cyan") end
part("ResearchLaboratory",{7,.65,4.5},{0,2.1,-1},"Navy");part("ResearchLaboratory",{5,.12,3},{0,4,-1},"Cyan",nil,nil,.18)
for x in {-9,-4,4,9} do part("ResearchLaboratory",{3,1.2,1.6},{x,2,-5},"White");part("ResearchLaboratory",{2.4,1.4,.16},{x,3.1,-5.7},"Dark");part("ResearchLaboratory",{2,.72,.08},{x,3.15,-5.82},"Cyan") end
part("ResearchLaboratory",{3,4,3},{-9,3,-1},"Glass","Cylinder",nil,.28);part("ResearchLaboratory",{3.2,.35,3.2},{-9,1.5,-1},"Metal","Cylinder")
part("ResearchLaboratory",{27.8,1.1,22.8},{0,13.2,0},"White");part("ResearchLaboratory",{8,1.5,.3},{0,12.8,11.5},"Navy");part("ResearchLaboratory",{6.5,.2,.12},{0,13,11.7},"Cyan")
for x in {-8,8} do part("ResearchLaboratory",{4,1.2,4},{x,14.2,-2},"Navy");for z in {-1,0,1} do part("ResearchLaboratory",{3.3,.16,.22},{x,14.9,z-2},"Metal") end end
part("ResearchLaboratory",{.25,4,.25},{0,16,8},"Metal","Cylinder");part("ResearchLaboratory",{1.4,.55,1.4},{0,18.2,8},"Cyan","Cylinder")

c.DustProcessingFacility={}
part("DustProcessingFacility",{34,1,30},{0,.5,0},"Navy");part("DustProcessingFacility",{32,.3,28},{0,1.1,0},"Metal")
for _,row in {{-11,9,10,17},{0,14,15,21},{11,9,11,17}} do local x,w,h,d=table.unpack(row)
	part("DustProcessingFacility",{w,h,d},{x,h/2+1,0},"Navy");part("DustProcessingFacility",{w-.75,h-1.2,d-.8},{x,h/2+1.4,-.3},"White")
	part("DustProcessingFacility",{w+.25,.42,d+.3},{x,h+1.5,0},"Metal")
end
part("DustProcessingFacility",{12.4,11,12.4},{0,6.8,0},"Navy","Cylinder");part("DustProcessingFacility",{10.8,9,10.8},{0,7.3,0},"Glass","Cylinder",nil,.25)
part("DustProcessingFacility",{9,.8,9},{0,7.3,0},"Metal","Cylinder");part("DustProcessingFacility",{2.8,2.1,2.8},{0,7.3,0},"Orange","Cylinder")
for a=0,315,45 do local t=math.rad(a);local x,z=3.1*math.cos(t),3.1*math.sin(t);part("DustProcessingFacility",{2.7,.24,.6},{x,7.3,z},"Cyan",nil,{0,-a,0}) end
for y in {2.1,3,12.2} do part("DustProcessingFacility",{13.2,.34,13.2},{0,y,0},"Metal","Cylinder");part("DustProcessingFacility",{13.44,.13,13.44},{0,y+.22,0},"Orange","Cylinder") end
for side in {-1,1} do for z in {-6,-3,0,3,6} do part("DustProcessingFacility",{.6,8,.6},{side*10,5,z},"Metal","Cylinder") end
	for z in {-5,0,5} do part("DustProcessingFacility",{2.2,4,2.2},{side*12.2,6,z},"Navy","Cylinder");part("DustProcessingFacility",{1.56,3.2,1.56},{side*12.2,6,z},"Cyan","Cylinder") end
	part("DustProcessingFacility",{3.6,5,3.6},{side*13.2,3.6,9},"Glass","Cylinder",nil,.35)
end
part("DustProcessingFacility",{13,1.1,4},{0,2,-11},"Navy");part("DustProcessingFacility",{11,.16,3},{0,2.65,-11},"Dark")
part("DustProcessingFacility",{6,3.2,.5},{0,3.2,-14},"Navy");part("DustProcessingFacility",{4.6,1.6,.12},{0,3.8,-14.3},"Cyan")
for x in {-14,-7,7,14} do part("DustProcessingFacility",{.8,10,.8},{x,5.5,0},"Metal","Cylinder") end

return {colors=colors,components=c,assemblies={
	SolarPowerStation={{component="SolarPowerStation",position={0,0,0},rotation={0,0,0},order=1}},
	DustStorageSilo={{component="DustStorageSilo",position={0,0,0},rotation={0,0,0},order=1}},
	ResearchLaboratory={{component="ResearchLaboratory",position={0,0,0},rotation={0,0,0},order=1}},
	DustProcessingFacility={{component="DustProcessingFacility",position={0,0,0},rotation={0,0,0},order=1}},
}}
