--!strict
-- BastionController: the Last Bastion HUD.
--   Bottom left, above your health: the round number and how many giants are left.
--   Bottom right: your points (with +60 popups), your tonics and active power-ups.
--   Center: round banners, power-ups, gates opening, and short notices ("Not enough points").
--   Downed: a red edge, the bleed-out timer, and who can help.
-- It also rewrites station prompts for you (Buy or Ammo, Forge or Collect) and hides your own
-- revive prompt. Everything here reads MatchState.Bastion, your player attributes and the
-- BastionEvent remote; it's hidden in every other mode.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)

local player = Players.LocalPlayer
local Weapons: { [string]: any } = Combat.Weapons :: any
local Tonics: { [string]: any } = Bastion.Tonics :: any
local PowerUps: { [string]: any } = Bastion.PowerUps :: any

local TITLE_FONT = Enum.Font.Antique
local NUMBER_FONT = Enum.Font.GothamBold
local BODY_FONT = Enum.Font.GothamMedium
local INK = Color3.fromRGB(24, 20, 18)
local CHALK = Color3.fromRGB(196, 52, 40) -- the round tally

local BastionController = {}
type Self = typeof(BastionController)

local controllers: { [string]: any }
local matchState: Folder
local gui: ScreenGui
local roundText: TextLabel
local leftText: TextLabel
local phaseText: TextLabel
local pointsText: TextLabel
local popupColumn: Frame
local tonicRow: Frame
local powerRow: Frame
local bannerTitle: TextLabel
local bannerSub: TextLabel
local noticeTitle: TextLabel
local noticeSub: TextLabel
local feedColumn: Frame
local downedFrame: Frame
local downedText: TextLabel
local downedSub: TextLabel
local bannerToken = 0
local noticeToken = 0
local bleedAt = 0
local shownPrompts: { [ProximityPrompt]: boolean } = {}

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

local function label(props: { [string]: any }): TextLabel
	local base: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = BODY_FONT,
		TextColor3 = Palette.Parchment,
		TextStrokeTransparency = 0.4,
		TextSize = 16,
	}
	for key, value in props do
		base[key] = value
	end
	return new("TextLabel", base)
end

local function bastion(): Instance?
	return matchState:FindFirstChild("Bastion")
end

local function active(): boolean
	return matchState:GetAttribute("Pve") == true
		and matchState:GetAttribute("State") == "Battle"
		and bastion() ~= nil
end

local function clockString(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function myTonics(): { string }
	local text = (player:GetAttribute("Tonics") :: string?) or ""
	local list = {}
	for id in string.gmatch(text, "[^,]+") do
		table.insert(list, id)
	end
	return list
end

local function fade(instance: GuiObject, after: number)
	task.delay(after, function()
		if not instance.Parent then
			return
		end
		local goal = if instance:IsA("TextLabel")
			then { TextTransparency = 1, TextStrokeTransparency = 1 }
			else {}
		TweenService:Create(instance, TweenInfo.new(0.4), goal):Play()
		task.wait(0.45)
		instance:Destroy()
	end)
end

local function build()
	gui = new("ScreenGui", {
		Name = "Nexus9Bastion",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 4,
		Enabled = false,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Round tally, bottom left above health and Steam.
	roundText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -150),
		Size = UDim2.fromOffset(200, 70),
		Font = TITLE_FONT,
		TextSize = 72,
		TextColor3 = CHALK,
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	leftText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 26, 1, -126),
		Size = UDim2.fromOffset(300, 22),
		Font = NUMBER_FONT,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	phaseText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(500, 30),
		Font = TITLE_FONT,
		TextSize = 26,
		TextColor3 = Palette.Brass,
		Text = "",
	})

	-- Points, tonics and power-ups, bottom right above the ammo counter.
	pointsText = label({
		Parent = gui,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(260, 34),
		Font = NUMBER_FONT,
		TextSize = 28,
		TextColor3 = Palette.Glow,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	popupColumn = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -188),
		Size = UDim2.fromOffset(200, 120),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = popupColumn,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	tonicRow = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -290, 1, -150),
		Size = UDim2.fromOffset(200, 34),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = tonicRow,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	powerRow = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.fromOffset(420, 30),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = powerRow,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
	})

	-- Banner (rounds, power-ups) and notices.
	bannerTitle = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.24),
		Size = UDim2.fromOffset(800, 60),
		Font = TITLE_FONT,
		TextSize = 54,
		TextColor3 = Palette.Brass,
		TextStrokeTransparency = 0.2,
		Text = "",
	})
	bannerSub = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.24, 44),
		Size = UDim2.fromOffset(800, 26),
		TextSize = 20,
		Text = "",
	})
	noticeTitle = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.68),
		Size = UDim2.fromOffset(600, 28),
		Font = TITLE_FONT,
		TextSize = 26,
		Text = "",
	})
	noticeSub = label({
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.68, 30),
		Size = UDim2.fromOffset(600, 20),
		TextSize = 16,
		TextColor3 = Palette.Stone,
		Text = "",
	})
	feedColumn = new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 140),
		Size = UDim2.fromOffset(360, 120),
		BackgroundTransparency = 1,
	})
	new("UIListLayout", {
		Parent = feedColumn,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- Downed: a red edge and the bleed-out timer.
	downedFrame = new("Frame", {
		Parent = gui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(120, 10, 10),
		BackgroundTransparency = 0.55,
		Visible = false,
	})
	new("UIGradient", {
		Parent = downedFrame,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 1),
			NumberSequenceKeypoint.new(0.75, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
	})
	downedText = label({
		Parent = downedFrame,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(600, 50),
		Font = TITLE_FONT,
		TextSize = 44,
		TextColor3 = Palette.Health,
		Text = "",
	})
	downedSub = label({
		Parent = downedFrame,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.36, 52),
		Size = UDim2.fromOffset(600, 24),
		TextSize = 18,
		Text = "",
	})
end

local function banner(title: string, subtitle: string, color: Color3?, seconds: number?)
	bannerToken += 1
	local token = bannerToken
	bannerTitle.Text = title
	bannerTitle.TextColor3 = color or Palette.Brass
	bannerSub.Text = subtitle
	bannerTitle.TextTransparency = 0
	bannerSub.TextTransparency = 0
	task.delay(seconds or 3.5, function()
		if bannerToken == token then
			TweenService:Create(bannerTitle, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
			TweenService:Create(bannerSub, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end)
end

local function notice(title: string, subtitle: string)
	noticeToken += 1
	local token = noticeToken
	noticeTitle.Text = title
	noticeSub.Text = subtitle
	noticeTitle.TextTransparency = 0
	noticeSub.TextTransparency = 0
	task.delay(2.2, function()
		if noticeToken == token then
			TweenService:Create(noticeTitle, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			TweenService:Create(noticeSub, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
	end)
end

local feedOrder = 0
local function feedLine(text: string, color: Color3?)
	feedOrder += 1
	local line = label({
		Parent = feedColumn,
		LayoutOrder = feedOrder,
		Size = UDim2.new(1, 0, 0, 22),
		Font = NUMBER_FONT,
		TextSize = 15,
		TextColor3 = color or Palette.Parchment,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = text,
	})
	fade(line, 5)
end

local popupOrder = 0
local function popup(amount: number, reason: string)
	popupOrder += 1
	local spent = amount < 0
	local text = label({
		Parent = popupColumn,
		LayoutOrder = popupOrder,
		Size = UDim2.new(1, 0, 0, 20),
		Font = NUMBER_FONT,
		TextSize = 17,
		TextColor3 = if spent then Palette.Health else Palette.Glow,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = if spent then `{amount}` else `+{amount}`,
	})
	local _ = reason
	fade(text, 1.1)
	local count = 0
	for _, child in popupColumn:GetChildren() do
		if child:IsA("TextLabel") then
			count += 1
		end
	end
	if count > 6 then
		for _, child in popupColumn:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
end

-- Tonic bottles and power-up timers.
local function refreshTonics()
	for _, child in tonicRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i, id in myTonics() do
		local tonic = Tonics[id]
		if tonic then
			local chip = new("TextLabel", {
				Parent = tonicRow,
				LayoutOrder = i,
				Size = UDim2.fromOffset(30, 34),
				BackgroundColor3 = tonic.color,
				BackgroundTransparency = 0.1,
				Font = NUMBER_FONT,
				TextSize = 14,
				TextColor3 = INK,
				Text = string.sub(id, 1, 2),
			}, { new("UICorner", { CornerRadius = UDim.new(0, 6) }) })
			local _ = chip
		end
	end
end

local powerLabels: { [string]: TextLabel } = {}
local function refreshPowerUps(state: Instance)
	local now = workspace:GetServerTimeNow()
	for _, entry in { { "Deathblow", "DeathblowUntil" }, { "DoublePay", "DoublePayUntil" } } do
		local id, attribute = entry[1], entry[2]
		local left = ((state:GetAttribute(attribute) :: number?) or 0) - now
		local text = powerLabels[id]
		if left > 0 then
			if not text then
				text = label({
					Parent = powerRow,
					Size = UDim2.fromOffset(180, 28),
					Font = NUMBER_FONT,
					TextSize = 18,
					TextColor3 = PowerUps[id].color,
				})
				powerLabels[id] = text
			end
			text.Text = `{string.upper(PowerUps[id].displayName)}  {math.ceil(left)}`
		elseif text then
			text:Destroy()
			powerLabels[id] = nil
		end
	end
end

-- Station prompts, worded for you -------------------------------------------------------------------

local function owns(weaponId: string): string?
	local loadout = controllers.WeaponController:Loadout()
	if table.find(loadout, weaponId) then
		return weaponId
	end
	local forged = `{weaponId}Forged`
	if table.find(loadout, forged) then
		return forged
	end
	return nil
end

local function wordPrompt(prompt: ProximityPrompt)
	local weaponId = prompt:GetAttribute("WeaponId") :: string?
	if weaponId then
		local owned = owns(weaponId)
		local weapon = Weapons[weaponId]
		if owned and weapon and weapon.kind == "Gun" then
			local price = if owned ~= weaponId
				then prompt:GetAttribute("ForgedAmmoPrice")
				else prompt:GetAttribute("AmmoPrice")
			prompt.ActionText = `Ammo · {price}`
		elseif owned then
			prompt.ActionText = "Owned"
		else
			prompt.ActionText = `Buy · {prompt:GetAttribute("Price")}`
		end
		return
	end
	if prompt:GetAttribute("Revive") then
		local mine = prompt:GetAttribute("Owner") == player.UserId
		prompt.Enabled = not mine
		local fast = table.find(myTonics(), "SecondWind") ~= nil
		prompt.HoldDuration = if fast
			then Bastion.TonicEffects.secondWindReviveSeconds
			else Bastion.reviveSeconds
		return
	end
	local owner = prompt:GetAttribute("Owner")
	if owner ~= nil and owner ~= player.UserId then
		prompt.ActionText = "In use"
	end
end

-- Lifecycle -----------------------------------------------------------------------------------------

function BastionController.Init(_self: Self, all: { [string]: any })
	controllers = all
	matchState = ReplicatedStorage:WaitForChild("MatchState") :: Folder
	build()
end

function BastionController.Start(_self: Self)
	Net.event("BastionEvent").OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any)
		if kind == "Points" then
			popup(a, b)
		elseif kind == "Notice" then
			notice(a, b)
		elseif kind == "Announce" then
			banner(a, b, nil, 4)
		elseif kind == "Round" then
			local warden, boss = c == true, b == true
			banner(
				`ROUND {a}`,
				if warden
					then "The ground shakes. The Warden is coming."
					elseif boss then "A Ravager hunts with this wave."
					else "Hold the line.",
				CHALK,
				4
			)
		elseif kind == "RoundOver" then
			banner(
				`ROUND {a} SURVIVED`,
				`Next round in {Bastion.betweenRoundsSeconds} seconds. Rebuild, rearm.`,
				Palette.Parchment,
				4
			)
		elseif kind == "PowerUp" then
			local def = PowerUps[a]
			if def then
				banner(string.upper(def.displayName), `{def.blurb}  ·  {b}`, def.color, 3)
			end
		elseif kind == "Unlocked" then
			feedLine(`{b} is open`, Palette.Brass)
		elseif kind == "Downed" then
			if a == player.DisplayName then
				bleedAt = b
			else
				feedLine(`{a} is down! Revive them`, Palette.Health)
			end
		elseif kind == "Revived" then
			feedLine(if b ~= "" then `{b} revived {a}` else `{a} got back up`, Palette.Concord)
		elseif kind == "BledOut" then
			feedLine(`{a} bled out`, Palette.Stone)
		end
	end)

	player:GetAttributeChangedSignal("Tonics"):Connect(refreshTonics)

	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		shownPrompts[prompt] = true
		wordPrompt(prompt)
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		shownPrompts[prompt] = nil
	end)
	-- Revive prompts start hidden for the soldier who's down (they'd see their own otherwise).
	workspace.DescendantAdded:Connect(function(item: Instance)
		if item:IsA("ProximityPrompt") and item:GetAttribute("Revive") then
			wordPrompt(item)
		end
	end)

	local slow = 0
	RunService.RenderStepped:Connect(function(dt: number)
		local on = active()
		gui.Enabled = on
		if not on then
			return
		end
		local state = bastion() :: Instance
		local now = workspace:GetServerTimeNow()
		local round = (state:GetAttribute("Round") :: number?) or 0
		local phase = (state:GetAttribute("Phase") :: string?) or "Pre"
		roundText.Text = if round > 0 then tostring(round) else ""
		local left = (state:GetAttribute("GiantsLeft") :: number?) or 0
		leftText.Text = if phase == "Round" then `GIANTS LEFT  {left}` else ""
		local endsAt = (state:GetAttribute("PhaseEndsAt") :: number?) or 0
		phaseText.Text = if phase == "Pre"
			then `FIRST WAVE IN {clockString(endsAt - now)}`
			elseif phase == "Break" then `NEXT ROUND IN {clockString(endsAt - now)}`
			elseif state:GetAttribute("Power") ~= true then "BOILER COLD  ·  RIGS UNPOWERED"
			else ""
		pointsText.Text = `{(player:GetAttribute("Points") :: number?) or 0}`

		local downed = player:GetAttribute("Downed") == true
		downedFrame.Visible = downed
		if downed then
			downedText.Text = `BLEEDING OUT  {clockString(bleedAt - now)}`
			local solo = #Players:GetPlayers() <= 1
			downedSub.Text = if solo then "Hold on..." else "Crawl to a teammate. They can revive you."
		end

		slow += dt
		if slow >= 0.25 then
			slow = 0
			refreshPowerUps(state)
			for prompt in shownPrompts do
				if prompt.Parent then
					wordPrompt(prompt)
				else
					shownPrompts[prompt] = nil
				end
			end
		end
	end)
	refreshTonics()
end

return BastionController
