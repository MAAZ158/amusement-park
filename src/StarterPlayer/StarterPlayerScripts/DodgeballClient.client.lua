-- Ice Dodgeball UI: lobby card (join / leave / how to play), match bar,
-- ammo bar, big countdown + winner text, and throwing.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local mouse = player:GetMouse()

local remotes = ReplicatedStorage:WaitForChild("DodgeballRemotes")
local Request = remotes:WaitForChild("Request")
local Throw = remotes:WaitForChild("Throw")
local Flash = remotes:WaitForChild("Flash")
local STATE = remotes:WaitForChild("State")

local BLUE = Color3.fromRGB(60, 140, 255)
local RED = Color3.fromRGB(255, 75, 85)
local PANEL = Color3.fromRGB(18, 24, 38)
local TEXT = Color3.fromRGB(235, 242, 255)
local DIM = Color3.fromRGB(140, 152, 175)
local SHOW_RANGE = 75

---------------------------------------------------------------- ui helpers
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 12) }, o)
end
local function stroke(o, color, t, trans)
	return new("UIStroke", { Color = color or Color3.new(1, 1, 1), Thickness = t or 1, Transparency = trans or 0.8, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function label(parent, props)
	local l = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }, parent)
	for k, v in props do
		l[k] = v
	end
	return l
end
local function button(parent, text, color, props)
	local b = new("TextButton", {
		Text = text, BackgroundColor3 = color, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 15,
		AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 36),
	}, parent)
	corner(b, 10)
	new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)), Rotation = 90 }, b)
	local base = color
	b.MouseEnter:Connect(function()
		if b.Active then
			TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.18) }):Play()
		end
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = b:GetAttribute("Base") or base }):Play()
	end)
	b:SetAttribute("Base", base)
	for k, v in props or {} do
		b[k] = v
	end
	return b
end
local function setButton(b, text, color, active)
	b.Text = text
	b.Active = active
	b.AutoButtonColor = false
	b:SetAttribute("Base", color)
	b.BackgroundColor3 = color
	b.TextTransparency = active and 0 or 0.35
end

local gui = new("ScreenGui", { Name = "DodgeballGui", ResetOnSpawn = false, IgnoreGuiInset = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

---------------------------------------------------------------- lobby card
local card = new("Frame", { Name = "Lobby", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = PANEL, BackgroundTransparency = 0.08, Visible = false }, gui)
corner(card, 16)
stroke(card, Color3.fromRGB(150, 200, 255), 1.5, 0.6)
new("UIPadding", { PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, card)
new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, card)
new("UISizeConstraint", { MaxSize = Vector2.new(300, 1000) }, card)
local scale = new("UIScale", {}, card)

local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 }, card)
label(header, { Text = "❄️ ICE DODGEBALL", Font = Enum.Font.GothamBlack, TextSize = 20, Size = UDim2.new(1, -40, 0, 22) })
local subtitle = label(header, { Text = "2 vs 2 • knock out both rivals to win", TextColor3 = DIM, TextSize = 13, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, -40, 0, 18) })
local collapseBtn = new("TextButton", { Text = "–", Font = Enum.Font.GothamBold, TextSize = 20, TextColor3 = TEXT, BackgroundColor3 = Color3.fromRGB(40, 50, 72), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(30, 30) }, header)
corner(collapseBtn, 15)

---------------------------------------------------------------- mode picker
local MODE_INFO = {
	{ id = "2v2", icon = "👥", name = "2 vs 2", sub = "Team battle" },
	{ id = "1v1", icon = "⚔️", name = "1 vs 1", sub = "Duel a player" },
	{ id = "Bot", icon = "🤖", name = "vs Bot", sub = "Solo practice" },
}
local SUBTITLES = {
	["2v2"] = "2 vs 2 • knock out both rivals to win",
	["1v1"] = "1 vs 1 • last one standing wins",
	["Bot"] = "Solo • beat Frosty the bot",
}
local HOW = {
	["2v2"] = "• Step on a team pad or press JOIN.\n• The match starts when both teams have 2 players.",
	["1v1"] = "• One player on each side.\n• The duel starts as soon as both sides are filled.",
	["Bot"] = "• Pick a difficulty, then press PLAY VS BOT.\n• Frosty dodges, reloads and throws back — stay moving!",
}
local HOW_COMMON = "\n• Rush the centre line and grab a ball: E (gamepad X / PICK UP button).\n• Hold click (R2 / THROW button) to charge, release to throw. Longer = harder.\n• C / Ctrl crouches behind cover. Q blocks a ball while you hold one.\n• Hide too long without throwing and you'll glow through cover!\n• Get hit = you're out. Teammates can't hit each other.\n• Leaving the arena counts as out. Forfeit any time."

label(card, { Text = "GAME MODE", Font = Enum.Font.GothamBlack, TextSize = 12, TextColor3 = DIM, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 2 })
local modeRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 66), LayoutOrder = 3 }, card)
local modeCards = {}
for i, m in MODE_INFO do
	local c = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(32, 42, 64), Size = UDim2.new(1 / 3, -6, 1, 0), Position = UDim2.new((i - 1) / 3, (i - 1) * 3, 0, 0) }, modeRow)
	corner(c, 10)
	local st = stroke(c, Color3.fromRGB(150, 200, 255), 2, 1)
	label(c, { Text = m.icon, TextSize = 20, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 4), TextXAlignment = Enum.TextXAlignment.Center })
	label(c, { Text = m.name, Font = Enum.Font.GothamBlack, TextSize = 13, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 29), TextXAlignment = Enum.TextXAlignment.Center })
	label(c, { Text = m.sub, TextSize = 10, TextColor3 = DIM, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 46), TextXAlignment = Enum.TextXAlignment.Center })
	c.Activated:Connect(function()
		Request:FireServer("mode", m.id)
	end)
	modeCards[m.id] = { button = c, stroke = st }
end

local diffRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 4, Visible = false }, card)
label(diffRow, { Text = "Bot skill", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = DIM, Size = UDim2.new(0, 64, 1, 0) })
local diffButtons = {}
local DIFF_COLORS = { Easy = Color3.fromRGB(70, 180, 110), Medium = Color3.fromRGB(230, 160, 50), Hard = Color3.fromRGB(220, 70, 80) }
for i, d in { "Easy", "Medium", "Hard" } do
	local b = button(diffRow, d, DIFF_COLORS[d], { Size = UDim2.new(1 / 3, -26, 1, 0), Position = UDim2.new((i - 1) / 3, 66 - (i - 1) * 22 + (i - 1) * 4, 0, 0), TextSize = 13 })
	b.Size = UDim2.new(0, 70, 1, 0)
	b.Position = UDim2.new(0, 66 + (i - 1) * 74, 0, 0)
	b.Activated:Connect(function()
		Request:FireServer("difficulty", d)
	end)
	diffButtons[d] = b
end

local teamsRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 5 }, card)
local teamUI = {}
for i, team in { "Blue", "Red" } do
	local color = team == "Blue" and BLUE or RED
	local col = new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.82, Size = UDim2.new(0.5, -5, 1, 0), Position = UDim2.new(i == 1 and 0 or 0.5, i == 1 and 0 or 5, 0, 0) }, teamsRow)
	corner(col, 12)
	stroke(col, color, 1.5, 0.3)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, col)
	label(col, { Text = (team == "Blue" and "🔵 BLUE" or "🔴 RED"), Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })
	local slots = {}
	for s = 1, 2 do
		local slot = new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 14, 24), BackgroundTransparency = 0.3, Position = UDim2.fromOffset(0, 26 + (s - 1) * 30), Size = UDim2.new(1, 0, 0, 26) }, col)
		corner(slot, 8)
		slots[s] = label(slot, { Text = "open slot", TextColor3 = DIM, TextSize = 13, Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(8, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	end
	local join = button(col, "JOIN " .. team:upper(), color, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 36) })
	join.Activated:Connect(function()
		if join.Active then
			Request:FireServer("join", team)
		end
	end)
	teamUI[team] = { slots = slots, join = join, color = color, slotFrames = { slots[1].Parent, slots[2].Parent } }
end

local status = label(card, { Text = "", TextWrapped = true, TextSize = 14, Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 6 })
local leaveBtn = button(card, "LEAVE QUEUE", Color3.fromRGB(70, 78, 98), { LayoutOrder = 7, Size = UDim2.new(1, 0, 0, 32), Visible = false })
leaveBtn.Activated:Connect(function()
	Request:FireServer("leave")
end)
local fillBtn = button(card, "🤖 FILL EMPTY SLOTS WITH BOTS", Color3.fromRGB(80, 110, 170), { LayoutOrder = 7, Size = UDim2.new(1, 0, 0, 32), Visible = false, TextSize = 13 })
fillBtn.Activated:Connect(function()
	Request:FireServer("fillbots")
end)

local howBtn = new("TextButton", { Text = "❓  How to play", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.fromRGB(170, 210, 255), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 8 }, card)
local how = label(card, {
	Text = HOW["2v2"] .. HOW_COMMON,
	TextWrapped = true, TextSize = 13, TextColor3 = Color3.fromRGB(205, 215, 235), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 9, Visible = false, LineHeight = 1.15,
})
howBtn.Activated:Connect(function()
	how.Visible = not how.Visible
end)

-- collapsed pill
local pill = new("TextButton", { Name = "DodgePill", Text = "❄️ Ice Dodgeball  ▸", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(170, 36), Visible = false }, gui)
corner(pill, 18)
stroke(pill, Color3.fromRGB(150, 200, 255), 1.5, 0.5)
card:SetAttribute("NoLayout", true) -- layout editor must not move the mode cards / buttons
local collapsed = false
collapseBtn.Activated:Connect(function()
	collapsed = true
end)
pill.Activated:Connect(function()
	collapsed = false
end)

---------------------------------------------------------------- match bar (top)
local bar = new("Frame", { Name = "MatchBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(360, 58), BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, Visible = false }, gui)
corner(bar, 16)
stroke(bar, Color3.new(1, 1, 1), 1, 0.85)
local barSide = {}
for i, team in { "Blue", "Red" } do
	local color = team == "Blue" and BLUE or RED
	local side = new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.15, Size = UDim2.new(0, 130, 1, -12), Position = i == 1 and UDim2.fromOffset(6, 6) or UDim2.new(1, -136, 0, 6) }, bar)
	corner(side, 12)
	local title = label(side, { Text = team:upper(), Font = Enum.Font.GothamBlack, TextSize = 13, Size = UDim2.new(1, -10, 0, 16), Position = UDim2.fromOffset(5, 3), TextXAlignment = Enum.TextXAlignment.Center })
	local dots = {}
	for d = 1, 2 do
		local dot = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(18, 18), Position = UDim2.new(0.5, (d == 1) and -24 or 6, 0, 22) }, side)
		corner(dot, 9)
		dots[d] = dot
	end
	barSide[team] = { title = title, dots = dots }
end
local timerLabel = label(bar, { Text = "2:00", Font = Enum.Font.GothamBlack, TextSize = 22, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(80, 30), TextXAlignment = Enum.TextXAlignment.Center })
local feed = label(gui, { Name = "Feed", Text = "", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74), Size = UDim2.fromOffset(420, 26), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold, TextSize = 16, TextStrokeTransparency = 0.5, Visible = false })

---------------------------------------------------------------- ammo bar (bottom)
local ammo = new("Frame", { Name = "Ammo", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -100), Size = UDim2.fromOffset(380, 44), BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, Visible = false }, gui)
corner(ammo, 22)
stroke(ammo, Color3.fromRGB(150, 220, 255), 1, 0.6)
local ammoText = label(ammo, { Text = "", Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(16, 0), Font = Enum.Font.GothamBold, TextSize = 15 })
local forfeit = button(ammo, "FORFEIT", Color3.fromRGB(90, 60, 70), { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(88, 32), TextSize = 12 })
forfeit.Activated:Connect(function()
	Request:FireServer("leave")
end)
-- phones: the bottom-right is full of touch buttons, so the ammo bar goes up top
if game:GetService("UserInputService").TouchEnabled then
	ammo.AnchorPoint = Vector2.new(0.5, 0)
	ammo.Position = UDim2.new(0.5, 0, 0, 48)
	bar.Position = UDim2.new(0.5, 0, 0, 4)
	Instance.new("UIScale", bar).Scale = 0.72
	Instance.new("UIScale", ammo).Scale = 0.75
	Instance.new("UIScale", feed).Scale = 0.75
	feed.Position = UDim2.new(0.5, 0, 0, 84)
end

---------------------------------------------------------------- big centre text
local big = label(gui, { Name = "Big", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(700, 110), Font = Enum.Font.GothamBlack, TextSize = 72, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3, Visible = false })
new("UISizeConstraint", { MaxSize = Vector2.new(700, 110) }, big)
local bigScale = new("UIScale", {}, big)
local bigToken = 0
Flash.OnClientEvent:Connect(function(text, color, seconds)
	bigToken += 1
	local my = bigToken
	big.Text = text
	big.TextColor3 = color or Color3.new(1, 1, 1)
	big.Visible = true
	big.TextTransparency = 0
	bigScale.Scale = 1.6
	TweenService:Create(bigScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(seconds or 1.5, function()
		if my == bigToken then
			TweenService:Create(big, TweenInfo.new(0.25), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.25)
			if my == bigToken then
				big.Visible = false
				big.TextStrokeTransparency = 0.3
			end
		end
	end)
end)

---------------------------------------------------------------- feed messages
local feedToken = 0
STATE:GetAttributeChangedSignal("MessageId"):Connect(function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local center = STATE:GetAttribute("Center")
	if not root or not center or ((root.Position - center).Magnitude > SHOW_RANGE + 20 and not player:GetAttribute("DodgeTeam")) then
		return
	end
	feedToken += 1
	local my = feedToken
	feed.Text = STATE:GetAttribute("Message") or ""
	feed.Visible = true
	task.delay(3.5, function()
		if my == feedToken then
			feed.Visible = false
		end
	end)
end)

---------------------------------------------------------------- throwing
-- (aiming, charging, pickup, crouch and block live in DodgeballControls)

---------------------------------------------------------------- refresh
local function split(s)
	local t = {}
	for name in string.gmatch(s or "", "[^,]+") do
		table.insert(t, name)
	end
	return t
end

local function fmtTime(sec)
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

RunService.RenderStepped:Connect(function()
	local phase = STATE:GetAttribute("Phase") or "Waiting"
	local center = STATE:GetAttribute("Center")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local near = root and center and (root.Position - center).Magnitude < SHOW_RANGE
	if near then
		local rinkCenter = Vector3.new(-230, 2.65, 320)
		near = (root.Position - center).Magnitude < (root.Position - rinkCenter).Magnitude
	end
	local myTeam = player:GetAttribute("DodgeTeam")
	local alive = player:GetAttribute("DodgeAlive")
	local inMatch = myTeam and alive ~= nil
	local live = phase == "Countdown" or phase == "Playing" or phase == "Ended"
	local cam = workspace.CurrentCamera
	scale.Scale = (cam and cam.ViewportSize.Y < 500) and 0.75 or 1

	-- lobby card
	local showLobby = near and not inMatch
	card.Visible = showLobby and not collapsed
	pill.Visible = showLobby and collapsed
	local mode = STATE:GetAttribute("Mode") or "2v2"
	local size = STATE:GetAttribute("TeamSize") or 2
	local diff = STATE:GetAttribute("Difficulty") or "Medium"
	if card.Visible then
		subtitle.Text = SUBTITLES[mode] or ""
		how.Text = (HOW[mode] or "") .. HOW_COMMON
		local canPick = phase == "Waiting"
		for id, mc in modeCards do
			local sel = id == mode
			mc.stroke.Transparency = sel and 0 or 1
			mc.button.BackgroundColor3 = sel and Color3.fromRGB(45, 80, 130) or Color3.fromRGB(32, 42, 64)
			mc.button.BackgroundTransparency = (canPick or sel) and 0 or 0.5
		end
		diffRow.Visible = mode == "Bot"
		for d, b in diffButtons do
			local sel = d == diff
			setButton(b, (sel and "✓ " or "") .. d, sel and DIFF_COLORS[d] or Color3.fromRGB(55, 62, 80), canPick)
		end
		teamsRow.Size = UDim2.new(1, 0, 0, size == 1 and 120 or 150)
		for team, ui in teamUI do
			ui.slotFrames[2].Visible = size >= 2
			local list = split(STATE:GetAttribute(team))
			for s = 1, 2 do
				local n = list[s]
				if n then
					local out = n:sub(1, 3) == "✖"
					ui.slots[s].Text = (out and "✖ " .. n:sub(4) or "★ " .. n)
					ui.slots[s].TextColor3 = out and DIM or TEXT
				else
					ui.slots[s].Text = "open slot"
					ui.slots[s].TextColor3 = DIM
				end
			end
			local open = phase == "Waiting" or phase == "Starting"
			if mode == "Bot" and team == "Red" then
				setButton(ui.join, "🤖 BOT SIDE", Color3.fromRGB(60, 66, 82), false)
			elseif mode == "Bot" and team == "Blue" and open and myTeam ~= "Blue" then
				setButton(ui.join, (#list >= 1) and "BOT BUSY" or "▶ PLAY VS BOT", (#list >= 1) and Color3.fromRGB(60, 66, 82) or ui.color, #list < 1)
			elseif myTeam == team and open then
				setButton(ui.join, "✓ JOINED", ui.color:Lerp(Color3.new(0, 0, 0), 0.35), false)
			elseif not open then
				setButton(ui.join, "IN PROGRESS", Color3.fromRGB(60, 66, 82), false)
			elseif #list >= size then
				setButton(ui.join, "FULL", Color3.fromRGB(60, 66, 82), false)
			else
				setButton(ui.join, myTeam and ("SWITCH TO " .. team:upper()) or ("JOIN " .. team:upper()), ui.color, true)
			end
		end
		local b, r = STATE:GetAttribute("BlueAlive") or 0, STATE:GetAttribute("RedAlive") or 0
		if phase == "Waiting" then
			if mode == "Bot" then
				status.Text = "Solo vs Frosty (" .. diff .. ") — press PLAY!"
			else
				status.Text = string.format("Waiting for players  •  %d / %d", b + r, size * 2)
			end
			status.TextColor3 = TEXT
		elseif phase == "Starting" then
			local left = (STATE:GetAttribute("StartsAt") or 0) - workspace:GetServerTimeNow()
			status.Text = string.format("🔥 Match starts in %d…", math.max(1, math.ceil(left)))
			status.TextColor3 = Color3.fromRGB(255, 220, 120)
		else
			status.Text = "⏳ Match in progress — join the next one!"
			status.TextColor3 = Color3.fromRGB(255, 220, 120)
		end
		leaveBtn.Visible = myTeam ~= nil and not inMatch
		fillBtn.Visible = myTeam ~= nil and not inMatch and mode == "2v2" and phase == "Waiting"
	end

	-- match bar
	bar.Visible = live and (near or inMatch)
	if bar.Visible then
		for team, side in barSide do
			local n = STATE:GetAttribute(team .. "Alive") or 0
			for d = 1, 2 do
				side.dots[d].BackgroundTransparency = (d <= n) and 0 or 0.75
				side.dots[d].Visible = d <= size
			end
			side.dots[1].Position = UDim2.new(0.5, size == 1 and -9 or -24, 0, 22)
			side.title.Text = (myTeam == team and "★ " or "") .. team:upper()
		end
		local ends = STATE:GetAttribute("EndsAt")
		if phase == "Playing" and ends then
			timerLabel.Text = fmtTime(ends - workspace:GetServerTimeNow())
		elseif phase == "Countdown" then
			timerLabel.Text = "READY"
		else
			timerLabel.Text = "END"
		end
		timerLabel.TextSize = (phase == "Playing") and 22 or 16
	end

	-- ammo bar
	ammo.Visible = inMatch and live
	if ammo.Visible then
		if alive then
			local n = player:GetAttribute("IceBalls") or 0
			ammoText.Text = n > 0 and "🧊 Ball ready — hold to charge" or "○ No ball — grab one (E)"
			forfeit.Visible = phase ~= "Ended"
		else
			ammoText.Text = "❄️ You're out — cheer from the stand!"
			forfeit.Visible = false
		end
	end
end)
