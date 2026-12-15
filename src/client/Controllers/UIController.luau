--!strict
-- UIController: the combat HUD. Crosshair and hit markers, health and Steam gauges, hook
-- lamps that light when a surface is in range, ammo, the Colossus health bar, short notices,
-- and a controls card (H to hide). Match UI (deploy screen, objectives, scoreboard) lives in
-- MatchController.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Palette = require(ReplicatedStorage.Shared.Palette)

local player = Players.LocalPlayer
local GIANT_BAR_RANGE = 260

local TITLE_FONT = Enum.Font.Antique
local BODY_FONT = Enum.Font.GothamMedium
local NUMBER_FONT = Enum.Font.GothamBold
local INK = Color3.fromRGB(24, 20, 18)

local CORE_SPOT_NAMES: { [string]: string } = {
	Neck = "back of the neck",
	Chest = "chest",
	LeftShoulder = "left shoulder",
	RightShoulder = "right shoulder",
	LowerBack = "lower back",
}

local CONTROLS = {
	"WASD  move (any direction)    Mouse  look",
	"Left click  fire    Right click  aim",
	"1 Primary  2 Pistol  3 Blast Pikes  4 Sabres",
	"Mouse wheel  switch    F  sabre slash",
	"Shift  sprint    C / Ctrl  crouch",
	"C while sprinting  slide (hold to dive)",
	"Space at a ledge  mantle (up to 14 studs)",
	"Hooked to a wall: W or Space climbs, S drops, A/D shimmy",
	"Q / E  left / right Skyhook",
	"Space (hold)  reel in and boost",
	"In the air: WASD steers with the camera",
	"   Shift  steam dash    C  dive down",
	"R  reload    Middle mouse  swap shoulder",
	"Tab  scoreboard    Left Alt  free the cursor",
	"H  hide this card",
}

type Bar = { frame: Frame, fill: Frame, label: TextLabel }

local UIController = {}

type Self = typeof(UIController)

local controllers: { [string]: any }
local gui: ScreenGui
local crosshair: Frame
local crosshairArms: { Frame } = {}
local hitMarker: Frame
local hitText: TextLabel
local notice: TextLabel
local ammoText: TextLabel
local weaponName: TextLabel
local slotBoxes: { TextLabel } = {}
local reloadText: TextLabel
local healthBar: Bar
local steamBar: Bar
local hookLamps: { [string]: TextLabel } = {}
local giantPanel: Frame
local giantBar: Bar
local giantInfo: TextLabel
local giantTitle: TextLabel
local help: Frame
local status: Frame
local ammoPanel: Frame
local crosshairKick = 0
local noticeToken = 0
local hitToken = 0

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
	local base = {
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

-- A brass-framed gauge with a label on the left.
local function bar(parent: Instance, title: string, position: UDim2, size: UDim2, color: Color3): Bar
	local frame = new("Frame", {
		Parent = parent,
		Position = position,
		Size = size,
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.25,
	}, { corner(4), stroke(Palette.DarkBrass, 2) })
	local fill = new("Frame", {
		Parent = frame,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	}, { corner(4) })
	local text = label({
		Parent = frame,
		Size = UDim2.new(1, -12, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = NUMBER_FONT,
		TextSize = 14,
		ZIndex = 2,
	})
	return { frame = frame, fill = fill, label = text }
end

local function setBar(b: Bar, fraction: number, text: string)
	b.fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	b.label.Text = text
end

local function build()
	gui = new("ScreenGui", {
		Name = "Nexus9Hud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Crosshair: four arms around a dot. The arms spread with the gun's spread.
	crosshair = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
	})
	new("Frame", {
		Parent = crosshair,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Palette.Parchment,
		BorderSizePixel = 0,
	}, { corner(2) })
	for i = 1, 4 do
		local horizontal = i <= 2
		crosshairArms[i] = new("Frame", {
			Parent = crosshair,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = if horizontal then UDim2.fromOffset(10, 2) else UDim2.fromOffset(2, 10),
			BackgroundColor3 = Palette.Parchment,
			BorderSizePixel = 0,
		})
	end

	hitMarker = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		BackgroundTransparency = 1,
		Visible = false,
	})
	for _, rotation in { 45, -45 } do
		new("Frame", {
			Parent = hitMarker,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(30, 3),
			Rotation = rotation,
			BackgroundColor3 = Palette.Parchment,
			BorderSizePixel = 0,
		})
	end
	hitText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 26),
		Size = UDim2.fromOffset(320, 28),
		Font = NUMBER_FONT,
		TextSize = 20,
		Text = "",
		TextStrokeTransparency = 0.3,
	})

	notice = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.fromOffset(420, 30),
		Font = TITLE_FONT,
		TextSize = 26,
		Text = "",
		TextStrokeTransparency = 0.3,
	})

	-- Bottom left: health, Steam and the two hook lamps.
	status = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.fromOffset(300, 92),
		BackgroundTransparency = 1,
	})
	healthBar = bar(status, "HEALTH", UDim2.fromOffset(0, 0), UDim2.fromOffset(300, 26), Palette.Health)
	steamBar = bar(status, "STEAM", UDim2.fromOffset(0, 34), UDim2.fromOffset(300, 22), Palette.Brass)
	for i, side in { "Left", "Right" } do
		hookLamps[side] = label({
			Parent = status,
			Position = UDim2.fromOffset((i - 1) * 52, 64),
			Size = UDim2.fromOffset(44, 26),
			BackgroundTransparency = 0.2,
			BackgroundColor3 = INK,
			Text = if side == "Left" then "Q" else "E",
			Font = NUMBER_FONT,
			TextSize = 16,
		})
		corner(4).Parent = hookLamps[side]
		stroke(Palette.DarkBrass, 2).Parent = hookLamps[side]
	end
	label({
		Parent = status,
		Position = UDim2.fromOffset(108, 64),
		Size = UDim2.fromOffset(190, 26),
		Text = "SKYHOOK RIG",
		Font = TITLE_FONT,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- Bottom right: ammo.
	ammoPanel = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(220, 80),
		BackgroundTransparency = 1,
	})
	ammoText = label({
		Parent = ammoPanel,
		Size = UDim2.new(1, 0, 0, 48),
		Font = NUMBER_FONT,
		TextSize = 42,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	weaponName = label({
		Parent = ammoPanel,
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 24),
		Font = TITLE_FONT,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		TextColor3 = Palette.Brass,
	})
	for i, id in Combat.Loadout do
		local box = label({
			Parent = ammoPanel,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -(#Combat.Loadout - i) * 34, 0, -34),
			Size = UDim2.fromOffset(30, 28),
			BackgroundTransparency = 0.2,
			BackgroundColor3 = INK,
			Text = tostring(i),
			Font = NUMBER_FONT,
			TextSize = 15,
		})
		box.Name = id
		corner(4).Parent = box
		stroke(Palette.DarkBrass, 2).Parent = box
		slotBoxes[i] = box
	end
	reloadText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 56),
		Size = UDim2.fromOffset(200, 24),
		Font = TITLE_FONT,
		TextSize = 22,
		Text = "Reloading",
		TextColor3 = Palette.Brass,
		Visible = false,
	})

	-- Top center: Colossus health.
	giantPanel = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 128), -- below the objective bar
		Size = UDim2.fromOffset(520, 70),
		BackgroundTransparency = 1,
		Visible = false,
	})
	giantTitle = label({
		Parent = giantPanel,
		Size = UDim2.new(1, 0, 0, 24),
		Font = TITLE_FONT,
		TextSize = 24,
		Text = "COLOSSUS",
		TextColor3 = Palette.Glow,
	})
	giantBar = bar(giantPanel, "", UDim2.fromOffset(0, 26), UDim2.new(1, 0, 0, 16), Palette.Glow)
	giantInfo = label({
		Parent = giantPanel,
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 15,
		Text = "",
	})

	-- Top left: controls card.
	help = new("Frame", {
		Parent = gui,
		Position = UDim2.fromOffset(24, 70),
		Size = UDim2.fromOffset(330, 40 + #CONTROLS * 20),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.25,
	}, { corner(6), stroke(Palette.DarkBrass, 2) })
	label({
		Parent = help,
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.new(1, -28, 0, 26),
		Font = TITLE_FONT,
		TextSize = 22,
		Text = "NEXUS 9 · BREAKTHROUGH",
		TextColor3 = Palette.Brass,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	for i, line in CONTROLS do
		label({
			Parent = help,
			Position = UDim2.fromOffset(14, 14 + i * 20),
			Size = UDim2.new(1, -28, 0, 20),
			TextSize = 14,
			Text = line,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
	end
end

function UIController.Notice(_self: Self, text: string)
	noticeToken += 1
	local token = noticeToken
	notice.Text = text
	notice.TextTransparency = 0
	task.delay(1.6, function()
		if noticeToken == token then
			TweenService:Create(notice, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
	end)
end

function UIController.SetAmmo(_self: Self, text: string, low: boolean)
	ammoText.Text = text
	ammoText.TextColor3 = if low then Palette.Health else Palette.Parchment
end

-- Highlights the slot of the weapon in hand and shows its name.
function UIController.SetWeapon(_self: Self, slot: number, name: string)
	weaponName.Text = string.upper(name)
	for i, box in slotBoxes do
		local active = i == slot
		box.BackgroundColor3 = if active then Palette.DarkBrass else INK
		box.TextColor3 = if active then Palette.Parchment else Palette.Stone
	end
end

-- Names the slot boxes after the loadout and hides the empty ones.
function UIController.SetSlots(_self: Self, loadout: { string })
	for i, box in slotBoxes do
		box.Name = loadout[i] or `Slot{i}`
		box.Visible = loadout[i] ~= nil
	end
end

function UIController.SetReloading(_self: Self, on: boolean)
	reloadText.Visible = on
end

function UIController.KickCrosshair(_self: Self)
	crosshairKick = math.min(crosshairKick + 6, 18)
end

-- Shows a hit marker. `kind` comes from CombatService, for example "Core", "BladeCore",
-- "Kill", "CoreShift:Chest" or "Crippled:LeftLeg".
function UIController.ShowHit(self: Self, kind: string, amount: number)
	hitToken += 1
	local token = hitToken
	local color = Palette.Parchment
	local text = `{amount}`
	local prefix = ""
	local core = kind
	for _, p in { "Blade", "Blast" } do
		if string.sub(kind, 1, #p) == p then
			prefix, core = p, string.sub(kind, #p + 1)
		end
	end
	if core == "Core" then
		color = Palette.Glow
		text = `BOILER CORE  {amount}`
	elseif core == "Head" then
		color = Palette.Brass
		text = `HEADSHOT  {amount}`
	elseif core == "Kill" then
		color = Palette.Health
		text = "DOWN"
	elseif core == "GiantDown" then
		color = Palette.Glow
		text = "GIANT DOWN"
		self:Notice("The giant falls!")
	elseif string.sub(core, 1, 10) == "CoreShift:" then
		color = Palette.Glow
		local spot = CORE_SPOT_NAMES[string.sub(core, 11)] or "somewhere new"
		text = `BOILER CORE  {amount}`
		self:Notice(`The core shifted to the {spot}!`)
	elseif string.sub(core, 1, 9) == "Crippled:" then
		self:Notice("Limb crippled! The Colossus slows down")
	end
	if prefix == "Blade" then
		text = `SABRE  {text}`
	elseif prefix == "Blast" then
		text = `PIKE  {text}`
	end
	for _, child in hitMarker:GetChildren() do
		if child:IsA("Frame") then
			child.BackgroundColor3 = color
		end
	end
	hitMarker.Visible = true
	hitText.Text = text
	hitText.TextColor3 = color
	hitText.TextTransparency = 0
	task.delay(0.12, function()
		if hitToken == token then
			hitMarker.Visible = false
		end
	end)
	task.delay(0.7, function()
		if hitToken == token then
			TweenService:Create(hitText, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
		end
	end)
end

-- The giant whose health bar to show: the nearest one, or in Last Bastion (where small giants
-- swarm) the nearest living boss.
local matchState: Instance? = nil

local function nearestGiant(root: BasePart): Model?
	local best: Model? = nil
	matchState = matchState or ReplicatedStorage:FindFirstChild("MatchState")
	local state = matchState
	local pveMode = state ~= nil and state:GetAttribute("Pve") == true
	local bestDistance = if pveMode then math.huge else GIANT_BAR_RANGE
	for _, giant in CollectionService:GetTagged("Colossus") do
		local wanted = not pveMode
			or (giant:GetAttribute("Boss") == true and ((giant:GetAttribute("Health") :: number?) or 0) > 0)
		if wanted and giant:IsA("Model") and giant.PrimaryPart then
			local distance = (giant:GetPivot().Position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = giant, distance
			end
		end
	end
	return best
end

local function update(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")

	-- Hide the combat HUD while you are not on the field (deploy screen, results).
	local onField = humanoid ~= nil and humanoid.Health > 0
	status.Visible = onField
	ammoPanel.Visible = onField
	if humanoid then
		setBar(healthBar, humanoid.Health / humanoid.MaxHealth, `HEALTH  {math.ceil(humanoid.Health)}`)
	end
	local steam, capacity = controllers.RigController:GetSteam()
	setBar(steamBar, steam / capacity, `STEAM  {math.floor(steam)}`)

	for side, lamp in hookLamps do
		local hooked = controllers.RigController:IsHooked(side)
		local inRange = controllers.RigController.inRange[side]
		lamp.BackgroundColor3 = if hooked then Palette.Glow elseif inRange then Palette.DarkBrass else INK
		lamp.TextColor3 = if hooked or inRange then Palette.Parchment else Palette.Stone
	end

	-- Crosshair arms sit further out with more spread, plus a little kick per shot.
	crosshairKick = math.max(0, crosshairKick - dt * 60)
	local gap = 6 + controllers.WeaponController:CurrentSpread() * 6 + crosshairKick
	crosshair.Visible = onField and not controllers.CameraController.cursorFree
	crosshairArms[1].Position = UDim2.fromOffset(-gap - 5, 0)
	crosshairArms[2].Position = UDim2.fromOffset(gap + 5, 0)
	crosshairArms[3].Position = UDim2.fromOffset(0, -gap - 5)
	crosshairArms[4].Position = UDim2.fromOffset(0, gap + 5)

	local giant = if root and root:IsA("BasePart") then nearestGiant(root) else nil
	giantPanel.Visible = giant ~= nil
	if giant then
		local health = (giant:GetAttribute("Health") :: number?) or 0
		local maxHealth = (giant:GetAttribute("MaxHealth") :: number?) or 1
		setBar(giantBar, health / maxHealth, "")
		local kindName = (giant:GetAttribute("DisplayName") :: string?) or "Colossus"
		local meters = (giant:GetAttribute("HeightMeters") :: number?) or 0
		giantTitle.Text = `{string.upper(kindName)}  ·  {meters} M`
		local spot = CORE_SPOT_NAMES[(giant:GetAttribute("CoreSpot") :: string?) or ""] or "?"
		local crippled = (giant:GetAttribute("Crippled") :: string?) or ""
		local info = if health <= 0
			then "Down. More will rise from the Aether Well."
			else `Boiler Core: {spot}   ·   {math.ceil(health)} / {math.ceil(maxHealth)}`
		if crippled ~= "" and health > 0 then
			info ..= `   ·   Crippled: {crippled}`
		end
		giantInfo.Text = info
	end
end

function UIController.Init(_self: Self, all: { [string]: any })
	controllers = all
	build()
end

function UIController.Start(_self: Self)
	ContextActionService:BindAction("ToggleHelp", function(_, state)
		if state == Enum.UserInputState.Begin then
			help.Visible = not help.Visible
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.H)
	RunService.RenderStepped:Connect(update)
end

return UIController
