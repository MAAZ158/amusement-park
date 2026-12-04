-- Surf Simulator (client): rolling wave visuals for every lane, and the
-- balance game for your own ride (A/D, arrows, stick or the on-screen buttons).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer

local SIM = workspace:WaitForChild("WaterPark"):WaitForChild("SurfSim")
local LANES = SIM:WaitForChild("Lanes")
local remotes = ReplicatedStorage:WaitForChild("SurfRemotes")
local StartRun = remotes:WaitForChild("Start")
local EndRun = remotes:WaitForChild("End")
local Result = remotes:WaitForChild("Result")

local LIMIT = math.rad(42) -- tilt past this = wipeout
local GRACE = 2 -- calm seconds at the start
local CRESTS = 3
local Z_FROM, Z_TO = 614, 582
local BOARD_Z = 597

local function levelAt(elapsed)
	return math.min(8, 1 + math.floor(elapsed / 10))
end
local function waveParams(level)
	-- period between crests, crest height, push strength
	return math.max(1.3, 3.1 - 0.24 * level), 0.35 + 0.14 * level, 0.5 + 0.38 * level
end

---------------------------------------------------------------- wave visuals (every lane, local only)
local fx = Instance.new("Folder")
fx.Name = "SurfWavesLocal"
fx.Parent = workspace
local laneFx = {}
for _, lane in LANES:GetChildren() do
	local crests = {}
	for i = 1, CRESTS do
		local c = Instance.new("Part")
		c.Name = "Crest"
		c.Anchored = true
		c.CanCollide = false
		c.CanQuery = false
		c.CanTouch = false
		c.CastShadow = false
		c.Size = Vector3.new(14.5, 0.6, 3)
		c.Material = Enum.Material.SmoothPlastic
		c.Color = Color3.fromRGB(215, 245, 255)
		c.Transparency = 0.25
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = c
		c.Parent = fx
		crests[i] = { part = c, mesh = m }
	end
	laneFx[lane] = { crests = crests, phase = math.random(), lastZ = {}, rest = lane:GetAttribute("RestCFrame") }
end

local function crestZ(phase, i)
	local f = (phase + (i - 1) / CRESTS) % 1
	return Z_FROM + (Z_TO - Z_FROM) * f
end

-- heave of the water surface at the board from the passing crests
local function heaveAt(st, height)
	local h, slope = 0, 0
	for i = 1, CRESTS do
		local d = (crestZ(st.phase, i) - BOARD_Z) / 3.2
		local g = math.exp(-d * d)
		h += height * g
		slope += height * g * d
	end
	return h, slope
end

---------------------------------------------------------------- HUD
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end
local gui = new("ScreenGui", { Name = "SurfGui", ResetOnSpawn = false, Enabled = true }, player:WaitForChild("PlayerGui"))
local hud = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(340, 118), BackgroundColor3 = Color3.fromRGB(12, 30, 52), BackgroundTransparency = 0.12, Visible = false }, gui)
corner(hud, 18)
new("UIStroke", { Color = Color3.fromRGB(120, 230, 255), Transparency = 0.5, Thickness = 1.5 }, hud)
local timeL = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 6), Font = Enum.Font.GothamBlack, TextSize = 34, TextColor3 = Color3.new(1, 1, 1), Text = "0.0s" }, hud)
local infoL = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 44), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(150, 225, 255), Text = "" }, hud)
local meter = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 68), Size = UDim2.new(1, -40, 0, 16), BackgroundColor3 = Color3.new(1, 1, 1) }, hud)
corner(meter, 8)
new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 70)),
		ColorSequenceKeypoint.new(0.22, Color3.fromRGB(255, 200, 60)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(90, 230, 130)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(90, 230, 130)),
		ColorSequenceKeypoint.new(0.78, Color3.fromRGB(255, 200, 60)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 70, 70)),
	}),
}, meter)
local needle = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 26), BackgroundColor3 = Color3.fromRGB(20, 20, 30), BorderSizePixel = 0 }, meter)
corner(needle, 3)
new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5 }, needle)
local helpL = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 92), Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Color3.fromRGB(210, 225, 240), Text = "A / D  or  ← / →  to balance  •  Space to bail" }, hud)

-- touch buttons
local touchHeld = { left = false, right = false }
local function touchButton(text, anchorX, posX, key)
	local b = new("TextButton", { Text = text, Font = Enum.Font.GothamBlack, TextSize = 34, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(30, 120, 190), BackgroundTransparency = 0.2, AnchorPoint = Vector2.new(anchorX, 1), Position = UDim2.new(posX, anchorX == 0 and 24 or -24, 1, -40), Size = UDim2.fromOffset(96, 96), Visible = false, AutoButtonColor = true }, gui)
	corner(b, 48)
	b.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
			touchHeld[key] = true
		end
	end)
	b.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
			touchHeld[key] = false
		end
	end)
	return b
end
local leftB = touchButton("◀", 0, 0, "left")
local rightB = touchButton("▶", 1, 1, "right")

-- result card
local card = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.32), Size = UDim2.fromOffset(360, 130), BackgroundColor3 = Color3.fromRGB(12, 30, 52), BackgroundTransparency = 0.08, Visible = false }, gui)
corner(card, 20)
new("UIStroke", { Color = Color3.fromRGB(255, 215, 90), Transparency = 0.3, Thickness = 2 }, card)
local cardTitle = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 10), Font = Enum.Font.GothamBlack, TextSize = 32, TextColor3 = Color3.fromRGB(120, 230, 255), Text = "WIPEOUT!" }, card)
local cardBody = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -20, 0, 66), Position = UDim2.fromOffset(10, 54), Font = Enum.Font.GothamBold, TextSize = 18, TextWrapped = true, TextColor3 = Color3.new(1, 1, 1), Text = "" }, card)
local cardScale = new("UIScale", {}, card)
local cardToken = 0

---------------------------------------------------------------- my run
local run = nil -- {lane, board, rest, start, a, w, seed, ended}
local lastBoard = nil
local function padStick()
	if not UIS.GamepadEnabled then
		return Vector3.zero
	end
	for _, st in UIS:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if st.KeyCode == Enum.KeyCode.Thumbstick1 then
			return st.Position
		end
	end
	return Vector3.zero
end

local function readSteer()
	local s = 0
	if not UIS:GetFocusedTextBox() then
		if UIS:IsKeyDown(Enum.KeyCode.D) or UIS:IsKeyDown(Enum.KeyCode.Right) then s += 1 end
		if UIS:IsKeyDown(Enum.KeyCode.A) or UIS:IsKeyDown(Enum.KeyCode.Left) then s -= 1 end
	end
	if touchHeld.right then s += 1 end
	if touchHeld.left then s -= 1 end
	if s == 0 then
		local mv = padStick()
		if math.abs(mv.X) > 0.2 then
			s = mv.X
		end
	end
	return math.clamp(s, -1, 1)
end

local function endRun(reason)
	if not run or run.ended then
		return
	end
	run.ended = true
	lastBoard = run.board
	EndRun:FireServer(reason, run.a >= 0 and 1 or -1)
	run = nil
	hud.Visible = false
	leftB.Visible = false
	rightB.Visible = false
end

StartRun.OnClientEvent:Connect(function(lane)
	local board = lane:WaitForChild("Board")
	run = {
		lane = lane,
		board = board,
		rest = lane:GetAttribute("RestCFrame"),
		start = lane:GetAttribute("RunStart") or workspace:GetServerTimeNow(),
		a = 0,
		w = 0,
		seed = math.random() * 100,
		ended = false,
	}
	hud.Visible = true
	local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
	leftB.Visible = touch
	rightB.Visible = touch
	helpL.Text = touch and "Hold ◀ / ▶ to balance" or "A / D  or  ← / →  to balance  •  Space to bail"
	card.Visible = false
end)

UIS.InputBegan:Connect(function(input, processed)
	if run and not processed and input.KeyCode == Enum.KeyCode.Space then
		endRun("bail")
	end
end)

Result.OnClientEvent:Connect(function(seconds, level, bestTime, record, reason, side)
	-- tumble off the board into the water (your character's physics are yours)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local board = lastBoard
	task.spawn(function()
		-- wait for the server to unweld us from the board
		local t0 = os.clock()
		while board and board:FindFirstChild("SurfWeld") and os.clock() - t0 < 1.5 do
			task.wait()
		end
		if root and hum and hum.Health > 0 and root.Parent then
			hum.PlatformStand = false
			hum.AutoRotate = true
			local s = (side == 1 or side == -1) and side or 1
			root.CFrame = root.CFrame + Vector3.new(-s * 2.5, 1, 0)
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
			root.AssemblyLinearVelocity = Vector3.new(-s * 26, 22, -4)
		end
	end)
	cardToken += 1
	local my = cardToken
	cardTitle.Text = record and "🏆 NEW BEST!" or (reason == "bail" and "🏄 NICE RIDE!" or "🌊 WIPEOUT!")
	cardTitle.TextColor3 = record and Color3.fromRGB(255, 215, 90) or Color3.fromRGB(120, 230, 255)
	cardBody.Text = string.format("You surfed %.1f seconds  •  Level %d\nYour best: %.1fs  •  Press E at a lane to go again", seconds, level, bestTime)
	card.Visible = true
	cardScale.Scale = 0.6
	TweenService:Create(cardScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(4.5, function()
		if my == cardToken then
			card.Visible = false
		end
	end)
end)

-- smooth pseudo-random gusts that are different every run
local function gust(t, seed)
	return math.sin(1.3 * t + seed) + 0.7 * math.sin(2.7 * t + seed * 1.7) + 0.4 * math.sin(4.1 * t + seed * 0.3)
end

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 1 / 20)
	local now = workspace:GetServerTimeNow()
	-- waves on every lane
	for lane, st in laneFx do
		local start = lane:GetAttribute("RunStart")
		local elapsed = start and (now - start) or 0
		local level = start and levelAt(elapsed) or 0
		local period, height = waveParams(level)
		if not start then
			period, height = 3.4, 0.25
		end
		st.phase = (st.phase + dt / (period * CRESTS)) % 1
		st.height = height
		local x = st.rest.Position.X
		for i, c in st.crests do
			local z = crestZ(st.phase, i)
			local f = (z - Z_TO) / (Z_FROM - Z_TO) -- 1 at the machine, 0 at the deck
			local hgt = height * (0.4 + 0.6 * math.sin(math.pi * math.clamp(1 - f, 0, 1) ^ 0.7))
			c.part.Size = Vector3.new(14.5, 0.3 + hgt * 1.6, 3.2)
			c.part.CFrame = CFrame.new(x, 0.05 + hgt * 0.45, z)
			c.part.Transparency = 0.15 + 0.6 * (1 - math.sin(math.pi * f))
			-- my own crest kicks
			if run and run.lane == lane and st.lastZ[i] and st.lastZ[i] > BOARD_Z and z <= BOARD_Z and elapsed > GRACE then
				local _, _, push = waveParams(level)
				local dir = (math.noise(i, elapsed * 0.37, run.seed) >= 0) and 1 or -1
				run.w += dir * push * 0.55
			end
			st.lastZ[i] = z
		end
		local face = lane:FindFirstChild("WaveFace")
		if face then
			local tex = face:FindFirstChild("Flow")
			if tex then
				tex.OffsetStudsV = (tex.OffsetStudsV + dt * (4 + 2 * level)) % 6
			end
		end
		local b = lane:FindFirstChild("Board")
		local spray = b and b:FindFirstChild("Spray")
		if spray then
			spray.Rate = start and (10 + level * 8) or 0
		end
	end

	-- my balance game
	if not run then
		return
	end
	if not run.lane.Parent or run.lane:GetAttribute("RiderId") ~= player.UserId then
		-- the server ended it (e.g. reset)
		run = nil
		hud.Visible = false
		leftB.Visible = false
		rightB.Visible = false
		return
	end
	local elapsed = now - run.start
	local level = levelAt(elapsed)
	local _, height, push = waveParams(level)
	local calm = math.clamp(elapsed / GRACE, 0, 1)
	local steer = readSteer()
	local K = 1.2 + 0.22 * level -- the board wants to tip over
	local force = K * run.a + calm * push * gust(elapsed, run.seed) * 0.75 + 6.2 * steer - 1.3 * run.w
	run.w += force * dt
	run.a += run.w * dt
	if math.abs(run.a) > LIMIT then
		endRun("fall")
		return
	end
	-- pose the board
	local st = laneFx[run.lane]
	local h, slope = heaveAt(st, height * calm + 0.15)
	local pos = run.rest.Position + Vector3.new(0, h, 0)
	local pitch = math.clamp(-slope * 0.12, -0.3, 0.3)
	local board = run.board
	local ap = board:FindFirstChild("AlignPosition")
	local ao = board:FindFirstChild("AlignOrientation")
	if ap and ao then
		ap.Position = pos
		ao.CFrame = run.rest.Rotation * CFrame.Angles(pitch, 0, run.a)
	end
	-- HUD
	timeL.Text = string.format("%.1fs", elapsed)
	local bestT = player:GetAttribute("SurfBest")
	infoL.Text = string.format("🌊 LEVEL %d%s", level, bestT and string.format("   •   BEST %.1fs", bestT) or "")
	needle.Position = UDim2.fromScale(0.5 + 0.5 * (run.a / LIMIT), 0.5)
	local danger = math.abs(run.a) / LIMIT
	timeL.TextColor3 = danger > 0.75 and Color3.fromRGB(255, 110, 110) or Color3.new(1, 1, 1)
end)
