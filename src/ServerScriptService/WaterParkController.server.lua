-- Water Park: wave pool machine, tube NPCs and the two giant slides.
-- Everything here is free.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))
local SlidePaths = require(ReplicatedStorage:WaitForChild("SlidePaths"))

local WP = workspace:WaitForChild("WaterPark")
local terrain = workspace.Terrain

local function inWaterPark(pos)
	return pos.X > 4 and pos.X < 302 and pos.Z > 268 and pos.Z < 702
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

local function sound(parent, id, volume)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 1
	s.RollOffMaxDistance = 250
	s.Parent = parent
	return s
end

---------------------------------------------------------------- float tubes
local TUBE_COLORS = {
	Color3.fromRGB(255, 80, 90), Color3.fromRGB(255, 200, 40), Color3.fromRGB(60, 170, 255),
	Color3.fromRGB(120, 220, 120), Color3.fromRGB(255, 130, 200), Color3.fromRGB(255, 150, 50),
}

-- ring of short cylinders welded around a centre part
local function ring(center, color, radius, thick)
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		local seg = Instance.new("Part")
		seg.Name = "Ring"
		seg.Shape = Enum.PartType.Cylinder
		seg.Size = Vector3.new(radius * 0.7, thick, thick)
		seg.Color = (k % 2 == 0) and color or Color3.new(1, 1, 1)
		seg.Material = Enum.Material.SmoothPlastic
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.Massless = true
		seg.CFrame = center.CFrame * CFrame.new(math.cos(a) * radius, 0, math.sin(a) * radius) * CFrame.Angles(0, math.pi / 2 - a, 0)
		local w = Instance.new("WeldConstraint")
		w.Part0 = center
		w.Part1 = seg
		w.Parent = seg
		seg.Parent = center.Parent
	end
end

local function makeTubeTool(color)
	local tool = Instance.new("Tool")
	tool.Name = "Float Tube"
	tool.ToolTip = "Take it up a slide tower to ride!"
	tool.CanBeDropped = false
	tool:SetAttribute("FloatTube", true)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(1, 1, 1)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	ring(handle, color, 1.6, 1)
	tool.Grip = CFrame.new(0, 0, 1.6) * CFrame.Angles(math.rad(90), 0, 0)
	return tool
end

local function findTube(player)
	local character = player.Character
	return (character and character:FindFirstChild("Float Tube")) or player.Backpack:FindFirstChild("Float Tube")
end

---------------------------------------------------------------- NPCs
local npcFolder = Instance.new("Folder")
npcFolder.Name = "TubeNPCs"
npcFolder.Parent = WP

local NPCS = {
	{ name = "Tube Tony", slide = "Tornado", at = Vector3.new(54, 0, 626), face = Vector3.new(40, 0, 610), shirt = Color3.fromRGB(255, 150, 40) },
	{ name = "Float Fiona", slide = "MegaDrop", at = Vector3.new(272, 0, 648), face = Vector3.new(280, 0, 630), shirt = Color3.fromRGB(150, 80, 230) },
}

for i, info in NPCS do
	-- tube stand: a stack of tubes beside the NPC
	local stand = part({
		Name = "TubeStand",
		Size = Vector3.new(4, 1, 4),
		Position = info.at + Vector3.new(3.5, 0.5, 0),
		Color = Color3.fromRGB(240, 240, 240),
	}, npcFolder)
	for k = 0, 3 do
		local c = part({
			Name = "StackCenter",
			Size = Vector3.new(0.4, 0.4, 0.4),
			Transparency = 1,
			CanCollide = false,
			Anchored = false,
			Position = stand.Position + Vector3.new(0, 1.2 + k * 1.1, 0),
		}, npcFolder)
		local w = Instance.new("WeldConstraint")
		w.Part0 = stand
		w.Part1 = c
		w.Parent = c
		ring(c, TUBE_COLORS[k + 1], 1.6, 1)
	end

	local model, hum = ParkNPC.make({ name = info.name, shirt = info.shirt, pants = Color3.fromRGB(40, 120, 200), rng = Random.new(500 + i) })
	local tracks
	if model then
		local root = model.HumanoidRootPart
		local standAt = Vector3.new(info.at.X, hum.HipHeight + root.Size.Y / 2, info.at.Z)
		model:PivotTo(CFrame.lookAt(standAt, Vector3.new(info.face.X, standAt.Y, info.face.Z)))
		root.Anchored = true
		model.Parent = npcFolder
		tracks = ParkNPC.animate(model)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Get a Float Tube"
	prompt.ObjectText = info.name .. " • FREE"
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = stand
	prompt.Triggered:Connect(function(player)
		if findTube(player) then
			ParkMoney.tell(player, "🛟 You already have a float tube! Climb a slide tower to ride.")
			return
		end
		local tool = makeTubeTool(TUBE_COLORS[math.random(#TUBE_COLORS)])
		tool.Parent = player.Backpack
		if tracks then
			tracks.wave:Play(0.1)
		end
		ParkMoney.tell(player, ("🛟 %s: Here's your tube! Climb the stairs and ride the slide."):format(info.name))
	end)
end

---------------------------------------------------------------- slides
local active = Instance.new("Folder")
active.Name = "ActiveTubes"
active.Parent = WP

local GRAVITY = 40
local FRICTION = 0.9
local MAX_SPEED = { Tornado = 42, MegaDrop = 85 } -- spiral is twisty, the drop is fast
local MIN_SPEED = 9
local riding = {}

local function makeRideTube(cf, rideName, color)
	local m = Instance.new("Model")
	m.Name = "RideTube"
	local root = part({ Name = "Root", Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, Anchored = false, CFrame = cf }, m)
	ring(root, color, 1.9, 1.3)
	local seat = Instance.new("Seat")
	seat.Name = "TubeSeat"
	seat.Size = Vector3.new(2.4, 0.4, 2.4)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.CFrame = cf * CFrame.new(0, 0.1, 0)
	seat:SetAttribute("RideName", rideName)
	seat:SetAttribute("Locked", true)
	seat.Parent = m
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = seat
	w.Parent = seat
	local att = Instance.new("Attachment")
	att.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.RigidityEnabled = true
	ap.Position = cf.Position
	ap.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.RigidityEnabled = true
	ao.CFrame = cf.Rotation
	ao.Parent = root
	local splash = Instance.new("ParticleEmitter")
	splash.Name = "Spray"
	splash.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	splash.Color = ColorSequence.new(Color3.fromRGB(190, 235, 255))
	splash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.4) })
	splash.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	splash.Rate = 50
	splash.Lifetime = NumberRange.new(0.3, 0.6)
	splash.Speed = NumberRange.new(4, 8)
	splash.SpreadAngle = Vector2.new(50, 50)
	splash.EmissionDirection = Enum.NormalId.Back
	splash.Parent = root
	m.PrimaryPart = root
	m.Parent = active
	CollectionService:AddTag(root, "DrivenRoot")
	return m, seat, ap, ao
end

local function splashAt(pos)
	local p = part({ Name = "Splash", Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, Position = pos }, workspace)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(200, 240, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 3) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.6, 1.1)
	e.Speed = NumberRange.new(18, 30)
	e.SpreadAngle = Vector2.new(40, 40)
	e.Acceleration = Vector3.new(0, -50, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = p
	e:Emit(80)
	local s = sound(p, "rbxasset://sounds/impact_water.mp3", 1.2)
	s:Play()
	game:GetService("Debris"):AddItem(p, 3)
end

local lastStart = {}

local function ride(player, key)
	local path = SlidePaths[key]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or riding[player] then
		return
	end
	local tube = findTube(player)
	if not tube then
		ParkMoney.tell(player, "🛟 You need a float tube! Get one free from the helper at the bottom of the tower.")
		return
	end
	if lastStart[key] and os.clock() - lastStart[key] < 3 then
		ParkMoney.tell(player, "⏳ Wait a moment, someone just went down!")
		return
	end
	lastStart[key] = os.clock()
	riding[player] = true
	humanoid:UnequipTools()
	if humanoid.SeatPart then
		humanoid.Sit = false
		task.wait(0.1)
	end

	local color = TUBE_COLORS[1]
	local ringPart = tube:FindFirstChild("Ring")
	if ringPart then
		color = ringPart.Color
	end
	tube.Parent = nil -- the tube rides with you, then comes back

	local OFFSET = CFrame.new(0, -0.6, 0)
	local startCF = path.CFrameAt(0.5) * OFFSET
	local model, seat, ap, ao = makeRideTube(startCF, path.Name, color)
	character:PivotTo(startCF * CFrame.new(0, 2.5, 0))
	seat:Sit(humanoid)
	task.wait(0.3)
	if seat.Occupant ~= humanoid then
		seat:Sit(humanoid)
		task.wait(0.3)
	end
	if seat.Occupant ~= humanoid then
		model:Destroy()
		tube.Parent = player:FindFirstChild("Backpack")
		riding[player] = nil
		lastStart[key] = nil
		return
	end
	ParkMoney.tell(player, ("💦 Woooo! Riding the %s!"):format(path.Name))

	local s, v = 0.5, 6
	local startY = path.StartY
	while s < path.Length - 0.5 do
		local dt = RunService.Heartbeat:Wait()
		if seat.Occupant ~= humanoid or not model.Parent then
			break
		end
		local y = path.PointAt(s).Y
		local energy = 0.5 * 6 ^ 2 + GRAVITY * (startY - y) - FRICTION * GRAVITY * 0.05 * s
		v = math.clamp(math.sqrt(math.max(2 * energy, MIN_SPEED ^ 2)), MIN_SPEED, MAX_SPEED[key])
		s = math.min(path.Length - 0.5, s + v * dt)
		local cf = path.CFrameAt(s) * OFFSET
		ap.Position = cf.Position
		ao.CFrame = cf.Rotation
	end

	-- splash down
	seat:SetAttribute("Locked", false)
	if seat.Occupant == humanoid then
		humanoid.Sit = false
	end
	splashAt(path.Pool + Vector3.new(0, 1, 0))
	task.wait()
	model:Destroy()
	if character.Parent and humanoid.Health > 0 then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			character:PivotTo(CFrame.new(path.Pool + Vector3.new(0, 2, 0)) * (root.CFrame - root.Position))
		end
	end
	if player.Parent then
		tube.Parent = player:FindFirstChild("Backpack")
		ParkMoney.tell(player, "🌊 SPLASH! Climb back up for another go!")
	else
		tube:Destroy()
	end
	riding[player] = nil
end

for _, slide in WP:WaitForChild("Slides"):GetChildren() do
	local pad = slide:FindFirstChild("RidePad")
	if not pad then
		continue
	end
	local key = pad:GetAttribute("Slide")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ride Slide"
	prompt.ObjectText = SlidePaths[key].Name .. " • needs a 🛟 tube"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	prompt.Triggered:Connect(function(player)
		ride(player, key)
	end)
end

Players.PlayerRemoving:Connect(function(player)
	riding[player] = nil
end)

---------------------------------------------------------------- wave pool
local wavePool = WP:WaitForChild("WavePool")
local wave = wavePool:WaitForChild("Wave")
local siren = WP.LifeguardTower.Siren
local alarm = sound(siren, "rbxasset://sounds/electronicpingshort.wav", 1.5)
local whoosh = sound(wave, "rbxasset://sounds/impact_water.mp3", 2)
local WMIN, WMAX = wavePool:GetAttribute("Min"), wavePool:GetAttribute("Max")
local START_Z, END_Z = WMAX.Z - 2, WMIN.Z + 4
local WAVE_EVERY = 22
local WAVE_TIME = 6

local calmSize, calmSpeed = terrain.WaterWaveSize, terrain.WaterWaveSpeed

local function playersInPark()
	local list = {}
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and inWaterPark(root.Position) then
			table.insert(list, p)
		end
	end
	return list
end

task.spawn(function()
	while true do
		task.wait(WAVE_EVERY)
		for _, p in playersInPark() do
			ParkMoney.tell(p, "🌊 WAVE INCOMING! Get in the wave pool!")
		end
		siren.SirenLight.Enabled = true
		for _ = 1, 3 do
			alarm:Play()
			task.wait(0.7)
		end
		siren.SirenLight.Enabled = false

		wave:SetAttribute("WaveId", (wave:GetAttribute("WaveId") or 0) + 1)
		wave:SetAttribute("Active", true)
		wave.Position = Vector3.new(wave.Position.X, -1.2, START_Z)
		wave.Transparency = 0.35
		wave.Foam.Enabled = true
		terrain.WaterWaveSize = 0.6
		terrain.WaterWaveSpeed = 22
		whoosh:Play()
		local tween = TweenService:Create(wave, TweenInfo.new(WAVE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			Position = Vector3.new(wave.Position.X, -2.6, END_Z),
		})
		tween:Play()
		tween.Completed:Wait()
		wave.Foam.Enabled = false
		wave.Transparency = 1
		wave:SetAttribute("Active", false)
		wave.Position = Vector3.new(wave.Position.X, -3, START_Z)
		terrain.WaterWaveSize = calmSize
		terrain.WaterWaveSpeed = calmSpeed
	end
end)
