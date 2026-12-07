--!strict
-- Animation asset ids. 0 means "not uploaded yet": the game then falls back to the simple
-- body tilt for movement poses and skips the rest. Upload the KeyframeSequences in
-- ServerStorage.NexusAnimations from Studio (see docs/ANIMATIONS.md) and paste each id here.
-- They are R15 animations; R6 avatars keep the fallback.
return table.freeze({
	-- Movement
	Sprint = 0,
	CrouchIdle = 0,
	CrouchWalk = 0,
	Slide = 0,
	Dive = 0,
	Prone = 0,
	Mantle = 0,
	RigFly = 0,
	AirDash = 0,
	-- Weapons
	HoldPistol = 0,
	HoldRifle = 0,
	HoldPike = 0,
	HoldSabres = 0,
	Reload = 0,
	SabreSlashA = 0,
	SabreSlashB = 0,
} :: { [string]: number })
