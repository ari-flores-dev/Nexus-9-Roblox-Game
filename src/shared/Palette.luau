--!strict
-- Shared colors so every code-built model reads as one art style (see docs/ART_DIRECTION.md):
-- grounded soot, iron and brass for the base, with a few saturated anime-style accents
-- (Concord gold, Dominion crimson, cyan Aether, warm furnace glow, fresh foliage).
return table.freeze({
	Brass = Color3.fromRGB(181, 137, 64),
	DarkBrass = Color3.fromRGB(120, 86, 38),
	Copper = Color3.fromRGB(166, 92, 56),
	Iron = Color3.fromRGB(62, 64, 70),
	Gunmetal = Color3.fromRGB(44, 46, 52),
	Soot = Color3.fromRGB(28, 27, 30),
	Wood = Color3.fromRGB(110, 70, 42),
	Brick = Color3.fromRGB(122, 62, 48),
	Stone = Color3.fromRGB(128, 122, 112),
	Concrete = Color3.fromRGB(104, 100, 94),
	Mud = Color3.fromRGB(78, 66, 50),
	Canvas = Color3.fromRGB(150, 138, 104),
	Parchment = Color3.fromRGB(234, 220, 186),
	Hide = Color3.fromRGB(104, 94, 86), -- Colossus skin
	Glow = Color3.fromRGB(255, 140, 40), -- Boiler Cores and furnace light
	Aether = Color3.fromRGB(90, 230, 210),
	Concord = Color3.fromRGB(224, 172, 58),
	Dominion = Color3.fromRGB(176, 42, 52),
	Health = Color3.fromRGB(214, 70, 56),
	Leaf = Color3.fromRGB(92, 158, 88),
	LeafLight = Color3.fromRGB(150, 196, 104),
	Bark = Color3.fromRGB(86, 62, 50),
	Ribbon = Color3.fromRGB(54, 110, 168), -- cool accent cloth
	Outline = Color3.fromRGB(26, 20, 30), -- dark ink outline on characters and giants
	Steam = Color3.fromRGB(222, 214, 196),
	-- Towns (Stonegate, Emberwall and later maps)
	Plaster = Color3.fromRGB(226, 212, 184),
	Timber = Color3.fromRGB(70, 46, 34),
	RoofSlate = Color3.fromRGB(74, 84, 104),
	RoofTile = Color3.fromRGB(166, 82, 58),
	Grass = Color3.fromRGB(104, 138, 74),
	Cobble = Color3.fromRGB(116, 108, 100),
	WallStone = Color3.fromRGB(150, 140, 124),
	Lamp = Color3.fromRGB(255, 196, 120),
})
