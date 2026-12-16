--!strict
-- MatchController: everything about the match on screen.
--   Vote screen: between matches, pick the next mode and map from a few cards.
--   Deploy screen: your faction and role, the four class cards, and the Deploy button with the
--     respawn timer. While it is up the camera slowly pans over the battlefield.
--   Objective bar (top center): the mode's headline, clock, team scores, and a badge per
--     objective with its progress (PvP modes; Last Bastion has its own HUD).
--   World markers over the active objectives, and name tags over your teammates.
--   Battle Points (bottom right) with "+100 Elimination" popups, the kill feed (top right),
--   big banners for phase changes, overtime and the result, and the Tab scoreboard.
-- It reads ReplicatedStorage.MatchState, which MatchService keeps up to date.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)

local player = Players.LocalPlayer

local TITLE_FONT = Enum.Font.Antique
local BODY_FONT = Enum.Font.GothamMedium
local NUMBER_FONT = Enum.Font.GothamBold
local INK = Color3.fromRGB(24, 20, 18)
local DEATH_CAM_SECONDS = 2
local FEED_SECONDS = 6
local FEED_LINES = 5

local REASON_TEXT: { [string]: string } = {
	Elimination = "Elimination",
	Assist = "Assist",
	HealPer50 = "Healing",
	Revive = "Revive",
	ObjectiveCapture = "Objective taken",
	ObjectiveDefend = "Objective defended",
	BoilerCoreBreak = "Boiler Core broken",
	BigTargetKill = "Colossus down",
	SpotAssist = "Spot assist",
}

local MatchController = {}
type Self = typeof(MatchController)

local controllers: { [string]: any }
local matchState: Folder
local remotes: { [string]: RemoteEvent } = {}

local gui: ScreenGui
-- Deploy screen
local deployScreen: Frame
local deployFaction: TextLabel
local deployPhase: TextLabel
local deployInfo: TextLabel
local deployButton: TextButton
local classCards: { [string]: Frame } = {}
local resultsPanel: Frame
local resultsTitle: TextLabel
local resultsSub: TextLabel
local resultsStats: TextLabel
-- HUD
local objectiveBar: Frame
local phaseText: TextLabel
local clockText: TextLabel
local roleText: TextLabel
local myScoreText: TextLabel
local enemyScoreText: TextLabel
local badgeRow: Frame
-- Vote
local votePanel: Frame
local voteCards: { [number]: TextButton } = {}
local badges: { [string]: { frame: Frame, fill: Frame, letter: TextLabel, name: TextLabel } } = {}
local markers: { [string]: { gui: BillboardGui, attachment: Attachment, label: TextLabel, fill: Frame } } = {}
local bpText: TextLabel
local popupColumn: Frame
local feedColumn: Frame
local banner: Frame
local bannerTitle: TextLabel
local bannerSub: TextLabel
local scoreboard: Frame
local scoreColumns: { [string]: Frame } = {}
local tagFolder: Folder
local tags: { [Model]: BillboardGui } = {}

local diedAt = 0
local deployShown = false
local bannerToken = 0
local panAngle = 0

-- Helpers ----------------------------------------------------------------------------------

local function new(className: string, props: { [string]: any }, children: { Instance }?): any
	local instance = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end

local function corner(radius: number): Instance
	return new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local function stroke(color: Color3, thickness: number): Instance
	return new(
		"UIStroke",
		{ Color = color, Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
	)
end

local function label(props: { [string]: any }): TextLabel
	local base: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = BODY_FONT,
		TextColor3 = Palette.Parchment,
		TextStrokeTransparency = 0.6,
		TextSize = 16,
	}
	for key, value in props do
		base[key] = value
	end
	return new("TextLabel", base)
end

local function factionColor(team: string?): Color3
	if team == "BrassConcord" then
		return Palette.Concord
	elseif team == "IronDominion" then
		return Palette.Dominion
	end
	return Palette.Parchment
end

local function myTeam(): string
	return (player:GetAttribute("Faction") :: string?) or ""
end

local function attacking(): boolean
	return myTeam() == Match.Attackers
end

local function stateName(): string
	return (matchState:GetAttribute("State") :: string?) or "Intermission"
end

-- Last Bastion (co-op against giants): no sides, no classes to pick.
local function pve(): boolean
	return matchState:GetAttribute("Pve") == true
end

-- Both teams have the same goal (King of the Hill, Team Deathmatch).
local function symmetric(): boolean
	return matchState:GetAttribute("Symmetric") == true
end

local function enemyTeam(): string
	return if myTeam() == Match.Attackers then Match.Defenders else Match.Attackers
end

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function clockString(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function aliveCharacter(): Model?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 then
		return character
	end
	return nil
end

-- Building ---------------------------------------------------------------------------------

local function buildClassCard(parent: Instance, classId: string, index: number): Frame
	local class = (Classes.ById :: any)[classId]
	local primary = (Combat.Weapons :: any)[class.loadout[1]]
	local card = new("TextButton", {
		Parent = parent,
		Name = classId,
		Size = UDim2.fromOffset(210, 230),
		Position = UDim2.fromOffset((index - 1) * 226, 0),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.15,
		AutoButtonColor = false,
		Text = "",
	}, { corner(8), stroke(Palette.DarkBrass, 2) })
	label({
		Parent = card,
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -28, 0, 30),
		Font = TITLE_FONT,
		TextSize = 28,
		Text = class.displayName,
		TextColor3 = Palette.Brass,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	label({
		Parent = card,
		Position = UDim2.fromOffset(14, 42),
		Size = UDim2.new(1, -28, 0, 20),
		TextSize = 14,
		Text = string.upper(class.role),
		TextColor3 = Palette.Stone,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lines = {
		`Primary: {primary.displayName}`,
		"Kestrel Pistol · Blast Pikes · Rig Sabres",
		`Rig: {class.steamCapacity} Steam, {class.hookRange}-stud hooks`,
		`Passive: {class.passive}`,
	}
	for i, line in lines do
		label({
			Parent = card,
			Position = UDim2.fromOffset(14, 70 + (i - 1) * 38),
			Size = UDim2.new(1, -28, 0, 36),
			TextSize = 14,
			TextWrapped = true,
			Text = line,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
	end
	label({
		Parent = card,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -6),
		Size = UDim2.fromOffset(30, 22),
		Font = NUMBER_FONT,
		TextSize = 16,
		Text = tostring(index),
		TextColor3 = Palette.Stone,
	})
	card.Activated:Connect(function()
		MatchController:ChooseClass(classId)
	end)
	return card
end

-- Scoreboard columns: x offset and width of name, class, kills, deaths, score.
local SCORE_COLUMNS = { { 6, 180 }, { 190, 120 }, { 314, 36 }, { 352, 36 }, { 390, 50 } }

local function fillRow(row: Frame, cells: { string }, color: Color3, font: Enum.Font)
	for i, text in cells do
		local column = SCORE_COLUMNS[i]
		label({
			Parent = row,
			Position = UDim2.fromOffset(column[1], 0),
			Size = UDim2.new(0, column[2], 1, 0),
			TextSize = 14,
			Font = font,
			Text = text,
			TextColor3 = color,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = if i <= 2 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			ZIndex = 21,
		})
	end
end

local function build()
	-- Our scoreboard replaces Roblox's player list (both use Tab). The core GUI may not be ready
	-- yet, so retry for a few seconds.
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end)
	gui = new("ScreenGui", {
		Name = "Nexus9Match",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	tagFolder = new("Folder", { Name = "Nexus9Tags", Parent = player:WaitForChild("PlayerGui") })

	-- Objective bar -----------------------------------------------------------------------
	objectiveBar = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(520, 112),
		BackgroundTransparency = 1,
	})
	clockText = label({
		Parent = objectiveBar,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(160, 36),
		Font = NUMBER_FONT,
		TextSize = 32,
		Text = "",
		TextStrokeTransparency = 0.3,
	})
	myScoreText = label({
		Parent = objectiveBar,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, -90, 0, 0),
		Size = UDim2.fromOffset(110, 36),
		Font = NUMBER_FONT,
		TextSize = 30,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextStrokeTransparency = 0.3,
	})
	enemyScoreText = label({
		Parent = objectiveBar,
		Position = UDim2.new(0.5, 90, 0, 0),
		Size = UDim2.fromOffset(110, 36),
		Font = NUMBER_FONT,
		TextSize = 30,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.3,
	})
	phaseText = label({
		Parent = objectiveBar,
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 22),
		Font = TITLE_FONT,
		TextSize = 22,
		Text = "",
		TextColor3 = Palette.Brass,
		TextStrokeTransparency = 0.4,
	})
	roleText = label({
		Parent = objectiveBar,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(470, 36),
		TextSize = 14,
		Font = NUMBER_FONT,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	badgeRow = new("Frame", {
		Parent = objectiveBar,
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.new(1, 0, 0, 50),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = badgeRow,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 18),
		SortOrder = Enum.SortOrder.Name,
	})

	-- Battle Points and popups --------------------------------------------------------------
	bpText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(260, 26),
		Font = NUMBER_FONT,
		TextSize = 20,
		TextColor3 = Palette.Glow,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "BATTLE POINTS  0",
		TextStrokeTransparency = 0.4,
	})
	popupColumn = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, 60, 0.5, -60),
		Size = UDim2.fromOffset(300, 120),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = popupColumn,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- Kill feed -----------------------------------------------------------------------------
	feedColumn = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 14),
		Size = UDim2.fromOffset(420, FEED_LINES * 24),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = feedColumn,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- Banner ------------------------------------------------------------------------------
	banner = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(760, 90),
		BackgroundTransparency = 1,
		Visible = false,
	})
	bannerTitle = label({
		Parent = banner,
		Size = UDim2.new(1, 0, 0, 52),
		Font = TITLE_FONT,
		TextSize = 46,
		Text = "",
		TextColor3 = Palette.Brass,
		TextStrokeTransparency = 0.2,
	})
	bannerSub = label({
		Parent = banner,
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 0, 26),
		TextSize = 20,
		Text = "",
		TextStrokeTransparency = 0.3,
	})

	-- Scoreboard --------------------------------------------------------------------------
	scoreboard = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(900, 470),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.12,
		Visible = false,
		ZIndex = 20,
	}, { corner(8), stroke(Palette.DarkBrass, 2) })
	for i, team in { Match.Attackers, Match.Defenders } do
		local faction = (Match.Factions :: any)[team]
		local column = new("Frame", {
			Parent = scoreboard,
			Position = UDim2.new((i - 1) * 0.5, 12, 0, 12),
			Size = UDim2.new(0.5, -24, 1, -24),
			BackgroundTransparency = 1,
			ZIndex = 20,
		})
		label({
			Parent = column,
			Name = "Header",
			Size = UDim2.new(1, 0, 0, 30),
			Font = TITLE_FONT,
			TextSize = 26,
			Text = faction.displayName,
			TextColor3 = factionColor(team),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 20,
		})
		local header = new("Frame", {
			Parent = column,
			Position = UDim2.fromOffset(0, 32),
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
			ZIndex = 20,
		})
		fillRow(header, { "NAME", "CLASS", "K", "D", "SCORE" }, Palette.Stone, NUMBER_FONT)
		local rows = new("Frame", {
			Parent = column,
			Name = "Rows",
			Position = UDim2.fromOffset(0, 54),
			Size = UDim2.new(1, 0, 1, -54),
			BackgroundTransparency = 1,
			ZIndex = 20,
		})
		new(
			"UIListLayout",
			{ Parent = rows, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }
		)
		scoreColumns[team] = rows
	end

	-- Deploy screen -----------------------------------------------------------------------
	deployScreen = new("Frame", {
		Parent = gui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(14, 12, 16),
		BackgroundTransparency = 0.35,
		Visible = false,
		ZIndex = 10,
	})
	new("UIGradient", {
		Parent = deployScreen,
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 0.1),
		}),
	})
	deployFaction = label({
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 150),
		Size = UDim2.fromOffset(900, 52),
		Font = TITLE_FONT,
		TextSize = 48,
		Text = "",
		TextStrokeTransparency = 0.2,
	})
	deployPhase = label({
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 204),
		Size = UDim2.fromOffset(900, 26),
		TextSize = 20,
		Text = "",
	})
	local cards = new("Frame", {
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -150),
		Size = UDim2.fromOffset(4 * 226 - 16, 230),
		BackgroundTransparency = 1,
	})
	for i, classId in Classes.Order do
		classCards[classId] = buildClassCard(cards, classId, i)
	end
	deployInfo = label({
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -118),
		Size = UDim2.fromOffset(900, 24),
		TextSize = 18,
		Text = "",
		TextColor3 = Palette.Stone,
	})
	deployButton = new("TextButton", {
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -50),
		Size = UDim2.fromOffset(320, 58),
		BackgroundColor3 = Palette.DarkBrass,
		AutoButtonColor = true,
		Font = TITLE_FONT,
		TextSize = 32,
		TextColor3 = Palette.Parchment,
		Text = "DEPLOY",
	}, { corner(8), stroke(Palette.Brass, 2) })
	deployButton.Activated:Connect(function()
		MatchController:Deploy()
	end)

	resultsPanel = new("Frame", {
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(700, 260),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.15,
		Visible = false,
	}, { corner(10), stroke(Palette.Brass, 2) })
	resultsTitle = label({
		Parent = resultsPanel,
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 60),
		Font = TITLE_FONT,
		TextSize = 54,
		Text = "",
	})
	resultsSub = label({
		Parent = resultsPanel,
		Position = UDim2.fromOffset(0, 80),
		Size = UDim2.new(1, 0, 0, 26),
		TextSize = 20,
		Text = "",
	})
	resultsStats = label({
		Parent = resultsPanel,
		Position = UDim2.fromOffset(30, 120),
		Size = UDim2.new(1, -60, 0, 120),
		TextSize = 18,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
	})

	-- Vote ------------------------------------------------------------------------------------
	votePanel = new("Frame", {
		Parent = deployScreen,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(4 * 236 - 16, 300),
		BackgroundTransparency = 1,
		Visible = false,
	})
	label({
		Parent = votePanel,
		Size = UDim2.new(1, 0, 0, 40),
		Font = TITLE_FONT,
		TextSize = 36,
		Text = "CHOOSE THE NEXT BATTLE",
		TextColor3 = Palette.Brass,
		TextStrokeTransparency = 0.3,
	})
	for i = 1, 4 do
		local card = new("TextButton", {
			Parent = votePanel,
			Name = `Vote{i}`,
			Position = UDim2.fromOffset((i - 1) * 236, 56),
			Size = UDim2.fromOffset(220, 220),
			BackgroundColor3 = INK,
			BackgroundTransparency = 0.15,
			AutoButtonColor = false,
			Text = "",
			Visible = false,
		}, { corner(8), stroke(Palette.DarkBrass, 2) })
		label({
			Parent = card,
			Name = "Mode",
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.new(1, -24, 0, 32),
			Font = TITLE_FONT,
			TextSize = 28,
			TextColor3 = Palette.Brass,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
		})
		label({
			Parent = card,
			Name = "Map",
			Position = UDim2.fromOffset(12, 46),
			Size = UDim2.new(1, -24, 0, 20),
			Font = NUMBER_FONT,
			TextSize = 15,
			TextColor3 = Palette.Parchment,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
		})
		label({
			Parent = card,
			Name = "Blurb",
			Position = UDim2.fromOffset(12, 74),
			Size = UDim2.new(1, -24, 0, 100),
			TextSize = 14,
			TextWrapped = true,
			TextColor3 = Palette.Stone,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = "",
		})
		label({
			Parent = card,
			Name = "Votes",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -10),
			Size = UDim2.new(1, -24, 0, 24),
			Font = NUMBER_FONT,
			TextSize = 18,
			TextColor3 = Palette.Glow,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
		})
		label({
			Parent = card,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -10, 1, -10),
			Size = UDim2.fromOffset(30, 24),
			Font = NUMBER_FONT,
			TextSize = 16,
			Text = tostring(i),
			TextColor3 = Palette.Stone,
		})
		card.Activated:Connect(function()
			remotes.CastVote:FireServer(i)
			player:SetAttribute("VotedLocal", i)
		end)
		voteCards[i] = card
	end
end

-- Objective badges and world markers --------------------------------------------------------

local function ensureObjective(entry: Instance)
	local id = entry.Name
	if badges[id] then
		return
	end
	local frame = new("Frame", {
		Parent = badgeRow,
		Name = id,
		Size = UDim2.fromOffset(120, 50),
		BackgroundTransparency = 1,
	})
	local box = new("Frame", {
		Parent = frame,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.15,
		ClipsDescendants = true,
	}, { corner(6), stroke(Palette.DarkBrass, 2) })
	local fill = new("Frame", {
		Parent = box,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Palette.Dominion,
		BorderSizePixel = 0,
	})
	local letter = label({
		Parent = box,
		Size = UDim2.fromScale(1, 1),
		Font = NUMBER_FONT,
		TextSize = 22,
		Text = id,
		ZIndex = 2,
	})
	local name = label({
		Parent = frame,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 12,
		Text = string.upper((entry:GetAttribute("Name") :: string?) or id),
	})
	letter.Text = (entry:GetAttribute("Letter") :: string?) or id
	badges[id] = { frame = frame, fill = fill, letter = letter, name = name }

	-- World marker: a letter and progress bar that shows through walls.
	local attachment = Instance.new("Attachment")
	attachment.Name = `Objective_{id}`
	attachment.WorldPosition = ((entry:GetAttribute("Position") :: Vector3?) or Vector3.zero)
		+ Vector3.new(0, 9, 0)
	attachment.Parent = workspace.Terrain
	local billboard = new("BillboardGui", {
		Parent = gui,
		Adornee = attachment,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(70, 64),
		LightInfluence = 0,
		MaxDistance = 2000,
		ResetOnSpawn = false,
	})
	local diamond = new("Frame", {
		Parent = billboard,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		Rotation = 45,
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.2,
	}, { stroke(Palette.Brass, 2) })
	label({
		Parent = billboard,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 3),
		Size = UDim2.fromOffset(30, 24),
		Font = NUMBER_FONT,
		TextSize = 18,
		Text = (entry:GetAttribute("Letter") :: string?) or id,
		ZIndex = 2,
	})
	local _ = diamond
	local distanceLabel = label({
		Parent = billboard,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 12,
		Font = NUMBER_FONT,
		Text = "",
	})
	local barBack = new("Frame", {
		Parent = billboard,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.fromOffset(50, 6),
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
	})
	local barFill = new("Frame", {
		Parent = barBack,
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Palette.Dominion,
		BorderSizePixel = 0,
	})
	markers[id] = { gui = billboard, attachment = attachment, label = distanceLabel, fill = barFill }
end

local STATUS_COLORS: { [string]: Color3 } = {
	Attacking = Palette.Dominion,
	Contested = Palette.Parchment,
	Recovering = Palette.Concord,
	Held = Palette.DarkBrass,
	Neutral = Palette.Stone,
}

local function statusColor(status: string): Color3
	local holder = string.match(status, "^Held:(.+)$")
	if holder then
		return factionColor(holder)
	end
	return STATUS_COLORS[status] or Palette.DarkBrass
end

-- The word on an objective's world marker, from your side's point of view.
local function markerVerb(kind: string, status: string): string
	if status == "Contested" then
		return "CONTESTED"
	end
	if kind == "Hill" then
		local holder = string.match(status, "^Held:(.+)$")
		return if holder == myTeam() then "HOLDING" elseif holder then "TAKE" else "CAPTURE"
	elseif kind == "Payload" then
		if attacking() then
			return if status == "Attacking" then "PUSHING" else "PUSH"
		end
		return if status == "Attacking" then "STOP IT" else "HOLD"
	end
	if attacking() then
		return if status == "Attacking" then "TAKING" else "ATTACK"
	end
	return if status == "Attacking" then "LOSING" else "DEFEND"
end

local function updateObjectives()
	local folder = matchState:WaitForChild("Objectives") :: Folder
	for id, badge in badges do
		if not folder:FindFirstChild(id) then
			badge.frame:Destroy()
			markers[id].gui:Destroy()
			markers[id].attachment:Destroy()
			badges[id] = nil
			markers[id] = nil
		end
	end
	local phase = (matchState:GetAttribute("Phase") :: number?) or 1
	local battle = stateName() == "Battle"
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local cameraPosition = workspace.CurrentCamera.CFrame.Position
	local from = if root and root:IsA("BasePart") then root.Position else cameraPosition
	for _, entry in folder:GetChildren() do
		ensureObjective(entry)
		local id = entry.Name
		local badge = badges[id]
		local marker = markers[id]
		local shown = entry:GetAttribute("Shown")
		local inPhase = if shown ~= nil then shown == true else entry:GetAttribute("Phase") == phase
		local active = entry:GetAttribute("Active")
		local status = (entry:GetAttribute("Status") :: string?) or "Locked"
		local kind = (entry:GetAttribute("Kind") :: string?) or "Capture"
		local live = entry:GetAttribute("Position") :: Vector3?
		if live then
			marker.attachment.WorldPosition = live + Vector3.new(0, if kind == "Payload" then 12 else 9, 0)
		end
		local progress = (entry:GetAttribute("Progress") :: number?) or 0
		badge.frame.Visible = inPhase
		badge.fill.Size = UDim2.fromScale(1, progress)
		local done = status == "Done"
		badge.letter.TextColor3 = if done then Palette.Stone else Palette.Parchment
		local box = badge.letter.Parent
		local edge = box and box:FindFirstChildOfClass("UIStroke")
		if edge then
			edge.Color = statusColor(status)
			edge.Thickness = if status == "Contested" or status == "Attacking" then 3 else 2
		end
		marker.gui.Enabled = battle and (if active ~= nil then active == true else inPhase) and not done
		marker.fill.Size = UDim2.fromScale(progress, 1)
		local position = marker.attachment.WorldPosition
		local distance = math.floor((position - from).Magnitude + 0.5)
		marker.label.Text = `{markerVerb(kind, status)}  {distance}m`
		marker.label.TextColor3 = statusColor(status)
	end
end

-- Name tags over teammates ------------------------------------------------------------------

local function soldierModels(): { Model }
	local list: { Model } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other.Character then
			table.insert(list, other.Character)
		end
	end
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		for _, model in bots:GetChildren() do
			if model:IsA("Model") then
				table.insert(list, model)
			end
		end
	end
	return list
end

local function updateTags()
	local mine = myTeam()
	local seen: { [Model]: boolean } = {}
	for _, model in soldierModels() do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local head = model:FindFirstChild("Head")
		if
			model:GetAttribute("Team") == mine
			and humanoid
			and humanoid.Health > 0
			and head
			and head:IsA("BasePart")
		then
			seen[model] = true
			if not tags[model] then
				local tag = new("BillboardGui", {
					Parent = tagFolder,
					Adornee = head,
					AlwaysOnTop = true,
					Size = UDim2.fromOffset(160, 30),
					StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0),
					MaxDistance = 220,
					LightInfluence = 0,
				})
				label({
					Parent = tag,
					Size = UDim2.new(1, 0, 0, 16),
					TextSize = 13,
					Font = NUMBER_FONT,
					Text = (model:GetAttribute("SoldierName") :: string?) or model.Name,
					TextColor3 = factionColor(mine),
					TextStrokeTransparency = 0.3,
				})
				new("Frame", {
					Parent = tag,
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 17),
					Size = UDim2.fromOffset(8, 8),
					Rotation = 45,
					BackgroundColor3 = factionColor(mine),
					BorderSizePixel = 0,
				})
				tags[model] = tag
			end
		end
	end
	for model, tag in tags do
		if not seen[model] then
			tag:Destroy()
			tags[model] = nil
		end
	end
end

-- Popups, feed, banner ----------------------------------------------------------------------

local function fadeOut(instance: GuiObject, delaySeconds: number, seconds: number)
	task.delay(delaySeconds, function()
		if not instance.Parent then
			return
		end
		for _, item in instance:GetDescendants() do
			if item:IsA("TextLabel") then
				TweenService
					:Create(
						item,
						TweenInfo.new(seconds),
						{ TextTransparency = 1, TextStrokeTransparency = 1 }
					)
					:Play()
			end
		end
		if instance:IsA("TextLabel") then
			TweenService
				:Create(
					instance,
					TweenInfo.new(seconds),
					{ TextTransparency = 1, TextStrokeTransparency = 1 }
				)
				:Play()
		end
		task.wait(seconds)
		instance:Destroy()
	end)
end

local popupOrder = 0
local function popup(amount: number, reason: string)
	popupOrder += 1
	local text = label({
		Parent = popupColumn,
		LayoutOrder = popupOrder,
		Size = UDim2.new(1, 0, 0, 22),
		Font = NUMBER_FONT,
		TextSize = 17,
		TextColor3 = Palette.Glow,
		TextStrokeTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = `+{amount}  {string.upper(REASON_TEXT[reason] or reason)}`,
	})
	fadeOut(text, 1.6, 0.5)
	local items = popupColumn:GetChildren()
	local count = 0
	for _, item in items do
		if item:IsA("TextLabel") then
			count += 1
		end
	end
	if count > 5 then
		for _, item in items do
			if item:IsA("TextLabel") then
				item:Destroy()
				break
			end
		end
	end
end

local feedOrder = 0
local function feed(killer: string, killerTeam: string, victim: string, victimTeam: string, weapon: string)
	feedOrder += 1
	local row = new("Frame", {
		Parent = feedColumn,
		LayoutOrder = feedOrder,
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
	})
	local victimText = if victim ~= "" then victim else "?"
	local middle = if weapon ~= "" then `  [{weapon}]  ` else "  ·  "
	local text = if killer ~= ""
		then `<font color="#{factionColor(killerTeam):ToHex()}">{killer}</font>{middle}<font color="#{factionColor(
			victimTeam
		):ToHex()}">{victimText}</font>`
		else `<font color="#{factionColor(victimTeam):ToHex()}">{victimText}</font>  went down`
	label({
		Parent = row,
		Size = UDim2.fromScale(1, 1),
		RichText = true,
		TextSize = 15,
		Font = NUMBER_FONT,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextStrokeTransparency = 0.4,
		Text = text,
	})
	fadeOut(row, FEED_SECONDS, 0.6)
	local rows = {}
	for _, item in feedColumn:GetChildren() do
		if item:IsA("Frame") then
			table.insert(rows, item)
		end
	end
	if #rows > FEED_LINES then
		table.sort(rows, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		rows[1]:Destroy()
	end
end

local function showBanner(kind: string, title: string, subtitle: string)
	bannerToken += 1
	local token = bannerToken
	bannerTitle.Text = title
	bannerSub.Text = subtitle
	bannerTitle.TextColor3 = if kind == "Overtime" then Palette.Health else Palette.Brass
	bannerTitle.TextTransparency = 0
	bannerSub.TextTransparency = 0
	banner.Visible = true
	task.delay(4, function()
		if bannerToken == token then
			banner.Visible = false
		end
	end)
end

-- Scoreboard --------------------------------------------------------------------------------

local function refreshScoreboard()
	local roster = matchState:FindFirstChild("Roster")
	if not roster then
		return
	end
	for team, rows in scoreColumns do
		-- Headers follow the mode: sides in Breakthrough and Payload, scores in symmetric modes,
		-- one co-op column in Last Bastion.
		local column = rows.Parent :: Frame
		local header = column:FindFirstChild("Header") :: TextLabel?
		local faction = (Match.Factions :: any)[team]
		column.Visible = not pve() or team == myTeam()
		column.Position = if pve()
			then UDim2.new(0.25, 12, 0, 12)
			else UDim2.new(if team == Match.Attackers then 0 else 0.5, 12, 0, 12)
		if header then
			local score = matchState:GetAttribute(`Score_{team}`)
			header.Text = if pve()
				then `{string.upper((matchState:GetAttribute("ModeName") :: string?) or "")}  ·  {(matchState:GetAttribute(
					"MapName"
				) :: string?) or ""}`
				elseif symmetric() then `{faction.displayName}  ·  {score or 0}`
				else `{faction.displayName}  ·  {if team == Match.Attackers
					then "Attacking"
					else "Defending"}`
		end
		for _, child in rows:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local entries = {}
		for _, entry in roster:GetChildren() do
			if entry:GetAttribute("Team") == team then
				table.insert(entries, entry)
			end
		end
		table.sort(entries, function(a, b)
			return ((a:GetAttribute("Score") :: number?) or 0) > ((b:GetAttribute("Score") :: number?) or 0)
		end)
		for i, entry in entries do
			local isMe = entry:GetAttribute("UserId") == player.UserId
			local class = (Classes.ById :: any)[entry:GetAttribute("Class") or ""]
			local name = (entry:GetAttribute("Name") :: string?) or "?"
			if entry:GetAttribute("IsBot") then
				name ..= " (bot)"
			end
			local row = new("Frame", {
				Parent = rows,
				LayoutOrder = i,
				Size = UDim2.new(1, 0, 0, 22),
				BackgroundTransparency = if isMe then 0.6 else 1,
				BackgroundColor3 = Palette.DarkBrass,
				BorderSizePixel = 0,
				ZIndex = 20,
			})
			fillRow(row, {
				name,
				if class then class.displayName else "",
				tostring((entry:GetAttribute("Kills") :: number?) or 0),
				tostring((entry:GetAttribute("Deaths") :: number?) or 0),
				tostring((entry:GetAttribute("Score") :: number?) or 0),
			}, Palette.Parchment, if isMe then NUMBER_FONT else BODY_FONT)
		end
	end
end

-- Deploy screen -----------------------------------------------------------------------------

function MatchController.ChooseClass(_self: Self, classId: string)
	remotes.ChooseClass:FireServer(classId)
	player:SetAttribute("ChosenClassLocal", classId)
end

function MatchController.Deploy(_self: Self)
	remotes.Deploy:FireServer()
end

local function chosenClass(): string
	return player:GetAttribute("ChosenClassLocal") :: string?
		or (player:GetAttribute("ChosenClass") :: string?)
		or Classes.Default
end

local function setDeployVisible(visible: boolean)
	if deployShown == visible then
		return
	end
	deployShown = visible
	deployScreen.Visible = visible
	controllers.CameraController.cursorFree = visible
	if visible then
		ContextActionService:BindActionAtPriority(
			"DeployKeys",
			function(_, state, input: InputObject)
				if state ~= Enum.UserInputState.Begin then
					return Enum.ContextActionResult.Pass
				end
				local keys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
				local index = table.find(keys, input.KeyCode)
				if index and stateName() == "Vote" then
					remotes.CastVote:FireServer(index)
					player:SetAttribute("VotedLocal", index)
				elseif index then
					MatchController:ChooseClass(Classes.Order[index])
				elseif input.KeyCode == Enum.KeyCode.DPadLeft or input.KeyCode == Enum.KeyCode.DPadRight then
					local current = table.find(Classes.Order, chosenClass()) or 1
					local step = if input.KeyCode == Enum.KeyCode.DPadLeft then -1 else 1
					MatchController:ChooseClass(Classes.Order[(current - 1 + step) % #Classes.Order + 1])
				else
					MatchController:Deploy()
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.One,
			Enum.KeyCode.Two,
			Enum.KeyCode.Three,
			Enum.KeyCode.Four,
			Enum.KeyCode.Space,
			Enum.KeyCode.Return,
			Enum.KeyCode.ButtonA,
			Enum.KeyCode.DPadLeft,
			Enum.KeyCode.DPadRight
		)
	else
		ContextActionService:UnbindAction("DeployKeys")
	end
end

local function updateDeploy()
	local state = stateName()
	local alive = aliveCharacter() ~= nil
	local deployed = player:GetAttribute("Deployed") == true
	local show = state == "Ended"
		or state == "Vote"
		or (not deployed and not alive and (diedAt == 0 or os.clock() - diedAt >= DEATH_CAM_SECONDS))
		or state == "Intermission"
	setDeployVisible(show)
	if not show then
		return
	end
	local endsAt = (matchState:GetAttribute("EndsAt") :: number?) or 0

	-- The vote between matches.
	local voting = state == "Vote"
	votePanel.Visible = voting
	if voting then
		resultsPanel.Visible = false
		deployButton.Visible = false
		for _, card in classCards do
			card.Visible = false
		end
		deployFaction.Text = "NEXT BATTLE"
		deployFaction.TextColor3 = Palette.Brass
		deployPhase.Text = `Vote closes in {clockString(endsAt - serverNow())}`
		deployInfo.Text = "Click a card or press 1 to 4 to vote."
		local mine = player:GetAttribute("VotedLocal") or player:GetAttribute("VotedFor")
		local folder = matchState:FindFirstChild("Vote")
		for i, card in voteCards do
			local option = folder and folder:FindFirstChild(`Option{i}`)
			card.Visible = option ~= nil
			if option then
				local function setText(name: string, text: string)
					local child = card:FindFirstChild(name)
					if child and child:IsA("TextLabel") then
						child.Text = text
					end
				end
				local votes = (option:GetAttribute("Votes") :: number?) or 0
				setText("Mode", (option:GetAttribute("ModeName") :: string?) or "")
				setText("Map", string.upper((option:GetAttribute("MapName") :: string?) or ""))
				setText("Blurb", (option:GetAttribute("Blurb") :: string?) or "")
				setText("Votes", `{votes} {if votes == 1 then "vote" else "votes"}`)
				local edge = card:FindFirstChildOfClass("UIStroke")
				local picked = mine == i
				if edge then
					edge.Color = if picked then Palette.Glow else Palette.DarkBrass
					edge.Thickness = if picked then 3 else 2
				end
				card.BackgroundTransparency = if picked then 0.02 else 0.2
			end
		end
		return
	end
	player:SetAttribute("VotedLocal", nil)

	local team = myTeam()
	local faction = (Match.Factions :: any)[team]
	local modeName = (matchState:GetAttribute("ModeName") :: string?) or ""
	local mapName = (matchState:GetAttribute("MapName") :: string?) or ""
	if pve() then
		deployFaction.Text = string.upper(modeName)
		deployFaction.TextColor3 = Palette.Brass
	else
		deployFaction.Text = if not faction
			then ""
			elseif symmetric() then string.upper(faction.displayName)
			else `{string.upper(faction.displayName)}  ·  {if attacking()
				then "ATTACKING"
				else "DEFENDING"}`
		deployFaction.TextColor3 = factionColor(team)
	end
	local phase = (matchState:GetAttribute("Phase") :: number?) or 1
	local count = (matchState:GetAttribute("PhaseCount") :: number?) or 3
	deployPhase.Text = if matchState:GetAttribute("Mode") == "Breakthrough"
		then `{mapName}  ·  Phase {phase} of {count}: {(matchState:GetAttribute("PhaseName") :: string?) or ""}`
		else `{modeName}  ·  {mapName}`

	local chosen = chosenClass()
	for id, card in classCards do
		local edge = card:FindFirstChildOfClass("UIStroke")
		local selected = id == chosen
		if edge then
			edge.Color = if selected then Palette.Glow else Palette.DarkBrass
			edge.Thickness = if selected then 3 else 2
		end
		card.BackgroundTransparency = if selected then 0.02 else 0.2
	end

	local ended = state == "Ended"
	resultsPanel.Visible = ended
	for _, card in classCards do
		card.Visible = not ended and not pve()
	end
	if ended then
		local winner = (matchState:GetAttribute("Winner") :: string?) or ""
		local title = (matchState:GetAttribute("ResultTitle") :: string?) or ""
		local subtitle = (matchState:GetAttribute("ResultSubtitle") :: string?) or ""
		local me = (matchState:FindFirstChild("Roster") :: Folder):FindFirstChild(`Player_{player.UserId}`)
		local kills = if me then me:GetAttribute("Kills") else 0
		local deaths = if me then me:GetAttribute("Deaths") else 0
		local score = if me then me:GetAttribute("Score") else 0
		local next = `Next vote in {clockString(endsAt - serverNow())}. Press Tab to see the scoreboard.`
		if pve() then
			resultsTitle.Text = string.upper(if title ~= "" then title else "Game over")
			resultsTitle.TextColor3 = Palette.Health
			resultsSub.Text = subtitle
			resultsStats.Text = `Your stand: {kills} giants felled, {score} points.\n\n{next}`
		else
			local won = winner == team
			resultsTitle.Text = if winner == "" then "DRAW" elseif won then "VICTORY" else "DEFEAT"
			resultsTitle.TextColor3 = if winner == ""
				then Palette.Parchment
				elseif won then Palette.Brass
				else Palette.Health
			local winFaction = (Match.Factions :: any)[winner]
			resultsSub.Text = if subtitle ~= "" and title ~= ""
				then `{title}  ·  {subtitle}`
				elseif winFaction then `The {winFaction.displayName} win the battle`
				else subtitle
			resultsStats.Text = `Your battle: {kills} eliminations, {deaths} deaths, {score} score.\n\n{next}`
		end
		deployButton.Visible = false
		deployInfo.Text = ""
		return
	end

	deployButton.Visible = true
	local killedBy = (player:GetAttribute("KilledBy") :: string?) or ""
	if pve() then
		-- Last Bastion: everyone deploys together; the fallen return at the next round.
		deployButton.BackgroundColor3 = INK
		if state == "Intermission" then
			deployButton.Text = `HOLD THE LINE IN {clockString(endsAt - serverNow())}`
			deployInfo.Text =
				"Co-op survival. Earn points, open gates, light the Boiler to power your Skyhook Rig."
		else
			deployButton.Text = "BACK NEXT ROUND"
			deployInfo.Text =
				"You bled out. You'll return at the start of the next round with a pistol and sabres."
		end
		return
	end
	if state == "Intermission" then
		deployButton.Text = `BATTLE IN {clockString(endsAt - serverNow())}`
		deployButton.BackgroundColor3 = INK
		deployInfo.Text =
			"Pick a class (click a card or press 1 to 4). Everyone deploys when the battle starts."
	else
		local readyAt = (player:GetAttribute("DeployReadyAt") :: number?) or 0
		local wait = readyAt - serverNow()
		if wait > 0 then
			deployButton.Text = `DEPLOY IN {math.ceil(wait)}`
			deployButton.BackgroundColor3 = INK
		else
			deployButton.Text = "DEPLOY"
			deployButton.BackgroundColor3 = Palette.DarkBrass
		end
		deployInfo.Text = if killedBy ~= ""
			then `Taken down by {killedBy}. Pick a class, then deploy (Space).`
			else "Pick a class, then deploy (Space)."
	end
end

-- Overview camera while you wait to deploy: a slow orbit high over the yards.
local function overviewCamera(dt: number)
	if aliveCharacter() then
		return
	end
	panAngle += dt * 0.03
	local center = (matchState:GetAttribute("OverviewCenter") :: Vector3?) or Vector3.zero
	local radius = (matchState:GetAttribute("OverviewRadius") :: number?) or 260
	local height = (matchState:GetAttribute("OverviewHeight") :: number?) or 150
	if matchState:GetAttribute("Mode") == "Breakthrough" then
		center += Vector3.new(0, 0, if attacking() then 120 else -120)
	end
	local offset = Vector3.new(math.sin(panAngle) * radius, height, math.cos(panAngle) * radius)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 60
	camera.CFrame = CFrame.lookAt(center + offset, center)
end

-- Top bar -----------------------------------------------------------------------------------

local function updateBar()
	local state = stateName()
	local endsAt = (matchState:GetAttribute("EndsAt") :: number?) or 0
	local overtime = matchState:GetAttribute("Overtime") == true
	local phase = (matchState:GetAttribute("Phase") :: number?) or 1
	local count = (matchState:GetAttribute("PhaseCount") :: number?) or 3
	objectiveBar.Visible = state == "Battle" and not pve()
	if overtime then
		clockText.Text = "OVERTIME"
		clockText.TextColor3 = Palette.Health
	else
		local left = endsAt - serverNow()
		clockText.Text = clockString(left)
		clockText.TextColor3 = if left < 30 then Palette.Health else Palette.Parchment
	end
	local headline = matchState:GetAttribute("Headline") :: string?
	phaseText.Text = headline
		or `PHASE {phase}/{count}  ·  {string.upper((matchState:GetAttribute("PhaseName") :: string?) or "")}`
	roleText.Text = if symmetric() then "" elseif attacking() then "ATTACK" else "DEFEND"
	roleText.TextColor3 = factionColor(myTeam())
	-- Team scores either side of the clock (King of the Hill, Team Deathmatch).
	local mine = matchState:GetAttribute(`Score_{myTeam()}`) :: number?
	local theirs = matchState:GetAttribute(`Score_{enemyTeam()}`) :: number?
	myScoreText.Text = if mine then tostring(mine) else ""
	myScoreText.TextColor3 = factionColor(myTeam())
	enemyScoreText.Text = if theirs then tostring(theirs) else ""
	enemyScoreText.TextColor3 = factionColor(enemyTeam())
	local bp = (player:GetAttribute("BattlePoints") :: number?) or 0
	bpText.Text = `BATTLE POINTS  {bp}`
	bpText.Visible = state == "Battle" and not pve()
end

-- Lifecycle ---------------------------------------------------------------------------------

function MatchController.Init(_self: Self, all: { [string]: any })
	controllers = all
	for _, name in { "ChooseClass", "Deploy", "CastVote" } do
		remotes[name] = Net.event(name)
	end
	matchState = ReplicatedStorage:WaitForChild("MatchState") :: Folder
	build()
end

function MatchController.Start(_self: Self)
	Net.event("BattlePointsChanged").OnClientEvent:Connect(function(amount: number, reason: string)
		popup(amount, reason)
	end)
	Net.event("KillFeed").OnClientEvent:Connect(feed)
	Net.event("MatchEvent").OnClientEvent:Connect(showBanner)

	ContextActionService:BindAction("Scoreboard", function(_, state)
		scoreboard.Visible = state == Enum.UserInputState.Begin
		if scoreboard.Visible then
			refreshScoreboard()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Tab, Enum.KeyCode.ButtonSelect)

	player.CharacterAdded:Connect(function(character: Model)
		diedAt = 0
		player:SetAttribute("ChosenClassLocal", nil)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				diedAt = os.clock()
			end)
		end
	end)

	RunService:BindToRenderStep("Nexus9Overview", Enum.RenderPriority.Camera.Value + 2, overviewCamera)

	local slow = 0
	RunService.RenderStepped:Connect(function(dt: number)
		updateBar()
		updateDeploy()
		slow += dt
		if slow >= 0.25 then
			slow = 0
			updateObjectives()
			updateTags()
			if scoreboard.Visible then
				refreshScoreboard()
			end
		end
	end)
end

return MatchController
