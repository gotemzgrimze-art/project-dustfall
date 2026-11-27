local starter=require(script.Parent.EquipmentDefinitions).ById.MK1
return {
	Name=starter.Name,
	Radius=starter.Radius,Rate=starter.Rate,Capacity=starter.Capacity,
	HoldTimeout=0.65,Tick=0.1,MaxNozzleDistance=5,
	ReferenceGroundOffset=3, -- Original unscaled rig; adjust grip with actual foot height.
	HoldOffset=CFrame.new(0.85,-0.45,-0.8)*CFrame.Angles(math.rad(-25),0,0),
	HandContact=CFrame.new(0,-0.30,0.17),
	NozzleOffset=starter.NozzleOffset,
	SuctionSoundId="", -- Set only an audio ID the experience is authorized to use.
	TurbineSpeed=starter.Effects.TurbineSpeed,
}
