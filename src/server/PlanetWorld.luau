local World = {}

function World.build(config)
	-- Generated objects are isolated so reruns do not duplicate the prototype.
	local old = workspace:FindFirstChild("DustfallPrototype")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "DustfallPrototype"
	folder.Parent = workspace
	for index, center in config.Centers do
		local model = Instance.new("Model")
		model.Name = if index == 1 then "Moon" else "JumpTestMoon"
		model.Parent = folder
		local sphere = Instance.new("Part")
		sphere.Name = "Surface"
		sphere.Shape = Enum.PartType.Ball
		sphere.Size = Vector3.one * config.Radius * 2
		sphere.Position = center
		sphere.Color = if index == 1 then Color3.fromRGB(174,180,190) else Color3.fromRGB(114,133,153)
		sphere.Material = Enum.Material.Slate
		sphere.Anchored = true
		sphere.Parent = model
		local random = Random.new(420 + index)
		for n = 1, 38 do
			local y = random:NextNumber(-1, 1)
			local angle = random:NextNumber(0, math.pi * 2)
			local up = Vector3.new(math.sqrt(1-y*y)*math.cos(angle), y, math.sqrt(1-y*y)*math.sin(angle))
			if y > 0.93 then continue end
			local rock = Instance.new("Part")
			rock.Name = "CraterScenery"
			rock.Shape = Enum.PartType.Ball
			local size = random:NextNumber(3, 9)
			rock.Size = Vector3.new(size, 0.7, size)
			rock.CFrame = CFrame.lookAt(center + up * (config.Radius + 0.1), center + up * (config.Radius + 0.1) + up:Cross(Vector3.xAxis).Unit, up)
			rock.Color = Color3.fromRGB(101,106,118)
			rock.Material = Enum.Material.Slate
			rock.Anchored, rock.CanCollide, rock.CanQuery = true, false, false
			rock.Parent = model
		end
		local marker = Instance.new("Part")
		marker.Name = "LandingMarker"
		marker.Size = Vector3.new(12, 0.3, 12)
		marker.Position = center + Vector3.yAxis * (config.Radius + 0.1)
		marker.Color = Color3.fromRGB(93,212,208)
		marker.Anchored, marker.CanCollide = true, false
		marker.Parent = model
	end
	return folder
end

return World
