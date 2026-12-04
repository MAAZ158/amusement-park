-- Snow Zone: free ski/snowboard rental, jackets, snowballs and the chairlift.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))

local SZ = workspace:WaitForChild("SnowZone")
local remotes = ReplicatedStorage:FindFirstChild("ZoneRemotes") or Instance.new("Folder")
remotes.Name = "ZoneRemotes"
remotes.Parent = ReplicatedStorage
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local ThrowSnowball = remote("ThrowSnowball")
local SnowHit = remote("SnowHit")

local function inSnowZone(pos)
	return pos.X > -302 and pos.X < 0 and pos.Z > 268 and pos.Z < 702
end

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function prompt(parent, action, object, dist)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object or ""
	pp.MaxActivationDistance = dist or 10
	pp.RequiresLineOfSight = false
	pp.HoldDuration = 0
	pp.Parent = parent
	return pp
end

local function promptSpot(pos, parent)
	return part({ Name = "PromptSpot", Size = Vector3.new(1, 1, 1), Position = pos, Transparency = 1, CanCollide = false, CanQuery = false }, parent)
end

local function npc(name, shirt, pos, look)
	local model, hum = ParkNPC.make({ name = name, shirt = shirt, pants = Color3.fromRGB(40, 40, 60), rng = Random.new(#name * 37) })
	if not model then
		return
	end
	local root = model.HumanoidRootPart
	local p = Vector3.new(pos.X, pos.Y + hum.HipHeight + root.Size.Y / 2, pos.Z)
	model:PivotTo(CFrame.lookAt(p, p + look))
	root.Anchored = true
	model.Parent = SZ
	return ParkNPC.animate(model)
end

local function hasTool(player, name)
	local char = player.Character
	return (char and char:FindFirstChild(name)) or player.Backpack:FindFirstChild(name)
end

---------------------------------------------------------------- skis & boards
local BOARD_COLORS = { Skis = Color3.fromRGB(230, 50, 60), Snowboard = Color3.fromRGB(40, 120, 230) }

local function attachBoard(tool, char)
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	local old = char:FindFirstChild("BoardVisual")
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "BoardVisual"
	local footY = -(hum.HipHeight + root.Size.Y / 2) + 0.15
	local function piece(size, offset)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = BOARD_COLORS[tool.Name]
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = root.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		p.Parent = m
	end
	if tool.Name == "Skis" then
		piece(Vector3.new(0.5, 0.2, 6), CFrame.new(-0.55, footY, -0.5))
		piece(Vector3.new(0.5, 0.2, 6), CFrame.new(0.55, footY, -0.5))
	else
		piece(Vector3.new(1.6, 0.25, 5.2), CFrame.new(0, footY, 0) * CFrame.Angles(0, math.rad(80), 0))
	end
	m.Parent = char
end

local function makeBoardTool(kind)
	local tool = Instance.new("Tool")
	tool.Name = kind
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ToolTip = kind == "Skis" and "Equip, then ride down the mountain!" or "Equip, then shred down the mountain!"
	tool.TextureId = kind == "Skis" and "rbxassetid://0" or "rbxassetid://0"
	tool:SetAttribute("Board", kind)
	tool.AncestryChanged:Connect(function()
		local parent = tool.Parent
		if parent and parent:FindFirstChildOfClass("Humanoid") then
			attachBoard(tool, parent)
		else
			for _, p in Players:GetPlayers() do
				local c = p.Character
				local v = c and c:FindFirstChild("BoardVisual")
				if v and not c:FindFirstChildOfClass("Tool") then
					v:Destroy()
				end
			end
		end
	end)
	return tool
end

---------------------------------------------------------------- snowballs
local function makeSnowballTool()
	local tool = Instance.new("Tool")
	tool.Name = "Snowballs"
	tool.CanBeDropped = false
	tool.ToolTip = "Click / tap to throw!"
	tool.GripPos = Vector3.new(0, 0, 0)
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Shape = Enum.PartType.Ball
	h.Size = Vector3.new(1.1, 1.1, 1.1)
	h.Color = Color3.fromRGB(250, 252, 255)
	h.Material = Enum.Material.Snow
	h.CanCollide = false
	h.Parent = tool
	local ls = script:FindFirstChild("SnowballThrow")
	if ls then
		local c = ls:Clone()
		c.Enabled = true
		c.Parent = tool
	end
	return tool
end

local lastThrow = {}
local balls = Instance.new("Folder")
balls.Name = "Snowballs"
balls.Parent = SZ

local function puff(pos)
	local p = part({ Name = "Puff", Size = Vector3.new(1, 1, 1), Position = pos, Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false }, balls)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.new(1, 1, 1))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 2.5) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.4, 0.7)
	e.Speed = NumberRange.new(6, 10)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = p
	e:Emit(18)
	Debris:AddItem(p, 1)
end

local function freeze(char)
	local old = char:FindFirstChild("SnowHighlight")
	if old then
		old:Destroy()
	end
	local hl = Instance.new("Highlight")
	hl.Name = "SnowHighlight"
	hl.FillColor = Color3.fromRGB(170, 220, 255)
	hl.FillTransparency = 0.35
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.Parent = char
	Debris:AddItem(hl, 1.3)
end

ThrowSnowball.OnServerEvent:Connect(function(player, target)
	if typeof(target) ~= "Vector3" then
		return
	end
	local char = player.Character
	local tool = char and char:FindFirstChild("Snowballs")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not tool or not root then
		return
	end
	local now = os.clock()
	if lastThrow[player] and now - lastThrow[player] < 0.35 then
		return
	end
	lastThrow[player] = now
	if not inSnowZone(root.Position) then
		ParkMoney.tell(player, "❄️ Snowballs only work in the Snow Zone!")
		return
	end
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm") or root
	local origin = hand.Position + Vector3.new(0, 0.5, 0)
	local dir = (target - origin)
	if dir.Magnitude < 1 then
		dir = root.CFrame.LookVector
	end
	dir = dir.Unit
	local ball = Instance.new("Part")
	ball.Name = "Snowball"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.2, 1.2, 1.2)
	ball.Color = Color3.fromRGB(250, 252, 255)
	ball.Material = Enum.Material.Snow
	ball.CanCollide = false
	ball.CFrame = CFrame.new(origin + dir * 2.5)
	ball.Parent = balls
	ball:SetNetworkOwner(nil)
	ball.AssemblyLinearVelocity = dir * 110 + Vector3.new(0, 10, 0)
	Debris:AddItem(ball, 4)
	local done = false
	ball.Touched:Connect(function(hit)
		if done or hit:IsDescendantOf(char) or hit.Name == "Snowball" or hit.Name == "Puff" then
			return
		end
		if not hit.CanCollide and not hit.Parent:FindFirstChildOfClass("Humanoid") then
			return
		end
		done = true
		local pos = ball.Position
		ball:Destroy()
		puff(pos)
		local model = hit:FindFirstAncestorOfClass("Model")
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		if hum then
			freeze(model)
			local victim = Players:GetPlayerFromCharacter(model)
			if victim then
				SnowHit:FireClient(victim, dir, player.DisplayName)
				ParkMoney.tell(player, "☃️ Direct hit on " .. victim.DisplayName .. "!")
			end
		end
	end)
end)
Players.PlayerRemoving:Connect(function(p)
	lastThrow[p] = nil
end)

---------------------------------------------------------------- jackets
local JACKETS = {
	{ name = "Red", color = Color3.fromRGB(220, 40, 50) },
	{ name = "Blue", color = Color3.fromRGB(40, 110, 230) },
	{ name = "Pink", color = Color3.fromRGB(255, 120, 190) },
	{ name = "Black", color = Color3.fromRGB(35, 35, 40) },
	{ name = "Yellow", color = Color3.fromRGB(255, 200, 40) },
	{ name = "Green", color = Color3.fromRGB(50, 170, 90) },
}
local LIMBS = {
	UpperTorso = 1.18, LowerTorso = 1.12, LeftUpperArm = 1.25, RightUpperArm = 1.25, LeftLowerArm = 1.2, RightLowerArm = 1.2,
	Torso = 1.12, ["Left Arm"] = 1.15, ["Right Arm"] = 1.15,
}
local function removeJacket(char)
	local j = char and char:FindFirstChild("Jacket")
	if j then
		j:Destroy()
	end
end
local function wearJacket(char, color)
	removeJacket(char)
	local f = Instance.new("Model")
	f.Name = "Jacket"
	for limbName, scale in LIMBS do
		local limb = char:FindFirstChild(limbName)
		if limb and limb:IsA("BasePart") then
			local p = Instance.new("Part")
			p.Name = "Jacket" .. limbName
			p.Size = limb.Size * scale
			p.Color = color
			p.Material = Enum.Material.Fabric
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CFrame = limb.CFrame
			local w = Instance.new("WeldConstraint")
			w.Part0 = limb
			w.Part1 = p
			w.Parent = p
			p.Parent = f
		end
	end
	-- fluffy white collar
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if torso then
		local c = Instance.new("Part")
		c.Name = "Collar"
		c.Shape = Enum.PartType.Cylinder
		c.Size = Vector3.new(0.6, torso.Size.X * 0.9, torso.Size.X * 0.9)
		c.Color = Color3.fromRGB(250, 250, 250)
		c.Material = Enum.Material.Fabric
		c.CanCollide = false
		c.CanQuery = false
		c.Massless = true
		c.CFrame = torso.CFrame * CFrame.new(0, torso.Size.Y / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
		local w = Instance.new("WeldConstraint")
		w.Part0 = torso
		w.Part1 = c
		w.Parent = c
		c.Parent = f
	end
	f.Parent = char
end

local function onCharacter(player, char)
	local name = player:GetAttribute("Jacket")
	if not name then
		return
	end
	char:WaitForChild("Humanoid")
	task.wait(1)
	for _, j in JACKETS do
		if j.name == name and char.Parent then
			wearJacket(char, j.color)
		end
	end
end
Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function(c)
		onCharacter(p, c)
	end)
end)
for _, p in Players:GetPlayers() do
	p.CharacterAdded:Connect(function(c)
		onCharacter(p, c)
	end)
end

---------------------------------------------------------------- rental huts & NPCs
local gear = SZ:WaitForChild("Gear")
local skiHut = gear:WaitForChild("🎿 SKI & BOARD RENTAL")
local jacketHut = gear:WaitForChild("🧥 JACKETS")
local samTracks = npc("Ski Sam", Color3.fromRGB(40, 120, 220), Vector3.new(-75, 1.1, 312), Vector3.new(0, 0, -1))
local jessTracks = npc("Jacket Jess", Color3.fromRGB(220, 60, 80), Vector3.new(-45, 1.1, 337), Vector3.new(0, 0, -1))

local skiCounter = skiHut:WaitForChild("Counter")
for i, kind in { "Skis", "Snowboard" } do
	local spot = promptSpot(skiCounter.Position + Vector3.new(i == 1 and -3 or 3, 1, -1), skiHut)
	-- display item on the counter
	if kind == "Skis" then
		part({ Name = "Display", Size = Vector3.new(0.4, 0.2, 5), CFrame = CFrame.new(spot.Position + Vector3.new(-0.4, 0.3, 0.6)) * CFrame.Angles(0, math.rad(90), 0), Color = BOARD_COLORS.Skis, CanCollide = false }, skiHut)
		part({ Name = "Display", Size = Vector3.new(0.4, 0.2, 5), CFrame = CFrame.new(spot.Position + Vector3.new(0.4, 0.3, 0.9)) * CFrame.Angles(0, math.rad(90), 0), Color = BOARD_COLORS.Skis, CanCollide = false }, skiHut)
	else
		part({ Name = "Display", Size = Vector3.new(1.4, 0.25, 4.6), CFrame = CFrame.new(spot.Position + Vector3.new(0, 0.3, 0.8)) * CFrame.Angles(0, math.rad(90), 0), Color = BOARD_COLORS.Snowboard, CanCollide = false }, skiHut)
	end
	local pp = prompt(spot, "Take " .. kind, "Ski Sam • FREE")
	pp.Triggered:Connect(function(player)
		if hasTool(player, kind) then
			ParkMoney.tell(player, "🎿 You already have " .. kind .. "! Equip them from your backpack.")
			return
		end
		makeBoardTool(kind).Parent = player.Backpack
		if samTracks then
			samTracks.wave:Play(0.1)
		end
		ParkMoney.tell(player, "🎿 Got " .. kind .. "! Take the chairlift up, equip them and ride down!")
	end)
end

local jCounter = jacketHut:WaitForChild("Counter")
for i, j in JACKETS do
	local x = jCounter.Position.X - 5 + (i - 1) * 2
	local spot = part({ Name = "JacketDisplay", Size = Vector3.new(1.5, 1.8, 0.8), Position = Vector3.new(x, jCounter.Position.Y + 2.4, jCounter.Position.Z), Color = j.color, Material = Enum.Material.Fabric }, jacketHut)
	local pp = prompt(spot, "Wear " .. j.name .. " Jacket", "Jacket Jess • FREE", 8)
	pp.UIOffset = Vector2.new(0, (i % 2 == 0) and 40 or 0)
	pp.Triggered:Connect(function(player)
		local char = player.Character
		if not char then
			return
		end
		player:SetAttribute("Jacket", j.name)
		wearJacket(char, j.color)
		if jessTracks then
			jessTracks.wave:Play(0.1)
		end
		ParkMoney.tell(player, "🧥 Cozy! You're wearing the " .. j.name .. " jacket.")
	end)
end
local offSpot = promptSpot(jCounter.Position + Vector3.new(6.5, 1, -1), jacketHut)
prompt(offSpot, "Take Off Jacket", "Jacket Jess", 8).Triggered:Connect(function(player)
	player:SetAttribute("Jacket", nil)
	removeJacket(player.Character)
	ParkMoney.tell(player, "🧥 Jacket off.")
end)

local pile = gear:WaitForChild("SnowballPile"):WaitForChild("PileBase")
prompt(pile, "Grab Snowballs", "Snowball Pile • FREE").Triggered:Connect(function(player)
	if hasTool(player, "Snowballs") then
		ParkMoney.tell(player, "☃️ You already have snowballs! Equip them and click to throw.")
		return
	end
	makeSnowballTool().Parent = player.Backpack
	ParkMoney.tell(player, "☃️ Got snowballs! Equip and click / tap to throw. Unlimited!")
end)

---------------------------------------------------------------- chairlift
local liftF = SZ:WaitForChild("Chairlift")
local topStation = liftF:WaitForChild("TopStation")
local TY = topStation.Position.Y
local UP_X, DOWN_X = -36, -28
-- seat path going up (x is replaced per side)
local PROFILE = {
	Vector2.new(364, 3.5), Vector2.new(378, 3.5), Vector2.new(398, 20),
	Vector2.new(632, TY + 18), Vector2.new(650, TY + 3), Vector2.new(660, TY + 3),
}
local pts = {}
for _, p in PROFILE do
	table.insert(pts, Vector3.new(UP_X, p.Y, p.X))
end
for i = #PROFILE, 1, -1 do
	table.insert(pts, Vector3.new(DOWN_X, PROFILE[i].Y, PROFILE[i].X))
end
table.insert(pts, pts[1])
local cum = { 0 }
for i = 2, #pts do
	cum[i] = cum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
end
local LOOP = cum[#pts]
local N = #PROFILE
local SPEED = 10
local CHAIRS = 12
-- returns cframe and a stage: "load" (bottom), "unload" (top), "down" or "ride"
local function loopCFrame(s)
	s = s % LOOP
	local i = 1
	while i < #pts - 1 and cum[i + 1] < s do
		i += 1
	end
	local t = (s - cum[i]) / math.max(cum[i + 1] - cum[i], 1e-3)
	local pos = pts[i]:Lerp(pts[i + 1], t)
	local facing = (i <= N) and Vector3.new(0, 0, 1) or Vector3.new(0, 0, -1)
	if i == N then
		facing = Vector3.new(0, 0, 1)
	end
	local stage = "ride"
	if i == 1 or i == #pts - 1 then
		stage = "load"
	elseif i == N - 1 or i == N then
		stage = "unload"
	elseif i > N then
		stage = "down"
	end
	return CFrame.lookAt(pos, pos + facing), stage
end
local chairsF = Instance.new("Folder")
chairsF.Name = "Chairs"
chairsF.Parent = liftF
local chairs = {}
for i = 1, CHAIRS do
	local m = Instance.new("Model")
	m.Name = "Chair"
	local seat = Instance.new("Seat")
	seat.Name = "LiftSeat"
	seat.Size = Vector3.new(4, 0.6, 2)
	seat.Color = Color3.fromRGB(30, 80, 160)
	seat.Anchored = true
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = m
	local back = part({ Name = "Back", Size = Vector3.new(4, 2.2, 0.4), Color = Color3.fromRGB(30, 80, 160), CanCollide = false }, m)
	local bar = part({ Name = "Hanger", Size = Vector3.new(0.3, 4.5, 0.3), Color = Color3.fromRGB(60, 60, 70), CanCollide = false, CanQuery = false }, m)
	m.PrimaryPart = seat
	m.Parent = chairsF
	local pp = prompt(seat, "Ride Lift", "Chairlift • FREE", 12)
	pp.Triggered:Connect(function(player)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or seat.Occupant or hum.Health <= 0 then
			return
		end
		if hum.SeatPart then
			hum.Sit = false
			task.wait(0.1)
		end
		seat:Sit(hum)
	end)
	chairs[i] = { seat = seat, back = back, bar = bar, prompt = pp, offset = LOOP * (i - 1) / CHAIRS }
end

local function dropAtSummit(hum)
	local char = hum.Parent
	hum.Sit = false
	task.wait(0.15)
	if char and char.Parent then
		local p = Vector3.new(-50 + math.random(-3, 3), topStation.Position.Y + 5, 662 + math.random(-3, 3))
		char:PivotTo(CFrame.lookAt(p, p + Vector3.new(0, 0, -1)))
	end
end

local clock = 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt * SPEED
	for _, c in chairs do
		local cf, stage = loopCFrame(clock + c.offset)
		c.seat.CFrame = cf
		c.back.CFrame = cf * CFrame.new(0, 1.2, 1.1)
		c.bar.CFrame = cf * CFrame.new(0, 3.5, 0.9)
		local occ = c.seat.Occupant
		c.prompt.Enabled = occ == nil and stage == "load"
		if occ and stage == "unload" and not c.dropping then
			c.dropping = true
			task.spawn(function()
				dropAtSummit(occ)
				c.dropping = false
			end)
		elseif occ and stage == "down" then
			occ.Sit = false
		end
	end
end)
