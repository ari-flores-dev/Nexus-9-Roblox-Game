--!strict
-- Core combat, camera, Skyhook Rig and Colossus tuning. Change numbers here, not in gameplay code.
return table.freeze({
	Soldier = table.freeze({
		maxHealth = 150,
		walkSpeed = 18,
		regenDelaySeconds = 5,
		regenPerSecond = 30,
		reviveWindowSeconds = 10,
	}),
	Camera = table.freeze({
		distance = 10, -- studs behind the shoulder
		aimDistance = 5.5,
		shoulderOffset = 2.4, -- studs to the side; the shoulder key flips it
		height = 1.8, -- studs above the HumanoidRootPart
		fov = 70,
		aimFov = 42,
		speedFovBonus = 14, -- extra FOV at full Rig speed
		mouseSensitivity = 0.0032, -- radians per pixel
		gamepadSensitivity = 3.2, -- radians per second at full stick
		aimSensitivityMultiplier = 0.55,
		pitchLimit = math.rad(80),
	}),
	Weapons = table.freeze({
		LeverCarbine = table.freeze({
			displayName = "Lever Carbine",
			damage = 30,
			minDamage = 20,
			falloffStart = 60,
			falloffEnd = 220,
			range = 600,
			headMultiplier = 1.5,
			fireInterval = 0.18, -- 5 body shots kill in about 0.72 s
			magazine = 12,
			reloadSeconds = 2.2,
			hipSpreadDegrees = 1.6,
			aimSpreadDegrees = 0.35,
			recoilDegrees = 0.9,
		}),
	}),
	Lance = table.freeze({
		range = 12,
		radius = 2.5,
		cooldownSeconds = 0.6,
		soldierDamage = 75,
		colossusDamage = 60,
		bonusStartSpeed = 25, -- studs per second where the speed bonus starts
		bonusSpeedRange = 65, -- full bonus at 25 + 65 = 90 studs per second
		maxSpeedMultiplier = 3,
	}),
	Rig = table.freeze({
		hookRange = 60, -- studs
		hookCost = 2.5, -- Steam per hook shot (halved after the first playtest)
		boostCostPerSecond = 12.5, -- halved after the first playtest
		groundRefillPerSecond = 10,
		maxSpeed = 120, -- studs per second; the server corrects anything faster
		airborneSpreadMultiplier = 1.3,
		flameSteamDrainMultiplier = 2,
		hookSideAngleDegrees = 9, -- left and right hooks aim this far off the crosshair
		reelSpeed = 40, -- studs of cable reeled in per second while boosting
		minRopeLength = 3,
		boostAcceleration = 70, -- studs/s² while hooked
		airBoostAcceleration = 35, -- studs/s² while flying without a hook
		steerAcceleration = 45, -- camera-relative 3D steering while hooked or flying
		airSteerAcceleration = 32, -- the same without a hook: sideways, up and down
		diveAcceleration = 60, -- holding crouch while flying pulls you down
		airDashSpeed = 45, -- Shift in the air: a steam burst toward where you are steering
		airDashCost = 10,
		airDashCooldown = 0.6,
		gravity = 150, -- a little lower than Roblox's 196.2 so swings feel floaty
		supplyCrateRadius = 10,
		serverSpeedTolerance = 1.35,
		serverHookSlack = 8,
	}),
	Colossus = table.freeze({
		maxHealth = 3000,
		walkSpeed = 9,
		crippledWalkSpeed = 4.5,
		turnSpeed = 1.1, -- radians per second
		aggroRange = 200,
		stompRange = 18,
		stompDamage = 55,
		stompWindupSeconds = 0.9,
		swipeRange = 24,
		swipeDamage = 45,
		swipeWindupSeconds = 0.75,
		shakeRadius = 16,
		shakeDamage = 25,
		shakeWindupSeconds = 1.2,
		riderSecondsBeforeShake = 1.5,
		attackCooldownSeconds = 2.2,
		knockback = 90,
		coreLanceMultiplier = 5,
		coreBulletMultiplier = 2,
		bodyBulletMultiplier = 0.2,
		bodyLanceMultiplier = 0.5,
		limbCrippleDamage = 400,
		coreShiftHealthFraction = 0.3,
		coreSpots = table.freeze({ "Neck", "Chest", "LeftShoulder", "RightShoulder", "LowerBack" }),
		respawnSeconds = 20,
	}),
	Movement = table.freeze({
		sprintSpeed = 27, -- sprint works in every direction, not only forward
		crouchSpeed = 9,
		proneSpeed = 4,
		slideSpeed = 40, -- starting speed of a slide; it slows to slideEndSpeed
		slideEndSpeed = 14,
		slideSeconds = 0.75,
		slideCooldown = 0.35,
		holdToDiveSeconds = 0.18, -- hold crouch this long during a sprint to dive instead of slide
		diveSpeed = 38,
		diveUpSpeed = 26,
		proneAfterDiveSeconds = 0.55,
		mantleMinHeight = 2, -- ledge height above your feet, in studs
		mantleMaxHeight = 8.5,
		mantleReach = 3.5,
		mantleSeconds = 0.32,
		cameraDrop = table.freeze({ Crouch = 1.4, Slide = 2.1, Prone = 2.7, Dive = 1.2 }),
		sprintFovBonus = 6,
	}),
	Hero = table.freeze({
		maxHealth = 1000,
	}),
})
