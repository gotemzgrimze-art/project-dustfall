-- Called by the equipment integration harness after a real MK2 equip.
do
	local layout=modules.HUDLayout
	local shop=modules.EquipmentShopModel
	for _,screen in {{320,480},{390,844},{844,390},{768,1024},{1366,768},{1920,1080}} do
		for _,scale in {.8,1,1.2} do
			local w,h=screen[1],screen[2]
			local actual=layout.fitScale(w,h,scale)
			local hudPlan=layout.calculate(w,h,w<1000,actual)
			local width=hudPlan.menu[3]-52
			local plan=shop.layout(width)
			hud.layout=hudPlan
			hud.shop.layout()
			for _,model in hud.shop.previews do
				local id=model.tool:GetAttribute("EquipmentId")
				local card=cards[id]
				local view=card.preview
				assert(view.Size[1]==plan.preview[3] and view.Size[2]==plan.preview[4])
				assert(plan.name[2]+plan.name[4]<=plan.preview[2])
				assert(plan.preview[1]+plan.preview[3]<=plan.stats[1] or plan.preview[2]+plan.preview[4]<=plan.stats[2])
				assert(plan.stats[2]+plan.stats[4]<=plan.state[2] and plan.action[2]+plan.action[4]<=plan.height)
				assert(plan.action[4]*actual>=38 and plan.stats[3]>=190)
				if model.resizeConnection then model.resizeConnection:Disconnect() end
				-- The generic mesh double returns unit sizes. Supply the generated
				-- dimensions so projection is checked against production vertices.
				for _,record in model.records do record.part.Size=vec(table.unpack(record.data.size)) end
				view.AbsoluteSize=vec(view.Size[1],view.Size[2],0)
				modules.VacuumVisuals.framePreview(model,view)
				local cam=view.CurrentCamera
				local extent=0
				local aspect=view.Size[1]/view.Size[2]
				local tan=math.tan(math.rad(cam.FieldOfView*.5))
				local projection=cam.CFrame:Inverse()
				for _,record in model.records do
					local points=record.data.vertices
					if record.part.Transparency==1 then continue end
					for j=1,#points,3 do
						local v=projection:PointToWorldSpace(vec(points[j],points[j+1],points[j+2]))
						assert(v.Z<0)
						extent=math.max(extent,math.abs(v.X/aspect)/(-v.Z*tan),math.abs(v.Y)/(-v.Z*tan))
					end
				end
				assert(extent<.95 and extent>.55,id.." framing "..extent)
				if traceLayout and scale==1 and (w==390 or w==1366) then
					local pos=cam.CFrame.Position
					local look=cam.CFrame.LookVector
					print("CARD",id,width,plan.height,pos.X,pos.Y,pos.Z,look.X,look.Y,look.Z,cam.FieldOfView,
						card.title.Text,card.stats.Text:gsub("\n","|"),card.status.Text,card.button.Text)
					for _,key in {"name","preview","stats","state","action"} do print("RECT",key,table.unpack(plan[key])) end
				end
			end
		end
	end
	if traceLayout then
		for key,shapes in modules.HUDIcons.shapes do
			for _,shape in shapes do print("ICON",key,table.unpack(shape)) end
		end
	end
	print("PASS: production equipment cards and camera fit five vacuum meshes, six screen sizes and three scales")
end
