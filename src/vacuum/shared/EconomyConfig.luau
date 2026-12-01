return {
	SoloRelease=true, -- Mandatory until each owned Moon has a separate dust state.
	AllowStudioMultiplayer=true, -- Isolated test doubles/Studio audit only; never live.
	DUST_TO_COIN_RATE=1,
	StoreName="DustfallPlayerData_v1",
	StudioSuffix="_Studio",
	LeaseSeconds=180,
	RefreshSeconds=60,
	AutosaveSeconds=60,
	StaggerSeconds=12,
	SaveRetrySeconds=5,
	MaxSaveAttempts=3,
	RetryBaseSeconds=0.5,
	RetryMaxSeconds=4,
	OperationTimeout=12,
	CloseTimeout=24,
	MaxProfileBytes=3500000,
	MaxStoredDust=1200,
	RetrySeconds=5,
	RequestCooldown=0.75,
	MaxCoins=9000000000000000,
}
