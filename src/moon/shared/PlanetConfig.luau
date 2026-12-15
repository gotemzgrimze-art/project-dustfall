-- All active Moon coordinates and physical tuning originate here.
return {
	Radius = 600,
	Center = Vector3.new(0, 0, 0),
	Seed = 20261104,
	GenerationVersion = 2, -- Region anchors now follow SpawnDirection.
	SpawnDirection = Vector3.yAxis,
	SmoothCapAngle = 0.19,
	Terrain = {
		Resolution = 4, -- Roblox smooth terrain's supported voxel resolution.
		ChunkVoxels = 24,
		HeightLimitFraction = 0.12,
		Rocks = 320,
		MajorCraters = 16,
		MediumCraters = 64,
		SmallCraters = 220,
	},
	Movement = {
		-- Pair gravity and launch speed to preserve the ~5.14 stud ballistic apex.
		Gravity = 52,
		WalkSpeed = 18,
		WalkAnimationSpeed = 9,
		JumpVelocity = 23.1,
		JumpCooldown = 0.32,
		GroundMargin = 0.38,
		GroundProbeFraction = 0.4, -- Fraction of root width/depth, inside the footprint.
		GroundSeamTolerance = 0.16, -- Maximum mismatch between two support planes.
		GroundExitMargin = 0.66,
		GroundReleaseSpeed = 6,
		GroundNormalResponse = 24,
		MaxLandingSpeed = 12,
		GroundAccelerationTime = 0.10,
		GroundDecelerationTime = 0.07,
		GroundFriction = 2,
		OrientationResponse = 14,
		TurnSpeed = 10,
		AirAcceleration = 18,
		InputHz = 30,
		MaxSlopeDegrees = 48,
		InputTimeout = 0.22,
		RecoveryHeight = 260,
		MaxFallSpeed = 100,
	},
	Camera = {Distance = 20, MinDistance = 7, MaxDistance = 48, Response = 16},
	-- Can be enabled in Studio for a panel with six surface checkpoint buttons.
	StudioDiagnostics = false,
}
