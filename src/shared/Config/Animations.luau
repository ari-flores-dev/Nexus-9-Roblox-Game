--!strict
-- Animation asset ids, uploaded under Ari's account on 2026-12-07. 0 means "not uploaded yet": the game then falls back to the simple
-- body tilt for movement poses and skips the rest. Upload the KeyframeSequences in
-- ServerStorage.NexusAnimations from Studio (see docs/ANIMATIONS.md) and paste each id here.
-- They are R15 animations; R6 avatars keep the fallback.
return table.freeze({
	-- Movement
	Sprint = 110367084883795,
	CrouchIdle = 121170226222835,
	CrouchWalk = 111404992356715,
	Slide = 137342935768778,
	Dive = 103314740254839,
	Prone = 83800934726081,
	Mantle = 131633156073677,
	RigFly = 136162054098725,
	WallClimb = 82765685779124,
	AirDash = 106718966228067,
	-- Weapons
	HoldPistol = 104280161762660,
	HoldRifle = 95937328625175,
	HoldPike = 112214579614573,
	HoldSabres = 111579989120532,
	Reload = 77656249328114,
	SabreSlashA = 93944348961359,
	SabreSlashB = 107512497996108,
} :: { [string]: number })
