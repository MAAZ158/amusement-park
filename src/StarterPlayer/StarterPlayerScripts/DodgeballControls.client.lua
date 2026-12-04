-- Ice Dodgeball controls (client): over-the-shoulder aim, hold-to-charge
-- throws with a trajectory preview, pickup / crouch / block, drawing every
-- ball in flight, hit effects + sounds, team markers, and touch / gamepad /
-- rebindable keyboard controls. The server validates every action.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer

local remotes = ReplicatedStorage:WaitForChild("DodgeballRemotes")
local Throw = remotes:WaitForChild("Throw")
local Action = remotes:WaitForChild("Action")
local BallEvent = remotes:WaitForChild("BallEvent")
local STATE = remotes:WaitForChild("State")
local ARENA = workspace:WaitForChild("SnowZone"):WaitForChild("SnowballArena"):WaitForChild("DodgeArena")

local function cfg(name, default)
	return STATE:GetAttribute(name) or default
end
local G = cfg("BallG", 55)
local SPEED_MIN, SPEED_MAX = cfg("SpeedMin", 70), cfg("SpeedMax", 140)
local MIN_POWER = cfg("MinPower", 0.35)
local CHARGE_TIME = cfg("ChargeTime", 0.7)
local COOLDOWN = cfg("ThrowCooldown", 0.45)
local BLOCK_TIME = cfg("BlockTime", 1)
local TEAM_COLOR = { Blue = Color3.fromRGB(60, 140, 255), Red = Color3.fromRGB(255, 75, 85) }

local SND = {
	throw = "rbxasset://sounds/swoosh.wav",
	hit = "rbxasset://sounds/hit.wav",
	splat = "rbxasset://sounds/splat.wav",
	block = "rbxasset://sounds/metal.ogg",
	land = "rbxasset://sounds/collide.wav",
	pick = "rbxasset://sounds/snap.mp3",
	marker = "rbxasset://sounds/electronicpingshort.wav",
	out = "rbxasset://sounds/uuhhh.mp3",
}

---------------------------------------------------------------- small helpers
local fx = Instance.new("Folder")
fx.Name = "DodgeFX"
fx.Parent = workspace

local function sound3D(id, pos, vol, pitch)
	local a = Instance.new("Attachment")
	a.Parent = workspace.Terrain
	a.WorldPosition = pos
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.6
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 160
	s.RollOffMinDistance = 12
	s.Parent = a
	s:Play()
	Debris:AddItem(a, 3)
end

local function sound2D(id, vol, pitch)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.5
	s.PlaybackSpeed = pitch or 1
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 3)
end

local function burst(pos, color, n, speed)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = pos
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(0.25, 0.55)
	e.Speed = NumberRange.new(speed or 10, (speed or 10) * 2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -30, 0)
	e.Rate = 0
	e.Parent = p
	p.Parent = fx
	e:Emit(n or 20)
	Debris:AddItem(p, 1)
end

local function floatText(pos, text, color)
	local a = Instance.new("Attachment")
	a.Parent = workspace.Terrain
	a.WorldPosition = pos
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(180, 40)
	bb.AlwaysOnTop = true
	bb.Adornee = a
	bb.Parent = a
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.3
	l.Parent = bb
	TweenService:Create(bb, TweenInfo.new(0.9), { StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(a, 1)
end

local function charParts()
	return player.Character, player.Character and player.Character:FindFirstChild("HumanoidRootPart"), player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end

local function myTeam()
	return player:GetAttribute("DodgeTeam")
end
local function holding()
	return (player:GetAttribute("IceBalls") or 0) > 0
end
local function phase()
	return STATE:GetAttribute("Phase")
end
local function participating()
	local ph = phase()
	return player:GetAttribute("DodgeAlive") == true and (ph == "Countdown" or ph == "Playing")
end
local function canPlay()
	return player:GetAttribute("DodgeAlive") == true and phase() == "Playing"
end

---------------------------------------------------------------- HUD
local gui = Instance.new("ScreenGui")
gui.Name = "DodgeAimGui"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local cross = Instance.new("Frame")
cross.Name = "Crosshair"
cross.AnchorPoint = Vector2.new(0.5, 0.5)
cross.Position = UDim2.fromScale(0.5, 0.5)
cross.Size = UDim2.fromOffset(34, 34)
cross.BackgroundTransparency = 1
cross.Parent = gui
local crossBits = {}
for i, d in { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) } do
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = (d.X == 0) and UDim2.fromOffset(2, 8) or UDim2.fromOffset(8, 2)
	f.Position = UDim2.new(0.5, d.X * 10, 0.5, d.Y * 10)
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BorderSizePixel = 0
	local st = Instance.new("UIStroke")
	st.Thickness = 1
	st.Transparency = 0.4
	st.Parent = f
	f.Parent = cross
	crossBits[i] = { frame = f, dir = d }
end
local dot = Instance.new("Frame")
dot.AnchorPoint = Vector2.new(0.5, 0.5)
dot.Position = UDim2.fromScale(0.5, 0.5)
dot.Size = UDim2.fromOffset(4, 4)
dot.BackgroundColor3 = Color3.new(1, 1, 1)
dot.BorderSizePixel = 0
Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
dot.Parent = cross

-- hit marker (an X that flashes on a hit)
local marker = Instance.new("Frame")
marker.AnchorPoint = Vector2.new(0.5, 0.5)
marker.Position = UDim2.fromScale(0.5, 0.5)
marker.Size = UDim2.fromOffset(30, 30)
marker.BackgroundTransparency = 1
marker.Visible = false
marker.Parent = gui
for _, r in { 45, -45 } do
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromOffset(30, 3)
	f.Rotation = r
	f.BackgroundColor3 = Color3.fromRGB(255, 90, 90)
	f.BorderSizePixel = 0
	f.Parent = marker
end

-- power bar under the crosshair
local power = Instance.new("Frame")
power.AnchorPoint = Vector2.new(0.5, 0)
power.Position = UDim2.new(0.5, 0, 0.5, 30)
power.Size = UDim2.fromOffset(120, 10)
power.BackgroundColor3 = Color3.fromRGB(15, 20, 32)
power.BackgroundTransparency = 0.3
power.Visible = false
power.Parent = gui
Instance.new("UICorner", power).CornerRadius = UDim.new(1, 0)
local powerStroke = Instance.new("UIStroke")
powerStroke.Color = Color3.new(1, 1, 1)
powerStroke.Transparency = 0.5
powerStroke.Parent = power
local powerFill = Instance.new("Frame")
powerFill.Size = UDim2.fromScale(0, 1)
powerFill.BackgroundColor3 = Color3.fromRGB(120, 220, 255)
powerFill.BorderSizePixel = 0
powerFill.Parent = power
Instance.new("UICorner", powerFill).CornerRadius = UDim.new(1, 0)

local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.new(0.5, 0, 0.5, 46)
hint.Size = UDim2.fromOffset(360, 20)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.GothamBold
hint.TextSize = 14
hint.TextColor3 = Color3.fromRGB(230, 240, 255)
hint.TextStrokeTransparency = 0.4
hint.Text = ""
hint.Parent = gui

local vignette = Instance.new("Frame")
vignette.Size = UDim2.fromScale(1, 1)
vignette.BackgroundColor3 = Color3.fromRGB(200, 230, 255)
vignette.BackgroundTransparency = 1
vignette.ZIndex = 0
vignette.Parent = gui

---------------------------------------------------------------- key bindings (rebindable)
local binds = {
	pickup = { Enum.KeyCode.E },
	crouch = { Enum.KeyCode.C, Enum.KeyCode.LeftControl },
	block = { Enum.KeyCode.Q },
}
local PAD = { pickup = Enum.KeyCode.ButtonX, crouch = Enum.KeyCode.ButtonB, block = Enum.KeyCode.ButtonL1 }
local function keyName(list)
	local t = {}
	for _, k in list do
		table.insert(t, (k.Name:gsub("Left", "L")))
	end
	return table.concat(t, "/")
end

---------------------------------------------------------------- balls in flight (everyone's)
local live = {} -- [ball] = true
local byId = {} -- server id -> ball
local predicted = {} -- my seq -> ball
local throwerOf = {} -- server id -> userId
local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Include

local function refreshCastFilter()
	local list = {}
	for _, n in { "Cover", "Walls", "Field" } do
		local f = ARENA:FindFirstChild(n)
		if f then
			table.insert(list, f)
		end
	end
	castParams.FilterDescendantsInstances = list
end
refreshCastFilter()

local function newBall(team, origin, vel, t0)
	local p = Instance.new("Part")
	p.Name = "FlyingIceBall"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(1.4, 1.4, 1.4)
	p.Material = Enum.Material.Ice
	p.Color = Color3.fromRGB(205, 240, 255)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Position = origin
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.45, 0)
	a0.Parent = p
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.45, 0)
	a1.Parent = p
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Color = ColorSequence.new(TEAM_COLOR[team] or Color3.new(1, 1, 1), Color3.new(1, 1, 1))
	tr.Transparency = NumberSequence.new(0.25, 1)
	tr.Lifetime = 0.2
	tr.LightEmission = 0.7
	tr.FaceCamera = true
	tr.Parent = p
	local l = Instance.new("PointLight")
	l.Color = TEAM_COLOR[team] or Color3.new(1, 1, 1)
	l.Range = 7
	l.Brightness = 1.2
	l.Parent = p
	p.Parent = fx
	local b = { part = p, origin = origin, vel = vel, t0 = t0, offset = Vector3.zero, offAt = 0, last = origin, born = os.clock() }
	live[b] = true
	return b
end

local function killBall(b)
	if b then
		live[b] = nil
		b.part:Destroy()
	end
end

local function pathAt(origin, vel, t)
	return origin + vel * t + Vector3.new(0, -0.5 * G * t * t, 0)
end

-- the same launch maths the server uses
local function launchVelocity(origin, aim, pow)
	local to = aim - origin
	local dir = to.Magnitude > 2 and to.Unit or Vector3.new(0, 0, -1)
	local speed = SPEED_MIN + (SPEED_MAX - SPEED_MIN) * pow
	local t = math.min(to.Magnitude, 110) / speed
	return dir * speed + Vector3.new(0, 0.5 * G * t, 0)
end

local shakeUntil, shakeAmp = 0, 0
local function shake(seconds, amp)
	shakeUntil = os.clock() + seconds
	shakeAmp = amp
end

local function showMarker()
	marker.Visible = true
	marker.Size = UDim2.fromOffset(40, 40)
	TweenService:Create(marker, TweenInfo.new(0.2), { Size = UDim2.fromOffset(26, 26) }):Play()
	task.delay(0.35, function()
		marker.Visible = false
	end)
end

BallEvent.OnClientEvent:Connect(function(kind, ...)
	if kind == "throw" then
		local id, origin, vel, t0, team, uid, seq = ...
		throwerOf[id] = uid
		local b = (uid == player.UserId and seq) and predicted[seq]
		if b then
			-- my own throw: keep the ball I already drew, glide it onto the server's path
			predicted[seq] = nil
			local now = workspace:GetServerTimeNow()
			local mine = pathAt(b.origin, b.vel, now - b.t0) + b.offset
			b.origin, b.vel, b.t0 = origin, vel, t0
			b.offset = mine - pathAt(origin, vel, now - t0)
			b.offAt = os.clock()
			byId[id] = b
		else
			byId[id] = newBall(team, origin, vel, t0)
			sound3D(SND.throw, origin, 0.55, 1.05)
		end
	elseif kind == "end" then
		local id, pos, how, victim = ...
		killBall(byId[id])
		byId[id] = nil
		local mine = throwerOf[id] == player.UserId
		throwerOf[id] = nil
		if how == "hit" then
			burst(pos, Color3.fromRGB(210, 240, 255), 45, 14)
			sound3D(SND.hit, pos, 0.9)
			sound3D(SND.splat, pos, 0.6, 1.3)
			if victim == player.UserId then
				shake(0.45, 0.9)
				vignette.BackgroundTransparency = 0.4
				TweenService:Create(vignette, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
				sound2D(SND.out, 0.5)
			end
			if mine then
				showMarker()
				sound2D(SND.marker, 0.6, 1.2)
			end
		elseif how == "block" then
			burst(pos, Color3.fromRGB(150, 210, 255), 30, 18)
			sound3D(SND.block, pos, 0.9, 1.1)
			floatText(pos + Vector3.new(0, 2, 0), "BLOCKED!", Color3.fromRGB(150, 210, 255))
			if victim == player.UserId then
				shake(0.15, 0.3)
			end
		elseif how == "land" then
			burst(pos, Color3.fromRGB(220, 245, 255), 14, 7)
			sound3D(SND.land, pos, 0.35, 1.4)
		end
	elseif kind == "picked" then
		sound2D(SND.pick, 0.6, 1.1)
	end
end)

---------------------------------------------------------------- aiming
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude

local function aimPoint()
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	aimParams.FilterDescendantsInstances = { player.Character, fx, ARENA:FindFirstChild("LiveBalls"), ARENA:FindFirstChild("CenterBarrier") }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 260, aimParams)
	return hit and hit.Position or (ray.Origin + ray.Direction * 160)
end

local function throwOrigin(root)
	return (root.CFrame * CFrame.new(0.9, 1.4, -1.2)).Position
end

-- trajectory preview dots
local dots = {}
for i = 1, 22 do
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * (0.45 - i * 0.012)
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(170, 230, 255)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Parent = fx
	dots[i] = p
end
local previewParams = RaycastParams.new()
previewParams.FilterType = Enum.RaycastFilterType.Exclude

local function hidePreview()
	for _, d in dots do
		d.Transparency = 1
	end
end

local function drawPreview(origin, vel)
	previewParams.FilterDescendantsInstances = { player.Character, fx, ARENA:FindFirstChild("LiveBalls"), ARENA:FindFirstChild("CenterBarrier") }
	local last = origin
	local stopped = false
	for i, d in dots do
		local p = pathAt(origin, vel, i * 0.035)
		if not stopped then
			local hit = workspace:Raycast(last, p - last, previewParams)
			if hit then
				stopped = true
				d.Position = hit.Position
				d.Transparency = 0.1
				d.Color = Color3.fromRGB(255, 240, 140)
				continue
			end
			d.Position = p
			d.Transparency = 0.25 + i * 0.025
			d.Color = Color3.fromRGB(170, 230, 255)
			last = p
		else
			d.Transparency = 1
		end
	end
end

---------------------------------------------------------------- actions
local charging, chargeStart = false, 0
local lastThrow = 0
local seq = 0
local crouched = false
local blocking, blockEnds = false, 0

local function localPose(pose)
	local char = player.Character
	if char then
		char:SetAttribute("Pose", pose)
		char:SetAttribute("PoseAt", workspace:GetServerTimeNow())
	end
end

local function chargePower()
	return MIN_POWER + (1 - MIN_POWER) * math.clamp((os.clock() - chargeStart) / CHARGE_TIME, 0, 1)
end

local function startCharge()
	if charging or not canPlay() or blocking then
		return
	end
	if not holding() then
		hint.Text = "No ball — grab one first (" .. keyName(binds.pickup) .. ")"
		return
	end
	if os.clock() - lastThrow < COOLDOWN then
		return
	end
	charging = true
	chargeStart = os.clock()
	Action:FireServer("charge")
	localPose("charge")
end

local function release()
	if not charging then
		return
	end
	charging = false
	hidePreview()
	local _, root = charParts()
	if not root or not canPlay() or not holding() then
		Action:FireServer("cancel")
		localPose("")
		return
	end
	local pow = chargePower()
	local aim = aimPoint()
	seq += 1
	Throw:FireServer(aim, pow, seq)
	lastThrow = os.clock()
	localPose("throw")
	-- draw my ball right away (no waiting for the server)
	local origin = throwOrigin(root)
	local b = newBall(myTeam(), origin, launchVelocity(origin, aim, pow), workspace:GetServerTimeNow())
	b.predicted = true
	predicted[seq] = b
	local held = player.Character:FindFirstChild("HeldIceBall")
	if held then
		held.LocalTransparencyModifier = 1
		held.Transparency = 1
	end
	sound2D(SND.throw, 0.6, 0.9 + pow * 0.3)
end

local function pickup()
	if canPlay() and not holding() then
		Action:FireServer("pickup")
	end
end

local function setCrouch(on)
	if crouched == on then
		return
	end
	crouched = on
	if player.Character then
		player.Character:SetAttribute("Crouch", on)
	end
	Action:FireServer("crouch", on)
end

local function setBlock(on)
	if on then
		if blocking or not canPlay() or not holding() or charging then
			return
		end
		blocking = true
		blockEnds = os.clock() + BLOCK_TIME
		localPose("block")
		Action:FireServer("block", true)
	elseif blocking then
		blocking = false
		localPose("")
		Action:FireServer("block", false)
	end
end

---------------------------------------------------------------- binding (only during a match)
local bound = false
local hiddenForMatch = {}
local function onThrow(_, state)
	if state == Enum.UserInputState.Begin then
		startCharge()
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		release()
	end
	return Enum.ContextActionResult.Sink
end
local function onPickup(_, state)
	if state == Enum.UserInputState.Begin then
		pickup()
	end
	return Enum.ContextActionResult.Sink
end
local function onCrouch(_, state)
	if state == Enum.UserInputState.Begin then
		setCrouch(not crouched)
	end
	return Enum.ContextActionResult.Sink
end
local function onBlock(_, state)
	if state == Enum.UserInputState.Begin then
		setBlock(true)
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		setBlock(false)
	end
	return Enum.ContextActionResult.Sink
end

local function styleButton(name, title, pos, size)
	local b = CAS:GetButton(name)
	CAS:SetTitle(name, title)
	CAS:SetPosition(name, pos)
	if b then
		b.Size = UDim2.fromOffset(size, size)
		local t = b:FindFirstChild("ActionTitle")
		if t then
			t.TextScaled = true
			t.Font = Enum.Font.GothamBlack
		end
	end
end

local function bindAll()
	if bound then
		return
	end
	bound = true
	local P = 3000
	CAS:BindActionAtPriority("DodgeThrow", onThrow, true, P, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	CAS:BindActionAtPriority("DodgePickup", onPickup, true, P, PAD.pickup, table.unpack(binds.pickup))
	CAS:BindActionAtPriority("DodgeCrouch", onCrouch, true, P, PAD.crouch, table.unpack(binds.crouch))
	CAS:BindActionAtPriority("DodgeBlock", onBlock, true, P, PAD.block, table.unpack(binds.block))
	-- touch buttons sit around the jump button (players can move them with ⚙ Layout)
	styleButton("DodgeThrow", "THROW", UDim2.new(0, -40, 0, -10), 84)
	styleButton("DodgePickup", "GRAB", UDim2.new(0, 50, 0, -80), 60)
	styleButton("DodgeCrouch", "DUCK", UDim2.new(0, -30, 0, -90), 56)
	styleButton("DodgeBlock", "BLOCK", UDim2.new(0, 110, 0, -20), 56)
	-- phones: fixed spots that stay clear of the right-side panels; hide other
	-- context buttons (e.g. RUN) for the match
	if UIS.TouchEnabled then
		local mine = {}
		for name, xy in { DodgeThrow = { 126, 50 }, DodgePickup = { 40, 90 }, DodgeCrouch = { 50, 10 }, DodgeBlock = { -20, 40 } } do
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
					table.insert(hiddenForMatch, b)
				end
			end
		end
	end
end

local function unbindAll()
	if not bound then
		return
	end
	bound = false
	for _, b in hiddenForMatch do
		if b.Parent then
			b.Visible = true
		end
	end
	table.clear(hiddenForMatch)
	for _, n in { "DodgeThrow", "DodgePickup", "DodgeCrouch", "DodgeBlock" } do
		CAS:UnbindAction(n)
	end
end

---------------------------------------------------------------- key rebinding panel (keyboard players)
local keysBtn = Instance.new("TextButton")
keysBtn.AnchorPoint = Vector2.new(1, 1)
keysBtn.Position = UDim2.new(1, -16, 1, -16)
keysBtn.Size = UDim2.fromOffset(96, 30)
keysBtn.BackgroundColor3 = Color3.fromRGB(18, 24, 38)
keysBtn.BackgroundTransparency = 0.15
keysBtn.TextColor3 = Color3.new(1, 1, 1)
keysBtn.Font = Enum.Font.GothamBold
keysBtn.TextSize = 13
keysBtn.Text = "⌨ Controls"
keysBtn.Parent = gui
Instance.new("UICorner", keysBtn).CornerRadius = UDim.new(0, 10)

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(1, 1)
panel.Position = UDim2.new(1, -16, 1, -54)
panel.Size = UDim2.fromOffset(230, 150)
panel.BackgroundColor3 = Color3.fromRGB(18, 24, 38)
panel.BackgroundTransparency = 0.08
panel.Visible = false
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 10)
pad.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = panel
local waitingFor = nil
local rows = {}
local ROWS = { { "pickup", "Pick up" }, { "crouch", "Crouch" }, { "block", "Block" } }
local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, 0, 0, 18)
title.Font = Enum.Font.GothamBlack
title.TextSize = 13
title.TextColor3 = Color3.fromRGB(150, 160, 185)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "THROW: hold left click  •  click a key to change"
title.TextWrapped = true
title.LayoutOrder = 0
title.Parent = panel
for i, r in ROWS do
	local row = Instance.new("TextButton")
	row.LayoutOrder = i
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundColor3 = Color3.fromRGB(40, 50, 72)
	row.TextColor3 = Color3.new(1, 1, 1)
	row.Font = Enum.Font.GothamBold
	row.TextSize = 14
	row.Parent = panel
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
	row.Activated:Connect(function()
		waitingFor = r[1]
		row.Text = r[2] .. ":  press a key…"
	end)
	rows[r[1]] = { button = row, label = r[2] }
end
local function refreshRows()
	for id, r in rows do
		if waitingFor ~= id then
			r.button.Text = r.label .. ":  " .. keyName(binds[id])
		end
	end
end
refreshRows()
keysBtn.Activated:Connect(function()
	panel.Visible = not panel.Visible
	waitingFor = nil
	refreshRows()
end)
UIS.InputBegan:Connect(function(input)
	if waitingFor and input.UserInputType == Enum.UserInputType.Keyboard then
		local k = input.KeyCode
		if k ~= Enum.KeyCode.Escape and k ~= Enum.KeyCode.W and k ~= Enum.KeyCode.A and k ~= Enum.KeyCode.S and k ~= Enum.KeyCode.D and k ~= Enum.KeyCode.Space then
			binds[waitingFor] = { k }
			if bound then
				unbindAll()
				bindAll()
			end
		end
		waitingFor = nil
		refreshRows()
	end
end)

---------------------------------------------------------------- team markers over heads
local function updateTags()
	local mine = myTeam()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local head = char and char:FindFirstChild("Head")
		if head then
			local team = char:GetAttribute("DodgeTeam")
			local tag = head:FindFirstChild("DodgeTeamTag")
			if team and p ~= player and char:GetAttribute("DodgeTeam") then
				if not tag then
					tag = Instance.new("BillboardGui")
					tag.Name = "DodgeTeamTag"
					tag.Size = UDim2.fromOffset(120, 34)
					tag.StudsOffset = Vector3.new(0, 3.2, 0)
					tag.AlwaysOnTop = true
					tag.MaxDistance = 140
					local l = Instance.new("TextLabel")
					l.Name = "L"
					l.BackgroundTransparency = 1
					l.Size = UDim2.fromScale(1, 1)
					l.Font = Enum.Font.GothamBlack
					l.TextScaled = true
					l.TextStrokeTransparency = 0.35
					l.Parent = tag
					tag.Parent = head
				end
				local ally = mine and team == mine
				tag.L.Text = (ally and "▼ " or "◆ ") .. p.DisplayName
				tag.L.TextColor3 = TEAM_COLOR[team]:Lerp(Color3.new(1, 1, 1), 0.25)
				tag.Enabled = p:GetAttribute("DodgeAlive") == true
			elseif tag then
				tag:Destroy()
			end
		end
	end
end

---------------------------------------------------------------- per-frame
local wasIn = false
local savedOffset = Vector3.zero
local savedZoom = nil

local function enterMatch()
	wasIn = true
	gui.Enabled = true
	local _, _, hum = charParts()
	if hum then
		savedOffset = hum.CameraOffset
		hum.AutoRotate = false
	end
	bindAll()
	refreshCastFilter()
	-- keep the camera far enough back to see over cover
	savedZoom = player.CameraMinZoomDistance
	player.CameraMinZoomDistance = math.max(savedZoom, 9)
end

local function leaveMatch()
	wasIn = false
	gui.Enabled = false
	charging, blocking = false, false
	hidePreview()
	unbindAll()
	crouched = false
	panel.Visible = false
	local char, _, hum = charParts()
	if hum then
		hum.CameraOffset = savedOffset
		hum.AutoRotate = true
	end
	if char then
		char:SetAttribute("Crouch", nil)
	end
	UIS.MouseBehavior = Enum.MouseBehavior.Default
	UIS.MouseIconEnabled = true
	if savedZoom then
		player.CameraMinZoomDistance = savedZoom
		savedZoom = nil
	end
end

player.CharacterAdded:Connect(function()
	if wasIn then
		leaveMatch()
	end
end)

RunService:BindToRenderStep("DodgeAim", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local now = os.clock()
	local sNow = workspace:GetServerTimeNow()

	-- balls in flight (drawn for everyone, in the arena or watching)
	for b in live do
		if b.stopped then
			if now - b.stopped > 0.6 then
				killBall(b)
			end
			continue
		end
		local t = sNow - b.t0
		local fade = math.max(0, 1 - (now - b.offAt) / 0.15)
		local pos = pathAt(b.origin, b.vel, t) + b.offset * fade
		-- don't draw through cover while waiting for the server's verdict
		local step = pos - b.last
		if step.Magnitude > 0.01 then
			local hit = workspace:Raycast(b.last, step, castParams)
			if hit then
				pos = hit.Position
				b.stopped = now
				b.part.Transparency = 1
			end
		end
		b.part.Position = pos
		b.last = pos
		if t > 3.5 or (b.predicted and now - b.born > 1.5) then
			killBall(b)
		end
	end
	for k, b in predicted do
		if not live[b] then
			predicted[k] = nil
		end
	end

	-- match mode on/off
	local inM = participating()
	if inM and not wasIn then
		enterMatch()
	elseif not inM and wasIn then
		leaveMatch()
	end
	local char, root, hum = charParts()
	local cam = workspace.CurrentCamera

	if wasIn and root and hum then
		local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
		-- over-the-shoulder camera, body faces where you aim
		hum.CameraOffset = hum.CameraOffset:Lerp(Vector3.new(1.8, crouched and -0.2 or 0.5, 0), math.min(1, dt * 10))
		hum.AutoRotate = false
		if not touch and not panel.Visible then
			UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
			UIS.MouseIconEnabled = false
		else
			UIS.MouseBehavior = Enum.MouseBehavior.Default
			UIS.MouseIconEnabled = true
		end
		local look = cam.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			local want = CFrame.lookAt(root.Position, root.Position + flat)
			root.CFrame = root.CFrame:Lerp(want, math.min(1, dt * 18))
		end

		-- blocks run out on their own
		if blocking and now > blockEnds then
			setBlock(false)
		end
		if not canPlay() then
			charging = false
		end

		-- charging: power bar, crosshair spread, trajectory preview
		if charging then
			local pow = chargePower()
			power.Visible = true
			powerFill.Size = UDim2.fromScale((pow - MIN_POWER) / (1 - MIN_POWER), 1)
			powerFill.BackgroundColor3 = Color3.fromRGB(120, 220, 255):Lerp(Color3.fromRGB(255, 120, 90), (pow - MIN_POWER) / (1 - MIN_POWER))
			local origin = throwOrigin(root)
			drawPreview(origin, launchVelocity(origin, aimPoint(), pow))
			for _, c in crossBits do
				c.frame.Position = UDim2.new(0.5, c.dir.X * (10 - 5 * pow), 0.5, c.dir.Y * (10 - 5 * pow))
			end
		else
			power.Visible = false
			hidePreview()
			for _, c in crossBits do
				c.frame.Position = UDim2.new(0.5, c.dir.X * 10, 0.5, c.dir.Y * 10)
			end
		end
		dot.BackgroundColor3 = holding() and Color3.fromRGB(150, 230, 255) or Color3.fromRGB(150, 150, 160)
		keysBtn.Visible = UIS.KeyboardEnabled

		-- hint line
		if phase() == "Countdown" then
			hint.Text = "Get ready — rush for a ball!"
		elseif blocking then
			hint.Text = "🛡️ BLOCKING"
		elseif charging then
			hint.Text = "Release to throw!"
		elseif holding() then
			hint.Text = touch and "Hold THROW to charge" or ("Hold click to charge  •  " .. keyName(binds.block) .. " block")
		else
			local near = false
			local lb = ARENA:FindFirstChild("LiveBalls")
			if lb then
				for _, b in lb:GetChildren() do
					if b.Name == "IceBall" and b:GetAttribute("Side") == myTeam() and (b.Position - root.Position).Magnitude < 7 then
						near = true
						break
					end
				end
			end
			if near then
				hint.Text = touch and "Tap GRAB to pick up the ball" or ("Press " .. keyName(binds.pickup) .. " to pick up")
			else
				hint.Text = "Find a ball on your side"
			end
		end
		if crouched then
			hint.Text = "🧎 " .. hint.Text
		end
	end

	-- camera shake when you get hit
	if now < shakeUntil then
		local k = (shakeUntil - now) * shakeAmp
		cam.CFrame = cam.CFrame * CFrame.Angles(math.rad((math.random() - 0.5) * 4 * k), math.rad((math.random() - 0.5) * 4 * k), 0)
	end
end)

-- a new ball in hand: show it again (it was hidden locally on throw)
player:GetAttributeChangedSignal("IceBalls"):Connect(function()
	if not holding() then
		charging = false
		if blocking then
			setBlock(false)
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.5)
		updateTags()
	end
end)
