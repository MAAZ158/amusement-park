-- Go-Kart Racing (client): lobby menu, kart picker, driving, race HUD and results.
-- The server (KartRace) owns the race; this script only shows it and sends requests.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("KartRemotes")
local Request = remotes:WaitForChild("Request")
local Notify = remotes:WaitForChild("Notify")
local STATE = remotes:WaitForChild("State")
local KartDrive = require(ReplicatedStorage:WaitForChild("KartDrive"))
local MODELS = ReplicatedStorage:WaitForChild("KartModels")

local GK = workspace:WaitForChild("GoKarts")
local LOBBY = GK:WaitForChild("Lobby")
local ZMIN, ZMAX = LOBBY:GetAttribute("ZoneMin"), LOBBY:GetAttribute("ZoneMax")

local ITEM_ICON = { Nitro = "🔥", Oil = "🛢️", Shield = "🛡️", Rocket = "🚀" }
local ITEM_TEXT = {
	Nitro = "NITRO - huge speed boost",
	Oil = "OIL - drop a slick behind you",
	Shield = "SHIELD - blocks one hit",
	Rocket = "ROCKET - hits the racer ahead",
}
local PLACE = { "1st", "2nd", "3rd", "4th", "5th", "6th" }

local function now()
	return workspace:GetServerTimeNow()
end

local function decode(attr)
	local raw = STATE:GetAttribute(attr)
	if type(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok, v = pcall(HttpService.JSONDecode, HttpService, raw)
	return ok and type(v) == "table" and v or {}
end

local function fmtTime(t)
	if not t then
		return "--:--.--"
	end
	t = math.max(0, t)
	return string.format("%d:%05.2f", t // 60, t % 60)
end

---------------------------------------------------------------- karts list
local KARTS = MODELS:GetChildren()
table.sort(KARTS, function(a, b)
	return (a:GetAttribute("Order") or 0) < (b:GetAttribute("Order") or 0)
end)
local function kartIndex(id)
	for i, m in KARTS do
		if m.Name == id then
			return i
		end
	end
	return 1
end
local function kartName(id)
	local m = MODELS:FindFirstChild(id or "")
	return m and m:GetAttribute("KartName") or id or "?"
end

---------------------------------------------------------------- ui helpers
local gui = Instance.new("ScreenGui")
gui.Name = "KartGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5 -- above the coin HUD, which otherwise covers the kart picker on phones
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local DARK = Color3.fromRGB(22, 24, 34)
local PANEL = Color3.fromRGB(34, 37, 52)
local ACCENT = Color3.fromRGB(255, 196, 0)
local RED = Color3.fromRGB(230, 60, 60)
local GREEN = Color3.fromRGB(60, 200, 100)
local BLUE = Color3.fromRGB(60, 140, 240)
local GREY = Color3.fromRGB(80, 84, 100)

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = o
end
local function stroke(o, color, th)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.new(0, 0, 0)
	s.Thickness = th or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = o
	return s
end
local function frame(parent, size, pos, color, transp)
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos or UDim2.new()
	f.BackgroundColor3 = color or PANEL
	f.BackgroundTransparency = transp or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end
local function label(parent, text, size, pos, textSize, color, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos or UDim2.new()
	l.Text = text
	l.TextSize = textSize or 16
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.Font = font or Enum.Font.GothamBold
	l.TextWrapped = true
	l.Parent = parent
	return l
end
local function button(parent, text, size, pos, color, onClick)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.new()
	b.BackgroundColor3 = color or GREY
	b.AutoButtonColor = true
	b.Text = text
	b.TextSize = 16
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBlack
	b.BorderSizePixel = 0
	b.Parent = parent
	corner(b, 8)
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

---------------------------------------------------------------- lobby panel
local lobbyPanel = frame(gui, UDim2.fromOffset(380, 560), UDim2.new(0, 16, 0.5, -250), DARK, 0.05)
lobbyPanel.Name = "Lobby"
corner(lobbyPanel, 14)
stroke(lobbyPanel, ACCENT, 3)
lobbyPanel.Visible = false
local lobbyScale = Instance.new("UIScale")
lobbyScale.Parent = lobbyPanel

local titleBar = frame(lobbyPanel, UDim2.new(1, 0, 0, 46), nil, RED)
corner(titleBar, 14)
label(titleBar, "🏎️  GO-KART RACING", UDim2.fromScale(1, 1), nil, 22, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
local statusLabel = label(lobbyPanel, "", UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 50), 14, ACCENT)

-- racers in the lobby
label(lobbyPanel, "RACERS", UDim2.new(0, 100, 0, 18), UDim2.fromOffset(12, 84), 13, Color3.fromRGB(170, 175, 200)).TextXAlignment =
	Enum.TextXAlignment.Left
local rows = {}
for i = 1, 4 do
	local r = frame(lobbyPanel, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 102 + (i - 1) * 29), PANEL)
	corner(r, 6)
	local name = label(r, "", UDim2.new(0.62, -8, 1, 0), UDim2.fromOffset(8, 0), 14)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local tag = label(r, "", UDim2.new(0.38, -8, 1, 0), UDim2.new(0.62, 0, 0, 0), 13)
	tag.TextXAlignment = Enum.TextXAlignment.Right
	rows[i] = { frame = r, name = name, tag = tag }
end

-- settings (host only)
local setY = 222
local hostNote = label(lobbyPanel, "", UDim2.new(1, -24, 0, 16), UDim2.fromOffset(12, setY), 12, Color3.fromRGB(170, 175, 200), Enum.Font.Gotham)
hostNote.TextXAlignment = Enum.TextXAlignment.Left
label(lobbyPanel, "LAPS", UDim2.fromOffset(60, 26), UDim2.fromOffset(12, setY + 20), 13).TextXAlignment = Enum.TextXAlignment.Left
local lapButtons = {}
for i, n in { 1, 3, 5, 10 } do
	lapButtons[n] = button(lobbyPanel, tostring(n), UDim2.fromOffset(56, 26), UDim2.fromOffset(110 + (i - 1) * 64, setY + 20), GREY, function()
		Request:FireServer("laps", n)
	end)
end
label(lobbyPanel, "AI LEVEL", UDim2.fromOffset(90, 26), UDim2.fromOffset(12, setY + 52), 13).TextXAlignment = Enum.TextXAlignment.Left
local diffButtons = {}
for i, d in { "Easy", "Medium", "Hard" } do
	diffButtons[d] = button(lobbyPanel, d, UDim2.fromOffset(80, 26), UDim2.fromOffset(110 + (i - 1) * 86, setY + 52), GREY, function()
		Request:FireServer("difficulty", d)
	end)
end
label(lobbyPanel, "AI RACERS", UDim2.fromOffset(90, 26), UDim2.fromOffset(12, setY + 84), 13).TextXAlignment = Enum.TextXAlignment.Left
local fillButton = button(lobbyPanel, "", UDim2.fromOffset(252, 26), UDim2.fromOffset(110, setY + 84), GREY, function()
	Request:FireServer("fillAI", not STATE:GetAttribute("FillAI"))
end)

-- kart picker
local pickY = setY + 120
local picker = frame(lobbyPanel, UDim2.new(1, -24, 0, 148), UDim2.fromOffset(12, pickY), PANEL)
corner(picker, 10)
local vp = Instance.new("ViewportFrame")
vp.Size = UDim2.fromOffset(150, 128)
vp.Position = UDim2.fromOffset(34, 10)
vp.BackgroundColor3 = Color3.fromRGB(50, 54, 74)
vp.BorderSizePixel = 0
vp.LightDirection = Vector3.new(-1, -2, -1)
vp.Ambient = Color3.fromRGB(170, 170, 180)
vp.Parent = picker
corner(vp, 8)
local vpCam = Instance.new("Camera")
vpCam.FieldOfView = 40
vpCam.Parent = vp
vp.CurrentCamera = vpCam
local prevBtn = button(picker, "◀", UDim2.fromOffset(26, 128), UDim2.fromOffset(4, 10), GREY)
local nextBtn = button(picker, "▶", UDim2.fromOffset(26, 128), UDim2.fromOffset(188, 10), GREY)
local kName = label(picker, "", UDim2.fromOffset(130, 22), UDim2.fromOffset(220, 6), 16, ACCENT, Enum.Font.GothamBlack)
kName.TextXAlignment = Enum.TextXAlignment.Left
local kTag = label(picker, "", UDim2.fromOffset(130, 34), UDim2.fromOffset(220, 28), 11, Color3.fromRGB(200, 205, 225), Enum.Font.Gotham)
kTag.TextXAlignment = Enum.TextXAlignment.Left
kTag.TextYAlignment = Enum.TextYAlignment.Top
local bars = {}
for i, s in { "SPEED", "ACCEL", "HANDLING" } do
	local y = 66 + (i - 1) * 24
	label(picker, s, UDim2.fromOffset(130, 12), UDim2.fromOffset(220, y), 10, Color3.fromRGB(170, 175, 200)).TextXAlignment =
		Enum.TextXAlignment.Left
	local back = frame(picker, UDim2.fromOffset(120, 8), UDim2.fromOffset(220, y + 13), Color3.fromRGB(20, 22, 30))
	corner(back, 4)
	local fill = frame(back, UDim2.fromScale(0.5, 1), nil, ACCENT)
	corner(fill, 4)
	bars[s] = fill
end

local pickIndex = kartIndex(player:GetAttribute("KartChoice") or KARTS[1].Name)
local previewModel, previewCF, previewRadius

-- ownership / shop (display only: the server decides every purchase)
local Catalog = require(ReplicatedStorage:WaitForChild("KartCatalog"))
local ShopRequest = ReplicatedStorage:WaitForChild("ShopRequest")
local function owns(id)
	local list = player:GetAttribute("OwnedKarts") or ",Blaze,"
	return string.find(list, "," .. id .. ",", 1, true) ~= nil
end
local buyBtn = button(picker, "", UDim2.fromOffset(150, 40), UDim2.fromOffset(34, 98), Color3.fromRGB(230, 150, 20), function()
	local m = KARTS[pickIndex]
	if m and not owns(m.Name) then
		ShopRequest:FireServer(m.Name)
	end
end)
buyBtn.TextSize = 14
buyBtn.ZIndex = 5
buyBtn.Visible = false
local function refreshBuy()
	local m = KARTS[pickIndex]
	local skin = m and Catalog.get(m.Name)
	if not m or owns(m.Name) or not skin then
		buyBtn.Visible = false
		return
	end
	local token = (player:GetAttribute("DiscountTokens") or 0) > 0
	local price = Catalog.priceFor(skin, token)
	buyBtn.Text = ("🔒 BUY %d 💰%s"):format(price, token and " (-50%)" or "")
	buyBtn.Visible = true
end
local wasOwned = {}
for _, k in KARTS do
	wasOwned[k.Name] = owns(k.Name)
end
player:GetAttributeChangedSignal("OwnedKarts"):Connect(function()
	local m = KARTS[pickIndex]
	local justBought = m and owns(m.Name) and not wasOwned[m.Name]
	for _, k in KARTS do
		wasOwned[k.Name] = owns(k.Name)
	end
	refreshBuy()
	if justBought then
		Request:FireServer("kart", m.Name) -- just bought the one on screen: equip it
	end
end)
player:GetAttributeChangedSignal("DiscountTokens"):Connect(refreshBuy)

local function showKart(i, send)
	pickIndex = (i - 1) % #KARTS + 1
	local m = KARTS[pickIndex]
	if previewModel then
		previewModel:Destroy()
	end
	previewModel = m:Clone()
	for _, d in previewModel:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Constraint") then
			d:Destroy()
		end
	end
	previewModel.Parent = vp
	local cf, size = previewModel:GetBoundingBox()
	previewCF = cf
	previewRadius = size.Magnitude * 0.5
	kName.Text = m:GetAttribute("KartName") or m.Name
	kTag.Text = m:GetAttribute("Tagline") or ""
	local function bar(name, v, lo, hi)
		bars[name].Size = UDim2.fromScale(math.clamp((v - lo) / (hi - lo), 0.08, 1), 1)
		bars[name].BackgroundColor3 = m:GetAttribute("Color") or ACCENT
	end
	bar("SPEED", m:GetAttribute("MaxSpeed") or 80, 74, 90)
	bar("ACCEL", m:GetAttribute("Accel") or 35, 24, 42)
	bar("HANDLING", m:GetAttribute("Turn") or 2, 1.6, 2.35)
	refreshBuy()
	if send and owns(m.Name) then
		Request:FireServer("kart", m.Name)
	end
end
prevBtn.Activated:Connect(function()
	showKart(pickIndex - 1, true)
end)
nextBtn.Activated:Connect(function()
	showKart(pickIndex + 1, true)
end)
showKart(pickIndex, false)

-- main buttons
local joinBtn = button(lobbyPanel, "JOIN RACE", UDim2.new(0.5, -18, 0, 46), UDim2.new(0, 12, 1, -58), BLUE)
local readyBtn = button(lobbyPanel, "READY!", UDim2.new(0.5, -18, 0, 46), UDim2.new(0.5, 6, 1, -58), GREEN)
joinBtn.TextSize = 18
readyBtn.TextSize = 18
local closeBtn = button(lobbyPanel, "✕", UDim2.fromOffset(30, 30), UDim2.new(1, -38, 0, 8), Color3.fromRGB(150, 30, 30))
closeBtn.Text = "X"
local hidden = false -- player closed the panel while just looking around
local readInput -- forward
local pedals = { gas = false, brake = false, left = false, right = false }
local reopenBtn = button(gui, "🏎️ RACE MENU", UDim2.fromOffset(150, 40), UDim2.new(0, 16, 0.5, -20), RED)
reopenBtn.Visible = false
closeBtn.Activated:Connect(function()
	hidden = true
end)
reopenBtn.Activated:Connect(function()
	hidden = false
end)

---------------------------------------------------------------- race HUD
local hud = Instance.new("Frame")
hud.Name = "HUD"
hud.BackgroundTransparency = 1
hud.Size = UDim2.fromScale(1, 1)
hud.Visible = false
hud.Parent = gui

local posBox = frame(hud, UDim2.fromOffset(170, 96), UDim2.fromOffset(16, 215), DARK, 0.2)
corner(posBox, 12)
stroke(posBox, ACCENT, 2)
local posLabel = label(posBox, "1st", UDim2.new(1, 0, 0, 52), UDim2.fromOffset(0, 2), 46, ACCENT, Enum.Font.GothamBlack)
local lapLabel = label(posBox, "LAP 1/3", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 52), 18)
local timeLabel = label(posBox, "0:00.00", UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 74), 15, Color3.fromRGB(200, 205, 225), Enum.Font.Code)

local quitArmed = 0
local quitBtn = button(hud, "🏳️ QUIT RACE", UDim2.fromOffset(170, 30), UDim2.fromOffset(16, 318), Color3.fromRGB(120, 40, 40))
quitBtn.TextSize = 14
quitBtn.Activated:Connect(function()
	-- press twice so nobody quits by accident
	if os.clock() - quitArmed > 3 then
		quitArmed = os.clock()
		quitBtn.Text = "TAP AGAIN TO QUIT"
		task.delay(3, function()
			quitBtn.Text = "🏳️ QUIT RACE"
		end)
		return
	end
	quitArmed = 0
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if hum and hum.SeatPart then
		hum.Sit = false
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end)

local speedBox = frame(hud, UDim2.fromOffset(150, 70), UDim2.new(0.5, -75, 1, -110), DARK, 0.2)
corner(speedBox, 12)
local speedLabel = label(speedBox, "0", UDim2.new(1, 0, 0, 46), UDim2.fromOffset(0, 2), 42, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
label(speedBox, "MPH", UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 48), 13, Color3.fromRGB(170, 175, 200))

local itemBox = frame(hud, UDim2.fromOffset(84, 84), UDim2.new(0.5, -42, 0, 56), DARK, 0.15)
corner(itemBox, 14)
local itemStroke = stroke(itemBox, Color3.new(1, 1, 1), 3)
local itemIcon = label(itemBox, "", UDim2.fromScale(1, 1), nil, 46)
local itemHint = label(hud, "", UDim2.fromOffset(300, 18), UDim2.new(0.5, -150, 0, 144), 14)
itemHint.TextStrokeTransparency = 0.4

local standBox = frame(hud, UDim2.fromOffset(210, 30), UDim2.new(1, -226, 0, 230), DARK, 0.25)
corner(standBox, 10)
local standList = Instance.new("UIListLayout")
standList.Padding = UDim.new(0, 2)
standList.Parent = standBox
local standPad = Instance.new("UIPadding")
standPad.PaddingTop = UDim.new(0, 6)
standPad.PaddingLeft = UDim.new(0, 8)
standPad.PaddingRight = UDim.new(0, 8)
standPad.Parent = standBox
local standRows = {}
for i = 1, 6 do
	local l = label(standBox, "", UDim2.new(1, 0, 0, 20), nil, 14)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.LayoutOrder = i
	l.Visible = false
	standRows[i] = l
end

local bigText = label(gui, "", UDim2.new(1, 0, 0, 140), UDim2.new(0, 0, 0.3, -70), 110, ACCENT, Enum.Font.GothamBlack)
bigText.TextStrokeTransparency = 0
bigText.TextStrokeColor3 = Color3.new(0, 0, 0)
bigText.Visible = false
local subText = label(gui, "", UDim2.new(1, 0, 0, 40), UDim2.new(0, 0, 0.3, 70), 28, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
subText.TextStrokeTransparency = 0.2
subText.Visible = false

local toastLabel = label(hud, "", UDim2.new(1, 0, 0, 44), UDim2.new(0, 0, 0.62, 0), 30, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
toastLabel.TextStrokeTransparency = 0
toastLabel.TextTransparency = 1
toastLabel.TextStrokeTransparency = 1
local toastToken = 0
local function toast(text, color, seconds)
	toastToken += 1
	local my = toastToken
	toastLabel.Text = text
	toastLabel.TextColor3 = color or Color3.new(1, 1, 1)
	toastLabel.TextTransparency = 0
	toastLabel.TextStrokeTransparency = 0
	task.delay(seconds or 1.6, function()
		if my == toastToken then
			TweenService:Create(toastLabel, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local flash = frame(gui, UDim2.fromScale(1, 1), nil, RED, 1)
flash.ZIndex = 0
local function flashScreen(color)
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 0.55
	TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
end

local helpLabel = label(hud, "", UDim2.fromOffset(520, 20), UDim2.new(0.5, -260, 1, -30), 13, Color3.fromRGB(220, 225, 240), Enum.Font.Gotham)
helpLabel.TextStrokeTransparency = 0.5
helpLabel.Text = "W/S or ↑/↓ drive & brake • A/D or ←/→ steer • E use item • R reset kart"

-- touch buttons
local touchItem = button(hud, "ITEM", UDim2.fromOffset(84, 84), UDim2.new(1, -110, 1, -290), Color3.fromRGB(230, 140, 0), function()
	Request:FireServer("item")
end)
corner(touchItem, 42)
local touchReset = button(hud, "RESET", UDim2.fromOffset(64, 64), UDim2.new(1, -200, 1, -250), GREY, function()
	Request:FireServer("reset")
end)
corner(touchReset, 32)
touchItem.Visible = false
touchReset.Visible = false
-- touch pedals: steer on the left, gas/brake on the right
local pedalFrame = Instance.new("Frame")
pedalFrame.BackgroundTransparency = 1
pedalFrame.Size = UDim2.fromScale(1, 1)
pedalFrame.Visible = false
pedalFrame.Parent = hud
local function pedal(text, size, pos, color, field)
	local b = button(pedalFrame, text, size, pos, color)
	b.BackgroundTransparency = 0.25
	b.TextSize = 24
	b.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
			pedals[field] = true
		end
	end)
	b.InputEnded:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
			pedals[field] = false
		end
	end)
end
pedal("◀", UDim2.fromOffset(80, 80), UDim2.new(0, 20, 1, -110), GREY, "left")
pedal("▶", UDim2.fromOffset(80, 80), UDim2.new(0, 112, 1, -110), GREY, "right")
pedal("GAS", UDim2.fromOffset(90, 90), UDim2.new(1, -110, 1, -120), GREEN, "gas")
pedal("BRAKE", UDim2.fromOffset(80, 70), UDim2.new(1, -210, 1, -100), RED, "brake")

---------------------------------------------------------------- results
local resultsPanel = frame(gui, UDim2.fromOffset(460, 400), UDim2.new(0.5, -230, 0.5, -200), DARK, 0.04)
corner(resultsPanel, 16)
stroke(resultsPanel, ACCENT, 3)
resultsPanel.Visible = false
local resultsScale = Instance.new("UIScale")
resultsScale.Parent = resultsPanel
local resTitle = label(resultsPanel, "🏁 RACE RESULTS", UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 8), 28, ACCENT, Enum.Font.GothamBlack)
local resSub = label(resultsPanel, "", UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 50), 16)
local resRows = {}
for i = 1, 6 do
	local r = frame(resultsPanel, UDim2.new(1, -40, 0, 34), UDim2.fromOffset(20, 80 + (i - 1) * 38), PANEL)
	corner(r, 8)
	local place = label(r, "", UDim2.fromOffset(50, 34), UDim2.fromOffset(6, 0), 20, ACCENT, Enum.Font.GothamBlack)
	local name = label(r, "", UDim2.new(1, -200, 1, 0), UDim2.fromOffset(60, 0), 15)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local t = label(r, "", UDim2.fromOffset(130, 34), UDim2.new(1, -136, 0, 0), 15, Color3.fromRGB(210, 215, 235), Enum.Font.Code)
	t.TextXAlignment = Enum.TextXAlignment.Right
	r.Visible = false
	resRows[i] = { frame = r, place = place, name = name, time = t }
end
local againBtn = button(resultsPanel, "🔁 RACE AGAIN", UDim2.new(0.5, -26, 0, 48), UDim2.new(0, 20, 1, -62), GREEN)
local parkBtn = button(resultsPanel, "🎡 BACK TO PARK", UDim2.new(0.5, -26, 0, 48), UDim2.new(0.5, 6, 1, -62), BLUE)
againBtn.TextSize = 18
parkBtn.TextSize = 18
local resultsDismissed = false
local wantAgain = false
againBtn.Activated:Connect(function()
	wantAgain = true
	Request:FireServer("again")
end)
parkBtn.Activated:Connect(function()
	resultsDismissed = true
	wantAgain = false
	Request:FireServer("park")
end)

---------------------------------------------------------------- state
local function myLobbyEntry()
	for _, e in decode("Lobby") do
		if e.id == player.UserId then
			return e
		end
	end
	return nil
end

local function inZone()
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart")
	if not root or not ZMIN then
		return false
	end
	local p = root.Position
	return p.X >= ZMIN.X and p.X <= ZMAX.X and p.Z >= ZMIN.Z and p.Z <= ZMAX.Z and p.Y <= ZMAX.Y + 20
end

local function myKart()
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if seat and seat:IsA("VehicleSeat") then
		local kart = seat.Parent
		if kart and kart:GetAttribute("Owner") == player.UserId then
			return kart, seat, hum
		end
	end
	return nil, nil, hum
end

local function refreshLobby()
	local phase = STATE:GetAttribute("Phase") or "Lobby"
	local list = decode("Lobby")
	local me = myLobbyEntry()
	local hostId = STATE:GetAttribute("Host") or 0
	local amHost = hostId == player.UserId or hostId == 0
	statusLabel.Text = STATE:GetAttribute("Message") or ""
	local ai = STATE:GetAttribute("AICount") or 0
	for i, row in rows do
		local e = list[i]
		if e then
			row.frame.Visible = true
			row.name.Text = (e.id == hostId and "👑 " or "") .. e.name .. "  •  " .. kartName(e.kart)
			row.tag.Text = e.ready and "✅ READY" or "⏳ not ready"
			row.tag.TextColor3 = e.ready and GREEN or Color3.fromRGB(200, 200, 200)
			row.frame.BackgroundColor3 = e.id == player.UserId and Color3.fromRGB(50, 60, 90) or PANEL
		elseif i <= #list + ai and STATE:GetAttribute("FillAI") then
			row.frame.Visible = true
			row.name.Text = "🤖 AI racer"
			row.tag.Text = STATE:GetAttribute("Difficulty") or ""
			row.tag.TextColor3 = Color3.fromRGB(170, 175, 200)
			row.frame.BackgroundColor3 = PANEL
		else
			row.frame.Visible = true
			row.name.Text = "— open slot —"
			row.tag.Text = ""
			row.frame.BackgroundColor3 = Color3.fromRGB(28, 30, 42)
		end
	end
	hostNote.Text = amHost and "Race settings:" or "Race settings (the 👑 host chooses):"
	local laps = STATE:GetAttribute("Laps") or 3
	for n, b in lapButtons do
		b.BackgroundColor3 = n == laps and ACCENT or GREY
		b.TextColor3 = n == laps and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
		b.AutoButtonColor = amHost
	end
	local diff = STATE:GetAttribute("Difficulty") or "Medium"
	local dcol = { Easy = GREEN, Medium = Color3.fromRGB(230, 150, 0), Hard = RED }
	for d, b in diffButtons do
		b.BackgroundColor3 = d == diff and dcol[d] or GREY
		b.AutoButtonColor = amHost
	end
	local fill = STATE:GetAttribute("FillAI")
	fillButton.Text = fill and "🤖 ON - fill empty slots" or "OFF - humans only"
	fillButton.BackgroundColor3 = fill and BLUE or GREY
	fillButton.AutoButtonColor = amHost

	if phase ~= "Lobby" then
		joinBtn.Text = "RACE ON..."
		joinBtn.BackgroundColor3 = GREY
		readyBtn.Visible = false
	elseif me then
		joinBtn.Text = "LEAVE"
		joinBtn.BackgroundColor3 = RED
		readyBtn.Visible = true
		readyBtn.Text = me.ready and "✅ READY" or "READY!"
		readyBtn.BackgroundColor3 = me.ready and Color3.fromRGB(40, 140, 70) or GREEN
	else
		joinBtn.Text = #list >= 4 and "LOBBY FULL" or "JOIN RACE"
		joinBtn.BackgroundColor3 = #list >= 4 and GREY or BLUE
		readyBtn.Visible = false
	end
	if me and me.kart and KARTS[pickIndex].Name ~= me.kart then
		showKart(kartIndex(me.kart), false)
	end
end

joinBtn.Activated:Connect(function()
	if STATE:GetAttribute("Phase") ~= "Lobby" then
		return
	end
	if myLobbyEntry() then
		Request:FireServer("leave")
	else
		if owns(KARTS[pickIndex].Name) then
			Request:FireServer("kart", KARTS[pickIndex].Name)
		else
			Request:FireServer("kart", player:GetAttribute("KartChoice") or "Blaze") -- can't race a locked kart
		end
		Request:FireServer("join")
	end
end)
readyBtn.Activated:Connect(function()
	Request:FireServer("ready")
end)
STATE.AttributeChanged:Connect(function(a)
	if a == "Lobby" or a == "Host" or a == "Laps" or a == "Difficulty" or a == "FillAI" or a == "AICount" or a == "Message" or a == "Phase" then
		refreshLobby()
	end
	if a == "Phase" then
		local ph = STATE:GetAttribute("Phase")
		if ph ~= "Results" then
			resultsDismissed = false
			wantAgain = false
		end
	end
end)
refreshLobby()

---------------------------------------------------------------- results panel
local function refreshResults()
	local res = decode("Results")
	local mine = false
	for _, e in res do
		if e.id == player.UserId then
			mine = true
		end
	end
	local show = STATE:GetAttribute("Phase") == "Results" and mine and not resultsDismissed
	resultsPanel.Visible = show
	if not show then
		return
	end
	resSub.Text = STATE:GetAttribute("Message") or ""
	for i, row in resRows do
		local e = res[i]
		row.frame.Visible = e ~= nil
		if e then
			row.place.Text = e.dnf and "DNF" or (PLACE[e.place] or tostring(e.place))
			row.place.TextColor3 = e.place == 1 and not e.dnf and ACCENT or Color3.fromRGB(200, 205, 225)
			row.name.Text = (e.ai and "🤖 " or "") .. e.name .. "  •  " .. kartName(e.kart)
			row.time.Text = e.time and fmtTime(e.time) or (tostring(e.laps or 0) .. " laps")
			row.frame.BackgroundColor3 = e.id == player.UserId and Color3.fromRGB(50, 60, 90) or PANEL
		end
	end
	local left = math.max(0, math.ceil((STATE:GetAttribute("ResultsUntil") or 0) - now()))
	againBtn.Text = wantAgain and ("⏳ WAITING... " .. left) or "🔁 RACE AGAIN"
	againBtn.BackgroundColor3 = wantAgain and Color3.fromRGB(40, 140, 70) or GREEN
end

---------------------------------------------------------------- notifications
Notify.OnClientEvent:Connect(function(kind, a, b)
	if kind == "item" then
		toast(ITEM_ICON[a] and (ITEM_ICON[a] .. " " .. a:upper() .. "!") or "ITEM!", ACCENT, 1.2)
		TweenService:Create(itemBox, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true), {
			Size = UDim2.fromOffset(100, 100),
		}):Play()
	elseif kind == "used" then
		if a == "Nitro" then
			flashScreen(Color3.fromRGB(255, 140, 0))
		end
	elseif kind == "hit" then
		flashScreen(RED)
		toast("💥 " .. tostring(a or "HIT!"), RED, 1.4)
	elseif kind == "blocked" then
		flashScreen(BLUE)
		toast("🛡️ " .. tostring(a or "Blocked!"), BLUE, 1.4)
	elseif kind == "lap" then
		if a == b then
			toast("🏁 FINAL LAP!", ACCENT, 2)
		else
			toast("LAP " .. tostring(a) .. "/" .. tostring(b), Color3.new(1, 1, 1), 1.6)
		end
	elseif kind == "turbo" then
		toast("⚡ TURBO!", Color3.fromRGB(80, 220, 255), 0.8)
	elseif kind == "finish" then
		bigText.Text = "FINISH!"
		bigText.Visible = true
		subText.Text = (PLACE[a] or tostring(a)) .. " place  •  " .. fmtTime(b)
		subText.Visible = true
		task.delay(3, function()
			bigText.Visible = false
			subText.Visible = false
		end)
	elseif kind == "reset" then
		local kart = myKart()
		if kart then
			KartDrive.reset(kart)
		end
		toast("↩️ Back on track", Color3.new(1, 1, 1), 1)
	elseif kind == "results" then
		resultsDismissed = false
		wantAgain = false
	end
end)

---------------------------------------------------------------- input
local function onItem(_, state)
	if state == Enum.UserInputState.Begin and myKart() then
		Request:FireServer("item")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end
local function onReset(_, state)
	if state == Enum.UserInputState.Begin and myKart() then
		Request:FireServer("reset")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end
local bound = false
local function setBindings(on)
	if on == bound then
		return
	end
	bound = on
	if on then
		ContextActionService:BindAction("KartItem", onItem, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX, Enum.KeyCode.LeftShift)
		ContextActionService:BindAction("KartReset", onReset, false, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
	else
		ContextActionService:UnbindAction("KartItem")
		ContextActionService:UnbindAction("KartReset")
	end
end

---------------------------------------------------------------- per frame
local spinners = {}
for _, m in LOBBY:WaitForChild("Showroom"):GetChildren() do
	if m:IsA("Model") and m:GetAttribute("Spin") then
		table.insert(spinners, { model = m, base = m:GetPivot() })
	end
end
local boxes = {}
local boxFolder = GK:FindFirstChild("Pickups") and GK.Pickups:FindFirstChild("ItemBoxes")
if boxFolder then
	for _, b in boxFolder:GetChildren() do
		if b:IsA("BasePart") then
			table.insert(boxes, { part = b, base = b.CFrame })
		end
	end
end

local wasInKart = false
local lastStandings = 0

-- keyboard (WASD / arrows), gamepad (stick + triggers) and on-screen pedals
local function padStick()
	if not UserInputService.GamepadEnabled then
		return Vector3.zero
	end
	for _, st in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if st.KeyCode == Enum.KeyCode.Thumbstick1 then
			return st.Position
		end
	end
	return Vector3.zero
end
local function key(a, b)
	return UserInputService:IsKeyDown(a) or UserInputService:IsKeyDown(b)
end
function readInput(seat)
	local throttle, steer = 0, 0
	if not UserInputService:GetFocusedTextBox() then
		if key(Enum.KeyCode.W, Enum.KeyCode.Up) then throttle += 1 end
		if key(Enum.KeyCode.S, Enum.KeyCode.Down) then throttle -= 1 end
		if key(Enum.KeyCode.D, Enum.KeyCode.Right) then steer += 1 end
		if key(Enum.KeyCode.A, Enum.KeyCode.Left) then steer -= 1 end
	end
	if pedals.gas then throttle += 1 end
	if pedals.brake then throttle -= 1 end
	if pedals.right then steer += 1 end
	if pedals.left then steer -= 1 end
	if UserInputService.GamepadEnabled then
		local mv = padStick()
		if math.abs(mv.X) > 0.15 and steer == 0 then
			steer = mv.X
		end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2) then
			throttle = 1
		elseif UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL2) then
			throttle = -1
		elseif throttle == 0 and math.abs(mv.Y) > 0.15 then
			throttle = mv.Y
		end
	end
	if throttle == 0 and steer == 0 then
		throttle, steer = seat.ThrottleFloat, seat.SteerFloat
	end
	return math.clamp(throttle, -1, 1), math.clamp(steer, -1, 1)
end

RunService.Heartbeat:Connect(function(dt)
	local t = os.clock()
	local phase = STATE:GetAttribute("Phase") or "Lobby"
	local kart, seat, hum = myKart()

	-- drive my own kart (I own its physics)
	if kart then
		local throttle, steer = readInput(seat)
		KartDrive.step(kart, throttle, steer, dt, now())
	end
	if (kart ~= nil) ~= wasInKart then
		wasInKart = kart ~= nil
		if hum then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, not wasInKart)
		end
		setBindings(wasInKart)
	end

	-- race HUD
	local racers = (phase == "Countdown" or phase == "Racing" or phase == "Results") and decode("Racers") or {}
	local myPos, me
	for i, r in racers do
		if r.id == player.UserId then
			myPos, me = i, r
		end
	end
	local racing = me ~= nil and (phase == "Countdown" or phase == "Racing")
	hud.Visible = racing
	local touch = UserInputService.TouchEnabled
	touchItem.Visible = racing and touch
	touchReset.Visible = racing and touch
	pedalFrame.Visible = racing and touch
	if not pedalFrame.Visible then
		pedals.gas, pedals.brake, pedals.left, pedals.right = false, false, false, false
	end
	helpLabel.Visible = racing and not touch
	if racing then
		posLabel.Text = PLACE[myPos] or tostring(myPos)
		posLabel.TextColor3 = myPos == 1 and ACCENT or Color3.new(1, 1, 1)
		local total = STATE:GetAttribute("RaceLaps") or STATE:GetAttribute("Laps") or 3
		lapLabel.Text = me.done and "FINISHED" or ("LAP " .. tostring(me.lap) .. "/" .. tostring(total))
		local start = STATE:GetAttribute("RaceStart") or STATE:GetAttribute("GoAt")
		if me.done and me.time then
			timeLabel.Text = fmtTime(me.time)
		elseif start and now() > start then
			timeLabel.Text = fmtTime(now() - start)
		else
			timeLabel.Text = fmtTime(0)
		end
		local sp = kart and KartDrive.speed(kart) or 0
		speedLabel.Text = tostring(math.floor(math.abs(sp) * 0.9 + 0.5))
		local item = me.item
		itemIcon.Text = item and ITEM_ICON[item] or ""
		itemStroke.Color = item and ACCENT or Color3.fromRGB(90, 95, 110)
		itemHint.Text = item and ((ITEM_TEXT[item] or item) .. (touch and "  [ITEM]" or "  [E]")) or "drive through ❓ boxes for items"
		itemHint.TextColor3 = item and ACCENT or Color3.fromRGB(190, 195, 210)
		if t - lastStandings > 0.25 then
			lastStandings = t
			for i, l in standRows do
				local r = racers[i]
				l.Visible = r ~= nil
				if r then
					local tag = r.done and "🏁" or (r.dnf and "✖" or ("L" .. tostring(r.lap)))
					l.Text = string.format("%d. %s%s  %s", i, r.ai and "🤖 " or "", r.name, tag)
					l.TextColor3 = r.id == player.UserId and ACCENT or Color3.new(1, 1, 1)
				end
			end
			standBox.Size = UDim2.fromOffset(210, 12 + #racers * 22)
		end
	end

	-- countdown
	local goAt = STATE:GetAttribute("GoAt")
	if me and goAt and (phase == "Countdown" or phase == "Racing") then
		local left = goAt - now()
		if left > 3 then
			bigText.Visible = true
			bigText.Text = "GET READY"
			bigText.TextSize = 72
			bigText.TextColor3 = Color3.new(1, 1, 1)
		elseif left > 0 then
			bigText.Visible = true
			bigText.Text = tostring(math.ceil(left))
			bigText.TextSize = 130
			bigText.TextColor3 = RED
		elseif left > -1.2 then
			bigText.Visible = true
			bigText.Text = "GO!"
			bigText.TextSize = 140
			bigText.TextColor3 = GREEN
		elseif bigText.Text == "GO!" or bigText.Text == "GET READY" then
			bigText.Visible = false
			bigText.Text = ""
		end
	elseif bigText.Text == "GO!" or bigText.Text == "GET READY" or tonumber(bigText.Text) then
		bigText.Visible = false
		bigText.Text = ""
	end

	-- lobby panel
	local joined = myLobbyEntry() ~= nil
	local zone = inZone()
	local wantLobby = (zone or joined) and not racing and not resultsPanel.Visible
	if not zone and not joined then
		hidden = false
	end
	lobbyPanel.Visible = wantLobby and not hidden
	reopenBtn.Visible = wantLobby and hidden
	local cam = workspace.CurrentCamera
	local vh = cam and cam.ViewportSize.Y or 800
	lobbyScale.Scale = math.clamp(vh / 640, 0.55, 1)
	resultsScale.Scale = math.clamp(vh / 560, 0.6, 1)

	refreshResults()

	-- kart preview spin
	if lobbyPanel.Visible and previewModel and previewCF then
		local a = t * 0.8
		local camPos = previewCF.Position + Vector3.new(math.sin(a), 0.45, math.cos(a)).Unit * (previewRadius * 2.3)
		vpCam.CFrame = CFrame.lookAt(camPos, previewCF.Position)
	end

	-- showroom turntables and item boxes (just for looks)
	if zone then
		for _, s in spinners do
			s.model:PivotTo(s.base * CFrame.Angles(0, t * 0.6, 0))
		end
	end
	for _, b in boxes do
		if b.part.Parent then
			b.part.CFrame = b.base * CFrame.new(0, math.sin(t * 2 + b.base.X) * 0.4, 0) * CFrame.Angles(t * 0.7, t * 1.3, 0)
		end
	end
end)
