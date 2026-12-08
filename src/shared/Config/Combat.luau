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
	-- Each class has its own loadout (Config/Classes). This is the fallback when no class is set.
	Loadout = table.freeze({ "LeverCarbine", "KestrelPistol", "BlastPikes", "RigSabres" }),
	DefaultWeapon = "LeverCarbine",
	Weapons = table.freeze({
		-- Broom-handle service pistol: magazine ahead of the trigger, long slim barrel.
		KestrelPistol = table.freeze({
			kind = "Gun",
			displayName = "Kestrel Pistol",
			automatic = false,
			damage = 34,
			minDamage = 22,
			falloffStart = 30,
			falloffEnd = 120,
			range = 400,
			headMultiplier = 1.6,
			fireInterval = 0.16,
			magazine = 10,
			reloadSeconds = 1.8,
			hipSpreadDegrees = 1.1,
			aimSpreadDegrees = 0.4,
			recoilDegrees = 1.5,
			aimFov = 50,
		}),
		-- Bolt-action carbine: slow, hard-hitting, accurate when aimed.
		HarrierCarbine = table.freeze({
			kind = "Gun",
			displayName = "Harrier Bolt Carbine",
			automatic = false,
			damage = 95, -- two body shots, or one headshot from full health
			minDamage = 70,
			falloffStart = 120,
			falloffEnd = 400,
			range = 900,
			headMultiplier = 2,
			fireInterval = 1.0, -- working the bolt
			magazine = 5,
			reloadSeconds = 2.8,
			hipSpreadDegrees = 3,
			aimSpreadDegrees = 0.08,
			recoilDegrees = 3.4,
			aimFov = 28,
		}),
		LeverCarbine = table.freeze({
			kind = "Gun",
			displayName = "Lever Carbine",
			automatic = true,
			damage = 30,
			minDamage = 20,
			falloffStart = 60,
			falloffEnd = 220,
			range = 600,
			headMultiplier = 1.5,
			fireInterval = 0.18,
			magazine = 12,
			reloadSeconds = 2.2,
			hipSpreadDegrees = 1.6,
			aimSpreadDegrees = 0.35,
			recoilDegrees = 0.9,
			aimFov = 42,
		}),
		-- Drum-fed pump trench gun: eight pellets per shell, brutal up close, weak past 40 studs.
		DrumTrenchGun = table.freeze({
			kind = "Gun",
			displayName = "Drum Trench Gun",
			automatic = false,
			pellets = 8,
			damage = 19, -- per pellet
			minDamage = 4,
			falloffStart = 14,
			falloffEnd = 55,
			range = 140,
			headMultiplier = 1.25,
			fireInterval = 0.8,
			magazine = 6,
			reloadSeconds = 2.6,
			hipSpreadDegrees = 5,
			aimSpreadDegrees = 3.6,
			recoilDegrees = 4.5,
			aimFov = 55,
		}),
		-- Rocket-driven harpoons fired from tubes on the Rig. They stick where they hit and burst
		-- after a short fuse. The main tool for breaking a Boiler Core from range.
		BlastPikes = table.freeze({
			kind = "Pike",
			displayName = "Blast Pikes",
			magazine = 2, -- one per tube
			reserve = 6, -- refilled at supply crates
			reloadSeconds = 2.6,
			fireInterval = 0.45,
			speed = 320, -- studs per second
			gravity = 20, -- slight drop
			maxFlightSeconds = 3,
			fuseSeconds = 0.7,
			radius = 11,
			soldierDamage = 140, -- at the center, falling to 30% at the edge
			colossusDamage = 260,
			coreRadius = 5, -- bursting this close to a Boiler Core counts as a core hit
			recoilDegrees = 2.5,
			aimFov = 50,
		}),
		-- Twin sabres with brass basket hilts. Left click with them out, or F with anything out.
		RigSabres = table.freeze({
			kind = "Blade",
			displayName = "Rig Sabres",
			aimFov = 60,
		}),
	}),
	-- Rig Sabres: melee that hits much harder at speed, and 5x on a Boiler Core.
	Blade = table.freeze({
		range = 10,
		radius = 3,
		cooldownSeconds = 0.45,
		soldierDamage = 60,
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
		climbSpeed = 24, -- wall climbing, only while a hook is attached to that wall
		climbStrafeSpeed = 14,
		climbReach = 5.5, -- how close to the wall you must be
		climbGap = 1.4, -- studs kept between your root and the wall while climbing
		climbSteamPerSecond = 4,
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
		coreBladeMultiplier = 5,
		coreBlastMultiplier = 3,
		coreBulletMultiplier = 2,
		bodyBulletMultiplier = 0.2,
		bodyBladeMultiplier = 0.5,
		bodyBlastMultiplier = 0.6,
		limbCrippleDamage = 400,
		coreShiftHealthFraction = 0.3,
		coreSpots = table.freeze({ "Neck", "Chest", "LeftShoulder", "RightShoulder", "LowerBack" }),
		respawnSeconds = 20,
	}),
	-- Colossus kinds. Every kind is the same humanoid giant scaled to its height (3 studs per
	-- meter, so a 5.5-stud soldier is about 1.8 m). `Colossus` above holds the shared rules; these
	-- override health, speed and reach per kind. Ranges and hit areas scale with size.
	--   bodyDamageScale: multiplies damage on anything but the Boiler Core (small giants are
	--   soft enough to shoot down; the Warden shrugs off body hits).
	--   damageScale: multiplies stomp, swipe and shake damage and knockback.
	ColossusKinds = table.freeze({
		Gnasher = table.freeze({
			displayName = "Gnasher",
			heightMeters = 3,
			maxHealth = 320,
			walkSpeed = 20,
			turnSpeed = 3.5,
			aggroRange = 140,
			bodyDamageScale = 3.5,
			damageScale = 0.35,
			attackSpeed = 1.6, -- windups and cooldowns run this much faster
			hide = Color3.fromRGB(122, 104, 96),
			outline = false,
		}),
		Lurcher = table.freeze({
			displayName = "Lurcher",
			heightMeters = 4,
			maxHealth = 520,
			walkSpeed = 17,
			turnSpeed = 3,
			aggroRange = 150,
			bodyDamageScale = 3,
			damageScale = 0.45,
			attackSpeed = 1.45,
			hide = Color3.fromRGB(112, 100, 104),
			outline = false,
		}),
		Stalker = table.freeze({
			displayName = "Stalker",
			heightMeters = 10,
			maxHealth = 2400,
			walkSpeed = 11,
			turnSpeed = 1.5,
			aggroRange = 200,
			bodyDamageScale = 1.2,
			damageScale = 0.9,
			attackSpeed = 1.1,
			hide = Color3.fromRGB(104, 94, 86),
		}),
		Brawler = table.freeze({
			displayName = "Brawler",
			heightMeters = 12,
			maxHealth = 3200,
			walkSpeed = 10,
			turnSpeed = 1.3,
			aggroRange = 210,
			bodyDamageScale = 1,
			damageScale = 1,
			attackSpeed = 1,
			hide = Color3.fromRGB(118, 90, 78),
		}),
		Colossus = table.freeze({
			displayName = "Colossus",
			heightMeters = 15,
			maxHealth = 4500,
			walkSpeed = 10,
			turnSpeed = 1.1,
			aggroRange = 230,
			bodyDamageScale = 1,
			damageScale = 1.1,
			attackSpeed = 1,
			hide = Color3.fromRGB(104, 94, 86),
		}),
		Ironback = table.freeze({
			displayName = "Ironback",
			heightMeters = 17,
			maxHealth = 5600,
			walkSpeed = 10,
			turnSpeed = 1,
			aggroRange = 240,
			bodyDamageScale = 0.9,
			damageScale = 1.2,
			attackSpeed = 0.95,
			hide = Color3.fromRGB(86, 88, 94),
		}),
		Behemoth = table.freeze({
			displayName = "Behemoth",
			heightMeters = 20,
			maxHealth = 7000,
			walkSpeed = 11,
			turnSpeed = 0.9,
			aggroRange = 260,
			bodyDamageScale = 0.9,
			damageScale = 1.3,
			attackSpeed = 0.9,
			hide = Color3.fromRGB(96, 80, 74),
		}),
		Warden = table.freeze({
			displayName = "Warden",
			heightMeters = 50,
			maxHealth = 30000,
			walkSpeed = 15,
			turnSpeed = 0.45,
			aggroRange = 420,
			bodyDamageScale = 0.8,
			damageScale = 1.6,
			attackSpeed = 0.7,
			hide = Color3.fromRGB(72, 70, 78),
		}),
	}),
	studsPerMeter = 3,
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
		mantleMaxHeight = 14, -- extended after the second playtest
		mantleReach = 5.5,
		mantleSeconds = 0.3,
		mantleSecondsPerStud = 0.025, -- taller ledges take a little longer
		cameraDrop = table.freeze({ Crouch = 1.4, Slide = 2.1, Prone = 2.7, Dive = 1.2 }),
		sprintFovBonus = 6,
	}),
	Hero = table.freeze({
		maxHealth = 1000,
	}),
})
