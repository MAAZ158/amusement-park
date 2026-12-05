-- Thrilltopia Café client: menu TVs + the order screen (counter and table service).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Menu = require(RS:WaitForChild("CafeMenu"))
local Remote = RS:WaitForChild("CafeRemote")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

local C = Color3.fromRGB
local BG = C(20, 24, 40)
local PANEL = C(26, 31, 50)
local TEXT = C(240, 244, 255)
local DIM = C(160, 172, 200)
local GOLD = C(255, 214, 90)
local GREEN = C(70, 200, 120)

local function isFree()
	return RS:GetAttribute("CafeFree") ~= false
end
local function priceText(item)
	return isFree() and "FREE" or ("🪙 " .. item.price)
end

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(p, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end
local function lbl(parent, props)
	local l = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }, parent)
	for k, v in props do
		l[k] = v
	end
	return l
end

local allItems = {}
for _, cat in Menu.Categories do
	for _, it in cat.items do
		table.insert(allItems, it)
	end
end
local function catOf(item)
	for _, cat in Menu.Categories do
		if cat.id == item.category then
			return cat
		end
	end
end

---------------------------------------------------------------- TV rendering
local function clear(frame)
	for _, c in frame:GetChildren() do
		c:Destroy()
	end
end

local function tickerBar(frame, W, H, idx)
	local bar = new("Frame", { Size = UDim2.new(1, 0, 0, H * 0.085), Position = UDim2.new(0, 0, 1, -H * 0.085), BackgroundColor3 = C(255, 214, 90), BorderSizePixel = 0 }, frame)
	lbl(bar, { Size = UDim2.fromScale(1, 1), Text = Menu.Ticker[idx % #Menu.Ticker + 1], TextColor3 = C(40, 30, 20), Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
end

local function background(frame, color)
	frame.BackgroundColor3 = BG
	new("UIGradient", { Color = ColorSequence.new(BG, color:Lerp(C(10, 12, 24), 0.7)), Rotation = 90 }, frame)
end

local function renderList(frame, cat, W, H, tick)
	clear(frame)
	background(frame, cat.color)
	local headH = H * 0.16
	local head = new("Frame", { Size = UDim2.new(1, 0, 0, headH), BackgroundColor3 = cat.color, BorderSizePixel = 0 }, frame)
	new("UIGradient", { Color = ColorSequence.new(cat.color, cat.color:Lerp(C(255, 255, 255), 0.25)), Rotation = 0 }, head)
	lbl(head, { Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(28, 0), Text = cat.emoji .. "  " .. cat.title, Font = Enum.Font.GothamBlack, TextColor3 = C(255, 255, 255), TextScaled = true })
	new("UIStroke", { Thickness = 2, Color = C(0, 0, 0), Transparency = 0.6 }, head:FindFirstChildOfClass("TextLabel"))
	local n = #cat.items
	local areaTop = headH + H * 0.02
	local areaH = H - areaTop - H * 0.11
	local rowH = math.min(areaH / n, H * 0.14)
	for i, it in cat.items do
		local y = areaTop + (i - 1) * rowH
		local row = new("Frame", { Position = UDim2.fromOffset(W * 0.03, y), Size = UDim2.new(0.94, 0, 0, rowH * 0.92), BackgroundColor3 = C(255, 255, 255), BackgroundTransparency = 0.93, BorderSizePixel = 0 }, frame)
		corner(row, 12)
		lbl(row, { Size = UDim2.new(0.08, 0, 1, 0), Position = UDim2.fromScale(0.015, 0), Text = it.emoji, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
		lbl(row, { Size = UDim2.new(0.5, 0, 0.55, 0), Position = UDim2.fromScale(0.11, 0.06), Text = it.name, Font = Enum.Font.GothamBlack, TextScaled = true })
		lbl(row, { Size = UDim2.new(0.55, 0, 0.3, 0), Position = UDim2.fromScale(0.11, 0.62), Text = it.desc, TextColor3 = DIM, Font = Enum.Font.Gotham, TextScaled = true })
		if it.tag then
			lbl(row, { Size = UDim2.new(0.15, 0, 0.36, 0), Position = UDim2.fromScale(0.66, 0.3), Text = "★ " .. it.tag, TextColor3 = it.tag == "NEW" and C(120, 255, 160) or GOLD, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
		end
		local pill = new("Frame", { Size = UDim2.new(0.14, 0, 0.62, 0), Position = UDim2.fromScale(0.84, 0.19), BackgroundColor3 = isFree() and GREEN or GOLD, BorderSizePixel = 0 }, row)
		corner(pill, 10)
		lbl(pill, { Size = UDim2.fromScale(1, 1), Text = priceText(it), TextColor3 = C(20, 30, 20), Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
	end
	tickerBar(frame, W, H, tick)
end

local function renderFeature(frame, item, W, H, tick, title)
	clear(frame)
	local cat = catOf(item)
	background(frame, cat.color)
	lbl(frame, { Size = UDim2.new(1, 0, 0.12, 0), Position = UDim2.fromScale(0, 0.03), Text = title or "★ CHEF'S PICK ★", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
	lbl(frame, { Size = UDim2.new(0.38, 0, 0.62, 0), Position = UDim2.fromScale(0.05, 0.17), Text = item.emoji, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
	lbl(frame, { Size = UDim2.new(0.52, 0, 0.2, 0), Position = UDim2.fromScale(0.44, 0.2), Text = item.name, Font = Enum.Font.GothamBlack, TextScaled = true, TextWrapped = true })
	lbl(frame, { Size = UDim2.new(0.5, 0, 0.22, 0), Position = UDim2.fromScale(0.44, 0.42), Text = item.desc, TextColor3 = DIM, Font = Enum.Font.Gotham, TextScaled = true, TextWrapped = true })
	local pill = new("Frame", { Size = UDim2.new(0.26, 0, 0.14, 0), Position = UDim2.fromScale(0.44, 0.68), BackgroundColor3 = isFree() and GREEN or GOLD, BorderSizePixel = 0 }, frame)
	corner(pill, 14)
	lbl(pill, { Size = UDim2.fromScale(1, 1), Text = priceText(item), TextColor3 = C(20, 30, 20), Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
	if item.tag then
		lbl(frame, { Size = UDim2.new(0.22, 0, 0.1, 0), Position = UDim2.fromScale(0.72, 0.7), Text = "★ " .. item.tag, TextColor3 = GOLD, Font = Enum.Font.GothamBlack, TextScaled = true })
	end
	tickerBar(frame, W, H, tick)
end

local function renderTotem(frame, cat, W, H)
	clear(frame)
	background(frame, cat.color)
	local head = new("Frame", { Size = UDim2.new(1, 0, 0.12, 0), BackgroundColor3 = cat.color, BorderSizePixel = 0 }, frame)
	lbl(head, { Size = UDim2.fromScale(1, 1), Text = cat.emoji .. " " .. cat.title, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
	local n = #cat.items
	local rowH = (H * 0.76) / math.max(n, 6)
	for i, it in cat.items do
		local y = H * 0.14 + (i - 1) * rowH
		lbl(frame, { Size = UDim2.new(0.14, 0, 0, rowH), Position = UDim2.new(0.02, 0, 0, y), Text = it.emoji, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
		lbl(frame, { Size = UDim2.new(0.58, 0, 0, rowH * 0.8), Position = UDim2.new(0.17, 0, 0, y + rowH * 0.1), Text = it.name, Font = Enum.Font.GothamBold, TextScaled = true, TextWrapped = true })
		lbl(frame, { Size = UDim2.new(0.22, 0, 0, rowH * 0.6), Position = UDim2.new(0.76, 0, 0, y + rowH * 0.2), Text = priceText(it), TextColor3 = isFree() and GREEN or GOLD, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Right })
	end
	lbl(frame, { Size = UDim2.new(1, 0, 0.08, 0), Position = UDim2.fromScale(0, 0.91), Text = "☕ THRILLTOPIA CAFÉ — COME ON IN!", TextColor3 = GOLD, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center })
end

local screens = {} -- part -> state
local function setupScreen(part)
	if screens[part] then
		return
	end
	local kind = part:GetAttribute("Kind")
	local totem = kind == "Totem"
	local W, H = totem and 460 or 1280, totem and 840 or 720
	local sg = new("SurfaceGui", { Name = "CafeScreen", Adornee = part, Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(W, H), LightInfluence = 0, Brightness = 0.9, ClipsDescendants = true, ResetOnSpawn = false }, pg)
	local frame = new("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, sg)
	screens[part] = { part = part, gui = sg, frame = frame, kind = kind, W = W, H = H, page = nil, offset = math.random() * 20 }
end
for _, p in CS:GetTagged("CafeTV") do
	setupScreen(p)
end
CS:GetInstanceAddedSignal("CafeTV"):Connect(setupScreen)
CS:GetInstanceRemovedSignal("CafeTV"):Connect(function(p)
	local s = screens[p]
	if s then
		s.gui:Destroy()
		screens[p] = nil
	end
end)

local function updateScreen(s, t)
	local kind = s.kind
	local key
	local draw
	t += s.offset
	if kind == "Menu1" or kind == "Menu2" or kind == "Menu3" then
		local cat = Menu.Categories[tonumber(kind:sub(5))]
		local slot = math.floor(t / 9)
		if slot % 2 == 0 then
			key = "list" .. math.floor(t / 4.5) -- ticker line changes
			draw = function()
				renderList(s.frame, cat, s.W, s.H, math.floor(t / 4.5))
			end
		else
			local it = cat.items[(math.floor(slot / 2) % #cat.items) + 1]
			key = "feat" .. slot
			draw = function()
				renderFeature(s.frame, it, s.W, s.H, math.floor(t / 4.5), "★ CHEF'S PICK ★")
			end
		end
	elseif kind == "Special" then
		local slot = math.floor(t / 7)
		local it = allItems[(slot % #allItems) + 1]
		key = "sp" .. slot
		draw = function()
			renderFeature(s.frame, it, s.W, s.H, slot, "⭐ TODAY'S SPECIAL ⭐")
		end
	elseif kind == "Totem" then
		local slot = math.floor(t / 8)
		local cat = Menu.Categories[(slot % #Menu.Categories) + 1]
		key = "tot" .. slot
		draw = function()
			renderTotem(s.frame, cat, s.W, s.H)
		end
	end
	if key and key ~= s.page then
		s.page = key
		draw()
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.5 then
		return
	end
	acc = 0
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local t = os.clock()
	for part, s in screens do
		local near = (cam.CFrame.Position - part.Position).Magnitude < 150
		if s.gui.Enabled ~= near then
			s.gui.Enabled = near
		end
		if near then
			updateScreen(s, t)
		end
	end
end)

---------------------------------------------------------------- order screen
local gui = new("ScreenGui", { Name = "CafeOrderGui", ResetOnSpawn = false, DisplayOrder = 30, IgnoreGuiInset = true }, pg)
gui:SetAttribute("NoLayout", true)
local dim = new("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(0, 0, 0), BackgroundTransparency = 0.5, Visible = false }, gui)
local panel = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(740, 480), BackgroundColor3 = PANEL }, dim)
corner(panel, 20)
new("UIStroke", { Thickness = 2, Color = C(255, 190, 120), Transparency = 0.4 }, panel)
local pscale = new("UIScale", {}, panel)
local function fit()
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	pscale.Scale = math.clamp(math.min(vp.X / 800, vp.Y / 540), 0.5, 1.2)
end
fit()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

local title = lbl(panel, { Position = UDim2.fromOffset(22, 12), Size = UDim2.new(1, -90, 0, 30), Text = "☕ Thrilltopia Café", Font = Enum.Font.GothamBlack, TextSize = 26 })
local sub = lbl(panel, { Position = UDim2.fromOffset(22, 44), Size = UDim2.new(1, -90, 0, 20), Text = "", TextColor3 = DIM, TextSize = 14 })
local closeBtn = new("TextButton", { Text = "X", Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = TEXT, BackgroundColor3 = C(70, 60, 80), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 14), Size = UDim2.fromOffset(46, 40) }, panel)
corner(closeBtn, 12)

local tabs = new("Frame", { Position = UDim2.fromOffset(22, 74), Size = UDim2.new(1, -44, 0, 44), BackgroundTransparency = 1 }, panel)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10) }, tabs)
local grid = new("ScrollingFrame", { Position = UDim2.fromOffset(22, 128), Size = UDim2.new(1, -44, 1, -146), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel)
new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -8, 0, 132), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }, grid)

local ctx -- { mode, station / tableId, pos }
local tabButtons = {}
local function flash(card, text)
	local old = card:GetAttribute("Orig")
	local tl = card:FindFirstChild("Cta")
	if tl then
		tl.Text = text
		tl.BackgroundColor3 = GREEN
		task.delay(1.2, function()
			if tl.Parent then
				tl.Text = "ORDER"
				tl.BackgroundColor3 = card:GetAttribute("CatColor") or C(255, 140, 90)
			end
		end)
	end
end

local function showCategory(index)
	for i, b in tabButtons do
		b.BackgroundColor3 = (i == index) and Menu.Categories[i].color or C(44, 50, 74)
	end
	for _, c in grid:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local cat = Menu.Categories[index]
	for order, it in cat.items do
		local card = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = C(38, 44, 68), LayoutOrder = order }, grid)
		corner(card, 14)
		card:SetAttribute("CatColor", cat.color)
		new("UIStroke", { Thickness = 2, Color = cat.color, Transparency = 0.55 }, card)
		lbl(card, { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(52, 52), Text = it.emoji, TextSize = 40, TextXAlignment = Enum.TextXAlignment.Center })
		lbl(card, { Position = UDim2.fromOffset(62, 8), Size = UDim2.new(1, -68, 0, 22), Text = it.name, Font = Enum.Font.GothamBlack, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd })
		lbl(card, { Position = UDim2.fromOffset(62, 30), Size = UDim2.new(1, -68, 0, 34), Text = it.desc, TextColor3 = DIM, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		if it.tag then
			lbl(card, { Position = UDim2.new(1, -90, 0, 4), Size = UDim2.fromOffset(84, 14), Text = "★ " .. it.tag, TextColor3 = GOLD, Font = Enum.Font.GothamBlack, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right })
		end
		lbl(card, { Position = UDim2.fromOffset(10, 76), Size = UDim2.fromOffset(70, 40), Text = priceText(it), TextColor3 = isFree() and GREEN or GOLD, Font = Enum.Font.GothamBlack, TextSize = 17 })
		local cta = new("TextLabel", { Name = "Cta", Text = "ORDER", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = C(255, 255, 255), BackgroundColor3 = cat.color, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -8), Size = UDim2.fromOffset(92, 34) }, card)
		corner(cta, 10)
		card.Activated:Connect(function()
			if not ctx then
				return
			end
			Remote:FireServer("Order", { key = it.key, station = ctx.station, tableId = ctx.tableId })
			flash(card, "✔ SENT!")
		end)
	end
	grid.CanvasPosition = Vector2.zero
end

for i, cat in Menu.Categories do
	local b = new("TextButton", { Text = cat.emoji .. "  " .. cat.title, Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = C(255, 255, 255), BackgroundColor3 = C(44, 50, 74), Size = UDim2.new(1 / 3, -7, 1, 0), AutoButtonColor = false }, tabs)
	corner(b, 12)
	b.Activated:Connect(function()
		showCategory(i)
	end)
	tabButtons[i] = b
end

local function closeMenu()
	ctx = nil
	dim.Visible = false
end
closeBtn.Activated:Connect(closeMenu)
dim.Activated:Connect(closeMenu)
panel.Active = true -- clicks on the panel don't fall through to the dim button

local function openMenu(info)
	ctx = info
	sub.Text = info.label or ""
	showCategory(1)
	dim.Visible = true
end

-- walking away closes it
task.spawn(function()
	while true do
		task.wait(0.5)
		if ctx and ctx.pos then
			local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
			if not root or (root.Position - ctx.pos).Magnitude > 26 then
				closeMenu()
			end
		end
	end
end)

---------------------------------------------------------------- status pill
local pill = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(380, 38), BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, TextColor3 = TEXT, Font = Enum.Font.GothamBold, TextSize = 16, Text = "", Visible = false, ZIndex = 5 }, gui)
corner(pill, 19)
new("UIStroke", { Color = C(255, 190, 120), Thickness = 1.5, Transparency = 0.4 }, pill)
local pillToken = 0
local function setStatus(text)
	pillToken += 1
	local my = pillToken
	pill.Text = text
	pill.Visible = true
	task.delay(6, function()
		if my == pillToken then
			pill.Visible = false
		end
	end)
end

Remote.OnClientEvent:Connect(function(action, data)
	if action == "Open" then
		openMenu(data)
	elseif action == "Status" then
		setStatus(data.text)
	end
end)
