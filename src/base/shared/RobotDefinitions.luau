local Unlocks=require(game:GetService("ReplicatedStorage").DustfallVacuum.ProgressionUnlocks)
return {
	R1={Id="R1",Name="Lunar Sweeper R1",Price=2000,MinLevel=Unlocks.Buildings.Garage,
		Rate=6,Radius=4,Capacity=60,Speed=12,Battery=100,
		TravelDrain=.35,CleanDrain=.55,ReturnReserve=20,ChargeRate=10,
		OperatingRadius=64,GridStep=8,MaxSlope=35,Clearance=1.6,
		WheelRadius=.65,ChassisHeight=1.15,MaxCounter=1000000000000,
		UnloadSeconds=2,RecoverySeconds=4,SearchWait=8,Tick=.1,MaxElapsed=.2,
		Sound={MotorId="",SuctionId="",UnloadId=""}},
	InteractionRange=12,RequestCooldown=.4,SaveInterval=3,
}
