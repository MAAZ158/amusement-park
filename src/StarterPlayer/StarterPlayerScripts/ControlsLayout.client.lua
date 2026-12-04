-- Touch players can move and resize their on-screen buttons.
-- "Layout" button (top bar) -> drag any button, tap one + Bigger/Smaller,
-- Reset, Done. Saved per player (ControlsLayoutServer).
-- Offsets are stored as a share of the screen, on top of wherever the game's
-- own scripts put each button, so it keeps working when they move/tween them.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local pgui = player:WaitForChild("PlayerGui")
local remotes = RS:WaitForChild("LayoutRemotes")

local MY = "ControlsLayoutGui"
local saved = {}
do
	local ok, data = pcall(function()
		return remotes.Load:InvokeServer()
	end)
	if ok and type(data) == "table" then
		saved = data
	end
end

local tracked = {} -- obj -> { key, basePos, baseSize, lastPos, lastSize }

local function view()
	return workspace.CurrentCamera.ViewportSize
end

local function keyOf(obj)
	local parts = {}
	local o = obj
	while o and o ~= pgui do
		local par = o.Parent
		local idx = 1
		if par then
			for _, sib in par:GetChildren() do
				if sib == o then
					break
				end
				if sib.Name == o.Name and sib.ClassName == o.ClassName then
					idx += 1
				end
			end
		end
		table.insert(parts, 1, o.Name .. (idx > 1 and ("#" .. idx) or ""))
		o = par
	end
	if o ~= pgui then
		return nil
	end
	return table.concat(parts, "/")
end

local function eligible(obj)
	if not obj:IsA("GuiObject") then
		return false
	end
	if not (obj:IsA("GuiButton") or (obj:IsA("Frame") and obj.Name == "ThumbstickFrame")) then
		return false
	end
	local par = obj.Parent
	if not par or par:FindFirstChildWhichIsA("UIGridStyleLayout") then
		return false -- placed by a list/grid layout, can't be moved freely
	end
	local o = par
	while o and o ~= pgui do
		if o.Name == MY or o.Name == MY .. "Edit" or o:IsA("ScrollingFrame") or o:IsA("GuiButton") or o:GetAttribute("NoLayout") then
			return false
		end
		o = o.Parent
	end
	return o == pgui
end

-- a saved layout (made on another screen size / device) must never leave a button off-screen
local function keepOnScreen(obj, t)
	if not obj.Parent or tracked[obj] ~= t then
		return
	end
	local vs = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
	if not vs then
		return
	end
	local ap, sz = obj.AbsolutePosition, obj.AbsoluteSize
	if sz.X <= 0 or sz.Y <= 0 then
		return
	end
	local M = 6
	local dx, dy = 0, 0
	if ap.X < M then
		dx = M - ap.X
	elseif ap.X + sz.X > vs.X - M then
		dx = (vs.X - M) - (ap.X + sz.X)
	end
	if ap.Y < M then
		dy = M - ap.Y
	elseif ap.Y + sz.Y > vs.Y - M then
		dy = (vs.Y - M) - (ap.Y + sz.Y)
	end
	if dx ~= 0 or dy ~= 0 then
		local p = obj.Position
		local np = UDim2.new(p.X.Scale, p.X.Offset + math.floor(dx + 0.5), p.Y.Scale, p.Y.Offset + math.floor(dy + 0.5))
		t.lastPos = np
		obj.Position = np
	end
end

local function apply(obj)
	local t = tracked[obj]
	if not t then
		return
	end
	local v = saved[t.key]
	local pos, size = t.basePos, t.baseSize
	if v then
		local vs = view()
		pos = pos + UDim2.fromOffset(math.floor(v.x * vs.X + 0.5), math.floor(v.y * vs.Y + 0.5))
		local s = v.s or 1
		size = UDim2.new(size.X.Scale * s, size.X.Offset * s, size.Y.Scale * s, size.Y.Offset * s)
	end
	t.lastPos, t.lastSize = pos, size
	if obj.Position ~= pos then
		obj.Position = pos
	end
	if obj.Size ~= size then
		obj.Size = size
	end
	if saved[t.key] then
		task.delay(0.2, keepOnScreen, obj, t)
	end
end

local function register(obj)
	if tracked[obj] or not obj.Parent or not eligible(obj) then
		return
	end
	local key = keyOf(obj)
	if not key then
		return
	end
	local t = { key = key, basePos = obj.Position, baseSize = obj.Size }
	tracked[obj] = t
	-- the game's own scripts moved/resized it: take that as the new base
	obj:GetPropertyChangedSignal("Position"):Connect(function()
		if obj.Position ~= t.lastPos then
			t.basePos = obj.Position
			apply(obj)
		end
	end)
	obj:GetPropertyChangedSignal("Size"):Connect(function()
		if obj.Size ~= t.lastSize then
			t.baseSize = obj.Size
			apply(obj)
		end
	end)
	obj.Destroying:Connect(function()
		tracked[obj] = nil
	end)
	apply(obj)
end

pgui.DescendantAdded:Connect(function(d)
	if d:IsA("GuiObject") then
		task.delay(0.1, register, d)
	end
end)
for _, d in pgui:GetDescendants() do
	register(d)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	for obj in tracked do
		apply(obj)
	end
end)

---------------------------------------------------------------- editor ui
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(p, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 10) }, p)
end

local top = new("ScreenGui", { Name = MY, ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 50 }, pgui)
local openBtn = new("TextButton", {
	Size = UDim2.fromOffset(108, 44),
	Position = UDim2.fromOffset(216, 12),
	BackgroundColor3 = Color3.fromRGB(28, 28, 40),
	BackgroundTransparency = 0.25,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "⚙ Layout",
	Visible = UIS.TouchEnabled,
}, top)
corner(openBtn, 22)

local edit = new("ScreenGui", { Name = MY .. "Edit", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000, Enabled = false }, pgui)
new("TextButton", { -- blocks taps from reaching the game while editing
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.55,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 1,
}, edit)
new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 64),
	Size = UDim2.new(0.9, 0, 0, 44),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.4,
	Text = "Drag buttons to move them. Tap one, then Bigger / Smaller.\nOnly buttons on screen now can be moved — open Layout while driving for driving buttons.",
	ZIndex = 5,
}, edit)
local bar = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -16),
	Size = UDim2.fromOffset(440, 52),
	BackgroundTransparency = 1,
	ZIndex = 5,
}, edit)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, bar)
local function barBtn(text, color)
	local b = new("TextButton", {
		Size = UDim2.fromOffset(102, 52),
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBlack,
		TextSize = 17,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		ZIndex = 6,
	}, bar)
	corner(b, 12)
	return b
end
local bigBtn = barBtn("Bigger", Color3.fromRGB(60, 140, 255))
local smallBtn = barBtn("Smaller", Color3.fromRGB(60, 140, 255))
local resetBtn = barBtn("Reset", Color3.fromRGB(230, 90, 70))
local doneBtn = barBtn("Done", Color3.fromRGB(50, 190, 90))

local handles = {} -- obj -> handle frame
local selected
local dragging

-- AbsolutePosition is always measured from below the top bar (even in
-- IgnoreGuiInset guis); the editor gui ignores the inset, so add it back
local function insetOf(_obj)
	return (GuiService:GetGuiInset())
end

local function shown(obj)
	if obj.AbsoluteSize.X < 4 or obj.AbsoluteSize.Y < 4 then
		return false
	end
	local o = obj
	while o and o ~= pgui do
		if o:IsA("GuiObject") and not o.Visible then
			return false
		end
		if o:IsA("ScreenGui") and not o.Enabled then
			return false
		end
		o = o.Parent
	end
	local vs = view()
	return obj.AbsoluteSize.X < vs.X * 0.6 and obj.AbsoluteSize.Y < vs.Y * 0.6
end

local function entry(obj)
	local key = tracked[obj].key
	local v = saved[key]
	if not v then
		v = { x = 0, y = 0, s = 1 }
		saved[key] = v
	end
	return v
end

local function select(obj)
	selected = obj
	for o, h in handles do
		h.UIStroke.Color = o == obj and Color3.fromRGB(255, 220, 60) or Color3.new(1, 1, 1)
		h.UIStroke.Thickness = o == obj and 4 or 2
	end
end

local function clearHandles()
	for _, h in handles do
		h:Destroy()
	end
	table.clear(handles)
	selected, dragging = nil, nil
end

local function buildHandles()
	clearHandles()
	for obj in tracked do
		if obj.Parent and shown(obj) then
			local h = new("TextButton", {
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BackgroundTransparency = 0.75,
				Text = "",
				AutoButtonColor = false,
				ZIndex = 3,
			}, edit)
			corner(h, 8)
			new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, h)
			handles[obj] = h
			h.InputBegan:Connect(function(io)
				if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
					select(obj)
					local v = entry(obj)
					dragging = {
						obj = obj,
						io = io,
						start = Vector2.new(io.Position.X, io.Position.Y),
						x = v.x,
						y = v.y,
						abs = obj.AbsolutePosition + insetOf(obj),
						size = obj.AbsoluteSize,
					}
				end
			end)
		end
	end
end

RunService.RenderStepped:Connect(function()
	if not edit.Enabled then
		return
	end
	for obj, h in handles do
		if obj.Parent then
			h.Position = UDim2.fromOffset(obj.AbsolutePosition.X + insetOf(obj).X, obj.AbsolutePosition.Y + insetOf(obj).Y)
			h.Size = UDim2.fromOffset(obj.AbsoluteSize.X, obj.AbsoluteSize.Y)
		else
			h.Visible = false
		end
	end
end)

UIS.InputChanged:Connect(function(io)
	if not dragging then
		return
	end
	if io ~= dragging.io and io.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	local vs = view()
	local d = Vector2.new(io.Position.X, io.Position.Y) - dragging.start
	-- keep the whole button on screen
	local dx = math.clamp(d.X, -dragging.abs.X, vs.X - dragging.abs.X - dragging.size.X)
	local dy = math.clamp(d.Y, -dragging.abs.Y, vs.Y - dragging.abs.Y - dragging.size.Y)
	local v = entry(dragging.obj)
	v.x = math.clamp(dragging.x + dx / vs.X, -1, 1)
	v.y = math.clamp(dragging.y + dy / vs.Y, -1, 1)
	apply(dragging.obj)
end)

UIS.InputEnded:Connect(function(io)
	if dragging and (io == dragging.io or io.UserInputType == Enum.UserInputType.MouseButton1) then
		dragging = nil
	end
end)

local function resize(f)
	if not selected or not tracked[selected] then
		return
	end
	local v = entry(selected)
	v.s = math.clamp((v.s or 1) * f, 0.5, 2)
	apply(selected)
end
bigBtn.Activated:Connect(function()
	resize(1.15)
end)
smallBtn.Activated:Connect(function()
	resize(1 / 1.15)
end)
resetBtn.Activated:Connect(function()
	table.clear(saved)
	for obj in tracked do
		apply(obj)
	end
end)

local function close()
	edit.Enabled = false
	clearHandles()
	openBtn.Visible = UIS.TouchEnabled
	-- drop untouched entries, then save
	for k, v in saved do
		if v.x == 0 and v.y == 0 and (v.s or 1) == 1 then
			saved[k] = nil
		end
	end
	remotes.Save:FireServer(saved)
end
doneBtn.Activated:Connect(close)

openBtn.Activated:Connect(function()
	openBtn.Visible = false
	edit.Enabled = true
	buildHandles()
end)

local function refreshOpen()
	if not edit.Enabled then
		openBtn.Visible = UIS.TouchEnabled
	end
end
UIS.LastInputTypeChanged:Connect(refreshOpen)
UIS:GetPropertyChangedSignal("TouchEnabled"):Connect(refreshOpen)
