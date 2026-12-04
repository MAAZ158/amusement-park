-- Ice Hockey (client): lobby card, scoreboard + goal / victory screens,
-- skating with glide, hold-to-charge shots, passes, poke-check dash, the puck
-- (predicted with the shared HockeyPhysics), stick swings and sounds.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local P = require(ReplicatedStorage:WaitForChild("HockeyPhysics"))

local remotes = ReplicatedStorage:WaitForChild("HockeyRemotes")
local Request = remotes:WaitForChild("Request")
local Input = remotes:WaitForChild("Input")
local Event = remotes:WaitForChild("Event")
local PuckState = remotes:WaitForChild("PuckState")
local STATE = remotes:WaitForChild("State")
local RINK = workspace:WaitForChild("SnowZone"):WaitForChild("HockeyRink")
local g = P.geometry(RINK)
local C = g.C
local DODGE_CENTER = Vector3.new(-143, 3, 347)

local CHARGE_TIME = STATE:GetAttribute("ChargeTime") or 0.9
local MIN_POWER = STATE:GetAttribute("MinPower") or 0.2
local BLADE = Vector3.new(1.25, 0, -3)
local BLUE = Color3.fromRGB(60, 130, 255)
local RED = Color3.fromRGB(255, 80, 90)
local PANEL = Color3.fromRGB(16, 22, 36)
local TEXT = Color3.fromRGB(235, 242, 255)
local DIM = Color3.fromRGB(140, 152, 175)
local MAX_SKATE, CARRY_SKATE, CHARGE_SKATE = 24, 21, 15

local SND = {
	shot = { "rbxasset://sounds/hit.wav", 1.5, 0.9 },
	pass = { "rbxasset://sounds/hit.wav", 1.9, 0.5 },
	board = { "rbxasset://sounds/collide.wav", 1.1, 0.6 },
	post = { "rbxasset://sounds/metal.ogg", 1.3, 0.8 },
	pickup = { "rbxasset://sounds/snap.mp3", 0.9, 0.35 },
	steal = { "rbxasset://sounds/swordslash.wav", 1.3, 0.5 },
}

---------------------------------------------------------------- helpers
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
local function label(parent, props)
	local l = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }, parent)
	for k, v in props do
		l[k] = v
	end
	return l
end
local function button(parent, text, color, props)
	local b = new("TextButton", { Text = text, BackgroundColor3 = color, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 15, AutoButtonColor = true, Size = UDim2.new(1, 0, 0, 36) }, parent)
	corner(b, 10)
	for k, v in props or {} do
		b[k] = v
	end
	return b
end
local function sound3D(id, pos, vol, pitch)
	local a = Instance.new("Attachment")
	a.Parent = workspace.Terrain
	a.WorldPosition = pos
	local s = new("Sound", { SoundId = id, Volume = vol or 0.6, PlaybackSpeed = pitch or 1, RollOffMaxDistance = 160, RollOffMinDistance = 14 }, a)
	s:Play()
	Debris:AddItem(a, 4)
end
local function sound2D(id, vol, pitch)
	local s = new("Sound", { SoundId = id, Volume = vol or 0.5, PlaybackSpeed = pitch or 1 }, SoundService)
	s:Play()
	Debris:AddItem(s, 5)
end
local function myChar()
	return player.Character
end
local function myRoot()
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end
local function myHum()
	return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end
local function inMatch()
	return player:GetAttribute("HockeyTeam") ~= nil
end
local function phase()
	return STATE:GetAttribute("Phase") or "Waiting"
end

---------------------------------------------------------------- GUI
local gui = new("ScreenGui", { Name = "HockeyGui", ResetOnSpawn = false, IgnoreGuiInset = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

-- lobby card
local card = new("Frame", { Name = "Lobby", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(290, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = PANEL, BackgroundTransparency = 0.08, Visible = false }, gui)
corner(card, 16)
new("UIStroke", { Color = Color3.fromRGB(150, 210, 255), Thickness = 1.5, Transparency = 0.6 }, card)
new("UIPadding", { PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, card)
new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, card)
local cardScale = new("UIScale", {}, card)
local head = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 }, card)
label(head, { Text = "🏒 ICE HOCKEY", Font = Enum.Font.GothamBlack, TextSize = 20, Size = UDim2.new(1, -40, 0, 22) })
label(head, { Text = "2 vs 2 • first to 3 goals • AI fills spots", TextColor3 = DIM, TextSize = 12, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, -40, 0, 18) })
local collapseBtn = new("TextButton", { Text = "–", Font = Enum.Font.GothamBold, TextSize = 20, TextColor3 = TEXT, BackgroundColor3 = Color3.fromRGB(40, 50, 72), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(30, 30) }, head)
corner(collapseBtn, 15)
local teamsRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 140), LayoutOrder = 2 }, card)
local teamUI = {}
for i, team in { "Blue", "Red" } do
	local color = team == "Blue" and BLUE or RED
	local col = new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.82, Size = UDim2.new(0.5, -5, 1, 0), Position = UDim2.new(i == 1 and 0 or 0.5, i == 1 and 0 or 5, 0, 0) }, teamsRow)
	corner(col, 12)
	new("UIStroke", { Color = color, Thickness = 1.5, Transparency = 0.3 }, col)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, col)
	label(col, { Text = team == "Blue" and "🔵 BLUE" or "🔴 RED", Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })
	local slots = {}
	for k = 1, 2 do
		local slot = new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 14, 24), BackgroundTransparency = 0.3, Position = UDim2.fromOffset(0, 26 + (k - 1) * 28), Size = UDim2.new(1, 0, 0, 24) }, col)
		corner(slot, 8)
		slots[k] = label(slot, { Text = "🤖 AI", TextColor3 = DIM, TextSize = 13, Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(8, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	end
	local join = button(col, "JOIN", color, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 34) })
	join.Activated:Connect(function()
		Request:FireServer("join", team)
	end)
	teamUI[team] = { slots = slots, join = join, color = color }
end
local status = label(card, { Text = "", TextWrapped = true, TextSize = 14, Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 3 })
local startBtn = button(card, "⏩ START NOW (AI fills)", Color3.fromRGB(60, 160, 110), { LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 32), Visible = false })
startBtn.Activated:Connect(function()
	Request:FireServer("startnow")
end)
local leaveBtn = button(card, "LEAVE QUEUE", Color3.fromRGB(70, 78, 98), { LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 30), Visible = false })
leaveBtn.Activated:Connect(function()
	Request:FireServer("leave")
end)
local howBtn = new("TextButton", { Text = "❓  How to play", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.fromRGB(170, 210, 255), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 6 }, card)
local how = label(card, {
	Text = "• Skate into the puck to pick it up.\n• Hold click (R2 / SHOOT) to charge a shot, release to fire where you aim.\n• Right click (L2 / PASS) passes to your teammate.\n• Space (A / DASH) is a quick burst — skate into a puck carrier to poke the puck away.\n• First team to 3 goals wins!",
	TextWrapped = true, TextSize = 13, TextColor3 = Color3.fromRGB(205, 215, 235), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 7, Visible = false, LineHeight = 1.15,
})
howBtn.Activated:Connect(function()
	how.Visible = not how.Visible
end)
local pill = new("TextButton", { Text = "🏒 Ice Hockey  ▸", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(160, 36), Visible = false }, gui)
corner(pill, 18)
card:SetAttribute("NoLayout", true)
local collapsed = false
collapseBtn.Activated:Connect(function()
	collapsed = true
end)
pill.Activated:Connect(function()
	collapsed = false
end)

-- scoreboard (top)
local bar = new("Frame", { Name = "Score", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(330, 56), BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, Visible = false }, gui)
corner(bar, 16)
local blueBox = new("Frame", { BackgroundColor3 = BLUE, Size = UDim2.new(0, 110, 1, -12), Position = UDim2.fromOffset(6, 6) }, bar)
corner(blueBox, 12)
local redBox = new("Frame", { BackgroundColor3 = RED, Size = UDim2.new(0, 110, 1, -12), Position = UDim2.new(1, -116, 0, 6) }, bar)
corner(redBox, 12)
label(blueBox, { Text = "BLUE", Font = Enum.Font.GothamBlack, TextSize = 12, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.fromOffset(8, 0) })
label(redBox, { Text = "RED", Font = Enum.Font.GothamBlack, TextSize = 12, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.new(0.5, -8, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
local blueScore = label(blueBox, { Text = "0", Font = Enum.Font.GothamBlack, TextSize = 30, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0.5, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
local redScore = label(redBox, { Text = "0", Font = Enum.Font.GothamBlack, TextSize = 30, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(0.5, 0, 1, 0) })
local midText = label(bar, { Text = "FIRST TO 3", Font = Enum.Font.GothamBlack, TextSize = 12, TextColor3 = Color3.fromRGB(255, 220, 120), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(90, 40), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
local feed = label(gui, { Text = "", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 72), Size = UDim2.fromOffset(460, 24), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold, TextSize = 16, TextStrokeTransparency = 0.5, Visible = false })

-- big centre text
local big = label(gui, { Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromOffset(700, 110), Font = Enum.Font.GothamBlack, TextSize = 72, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3, Visible = false })
local bigScale = new("UIScale", {}, big)
local bigToken = 0
local function flash(text, color, seconds)
	bigToken += 1
	local my = bigToken
	big.Text = text
	big.TextColor3 = color or Color3.new(1, 1, 1)
	big.TextTransparency = 0
	big.TextStrokeTransparency = 0.3
	big.Visible = true
	bigScale.Scale = 1.6
	TweenService:Create(bigScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(seconds or 1.5, function()
		if my == bigToken then
			TweenService:Create(big, TweenInfo.new(0.25), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.25)
			if my == bigToken then
				big.Visible = false
			end
		end
	end)
end

-- charge bar + hint (bottom centre)
local hud = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -96), Size = UDim2.fromOffset(360, 44), BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, Visible = false }, gui)
corner(hud, 22)
local hint = label(hud, { Text = "", Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(16, 0), Font = Enum.Font.GothamBold, TextSize = 14 })
local leaveMatch = button(hud, "LEAVE", Color3.fromRGB(90, 60, 70), { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(80, 32), TextSize = 12 })
leaveMatch.Activated:Connect(function()
	Request:FireServer("leave")
end)
local charge = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -8), Size = UDim2.fromOffset(200, 10), BackgroundColor3 = Color3.fromRGB(15, 20, 32), BackgroundTransparency = 0.2, Visible = false }, hud)
corner(charge, 5)
local chargeFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(120, 220, 255), BorderSizePixel = 0 }, charge)
corner(chargeFill, 5)

-- victory screen
-- PC / console: always-visible controls legend above the hint bar
if not (UIS.TouchEnabled and not UIS.KeyboardEnabled) then
	local legend = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -26), Size = UDim2.fromOffset(520, 30), BackgroundColor3 = PANEL, BackgroundTransparency = 0.25 }, hud)
	corner(legend, 10)
	label(legend, { Text = "HOLD LEFT CLICK: shoot   •   RIGHT CLICK / F: pass   •   SPACE: dash   •   WASD: move", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.fromRGB(200, 225, 255), Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
end
-- phones: shrink the scoreboard / hint bar / feed so they stop covering the screen
if UIS.TouchEnabled and not UIS.KeyboardEnabled then
	bar.Position = UDim2.new(0.5, 0, 0, 4)
	new("UIScale", { Scale = 0.72 }, bar)
	new("UIScale", { Scale = 0.75 }, hud)
	new("UIScale", { Scale = 0.75 }, feed)
	feed.Position = UDim2.new(0.5, 0, 0, 84)
end
local win = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(340, 230), BackgroundColor3 = PANEL, BackgroundTransparency = 0.05, Visible = false }, gui)
corner(win, 18)
local winStroke = new("UIStroke", { Thickness = 3, Color = BLUE }, win)
local winTitle = label(win, { Text = "BLUE WINS!", Font = Enum.Font.GothamBlack, TextSize = 30, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 16), TextXAlignment = Enum.TextXAlignment.Center })
local winScore = label(win, { Text = "3 - 1", Font = Enum.Font.GothamBlack, TextSize = 40, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 60), TextXAlignment = Enum.TextXAlignment.Center })
local winMvp = label(win, { Text = "", TextSize = 14, TextColor3 = DIM, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 108), TextXAlignment = Enum.TextXAlignment.Center })
local againBtn = button(win, "🔁 PLAY AGAIN", Color3.fromRGB(60, 160, 110), { Position = UDim2.new(0, 20, 1, -96), Size = UDim2.new(1, -40, 0, 38) })
local closeBtn = button(win, "CLOSE", Color3.fromRGB(70, 78, 98), { Position = UDim2.new(0, 20, 1, -50), Size = UDim2.new(1, -40, 0, 34) })
againBtn.Activated:Connect(function()
	Request:FireServer("playagain")
	againBtn.Text = "✓ YOU'RE IN THE NEXT GAME"
end)
closeBtn.Activated:Connect(function()
	win.Visible = false
end)

---------------------------------------------------------------- server events
local feedToken = 0
local function showFeed(text)
	feedToken += 1
	local my = feedToken
	feed.Text = text
	feed.Visible = true
	task.delay(4, function()
		if my == feedToken then
			feed.Visible = false
		end
	end)
end

local function nearRink()
	local r = myRoot()
	if not r then
		return false
	end
	local dR = (r.Position - C).Magnitude
	return dR < 75 or inMatch()
end

Event.OnClientEvent:Connect(function(kind, a, b, c, d, e)
	if kind == "flash" then
		flash(a, b, c)
	elseif kind == "sound" then
		if not nearRink() then
			return
		end
		if a == "whistle" then
			sound2D("rbxasset://sounds/electronicpingshort.wav", 0.6, 1.6)
			task.delay(0.12, sound2D, "rbxasset://sounds/electronicpingshort.wav", 0.6, 1.6)
		elseif a == "victory" then
			sound2D("rbxasset://sounds/victory.wav", 0.6)
		elseif SND[a] and typeof(b) == "Vector3" then
			local sd = SND[a]
			sound3D(sd[1], b, sd[3] * (0.6 + (tonumber(c) or 0.5) * 0.6), sd[2])
		end
	elseif kind == "goal" then
		if not nearRink() then
			return
		end
		sound2D("rbxasset://sounds/bass.mp3", 0.9, 0.55)
		task.delay(0.35, sound2D, "rbxasset://sounds/bass.mp3", 0.9, 0.55)
		showFeed("🚨 GOAL — " .. (a == "Blue" and "🔵 " or "🔴 ") .. tostring(b))
	elseif kind == "win" then
		local color = a == "Blue" and BLUE or RED
		winStroke.Color = color
		winTitle.Text = (a == "Blue" and "🔵 BLUE" or "🔴 RED") .. " WINS!"
		winTitle.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.3)
		winScore.Text = tostring(b) .. "  -  " .. tostring(c)
		winMvp.Text = (d ~= "" and e and e > 0) and ("⭐ Top scorer: " .. d .. " (" .. e .. ")") or ""
		local mine = player:GetAttribute("HockeyTeam")
		if mine then
			winMvp.Text = (mine == a and "🎉 You won! " or "Good game! ") .. winMvp.Text
		end
		againBtn.Text = "🔁 PLAY AGAIN"
		win.Visible = true
		-- auto-close after a while, or as soon as the player walks away from the rink
		local token = {}
		win:SetAttribute("Token", tostring(token))
		task.spawn(function()
			local t0 = os.clock()
			while win.Visible and win:GetAttribute("Token") == tostring(token) do
				if os.clock() - t0 > 25 or (os.clock() - t0 > 3 and not nearRink()) then
					win.Visible = false
					break
				end
				task.wait(0.5)
			end
		end)
	end
end)
STATE:GetAttributeChangedSignal("MessageId"):Connect(function()
	if nearRink() then
		showFeed(STATE:GetAttribute("Message") or "")
	end
end)

---------------------------------------------------------------- the puck (drawn here, simulated on the server)
local fx = new("Folder", { Name = "HockeyFX" }, workspace)
local puckPart = new("Part", {
	Name = "Puck", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.38, 1.2, 1.2), Color = Color3.fromRGB(18, 18, 22),
	Material = Enum.Material.SmoothPlastic, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = true,
	Transparency = 1,
}, fx)
local pa0 = new("Attachment", { Position = Vector3.new(0, 0, 0.45) }, puckPart)
local pa1 = new("Attachment", { Position = Vector3.new(0, 0, -0.45) }, puckPart)
local trail = new("Trail", { Attachment0 = pa0, Attachment1 = pa1, Lifetime = 0.25, Color = ColorSequence.new(Color3.fromRGB(200, 230, 255)), Transparency = NumberSequence.new(0.5, 1), Enabled = false, FaceCamera = true }, puckPart)
local aimArrow = new("Part", { Name = "AimArrow", Size = Vector3.new(0.5, 0.05, 6), Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 230, 255), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1 }, fx)

local snap = { p = Vector2.zero, v = Vector2.zero, carrier = nil, t = 0, phase = "Waiting" }
local overrideUntil = 0
local visual = nil
PuckState.OnClientEvent:Connect(function(p, v, carrier, t, ph)
	if os.clock() < overrideUntil and carrier == myChar() then
		return -- my shot already left the stick here; ignore stale "still carrying" packets
	end
	snap.p, snap.v, snap.carrier, snap.t, snap.phase = p, v, carrier, t, ph
end)

local function puckTarget()
	local c = snap.carrier
	if c and c.Parent then
		local r = c:FindFirstChild("HumanoidRootPart")
		if r then
			local bp = (r.CFrame * CFrame.new(BLADE)).Position
			local l = P.clampInside(g, P.toLocal(g, bp), P.PUCK_R)
			return l, true
		end
	end
	local age = math.clamp(workspace:GetServerTimeNow() - snap.t, 0, 0.35)
	local p = snap.p
	if age > 0 and snap.v.Magnitude > 0.05 then
		p = P.step(g, snap.p, snap.v, age)
	end
	return p, false
end

---------------------------------------------------------------- skating + controls (only while in a match)
local controls = nil
task.spawn(function()
	local ok, pm = pcall(function()
		local pm = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 8)
		return pm and require(pm)
	end)
	if ok and pm then
		controls = pm:GetControls()
	end
end)

local vel = Vector3.zero
local charging, chargeStart = false, 0
local dashReady = 0
local bound = false
local wasIn = false

local function hasPuck()
	local c = myChar()
	return c and c:GetAttribute("HasPuck") == true
end

local function aimDir()
	local r = myRoot()
	local cam = workspace.CurrentCamera
	local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
	local d
	if touch and r and Vector3.new(vel.X, 0, vel.Z).Magnitude > 4 then
		d = r.CFrame.LookVector
	else
		d = cam.CFrame.LookVector
	end
	d = Vector3.new(d.X, 0, d.Z)
	return d.Magnitude > 0.01 and d.Unit or Vector3.new(1, 0, 0)
end

local function power()
	return MIN_POWER + (1 - MIN_POWER) * math.clamp((os.clock() - chargeStart) / CHARGE_TIME, 0, 1)
end

local function faceAim(dir)
	local r = myRoot()
	if r then
		r.CFrame = CFrame.lookAt(r.Position, r.Position + dir)
	end
end

local function startCharge()
	if phase() ~= "Playing" or not hasPuck() then
		return
	end
	charging = true
	chargeStart = os.clock()
	Input:FireServer("charge")
	local c = myChar()
	c:SetAttribute("Pose", "windup")
	c:SetAttribute("PoseAt", workspace:GetServerTimeNow())
end

local function releaseShot()
	if not charging then
		return
	end
	charging = false
	if phase() ~= "Playing" or not hasPuck() then
		return
	end
	local dir = aimDir()
	local pw = power()
	faceAim(dir)
	Input:FireServer("shoot", dir, pw)
	local c = myChar()
	c:SetAttribute("Pose", "shoot")
	c:SetAttribute("PoseAt", workspace:GetServerTimeNow())
	-- predict the shot locally so the puck leaves the stick instantly
	local from = visual or snap.p
	snap.p = from
	snap.v = Vector2.new(dir.X, dir.Z) * (45 + 95 * pw)
	snap.carrier = nil
	snap.t = workspace:GetServerTimeNow()
	overrideUntil = os.clock() + 0.3
end

local function doPass()
	if phase() ~= "Playing" or not hasPuck() then
		return
	end
	charging = false
	Input:FireServer("pass", aimDir())
	local c = myChar()
	c:SetAttribute("Pose", "shoot")
	c:SetAttribute("PoseAt", workspace:GetServerTimeNow())
end

local function doDash()
	if phase() ~= "Playing" or os.clock() < dashReady then
		return
	end
	dashReady = os.clock() + 1.3
	Input:FireServer("dash")
	local r = myRoot()
	if r then
		local f = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z).Unit
		vel += f * 16
	end
	local c = myChar()
	c:SetAttribute("Pose", "poke")
	c:SetAttribute("PoseAt", workspace:GetServerTimeNow())
	sound2D("rbxasset://sounds/swoosh.wav", 0.4, 1.3)
end

-- Phones: put SHOOT/PASS/DASH where they don't collide with the right-side panels,
-- hide other context buttons (e.g. RUN) during the match, and move the hint bar to the top.
local PHONE_SPOTS = { HockeyShoot = { 126, 50 }, HockeyPass = { 36, 85 }, HockeyDash = { 51, 5 } }
local hiddenButtons = {}
local function phoneLayout(on)
	if not UIS.TouchEnabled then
		return
	end
	if on then
		local mine = {}
		for name, xy in PHONE_SPOTS do
			local b = CAS:GetButton(name)
			if b then
				b.Position = UDim2.fromOffset(xy[1], xy[2])
				mine[b] = true
			end
		end
		local pg = player:FindFirstChild("PlayerGui")
		local cag = pg and pg:FindFirstChild("ContextActionGui")
		local frame = cag and cag:FindFirstChild("ContextButtonFrame")
		if frame then
			for _, b in frame:GetChildren() do
				if b:IsA("GuiButton") and not mine[b] and b.Visible then
					b.Visible = false
					table.insert(hiddenButtons, b)
				end
			end
		end
		hud.AnchorPoint = Vector2.new(0.5, 0)
		hud.Position = UDim2.new(0.5, 0, 0, 48)
	else
		for _, b in hiddenButtons do
			if b.Parent then
				b.Visible = true
			end
		end
		table.clear(hiddenButtons)
	end
end

local function bindAll()
	if bound then
		return
	end
	bound = true
	local PRI = 3000
	CAS:BindActionAtPriority("HockeyShoot", function(_, st)
		if st == Enum.UserInputState.Begin then
			startCharge()
		elseif st == Enum.UserInputState.End or st == Enum.UserInputState.Cancel then
			releaseShot()
		end
		return Enum.ContextActionResult.Sink
	end, true, PRI, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	CAS:BindActionAtPriority("HockeyPass", function(_, st)
		if st == Enum.UserInputState.Begin then
			doPass()
		end
		return Enum.ContextActionResult.Sink
	end, true, PRI, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2, Enum.KeyCode.F)
	CAS:BindActionAtPriority("HockeyDash", function(_, st)
		if st == Enum.UserInputState.Begin then
			doDash()
		end
		return Enum.ContextActionResult.Sink
	end, true, PRI, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	for name, info in { HockeyShoot = { "SHOOT", UDim2.new(0, -40, 0, -10), 84 }, HockeyPass = { "PASS", UDim2.new(0, 50, 0, -80), 62 }, HockeyDash = { "DASH", UDim2.new(0, -30, 0, -95), 58 } } do
		CAS:SetTitle(name, info[1])
		CAS:SetPosition(name, info[2])
		local b = CAS:GetButton(name)
		if b then
			b.Size = UDim2.fromOffset(info[3], info[3])
			local t = b:FindFirstChild("ActionTitle")
			if t then
				t.TextScaled = true
				t.Font = Enum.Font.GothamBlack
			end
		end
	end
	phoneLayout(true)
end

local function unbindAll()
	if not bound then
		return
	end
	bound = false
	phoneLayout(false)
	for _, n in { "HockeyShoot", "HockeyPass", "HockeyDash" } do
		CAS:UnbindAction(n)
	end
end

local savedZoom
local function enter()
	wasIn = true
	vel = Vector3.zero
	bindAll()
	win.Visible = false
	savedZoom = player.CameraMinZoomDistance
	player.CameraMinZoomDistance = math.max(savedZoom, 10)
end
local function leave()
	wasIn = false
	charging = false
	unbindAll()
	UIS.MouseBehavior = Enum.MouseBehavior.Default
	if savedZoom then
		player.CameraMinZoomDistance = savedZoom
		savedZoom = nil
	end
	local h = myHum()
	if h then
		h.WalkSpeed = 16
	end
end

RunService:BindToRenderStep("HockeySkate", Enum.RenderPriority.Input.Value + 1, function(dt)
	local nowIn = inMatch()
	if nowIn and not wasIn then
		enter()
	elseif not nowIn and wasIn then
		leave()
	end
	if not wasIn then
		return
	end
	local h, r, c = myHum(), myRoot(), myChar()
	if not h or not r then
		return
	end
	-- freeze for face-offs (the glide itself runs in Heartbeat below)
	if c:GetAttribute("HockeyFreeze") or phase() == "Faceoff" then
		h.WalkSpeed = 0
		vel = Vector3.zero
	else
		h.WalkSpeed = charging and CHARGE_SKATE or (hasPuck() and CARRY_SKATE or MAX_SKATE)
	end
	h.Jump = false
	-- PC: mouse steers the camera
	if UIS.MouseEnabled and not (UIS.TouchEnabled and not UIS.KeyboardEnabled) then
		UIS.MouseBehavior = (win.Visible or phase() == "Ended") and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if not wasIn then
		return
	end
	local h, r, c = myHum(), myRoot(), myChar()
	if not h or not r or h.Health <= 0 then
		return
	end
	if c:GetAttribute("HockeyFreeze") or phase() == "Faceoff" then
		vel = Vector3.zero
		return
	end
	local md = h.MoveDirection
	local want = Vector3.new(md.X, 0, md.Z)
	if want.Magnitude > 1 then
		want = want.Unit
	end
	local top = h.WalkSpeed
	local k
	if want.Magnitude < 0.1 then
		k = 0.6 -- coast on the ice
	elseif vel.Magnitude > 3 and want.Unit:Dot(vel.Unit) < -0.2 then
		k = 3.4 -- hard stop / turn back
	else
		k = 2.2
	end
	vel += (want * top - vel) * (1 - math.exp(-k * dt))
	-- don't keep pushing into the boards
	local actual = Vector3.new(r.AssemblyLinearVelocity.X, 0, r.AssemblyLinearVelocity.Z)
	if vel.Magnitude > 6 and actual.Magnitude < vel.Magnitude * 0.4 then
		vel = vel:Lerp(actual, math.min(1, dt * 6))
	end
	r.AssemblyLinearVelocity = Vector3.new(vel.X, r.AssemblyLinearVelocity.Y, vel.Z)
end)

---------------------------------------------------------------- per frame: puck, aim arrow, sticks, UI
local stickState = {} -- [weld] = current angle
RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local sNow = workspace:GetServerTimeNow()
	-- puck
	local showPuck = snap.phase ~= "Waiting" and snap.phase ~= "Starting" and snap.phase ~= nil
	if showPuck then
		local target, carried = puckTarget()
		if not visual or (visual - target).Magnitude > 8 then
			visual = target
		else
			visual = visual:Lerp(target, math.min(1, dt * (carried and 25 or 18)))
		end
		puckPart.Transparency = 0
		puckPart.CFrame = CFrame.new(P.toWorld(g, visual, 0.2)) * CFrame.Angles(0, 0, math.rad(90))
		trail.Enabled = not carried and snap.v.Magnitude > 40
	else
		puckPart.Transparency = 1
		trail.Enabled = false
	end
	-- aim arrow while I carry the puck
	if wasIn and hasPuck() and visual then
		local dir = aimDir()
		local len = 4 + (charging and power() * 8 or 0)
		local from = P.toWorld(g, visual, 0.06)
		aimArrow.Size = Vector3.new(charging and 0.6 or 0.35, 0.05, len)
		aimArrow.CFrame = CFrame.lookAt(from + dir * (len / 2 + 0.8), from + dir * (len + 1))
		aimArrow.Transparency = charging and 0.15 or 0.5
		aimArrow.Color = charging and Color3.fromRGB(150, 230, 255):Lerp(Color3.fromRGB(255, 120, 90), (power() - MIN_POWER) / (1 - MIN_POWER)) or Color3.fromRGB(150, 230, 255)
	else
		aimArrow.Transparency = 1
	end
	-- stick swings for everyone on the ice
	local models = {}
	for _, p in Players:GetPlayers() do
		if p.Character and p.Character:FindFirstChild("HockeyStick") then
			table.insert(models, p.Character)
		end
	end
	for _, m in RINK.Bots:GetChildren() do
		table.insert(models, m)
	end
	for _, model in models do
		local stick = model:FindFirstChild("HockeyStick")
		local shaft = stick and stick:FindFirstChild("Shaft")
		local weld = shaft and shaft:FindFirstChild("StickWeld")
		local grip, base = shaft and shaft:GetAttribute("Grip"), shaft and shaft:GetAttribute("BaseC0")
		if weld and grip and base then
			local pose = model:GetAttribute("Pose")
			local since = sNow - (model:GetAttribute("PoseAt") or 0)
			local pitch, yaw = 0, 0
			if pose == "windup" then
				pitch = -125 * math.clamp(since / 0.35, 0, 1)
			elseif pose == "shoot" then
				if since < 0.08 then
					pitch = -125 + 165 * (since / 0.08)
				elseif since < 0.35 then
					pitch = 40 * (1 - (since - 0.08) / 0.27)
				end
			elseif pose == "poke" and since < 0.3 then
				pitch = 22 * math.sin(since / 0.3 * math.pi)
			end
			if model:GetAttribute("HasPuck") and pitch == 0 then
				yaw = math.sin(now * 9 + #model.Name) * 9 -- stick-handling
			end
			local cur = stickState[weld] or Vector2.zero
			local want = Vector2.new(pitch, yaw)
			cur = cur:Lerp(want, math.min(1, dt * ((pose == "shoot" and since < 0.1) and 60 or 18)))
			stickState[weld] = cur
			weld.C0 = CFrame.new(grip) * CFrame.Angles(math.rad(cur.X), math.rad(cur.Y), 0) * CFrame.new(-grip) * base
		end
	end
	for w in stickState do
		if not w.Parent then
			stickState[w] = nil
		end
	end

	-- UI
	local r = myRoot()
	local ph = phase()
	local mine = player:GetAttribute("HockeyTeam")
	local queued = player:GetAttribute("HockeyQueue")
	local near = false
	if r then
		local dR = (r.Position - C).Magnitude
		near = dR < 62 and dR < (r.Position - DODGE_CENTER).Magnitude
	end
	local cam = workspace.CurrentCamera
	cardScale.Scale = (cam and cam.ViewportSize.Y < 500) and 0.75 or 1
	local showLobby = near and not mine
	card.Visible = showLobby and not collapsed
	pill.Visible = showLobby and collapsed
	if card.Visible then
		for team, ui in teamUI do
			local list = {}
			for n in string.gmatch(STATE:GetAttribute(team) or "", "[^,]+") do
				table.insert(list, n)
			end
			for k = 1, 2 do
				ui.slots[k].Text = list[k] and ("★ " .. list[k]) or "🤖 AI"
				ui.slots[k].TextColor3 = list[k] and TEXT or DIM
			end
			local open = ph == "Waiting" or ph == "Starting"
			if not open then
				ui.join.Text = "IN PROGRESS"
				ui.join.BackgroundColor3 = Color3.fromRGB(60, 66, 82)
			elseif queued == team then
				ui.join.Text = "✓ JOINED"
				ui.join.BackgroundColor3 = ui.color:Lerp(Color3.new(0, 0, 0), 0.35)
			elseif #list >= 2 then
				ui.join.Text = "FULL"
				ui.join.BackgroundColor3 = Color3.fromRGB(60, 66, 82)
			else
				ui.join.Text = queued and "SWITCH" or ("JOIN " .. team:upper())
				ui.join.BackgroundColor3 = ui.color
			end
		end
		if ph == "Waiting" then
			status.Text = "Join a team to start — up to 4 players"
			status.TextColor3 = TEXT
		elseif ph == "Starting" then
			local left = (STATE:GetAttribute("StartsAt") or 0) - sNow
			status.Text = string.format("🔥 Match starts in %d…", math.max(1, math.ceil(left)))
			status.TextColor3 = Color3.fromRGB(255, 220, 120)
		else
			status.Text = "⏳ Match in progress — join the next one!"
			status.TextColor3 = Color3.fromRGB(255, 220, 120)
		end
		startBtn.Visible = queued ~= nil and ph == "Starting"
		leaveBtn.Visible = queued ~= nil
	end
	local live = ph == "Faceoff" or ph == "Playing" or ph == "Goal" or ph == "Ended"
	bar.Visible = live and (mine ~= nil or (r and (r.Position - C).Magnitude < 75))
	if bar.Visible then
		blueScore.Text = tostring(STATE:GetAttribute("BlueScore") or 0)
		redScore.Text = tostring(STATE:GetAttribute("RedScore") or 0)
		midText.Text = ph == "Goal" and "GOAL!" or (ph == "Faceoff" and "FACE-OFF" or ("FIRST TO " .. (STATE:GetAttribute("WinGoals") or 3)))
	end
	hud.Visible = mine ~= nil and live
	if hud.Visible then
		local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
		if ph == "Faceoff" then
			hint.Text = "Face-off — get ready!"
		elseif charging then
			hint.Text = "Release to shoot!"
		elseif hasPuck() then
			hint.Text = touch and "Hold SHOOT • tap PASS" or "Hold click: shoot • Right click: pass"
		else
			hint.Text = touch and "Skate to the puck • DASH to poke it away" or "Skate to the puck • Space: dash / poke check"
		end
		charge.Visible = charging
		if charging then
			local f = (power() - MIN_POWER) / (1 - MIN_POWER)
			chargeFill.Size = UDim2.fromScale(f, 1)
			chargeFill.BackgroundColor3 = Color3.fromRGB(120, 220, 255):Lerp(Color3.fromRGB(255, 120, 90), f)
		end
	end
end)

-- local sounds that don't need the server: the puck's own board bounces are sent by the server
player.CharacterAdded:Connect(function()
	charging = false
	vel = Vector3.zero
end)
