-- Go-Kart Racing (server). Everything that decides a race lives here:
-- lobby + settings, grid + countdown, lap/checkpoint tracking (in order, so
-- no shortcuts), positions, AI drivers, power-ups, results and clean-up.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ParkMoney = require(game.ServerStorage:WaitForChild("ParkMoney"))
local PlayerData = require(game.ServerStorage:WaitForChild("PlayerData"))
local Track = require(ReplicatedStorage:WaitForChild("KartTrack"))
local Drive = require(ReplicatedStorage:WaitForChild("KartDrive"))

-- coin rewards (real players who finish only; AI and unfinished racers earn nothing)
local RACE_REWARD_PLACE = { 40, 25, 15 } -- 1st, 2nd, 3rd
local RACE_REWARD_FINISH = 8 -- any other finisher

local ROOT = workspace:WaitForChild("GoKarts")
local LOBBY = ROOT:WaitForChild("Lobby")
local MODELS = ReplicatedStorage:WaitForChild("KartModels")
local LIGHTS = ROOT:WaitForChild("StartLine"):WaitForChild("Lights")
local BOXES = ROOT:WaitForChild("Pickups"):WaitForChild("ItemBoxes")
local PADS = ROOT:WaitForChild("Pickups"):WaitForChild("TurboPads")
local ZONE_MIN, ZONE_MAX = LOBBY:GetAttribute("ZoneMin"), LOBBY:GetAttribute("ZoneMax")
local RETURN_SPOT, LOBBY_SPOT = LOBBY:GetAttribute("ReturnSpot"), LOBBY:GetAttribute("LobbySpot")

-- karts (and their drivers) never physically touch each other; KartDrive
-- handles kart-to-kart bumps itself. They still hit walls and barriers.
local PhysicsService = game:GetService("PhysicsService")
if not PhysicsService:IsCollisionGroupRegistered("Karts") then
	PhysicsService:RegisterCollisionGroup("Karts")
end
PhysicsService:CollisionGroupSetCollidable("Karts", "Karts", false)
local function setRiderGroup(char, group)
	if char then
		for _, p in char:GetDescendants() do
			if p:IsA("BasePart") then
				p.CollisionGroup = group
				-- a seated rider must not weigh down / become the root of the kart:
				-- its mass tipped the player's kart nose-up (AI karts have no rider).
				-- Done here on the server so server and client agree on the assembly.
				if group == "Karts" then
					if p:GetAttribute("KartMassless") == nil then
						p:SetAttribute("KartMassless", p.Massless)
					end
					p.Massless = true
					p.RootPriority = -10
				elseif p:GetAttribute("KartMassless") ~= nil then
					p.Massless = p:GetAttribute("KartMassless")
					p:SetAttribute("KartMassless", nil)
					p.RootPriority = 0
				end
			end
		end
	end
end

local MAX_RACERS = 4
local LAP_CHOICES = { 1, 3, 5, 10 }
local DIFFICULTY = { Easy = 0.8, Medium = 0.9, Hard = 1.0 } -- AI top-speed share
local ITEM_COOLDOWN = 1
local RESET_COOLDOWN = 3
local BOX_RESPAWN = 4
local FINISH_GRACE = 30
local RESULTS_TIME = 25
local AI_NAMES = { "Ace", "Turbo Tess", "Drift King", "Nitro Nia", "Speedy Sam", "Apex Al", "Zippy Zoe", "Max Throttle" }
local ITEMS = { "Nitro", "Oil", "Shield", "Rocket" }

---------------------------------------------------------------- remotes / state
local remotes = ReplicatedStorage:FindFirstChild("KartRemotes") or Instance.new("Folder")
remotes.Name = "KartRemotes"
remotes.Parent = ReplicatedStorage
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local Request = remote("Request") -- client -> server (action, arg)
local Notify = remote("Notify") -- server -> client (kind, ...)
local STATE = remotes:FindFirstChild("State") or Instance.new("Folder")
STATE.Name = "State"
STATE.Parent = remotes

local raceFolder = ROOT:FindFirstChild("RaceKarts") or Instance.new("Folder")
raceFolder.Name = "RaceKarts"
raceFolder.Parent = ROOT
local fxFolder = ROOT:FindFirstChild("RaceFX") or Instance.new("Folder")
fxFolder.Name = "RaceFX"
fxFolder.Parent = ROOT

local phase = "Lobby" -- Lobby | Countdown | Racing | Results
local settings = { laps = 3, difficulty = "Medium", fillAI = true }
local lobby = {} -- ordered list of { player, kart, ready }
local racers = {} -- list of racer tables during a race
local raceStart = 0
local finishDeadline = nil
local finishedCount = 0
local results = nil
local raceToken = 0

local function now()
	return workspace:GetServerTimeNow()
end

local function kartIds()
	local t = {}
	for _, m in MODELS:GetChildren() do
		table.insert(t, m)
	end
	table.sort(t, function(a, b)
		return a:GetAttribute("Order") < b:GetAttribute("Order")
	end)
	local ids = {}
	for _, m in t do
		table.insert(ids, m.Name)
	end
	return ids
end
local KART_IDS = kartIds()

local function inZone(p)
	local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if not r then
		return false
	end
	local pos = r.Position
	return pos.X > ZONE_MIN.X and pos.X < ZONE_MAX.X and pos.Z > ZONE_MIN.Z and pos.Z < ZONE_MAX.Z and pos.Y < ZONE_MAX.Y
end

local function lobbyEntry(p)
	for i, e in lobby do
		if e.player == p then
			return e, i
		end
	end
end

local function host()
	return lobby[1] and lobby[1].player
end

local function aiCount()
	if not settings.fillAI then
		return 0
	end
	return math.max(0, MAX_RACERS - #lobby)
end

local function publishLobby()
	local list = {}
	for _, e in lobby do
		table.insert(list, { name = e.player.DisplayName, id = e.player.UserId, kart = e.kart, ready = e.ready })
	end
	STATE:SetAttribute("Lobby", HttpService:JSONEncode(list))
	STATE:SetAttribute("Host", host() and host().UserId or 0)
	STATE:SetAttribute("Laps", settings.laps)
	STATE:SetAttribute("Difficulty", settings.difficulty)
	STATE:SetAttribute("FillAI", settings.fillAI)
	STATE:SetAttribute("AICount", aiCount())
end

local function setPhase(p, msg)
	phase = p
	STATE:SetAttribute("Phase", p)
	if msg then
		STATE:SetAttribute("Message", msg)
	end
end

local function toast(p, text)
	if p and p.Parent then
		ParkMoney.tell(p, text)
	end
end

---------------------------------------------------------------- lights
local LIGHT_OFF, LIGHT_RED, LIGHT_GREEN = Color3.fromRGB(60, 20, 20), Color3.fromRGB(255, 40, 40), Color3.fromRGB(60, 255, 90)
local function setLights(n, green)
	for k = 1, 4 do
		local l = LIGHTS:FindFirstChild("Light" .. k)
		if l then
			if green then
				l.Color, l.Material = LIGHT_GREEN, Enum.Material.Neon
			elseif k <= n then
				l.Color, l.Material = LIGHT_RED, Enum.Material.Neon
			else
				l.Color, l.Material = LIGHT_OFF, Enum.Material.SmoothPlastic
			end
		end
	end
end
setLights(0)

---------------------------------------------------------------- item boxes / pads
local boxActive = {}
local boxGui = {}
for _, b in BOXES:GetChildren() do
	boxActive[b] = true
	boxGui[b] = b:FindFirstChildOfClass("BillboardGui")
end
local function setBox(b, on)
	boxActive[b] = on
	b.Transparency = on and 0.25 or 1
	if boxGui[b] then
		boxGui[b].Enabled = on
	end
end

---------------------------------------------------------------- racers
local function racerOf(player)
	for _, r in racers do
		if r.player == player then
			return r
		end
	end
end

local function charOf(p)
	return p.Character, p.Character and p.Character:FindFirstChildOfClass("Humanoid")
end

local function teleport(p, pos)
	local char, hum = charOf(p)
	if not char or not hum then
		return
	end
	if hum.SeatPart then
		local w = hum.SeatPart:FindFirstChild("SeatWeld")
		if w then
			w:Destroy()
		end
		hum.Sit = false
	end
	local target = pos + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4))
	task.defer(function()
		-- try a few times: right after leaving a kart the client can still be
		-- simulating the old spot for a moment and undo a single teleport
		for _ = 1, 4 do
			if not char.Parent then
				return
			end
			char:PivotTo(CFrame.new(target))
			task.wait(0.35)
			local root = char:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - target).Magnitude < 12 then
				return
			end
		end
	end)
end

local function setOwner(r)
	local c = r.kart.PrimaryPart
	pcall(function()
		c:SetNetworkOwner(r.player)
	end)
end

local function spawnKart(r, slot)
	local tmpl = MODELS:FindFirstChild(r.kartId) or MODELS:GetChildren()[1]
	local kart = tmpl:Clone()
	kart.Name = (r.player and r.player.Name or r.name) .. "_Kart"
	kart.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	kart:SetAttribute("RacerName", r.name)
	kart:SetAttribute("Owner", r.player and r.player.UserId or 0)
	kart:SetAttribute("IsAI", r.player == nil)
	kart:SetAttribute("Frozen", true)
	local cf = Track.gridSlot(slot)
	kart:PivotTo(cf)
	kart.PrimaryPart.Anchored = true
	kart.PrimaryPart.RootPriority = 10
	kart.Parent = raceFolder
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Size = UDim2.fromOffset(140, 26)
	tag.StudsOffset = Vector3.new(0, 4.2, 0)
	tag.MaxDistance = 90
	tag.AlwaysOnTop = true
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = tmpl:GetAttribute("Color")
	tl.TextStrokeTransparency = 0.3
	tl.Text = (r.player and "" or "🤖 ") .. r.name
	tl.Parent = tag
	tag.Parent = kart.PrimaryPart
	r.kart = kart
	r.seat = kart:FindFirstChild("DriverSeat")
	r.idx = Track.nearest(cf.Position)
	r.prevIdx = r.idx
end

local function seatPlayer(r)
	local char, hum = charOf(r.player)
	if not char or not hum or hum.Health <= 0 then
		return false
	end
	if hum.SeatPart then
		local w = hum.SeatPart:FindFirstChild("SeatWeld")
		if w then
			w:Destroy()
		end
		hum.Sit = false
		task.wait()
	end
	char:PivotTo(r.seat.CFrame + Vector3.new(0, 2.5, 0))
	task.wait()
	r.seat:Sit(hum)
	setRiderGroup(char, "Karts")
	return true
end

local function removeKart(r)
	if r.kart then
		if r.player then
			setRiderGroup(r.player.Character, "Default")
		end
		if r.player and r.seat and r.seat.Occupant then
			local w = r.seat:FindFirstChild("SeatWeld")
			if w then
				w:Destroy()
			end
		end
		r.kart:Destroy()
		r.kart = nil
	end
end

-- ranking score: checkpoints passed, then closeness to the next one
local function score(r)
	if r.finished then
		return 1e9 - r.finishOrder
	end
	local cpSample = Track.Checkpoints[r.cp]
	local passed = r.lap * Track.CHECKPOINTS + (r.cp - 1)
	return passed * 10000 - Track.forwardGap(r.idx, cpSample)
end

local function rank()
	local list = table.clone(racers)
	table.sort(list, function(a, b)
		if a.dnf ~= b.dnf then
			return not a.dnf
		end
		return score(a) > score(b)
	end)
	for i, r in list do
		r.place = i
		if r.kart then
			r.kart:SetAttribute("Place", i)
		end
	end
	return list
end

local function publishRacers()
	local list = rank()
	local out = {}
	for _, r in list do
		table.insert(out, {
			name = r.name,
			id = r.player and r.player.UserId or 0,
			ai = r.player == nil,
			kart = r.kartId,
			lap = math.clamp(r.lap, 1, settings.laps),
			done = r.finished,
			dnf = r.dnf,
			time = r.time,
			item = r.item,
		})
	end
	STATE:SetAttribute("Racers", HttpService:JSONEncode(out))
end

---------------------------------------------------------------- effects
local function boost(r, seconds)
	if r.kart then
		r.kart:SetAttribute("BoostUntil", math.max(r.kart:GetAttribute("BoostUntil") or 0, now() + seconds))
	end
end

local function shielded(r)
	return r.kart and now() < (r.kart:GetAttribute("ShieldUntil") or 0)
end

local function popShield(r)
	r.kart:SetAttribute("ShieldUntil", 0)
	local b = r.kart:FindFirstChild("ShieldBubble")
	if b then
		b:Destroy()
	end
end

local function hitKart(r, spinTime, slowTime, why)
	if not r.kart or r.finished then
		return
	end
	if shielded(r) then
		popShield(r)
		if r.player then
			Notify:FireClient(r.player, "blocked", why)
		end
		return
	end
	local t = now()
	r.kart:SetAttribute("SpinUntil", t + spinTime)
	r.kart:SetAttribute("SlowUntil", t + slowTime)
	if r.player then
		Notify:FireClient(r.player, "hit", why)
	end
end

local function explosionFx(pos)
	local e = Instance.new("Explosion")
	e.Position = pos
	e.BlastPressure = 0
	e.BlastRadius = 0
	e.DestroyJointRadiusPercent = 0
	e.Parent = fxFolder
end

local puddles = {} -- { part, owner, born }
local rockets = {}

local function dropOil(r)
	local c = r.kart.PrimaryPart
	local look = c.CFrame.LookVector
	local pos = c.Position - Vector3.new(look.X, 0, look.Z).Unit * 6
	local oil = Instance.new("Part")
	oil.Name = "OilSlick"
	oil.Shape = Enum.PartType.Cylinder
	oil.Size = Vector3.new(0.1, 7, 7)
	-- lie on the road surface (the track has hills and banking now)
	local oi = Track.nearest(pos, r.idx, 8, 8)
	oil.CFrame = Track.frame(oi) * CFrame.new(Track.frame(oi):PointToObjectSpace(pos).X, 0.06, 0) * CFrame.Angles(0, 0, math.rad(90))
	oil.Color = Color3.fromRGB(15, 12, 25)
	oil.Material = Enum.Material.Glass
	oil.Reflectance = 0.3
	oil.Anchored = true
	oil.CanCollide = false
	oil.CanQuery = false
	oil.Parent = fxFolder
	table.insert(puddles, { part = oil, owner = r, born = os.clock() })
end

local function shieldOn(r)
	r.kart:SetAttribute("ShieldUntil", now() + 6)
	local old = r.kart:FindFirstChild("ShieldBubble")
	if old then
		old:Destroy()
	end
	local c = r.kart.PrimaryPart
	local b = Instance.new("Part")
	b.Name = "ShieldBubble"
	b.Shape = Enum.PartType.Ball
	b.Size = Vector3.new(10, 10, 10)
	b.Material = Enum.Material.ForceField
	b.Color = Color3.fromRGB(90, 200, 255)
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	b.Massless = true
	b.CFrame = c.CFrame * CFrame.new(0, 1, 0)
	local w = Instance.new("WeldConstraint")
	w.Part0 = c
	w.Part1 = b
	w.Parent = b
	b.Parent = r.kart
	local kart = r.kart
	task.delay(6, function()
		if b.Parent and kart and now() >= (kart:GetAttribute("ShieldUntil") or 0) - 0.05 then
			b:Destroy()
		end
	end)
end

local function fireRocket(r)
	local list = rank()
	local target
	if r.place > 1 then
		target = list[r.place - 1]
	else
		target = list[2]
	end
	if target == r or not target or not target.kart or target.finished then
		target = nil
	end
	local c = r.kart.PrimaryPart
	local m = Instance.new("Part")
	m.Name = "Rocket"
	m.Size = Vector3.new(0.9, 0.9, 3)
	m.Color = Color3.fromRGB(255, 70, 50)
	m.Material = Enum.Material.Neon
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CFrame = c.CFrame * CFrame.new(0, 2, -4)
	local fire = Instance.new("Fire")
	fire.Size = 2
	fire.Heat = 0
	fire.Parent = m
	m.Parent = fxFolder
	table.insert(rockets, { part = m, owner = r, target = target, idx = r.idx, born = os.clock(), pos = m.Position })
end

local function useItem(r)
	if phase ~= "Racing" or not r.item or not r.kart or r.finished then
		return
	end
	local t = os.clock()
	if r.lastItem and t - r.lastItem < ITEM_COOLDOWN then
		return
	end
	r.lastItem = t
	local item = r.item
	r.item = nil
	r.kart:SetAttribute("Item", nil)
	if item == "Nitro" then
		boost(r, 2.2)
	elseif item == "Shield" then
		shieldOn(r)
	elseif item == "Oil" then
		dropOil(r)
	elseif item == "Rocket" then
		fireRocket(r)
	end
	if r.player then
		Notify:FireClient(r.player, "used", item)
	end
end

local function giveItem(r)
	local n = #racers
	local place = r.place or 1
	local pool
	if n <= 1 then
		pool = { Nitro = 60, Shield = 20, Oil = 20 }
	elseif place == 1 then
		pool = { Oil = 35, Shield = 35, Nitro = 30 }
	elseif place == n then
		pool = { Nitro = 40, Rocket = 45, Shield = 15 }
	else
		pool = { Nitro = 30, Rocket = 30, Oil = 20, Shield = 20 }
	end
	local total = 0
	for _, w in pool do
		total += w
	end
	local roll = math.random() * total
	for _, item in ITEMS do
		local w = pool[item]
		if w then
			roll -= w
			if roll <= 0 then
				r.item = item
				break
			end
		end
	end
	r.item = r.item or "Nitro"
	r.kart:SetAttribute("Item", r.item)
	r.aiItemAt = os.clock() + math.random(10, 35) / 10
	if r.player then
		Notify:FireClient(r.player, "item", r.item)
	end
end

---------------------------------------------------------------- AI driving
local BRAKE_PLAN = 55 -- braking the AI plans with (a bit under the real brake)
local underParams = RaycastParams.new()
underParams.FilterType = Enum.RaycastFilterType.Include
underParams.FilterDescendantsInstances = { workspace:WaitForChild("GoKarts"):WaitForChild("Track"):WaitForChild("Road") }

local function cornerSpeed(i, turn)
	local k = Track.curvature(i)
	if k < 0.002 then
		return 999
	end
	-- the kart turns ~20% slower flat out and the AI line isn't perfect, so
	-- keep a margin under the theoretical limit (hairpin/bowl walls otherwise)
	return turn * 0.65 / k
end

local function driveAI(r, dt, t)
	local kart = r.kart
	local c = kart.PrimaryPart
	if not c or r.finished then
		if c then
			Drive.step(kart, 0, 0, dt, t)
		end
		return
	end
	local pos = c.Position
	local look = c.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z).Unit
	local speed = Drive.speed(kart)
	local maxS = kart:GetAttribute("MaxSpeed")
	local turn = kart:GetAttribute("Turn")
	local skill = DIFFICULTY[settings.difficulty] or 0.9

	-- choose a lane: dodge karts right ahead, otherwise drift back to own line
	r.laneTimer = (r.laneTimer or 0) - dt
	if r.laneTimer <= 0 then
		r.laneTimer = 0.4
		local right = Track.right(r.idx)
		local blocked = false
		for _, o in racers do
			if o ~= r and o.kart and o.kart.PrimaryPart then
				local d = o.kart.PrimaryPart.Position - pos
				local ahead = d:Dot(look)
				local side = d:Dot(right)
				if ahead > 2 and ahead < 16 and math.abs(side - (r.lane or 0)) < 5 then
					blocked = true
					r.lane = math.clamp(side + ((side > 0) and -7 or 7), -9, 9)
					r.laneHold = 2.5
				end
			end
		end
		r.laneHold = (r.laneHold or 0) - 0.4
		if not blocked and r.laneHold <= 0 then
			-- want an item? steer for the box row ahead
			local goal = r.homeLane
			if not r.item then
				for b, on in boxActive do
					local gap = Track.forwardGap(r.idx, b:GetAttribute("Sample"))
					if on and gap > 2 and gap < 18 then
						goal = (b.Position - Track.point(b:GetAttribute("Sample"))):Dot(Track.right(b:GetAttribute("Sample")))
						break
					end
				end
			end
			r.lane = (r.lane or 0) + math.clamp(goal - (r.lane or 0), -2, 2)
		end
	end

	-- aim at a point down the track
	local ahead = 3 + math.floor(math.abs(speed) / 11)
	local ti = r.idx + ahead
	local target = Track.point(ti) + Track.right(ti) * (r.lane or 0)
	local to = target - pos
	to = Vector3.new(to.X, 0, to.Z)
	local steer = 0
	if to.Magnitude > 0.5 then
		to = to.Unit
		local ang = math.atan2(look:Cross(to).Y, look:Dot(to))
		steer = math.clamp(-ang * 2.4, -1, 1)
	end
	if settings.difficulty == "Easy" then
		steer = math.clamp(steer + math.noise(t * 0.7, r.seed) * 0.25, -1, 1)
	end

	-- speed plan: slow down early enough for every corner within ~100 studs
	local want = maxS * skill
	for k = 1, 25 do
		local i = r.idx + k
		local vc = cornerSpeed(i, turn) * (0.92 + skill * 0.08)
		local d = k * Track.Step
		want = math.min(want, math.sqrt(vc * vc + 2 * BRAKE_PLAN * d))
	end
	want = math.min(want, cornerSpeed(r.idx, turn) * (0.92 + skill * 0.08))
	local throttle
	if speed < want - 1 then
		throttle = 1
	elseif speed > want + 4 then
		throttle = -1
	else
		throttle = 0.3
	end

	-- stuck? back out, then put it back on the track if that fails
	local real = c.AssemblyLinearVelocity.Magnitude
	if r.reverseFor and r.reverseFor > 0 then
		r.reverseFor -= dt
		throttle, steer = -1, -(r.reverseSteer or 1)
	elseif real < 3 and kart:GetAttribute("Frozen") ~= true and t > (kart:GetAttribute("SpinUntil") or 0) then
		r.stuck = (r.stuck or 0) + dt
		if r.stuck > 1.6 then
			r.reverseFor = 1
			r.reverseSteer = steer >= 0 and 1 or -1
			r.stuckTotal = (r.stuckTotal or 0) + r.stuck
			r.stuck = 0
		end
	else
		r.stuck = 0
		if real > 10 then
			r.stuckTotal = 0
		end
	end
	Drive.step(kart, throttle, steer, dt, t)

	-- items
	if r.item and os.clock() > (r.aiItemAt or 0) then
		local use = false
		if r.item == "Nitro" then
			use = cornerSpeed(r.idx + 6, turn) > maxS and cornerSpeed(r.idx + 14, turn) > maxS
		elseif r.item == "Rocket" then
			use = (r.place or 1) > 1
		elseif r.item == "Oil" then
			use = true
		else
			use = true
		end
		if use then
			useItem(r)
		end
	end
end

local function putOnTrack(r)
	local kart = r.kart
	if not kart or not kart.PrimaryPart then
		return
	end
	local i = r.idx
	local p = Track.point(i) + Track.right(i) * math.clamp(r.lane or 0, -6, 6) + Vector3.new(0, 1.6, 0)
	local c = kart.PrimaryPart
	if r.player then
		pcall(function()
			c:SetNetworkOwner(nil)
		end)
	end
	kart:PivotTo(CFrame.lookAt(p, p + Track.tangent(i)))
	c.AssemblyLinearVelocity = Vector3.zero
	c.AssemblyAngularVelocity = Vector3.zero
	Drive.reset(kart)
	if r.player then
		Notify:FireClient(r.player, "reset")
		task.delay(0.25, function()
			if r.kart == kart and kart.Parent then
				setOwner(r)
			end
		end)
	end
end

---------------------------------------------------------------- race flow
local endRace -- forward
local checkStart -- forward (endRace calls it for RACE AGAIN)

local function finishRacer(r)
	if r.finished then
		return
	end
	finishedCount += 1
	r.finished = true
	r.finishOrder = finishedCount
	r.time = now() - raceStart
	if r.kart then
		r.kart:SetAttribute("Finished", true)
	end
	if r.player then
		Notify:FireClient(r.player, "finish", finishedCount, r.time)
	end
	if finishedCount == 1 then
		STATE:SetAttribute("Message", "🏁 " .. r.name .. " wins! Others have " .. FINISH_GRACE .. "s to finish")
		finishDeadline = os.clock() + FINISH_GRACE
	end
end

local function humansStillRacing()
	for _, r in racers do
		if r.player and not r.finished and not r.dnf then
			return true
		end
	end
	return false
end

local function dropOut(r, why)
	if r.dnf or r.finished then
		return
	end
	r.dnf = true
	removeKart(r)
	if r.player and r.player.Parent then
		toast(r.player, why or "You left the race.")
	end
end

local function progressTick()
	local t = now()
	for _, r in racers do
		if r.finished or r.dnf or not r.kart or not r.kart.PrimaryPart then
			continue
		end
		local c = r.kart.PrimaryPart
		local idx, dist = Track.nearest(c.Position, r.idx, 6, 20)
		if dist > 40 then
			-- lost track of it (e.g. after a reset): search the whole loop
			idx, dist = Track.nearest(c.Position)
		end
		r.prevIdx, r.idx = r.idx, idx
		-- checkpoint crossing (only the next one in order counts)
		local cpSample = Track.Checkpoints[r.cp]
		local before = Track.forwardGap(r.prevIdx, cpSample)
		local after = Track.forwardGap(r.idx, cpSample)
		if before <= 20 and after > Track.Count - 20 then
			if r.cp == 1 then
				r.lap += 1
				if r.lap > settings.laps then
					r.lap = settings.laps
					finishRacer(r)
				elseif r.lap > 1 and r.player then
					Notify:FireClient(r.player, "lap", r.lap, settings.laps)
				end
			end
			r.cp = r.cp % Track.CHECKPOINTS + 1
		end
		r.kart:SetAttribute("Lap", math.clamp(r.lap, 1, settings.laps))
		-- flipped / far off the road for a while -> back on the track
		-- (also catches a kart that got shoved under the road surface)
		-- "under the road" = road surface directly above the chassis (comparing
		-- with the centre-line height wrongly flagged karts on the low inside of
		-- banked corners and reset them to a standstill)
		local under = false
		if c.Position.Y < Track.point(idx).Y + 2 then
			local up = workspace:Raycast(c.Position, Vector3.new(0, 12, 0), underParams)
			under = up ~= nil and up.Instance.Name == "Road"
		end
		local bad = c.CFrame.UpVector.Y < 0.4 or dist > Track.WIDTH / 2 + 8 or under
		r.badTime = bad and (r.badTime or 0) + 0.1 or 0
		if r.badTime > (r.player and 3 or 1.5) or (r.stuckTotal or 0) > 6 then
			r.badTime = 0
			r.stuckTotal = 0
			putOnTrack(r)
		end
		-- item boxes
		if not r.item then
			for b, on in boxActive do
				if on then
					local d = b.Position - c.Position
					if Vector3.new(d.X, 0, d.Z).Magnitude < 4.6 then
						setBox(b, false)
						task.delay(BOX_RESPAWN, function()
							setBox(b, true)
						end)
						giveItem(r)
						break
					end
				end
			end
		end
		-- turbo pads
		for _, pad in PADS:GetChildren() do
			local rel = pad.CFrame:PointToObjectSpace(c.Position)
			if math.abs(rel.X) < pad.Size.X / 2 + 1.5 and math.abs(rel.Z) < pad.Size.Z / 2 + 1 and math.abs(rel.Y) < 4 then
				if not r.padAt or os.clock() - r.padAt > 1.5 then
					r.padAt = os.clock()
					boost(r, 1.3)
					if r.player then
						Notify:FireClient(r.player, "turbo")
					end
				end
			end
		end
	end
	-- oil puddles
	for k = #puddles, 1, -1 do
		local p = puddles[k]
		local gone = not p.part.Parent or os.clock() - p.born > 25
		if not gone then
			for _, r in racers do
				if r.kart and r.kart.PrimaryPart and not r.finished and (r ~= p.owner or os.clock() - p.born > 1.5) then
					local d = p.part.Position - r.kart.PrimaryPart.Position
					if Vector3.new(d.X, 0, d.Z).Magnitude < 4 then
						hitKart(r, 1.0, 1.3, "🛢️ Oil slick!")
						gone = true
						break
					end
				end
			end
		end
		if gone then
			p.part:Destroy()
			table.remove(puddles, k)
		end
	end
	publishRacers()
	-- end of race? everyone done -> now; humans all done -> give AI a few seconds
	local allDone = true
	for _, r in racers do
		if not r.finished and not r.dnf then
			allDone = false
		end
	end
	if not allDone and not humansStillRacing() then
		local soon = os.clock() + 8
		if not finishDeadline or finishDeadline > soon then
			finishDeadline = soon
		end
	end
	if allDone or (finishDeadline and os.clock() > finishDeadline) then
		task.spawn(endRace)
	end
end

-- rockets follow the track toward their target, then home in
local function rocketStep(dt)
	for k = #rockets, 1, -1 do
		local rk = rockets[k]
		local done = not rk.part.Parent or os.clock() - rk.born > 6
		if not done then
			local tgt = rk.target
			local tpos = tgt and tgt.kart and tgt.kart.PrimaryPart and tgt.kart.PrimaryPart.Position
			local step = 115 * dt
			local goal
			if tpos and (tpos - rk.pos).Magnitude < 30 then
				goal = tpos + Vector3.new(0, 1, 0)
			else
				rk.idx = Track.wrap(rk.idx + math.max(1, math.floor(step / Track.Step + 0.5)))
				goal = Track.point(rk.idx + 2) + Vector3.new(0, 2, 0)
			end
			local dir = goal - rk.pos
			if dir.Magnitude > 0.01 then
				rk.pos += dir.Unit * math.min(step, dir.Magnitude)
				rk.part.CFrame = CFrame.lookAt(rk.pos, rk.pos + dir)
			end
			if tpos and (tpos - rk.pos).Magnitude < 4.5 then
				explosionFx(rk.pos)
				hitKart(tgt, 0.8, 1.6, "🚀 Rocket hit from " .. rk.owner.name .. "!")
				done = true
			end
		end
		if done then
			rk.part:Destroy()
			table.remove(rockets, k)
		end
	end
end

local function cleanup()
	for _, r in racers do
		-- every human racer goes back to where they stood when the race started
		-- (in or out of their kart, wherever they ended up on the track)
		if r.player and r.player.Parent and not r.dropped then
			teleport(r.player, r.entry or LOBBY_SPOT)
		end
		removeKart(r)
	end
	racers = {}
	for _, p in puddles do
		p.part:Destroy()
	end
	puddles = {}
	for _, rk in rockets do
		rk.part:Destroy()
	end
	rockets = {}
	fxFolder:ClearAllChildren()
	raceFolder:ClearAllChildren()
	for b in boxActive do
		setBox(b, true)
	end
	setLights(0)
	finishDeadline = nil
	finishedCount = 0
	STATE:SetAttribute("Racers", "[]")
	STATE:SetAttribute("RaceStart", nil)
	STATE:SetAttribute("GoAt", nil)
end

function endRace()
	if phase ~= "Racing" and phase ~= "Countdown" then
		return
	end
	local my = raceToken
	local list = rank()
	local out = {}
	for i, r in list do
		table.insert(out, {
			place = i,
			name = r.name,
			id = r.player and r.player.UserId or 0,
			ai = r.player == nil,
			kart = r.kartId,
			time = r.finished and r.time or nil,
			laps = r.finished and settings.laps or math.max(0, r.lap - 1),
			dnf = r.dnf or not r.finished,
		})
	end
	results = out
	-- coin rewards: real players who finished (endRace runs once per race, so each is paid once)
	for i, r in list do
		if r.player and r.player.Parent and r.finished then
			local coins = RACE_REWARD_FINISH
			if i <= #RACE_REWARD_PLACE then
				coins = RACE_REWARD_PLACE[i]
			end
			ParkMoney.give(r.player, coins)
			toast(r.player, ("+%d coins for finishing #%d!"):format(coins, i))
		end
	end
	STATE:SetAttribute("Results", HttpService:JSONEncode(out))
	STATE:SetAttribute("ResultsUntil", now() + RESULTS_TIME)
	local winner = list[1]
	setPhase("Results", winner and ("🏆 " .. winner.name .. " wins!") or "Race over")
	-- stop everyone where they are
	for _, r in racers do
		if r.kart then
			r.kart:SetAttribute("Frozen", true)
		end
	end
	for _, r in racers do
		if r.player and r.player.Parent then
			Notify:FireClient(r.player, "results")
		end
	end
	task.wait(3)
	-- out of the karts, back to the lobby plaza
	if my ~= raceToken then
		return
	end
	cleanup()
	task.wait(RESULTS_TIME - 3)
	if my == raceToken and phase == "Results" then
		setPhase("Lobby", "Join the race lobby to play!")
		publishLobby()
		checkStart() -- everyone who pressed RACE AGAIN goes straight back out
	end
end


local function startRace()
	raceToken += 1
	local my = raceToken
	for _, e in lobby do
		e.ready = false -- "race again" has to be pressed after this one
	end
	publishLobby()
	setPhase("Countdown", "Get ready…")
	results = nil
	STATE:SetAttribute("Results", nil)
	racers = {}
	local usedNames = {}
	for _, e in lobby do
		local char = e.player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local entry = root and inZone(e.player) and (root.Position + Vector3.new(0, 0.5, 0)) or nil
		table.insert(racers, { player = e.player, name = e.player.DisplayName, kartId = e.kart, lap = 0, cp = 1, seed = math.random() * 100, homeLane = 0, entry = entry })
	end
	local nAI = aiCount()
	local free = table.clone(KART_IDS)
	for _, r in racers do
		local i = table.find(free, r.kartId)
		if i and #free > 1 then
			table.remove(free, i)
		end
	end
	for k = 1, nAI do
		local name
		repeat
			name = AI_NAMES[math.random(#AI_NAMES)]
		until not usedNames[name]
		usedNames[name] = true
		local kartId = (#free > 0) and table.remove(free, math.random(#free)) or KART_IDS[math.random(#KART_IDS)]
		table.insert(racers, { name = name, kartId = kartId, lap = 0, cp = 1, seed = math.random() * 100, homeLane = ({ -6, 6, -2, 2 })[k] or 0 })
	end
	for slot, r in racers do
		r.lane = r.homeLane
		spawnKart(r, slot)
	end
	for _, r in racers do
		if r.player then
			task.spawn(function()
				if not seatPlayer(r) then
					dropOut(r, "Couldn't put you in your kart.")
				end
			end)
		end
	end
	local goAt = now() + 5
	STATE:SetAttribute("GoAt", goAt)
	STATE:SetAttribute("RaceLaps", settings.laps)
	publishRacers()
	-- lights: one red per second, then green
	task.wait(1)
	for n = 1, 4 do
		if my ~= raceToken then
			return
		end
		setLights(n)
		task.wait(math.max(0, (goAt - (4 - n)) - now()))
	end
	if my ~= raceToken or phase ~= "Countdown" then
		return
	end
	setLights(0, true)
	raceStart = now()
	STATE:SetAttribute("RaceStart", raceStart)
	for _, r in racers do
		if r.kart then
			r.kart.PrimaryPart.Anchored = false
			r.kart:SetAttribute("Frozen", nil)
			if r.player then
				setOwner(r)
			else
				pcall(function()
					r.kart.PrimaryPart:SetNetworkOwner(nil)
				end)
			end
		end
	end
	setPhase("Racing", "🏎️ Race on! " .. settings.laps .. (settings.laps == 1 and " lap" or " laps"))
	task.delay(2, function()
		if my == raceToken then
			setLights(0)
		end
	end)
end

function checkStart()
	if phase ~= "Lobby" or #lobby == 0 then
		return
	end
	for _, e in lobby do
		if not e.ready then
			return
		end
	end
	task.spawn(startRace)
end

---------------------------------------------------------------- lobby actions
local function join(p)
	if lobbyEntry(p) then
		return
	end
	if phase ~= "Lobby" then
		toast(p, "⏳ A race is running — join the next one!")
		return
	end
	if #lobby >= MAX_RACERS then
		toast(p, "The race is full (4 racers). Wait for the next one!")
		return
	end
	if not inZone(p) then
		return
	end
	local taken = {}
	for _, e in lobby do
		taken[e.kart] = true
	end
	local kart = KART_IDS[1]
	local data = PlayerData.get(p)
	for _, id in KART_IDS do
		if not taken[id] and data and data.ownedKarts[id] then
			kart = id
			break
		end
	end
	table.insert(lobby, { player = p, kart = p:GetAttribute("KartChoice") or kart, ready = false })
	toast(p, "🏎️ You joined the race lobby! Pick a kart and press READY.")
	publishLobby()
end

local function leave(p, quiet)
	local e, i = lobbyEntry(p)
	if e then
		table.remove(lobby, i)
		if not quiet then
			toast(p, "You left the race lobby.")
		end
		publishLobby()
		checkStart()
	end
end

Request.OnServerEvent:Connect(function(p, action, arg)
	if action == "join" then
		join(p)
	elseif action == "leave" then
		leave(p)
	elseif action == "kart" then
		local data = PlayerData.get(p)
		if type(arg) == "string" and MODELS:FindFirstChild(arg) and data and data.ownedKarts[arg] == true then
			p:SetAttribute("KartChoice", arg)
			data.equippedKart = arg
			local e = lobbyEntry(p)
			if e and phase == "Lobby" then
				e.kart = arg
				publishLobby()
			end
		end
	elseif action == "ready" then
		local e = lobbyEntry(p)
		if e and phase == "Lobby" then
			e.ready = not e.ready
			publishLobby()
			checkStart()
		end
	elseif action == "laps" or action == "difficulty" or action == "fillAI" then
		if phase ~= "Lobby" then
			return
		end
		if host() and host() ~= p then
			toast(p, "Only the lobby host (first to join) can change race settings.")
			return
		end
		if not host() and not inZone(p) then
			return
		end
		if action == "laps" and table.find(LAP_CHOICES, arg) then
			settings.laps = arg
		elseif action == "difficulty" and DIFFICULTY[arg] then
			settings.difficulty = arg
		elseif action == "fillAI" and type(arg) == "boolean" then
			settings.fillAI = arg
		end
		publishLobby()
	elseif action == "item" then
		local r = racerOf(p)
		if r then
			useItem(r)
		end
	elseif action == "reset" then
		local r = racerOf(p)
		if r and phase == "Racing" and r.kart and not r.finished then
			if r.lastReset and os.clock() - r.lastReset < RESET_COOLDOWN then
				return
			end
			r.lastReset = os.clock()
			putOnTrack(r)
		end
	elseif action == "again" then
		if not lobbyEntry(p) then
			if phase == "Results" or phase == "Lobby" then
				local kart = p:GetAttribute("KartChoice") or KART_IDS[1]
				if #lobby < MAX_RACERS then
					table.insert(lobby, { player = p, kart = kart, ready = false })
				end
			end
		end
		local e = lobbyEntry(p)
		if e then
			e.ready = true
		end
		local r = racerOf(p)
		if not r then
			local _, hum = charOf(p)
			if hum and not hum.SeatPart and not inZone(p) then
				teleport(p, LOBBY_SPOT)
			end
		end
		if phase == "Results" then
			-- skip the rest of the results screen when everyone wants to go again
			local all = #lobby > 0
			for _, x in lobby do
				if not x.ready then
					all = false
				end
			end
			if all and #racers == 0 then
				raceToken += 1
				setPhase("Lobby", "Join the race lobby to play!")
			end
		end
		publishLobby()
		checkStart()
	elseif action == "park" then
		leave(p, true)
		local r = racerOf(p)
		if r then
			r.dropped = true -- they chose to leave; don't pull them back at the end
			dropOut(r, "🎡 Back to the park!")
		end
		teleport(p, p:GetAttribute("HasTicket") and RETURN_SPOT or LOBBY_SPOT)
	end
end)

---------------------------------------------------------------- loops
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	if phase ~= "Racing" and phase ~= "Countdown" then
		return
	end
	local t = now()
	if phase == "Racing" then
		for _, r in racers do
			if not r.player and r.kart and not r.dnf then
				driveAI(r, dt, t)
			end
		end
		rocketStep(dt)
	end
	acc += dt
	if acc >= 0.1 then
		acc = 0
		if phase == "Racing" then
			progressTick()
		else
			publishRacers()
		end
		-- a racer who got out of their kart (or reset their character) is out
		for _, r in racers do
			if r.player and r.kart and not r.dnf and not r.finished and phase == "Racing" then
				local _, hum = charOf(r.player)
				if not hum or hum.Health <= 0 or hum.SeatPart ~= r.seat then
					r.outTime = (r.outTime or 0) + 0.1
					if r.outTime > 1.5 then
						dropOut(r, "You got out of your kart, so you're out of the race.")
						-- don't leave them standing on the track: straight back to where they started
						if r.player.Parent and hum and hum.Health > 0 then
							teleport(r.player, r.entry or LOBBY_SPOT)
						end
						r.dropped = true -- already sent back; leave them be when the race ends
					end
				else
					r.outTime = 0
				end
			end
		end
	end
end)

-- lobby members who walk away are removed
task.spawn(function()
	while true do
		task.wait(1)
		if phase == "Lobby" then
			for i = #lobby, 1, -1 do
				local p = lobby[i].player
				if not p.Parent then
					table.remove(lobby, i)
					publishLobby()
				elseif not inZone(p) then
					local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
					if r then
						local c = (ZONE_MIN + ZONE_MAX) / 2
						if (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(c.X, 0, c.Z)).Magnitude > 110 then
							leave(p)
						end
					end
				end
			end
			checkStart()
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	leave(p, true)
	local r = racerOf(p)
	if r then
		dropOut(r)
	end
end)

setPhase("Lobby", "Join the race lobby to play!")
publishLobby()
STATE:SetAttribute("Racers", "[]")

-- Studio-only hook so a single tester can check things
if RunService:IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "KartTest"
	bf.OnInvoke = function(cmd, a, b)
		if cmd == "state" then
			local t = {}
			for _, r in racers do
				table.insert(t, string.format("%s lap%d cp%d idx%d place%s fin%s item%s", r.name, r.lap, r.cp, r.idx or -1, tostring(r.place), tostring(r.finished), tostring(r.item)))
			end
			return phase .. " | " .. table.concat(t, " ; ")
		elseif cmd == "give" then
			local r = racers[a or 1]
			if r and r.kart then
				r.item = b
				r.kart:SetAttribute("Item", b)
			end
		elseif cmd == "finish" then
			for _, r in racers do
				if r.player then
					r.lap = settings.laps
					finishRacer(r)
				end
			end
		end
	end
	bf.Parent = script
end
