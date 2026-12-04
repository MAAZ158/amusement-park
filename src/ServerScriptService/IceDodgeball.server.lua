-- Ice Dodgeball (Snow Zone). Modes: 2v2 (empty slots can be filled with
-- bots), 1v1, and solo vs a bot (Easy / Medium / Hard).
--
-- The server owns everything that matters: teams, the queue, who holds a
-- ball, every throw (power is validated against how long it was charged),
-- ball flight + hit checks, blocks, crouching, eliminations and the winner.
-- Balls in the air are simulated here and drawn smoothly by every client
-- from the launch data (BallEvent); balls on the floor are real parts.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))

local ARENA = workspace:WaitForChild("SnowZone"):WaitForChild("SnowballArena"):WaitForChild("DodgeArena")
local CENTER = ARENA:GetAttribute("Center") -- floor top, middle of the field
local SIZE = ARENA:GetAttribute("Size")
local HALF_W, HALF_L = SIZE.X / 2, SIZE.Z / 2
local SPAWNS = ARENA:WaitForChild("Spawns")
local STAND = ARENA:WaitForChild("SpectatorStand"):WaitForChild("StandSpot")
local LOBBY = ARENA:WaitForChild("Lobby")
local COVER = ARENA:WaitForChild("Cover")
local BOARDS = {}
for _, n in { "Scoreboard", "Scoreboard2" } do
	local b = ARENA:FindFirstChild(n)
	if b and b:FindFirstChild("BoardGui") then
		table.insert(BOARDS, b.BoardGui)
	end
end

local MODES = {
	["2v2"] = { size = 2, label = "2 vs 2" },
	["1v1"] = { size = 1, label = "1 vs 1" },
	["Bot"] = { size = 1, label = "vs Bot", bot = true },
}
-- bot skill: seconds between throws, aim error (studs), chance to dodge / block, walk speed, reaction
local DIFFICULTY = {
	Easy = { throwEvery = 2.4, aimError = 5.5, dodge = 0.3, block = 0.15, speed = 15, react = 0.45, charge = 0.35 },
	Medium = { throwEvery = 1.6, aimError = 3, dodge = 0.55, block = 0.35, speed = 17, react = 0.25, charge = 0.6 },
	Hard = { throwEvery = 1.1, aimError = 1.4, dodge = 0.8, block = 0.55, speed = 18.5, react = 0.12, charge = 0.85 },
}
local BOT_NAMES = { "Frosty", "Blizzard", "Icicle", "Sleet" }
local BALLS_PER_SIDE = 3
local START_DELAY = 5
local ROUND_TIME = 120
local WALK = 18 -- in-match run speed
local CROUCH_WALK = 9
local BLOCK_WALK = 7
local CROUCH_DROP = 1.3 -- studs the hips drop when crouching
local BALL_G = 55 -- gravity on a thrown ball
local BALL_RADIUS = 0.75
local SPEED_MIN, SPEED_MAX = 70, 140 -- throw speed at 0 / full power
local MIN_POWER = 0.35
local CHARGE_TIME = 0.7 -- seconds to full power
local THROW_COOLDOWN = 0.45
local PICKUP_RANGE = 7
local BLOCK_TIME = 1.0
local BLOCK_COOLDOWN = 1.2
local CAMP_TIME = 7 -- seconds hugging cover without throwing before you're exposed
local LOBBY_RANGE = 110
local WIN_REWARD, PLAY_REWARD = 25, 5

local TEAM_COLOR = { Blue = Color3.fromRGB(60, 140, 255), Red = Color3.fromRGB(255, 75, 85) }

---------------------------------------------------------------- remotes & shared state
local remotes = ReplicatedStorage:FindFirstChild("DodgeballRemotes") or Instance.new("Folder")
remotes.Name = "DodgeballRemotes"
remotes.Parent = ReplicatedStorage
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local Request = remote("Request") -- ("join", team) | ("leave") | ("mode", m) | ("difficulty", d) | ("fillbots")
local Throw = remote("Throw") -- (aimPosition, power, seq)
local Action = remote("Action") -- ("charge") | ("pickup") | ("crouch", bool) | ("block", bool)
local Flash = remote("Flash") -- server -> client: big centre text
local BallEvent = remote("BallEvent") -- server -> all: ("throw", ...) | ("end", ...)

local STATE = remotes:FindFirstChild("State") or Instance.new("Folder")
STATE.Name = "State"
STATE.Parent = remotes
STATE:SetAttribute("Center", CENTER)
STATE:SetAttribute("Size", SIZE)
STATE:SetAttribute("BallG", BALL_G)
STATE:SetAttribute("SpeedMin", SPEED_MIN)
STATE:SetAttribute("SpeedMax", SPEED_MAX)
STATE:SetAttribute("MinPower", MIN_POWER)
STATE:SetAttribute("ChargeTime", CHARGE_TIME)
STATE:SetAttribute("ThrowCooldown", THROW_COOLDOWN)
STATE:SetAttribute("BlockTime", BLOCK_TIME)

local phase = "Waiting" -- Waiting | Starting | Countdown | Playing | Ended
local mode = "2v2"
local difficulty = "Medium"
local queue = { Blue = {}, Red = {} }
local match = nil
local messageId = 0
local botsByModel = {}
local fillBots = false

local function teamSize()
	return MODES[mode].size
end

local function isBot(p)
	return type(p) == "table" and p.IsBot == true
end

local function tell(p, text)
	if not isBot(p) and p.Parent then
		ParkMoney.tell(p, text)
	end
end

local function names(list)
	local t = {}
	for _, p in list do
		table.insert(t, p.DisplayName)
	end
	return table.concat(t, ",")
end

local function aliveCount(team)
	if not match then
		return 0
	end
	local n = 0
	for p, t in match.team do
		if t == team and match.alive[p] then
			n += 1
		end
	end
	return n
end

local function teamNames(team)
	if match then
		local t = {}
		for _, p in match.order[team] do
			table.insert(t, (match.alive[p] and "" or "✖") .. (isBot(p) and "🤖 " or "") .. p.DisplayName)
		end
		return table.concat(t, ",")
	end
	if team == "Red" and MODES[mode].bot then
		return "🤖 Frosty (" .. difficulty .. ")"
	end
	return names(queue[team])
end

local function say(text)
	messageId += 1
	STATE:SetAttribute("Message", text)
	STATE:SetAttribute("MessageId", messageId)
end

local function setBoards(title, status)
	for _, g in BOARDS do
		local t, s = g:FindFirstChild("Title"), g:FindFirstChild("Status")
		if t then
			t.Text = title
		end
		if s then
			s.Text = status
		end
	end
end

local function publish()
	STATE:SetAttribute("Phase", phase)
	STATE:SetAttribute("Mode", mode)
	STATE:SetAttribute("Difficulty", difficulty)
	STATE:SetAttribute("TeamSize", teamSize())
	STATE:SetAttribute("Blue", teamNames("Blue"))
	STATE:SetAttribute("Red", teamNames("Red"))
	STATE:SetAttribute("BlueAlive", match and aliveCount("Blue") or #queue.Blue)
	STATE:SetAttribute("RedAlive", match and aliveCount("Red") or (MODES[mode].bot and 1 or #queue.Red))
	local n = teamSize()
	local status
	if phase == "Waiting" then
		if MODES[mode].bot then
			status = "Beat Frosty the bot (" .. difficulty .. ")!"
		else
			status = string.format("Blue %d/%d  •  Red %d/%d", #queue.Blue, n, #queue.Red, n)
		end
	elseif phase == "Starting" then
		status = "Match starting… get ready!"
	elseif phase == "Countdown" or phase == "Playing" then
		status = string.format("🔵 %d  vs  %d 🔴", aliveCount("Blue"), aliveCount("Red"))
	else
		status = STATE:GetAttribute("Message") or ""
	end
	setBoards("❄️ ICE DODGEBALL • " .. MODES[mode].label:upper(), status)
end

local function participants()
	local t = {}
	if match then
		for p in match.team do
			if not isBot(p) and p.Parent then
				table.insert(t, p)
			end
		end
	end
	return t
end

local function flashTo(list, text, color, seconds)
	for _, p in list do
		if not isBot(p) and p.Parent then
			Flash:FireClient(p, text, color, seconds)
		end
	end
end

local function nearbyPlayers()
	local t = {}
	for _, p in Players:GetPlayers() do
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if (r and (r.Position - CENTER).Magnitude < 90) or (match and match.team[p]) then
			table.insert(t, p)
		end
	end
	return t
end

---------------------------------------------------------------- helpers
local function rootOf(p)
	return p.Character and p.Character:FindFirstChild("HumanoidRootPart")
end
local function humOf(p)
	return p.Character and p.Character:FindFirstChildOfClass("Humanoid")
end

local function teleport(p, pos, lookAt)
	local char = p.Character
	local hum = humOf(p)
	if not char or not hum then
		return
	end
	if hum.SeatPart then
		hum.Sit = false
	end
	local y = pos.Y + hum.HipHeight + 1.6
	local at = Vector3.new(pos.X, y, pos.Z)
	char:PivotTo(CFrame.lookAt(at, Vector3.new(lookAt.X, y, lookAt.Z)))
	local r = rootOf(p)
	if r then
		r.AssemblyLinearVelocity = Vector3.zero
	end
end

local function inQueue(p)
	for team, list in queue do
		local i = table.find(list, p)
		if i then
			return team, i
		end
	end
end

local function insideArena(pos, margin)
	margin = margin or 0
	return math.abs(pos.X - CENTER.X) < HALF_W + margin and math.abs(pos.Z - CENTER.Z) < HALF_L + margin
end

local function sideOf(pos)
	return pos.Z < CENTER.Z and "Blue" or "Red"
end

local function clampToHalf(pos, team, margin)
	margin = margin or 2.5
	local x = math.clamp(pos.X, CENTER.X - HALF_W + margin, CENTER.X + HALF_W - margin)
	local z
	if team == "Red" then
		z = math.clamp(pos.Z, CENTER.Z + 1.5, CENTER.Z + HALF_L - margin)
	else
		z = math.clamp(pos.Z, CENTER.Z - HALF_L + margin, CENTER.Z - 1.5)
	end
	return Vector3.new(x, CENTER.Y, z)
end

-- poses read by every client (CharacterPoses): "charge", "throw", "block"
local function setPose(p, pose)
	local char = p.Character
	if char then
		char:SetAttribute("Pose", pose)
		char:SetAttribute("PoseAt", workspace:GetServerTimeNow())
	end
end

---------------------------------------------------------------- tools stash (other tools are put away during a match)
local stashRoot = ServerStorage:FindFirstChild("DodgeStash") or Instance.new("Folder")
stashRoot.Name = "DodgeStash"
stashRoot.Parent = ServerStorage

local function stashTools(p)
	if isBot(p) then
		return nil
	end
	local f = Instance.new("Folder")
	f.Name = tostring(p.UserId)
	f.Parent = stashRoot
	local hum = humOf(p)
	if hum then
		hum:UnequipTools()
	end
	for _, t in p.Backpack:GetChildren() do
		if t:IsA("Tool") then
			t.Parent = f
		end
	end
	return f
end

local function restoreTools(p, f)
	if f then
		for _, t in f:GetChildren() do
			if p.Parent and not p.Backpack:FindFirstChild(t.Name) then
				t.Parent = p.Backpack
			end
		end
		f:Destroy()
	end
end

---------------------------------------------------------------- held ball (visual in the right hand)
local function setHeld(p, n)
	p:SetAttribute("IceBalls", n)
	local char = p.Character
	if not char then
		return
	end
	local held = char:FindFirstChild("HeldIceBall")
	if n > 0 and not held then
		local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
		if hand then
			held = Instance.new("Part")
			held.Name = "HeldIceBall"
			held.Shape = Enum.PartType.Ball
			held.Size = Vector3.new(1.3, 1.3, 1.3)
			held.Material = Enum.Material.Ice
			held.Color = Color3.fromRGB(200, 240, 255)
			held.CanCollide = false
			held.CanQuery = false
			held.CanTouch = false
			held.Massless = true
			held.CFrame = hand.CFrame * CFrame.new(0, -0.6, 0)
			local w = Instance.new("WeldConstraint")
			w.Part0 = hand
			w.Part1 = held
			w.Parent = held
			held.Parent = char
		end
	elseif n <= 0 and held then
		held:Destroy()
	end
end

---------------------------------------------------------------- balls
local ballsF = ARENA:FindFirstChild("LiveBalls") or Instance.new("Folder")
ballsF.Name = "LiveBalls"
ballsF.Parent = ARENA
local flying = {} -- [id] = { thrower, team, origin, vel, t0, last, params }
local nextBallId = 0

local function puff(pos, color, n)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = pos
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color or Color3.fromRGB(200, 240, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.3, 0.6)
	e.Speed = NumberRange.new(8, 16)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = p
	p.Parent = ballsF
	e:Emit(n or 24)
	Debris:AddItem(p, 1)
end

local function groundBall(pos)
	pos = Vector3.new(
		math.clamp(pos.X, CENTER.X - HALF_W + 1.2, CENTER.X + HALF_W - 1.2),
		CENTER.Y + 0.7,
		math.clamp(pos.Z, CENTER.Z - HALF_L + 1.2, CENTER.Z + HALF_L - 1.2)
	)
	if math.abs(pos.Z - CENTER.Z) < 1.2 then
		pos = Vector3.new(pos.X, pos.Y, CENTER.Z + (pos.Z < CENTER.Z and -1.2 or 1.2))
	end
	local ball = Instance.new("Part")
	ball.Name = "IceBall"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.4, 1.4, 1.4)
	ball.Material = Enum.Material.Ice
	ball.Color = Color3.fromRGB(190, 235, 255)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Position = pos
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 220, 255)
	glow.Range = 6
	glow.Brightness = 0.6
	glow.Parent = ball
	ball:SetAttribute("Side", sideOf(pos))
	ball:SetAttribute("At", os.clock())
	ball.Parent = ballsF
	return ball
end

local function clearBalls()
	table.clear(flying)
	for _, b in ballsF:GetChildren() do
		b:Destroy()
	end
end

local function totalBalls()
	local n = 0
	for _, b in ballsF:GetChildren() do
		if b.Name == "IceBall" then
			n += 1
		end
	end
	for _ in flying do
		n += 1
	end
	if match then
		for p in match.team do
			n += (p:GetAttribute("IceBalls") or 0)
		end
	end
	return n
end

local function layoutBalls()
	for i = 1, BALLS_PER_SIDE do
		local x = CENTER.X + (i - (BALLS_PER_SIDE + 1) / 2) * 14
		groundBall(Vector3.new(x, 0, CENTER.Z - 2.5))
		groundBall(Vector3.new(x, 0, CENTER.Z + 2.5))
	end
end

-- launches a ball for a validated thrower (player or bot)
local function launch(p, aim, power, seq)
	local r = rootOf(p)
	local team = match.team[p]
	setHeld(p, (p:GetAttribute("IceBalls") or 1) - 1)
	local origin = (r.CFrame * CFrame.new(0.9, 1.4, -1.2)).Position
	local to = aim - origin
	if to.Magnitude < 2 then
		to = r.CFrame.LookVector * 30
	end
	local dir = to.Unit
	local speed = SPEED_MIN + (SPEED_MAX - SPEED_MIN) * power
	local dist = math.min(to.Magnitude, 110)
	local t = dist / speed
	local vel = dir * speed + Vector3.new(0, 0.5 * BALL_G * t, 0)
	local ignore = { ballsF, p.Character, ARENA:FindFirstChild("CenterBarrier") }
	for mate, t2 in match.team do
		if t2 == team and mate.Character then
			table.insert(ignore, mate.Character) -- no friendly fire
		end
	end
	for _, pl in Players:GetPlayers() do
		if pl.Character and not match.team[pl] then
			table.insert(ignore, pl.Character) -- spectators
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	nextBallId += 1
	local id = nextBallId
	local now = workspace:GetServerTimeNow()
	flying[id] = { thrower = p, team = team, origin = origin, vel = vel, t0 = now, last = origin, params = params }
	match.lastThrow[p] = os.clock()
	match.lastActive[p] = os.clock()
	setPose(p, "throw")
	BallEvent:FireAllClients("throw", id, origin, vel, now, team, isBot(p) and 0 or p.UserId, seq)
end

local function endBall(id, pos, kind, extra)
	flying[id] = nil
	BallEvent:FireAllClients("end", id, pos, kind, extra)
end

---------------------------------------------------------------- match flow
local function setPhase(ph)
	phase = ph
	publish()
end

local finishMatch -- forward
local soloTest = false -- Studio-only test hook (see bottom)

local function checkWin()
	if not match or phase ~= "Playing" or soloTest then
		return
	end
	local b, r = aliveCount("Blue"), aliveCount("Red")
	if b == 0 and r == 0 then
		task.spawn(finishMatch, nil)
	elseif b == 0 then
		task.spawn(finishMatch, "Red")
	elseif r == 0 then
		task.spawn(finishMatch, "Blue")
	end
end

local function setCrouch(p, on)
	local hum = humOf(p)
	if not hum or not match then
		return
	end
	on = on and true or false
	if (match.crouch[p] or false) == on then
		return
	end
	match.crouch[p] = on
	local base = match.hip[p] or hum.HipHeight
	match.hip[p] = base
	hum.HipHeight = on and math.max(0.4, base - CROUCH_DROP) or base
	if p.Character then
		p.Character:SetAttribute("Crouch", on)
	end
end

local function setBlock(p, on)
	if not match then
		return
	end
	local now = os.clock()
	if on then
		if (p:GetAttribute("IceBalls") or 0) <= 0 or now < (match.blockReady[p] or 0) or match.blockUntil[p] then
			return
		end
		match.blockUntil[p] = now + BLOCK_TIME
		setPose(p, "block")
	elseif match.blockUntil[p] then
		match.blockUntil[p] = nil
		match.blockReady[p] = now + BLOCK_COOLDOWN
		setPose(p, "")
	end
end

local function speedOf(p)
	if match.blockUntil[p] then
		return BLOCK_WALK
	elseif match.crouch[p] then
		return CROUCH_WALK
	end
	return isBot(p) and p.skill.speed or WALK
end

local function setExposed(p, on)
	local char = p.Character
	if not char then
		return
	end
	local hl = char:FindFirstChild("Exposed")
	if on and not hl then
		hl = Instance.new("Highlight")
		hl.Name = "Exposed"
		hl.FillTransparency = 0.75
		hl.FillColor = Color3.fromRGB(255, 230, 120)
		hl.OutlineColor = Color3.fromRGB(255, 230, 120)
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = char
		tell(p, "👀 You've hidden too long — you're visible through cover! Move or throw.")
	elseif not on and hl then
		hl:Destroy()
	end
	match.exposed[p] = on or nil
end

local function eliminate(p, why)
	if not match or not match.alive[p] then
		return
	end
	match.alive[p] = nil
	local r = rootOf(p)
	-- the ball they held drops where they stood
	if (p:GetAttribute("IceBalls") or 0) > 0 and r and insideArena(r.Position) then
		groundBall(r.Position)
	end
	setHeld(p, 0)
	setCrouch(p, false)
	match.blockUntil[p] = nil
	setExposed(p, false)
	setPose(p, "")
	p:SetAttribute("DodgeAlive", false)
	local char = p.Character
	if char and char.Parent then
		if r then
			puff(r.Position, TEAM_COLOR[match.team[p]], 40)
		end
		local hl = Instance.new("Highlight")
		hl.Name = "DodgeOut"
		hl.FillColor = Color3.fromRGB(120, 120, 130)
		hl.FillTransparency = 0.4
		hl.OutlineTransparency = 1
		hl.Parent = char
		local hum = humOf(p)
		if hum and hum.Health > 0 then
			hum.WalkSpeed = 16
			if isBot(p) then
				hum:MoveTo(rootOf(p).Position)
			end
			task.delay(0.6, function()
				if match and not match.alive[p] then
					teleport(p, STAND.Position, CENTER)
				end
			end)
		end
	end
	say(why)
	flashTo({ p }, "❄️ YOU'RE OUT!", Color3.fromRGB(200, 220, 255), 2)
	publish()
	checkWin()
end

local function resetPlayer(p)
	if isBot(p) then
		botsByModel[p.Character] = nil
		p.Parent = nil
		if p.Character then
			p.Character:Destroy()
		end
		return
	end
	p:SetAttribute("DodgeTeam", nil)
	p:SetAttribute("DodgeAlive", nil)
	p:SetAttribute("IceBalls", nil)
	if not p.Parent then
		return
	end
	local char = p.Character
	if char then
		for _, n in { "DodgeOut", "Exposed", "HeldIceBall", "DodgeTag" } do
			local x = char:FindFirstChild(n, true)
			if x then
				x:Destroy()
			end
		end
		char:SetAttribute("Pose", nil)
		char:SetAttribute("Crouch", nil)
		char:SetAttribute("DodgeTeam", nil)
	end
	local hum = humOf(p)
	if hum then
		if match and match.hip[p] then
			hum.HipHeight = match.hip[p]
		end
		hum.WalkSpeed = match and match.walk[p] or 16
		hum.JumpPower = match and match.jump[p] or 50
		hum.JumpHeight = match and match.jumpH[p] or 7.2
	end
	restoreTools(p, match and match.stash[p])
end

function finishMatch(winner)
	if not match or phase == "Ended" then
		return
	end
	setPhase("Ended")
	local text, color
	if winner then
		local champs = {}
		for _, p in match.order[winner] do
			table.insert(champs, p.DisplayName)
		end
		if teamSize() == 1 and #champs == 1 then
			text = champs[1]:upper() .. " WINS!"
		else
			text = (winner == "Blue" and "🔵 BLUE" or "🔴 RED") .. " TEAM WINS!"
		end
		color = TEAM_COLOR[winner]
		say("🏆 " .. text .. ((teamSize() > 1 and #champs > 0) and (" (" .. table.concat(champs, " & ") .. ")") or ""))
	else
		text = "⏱ IT'S A DRAW!"
		color = Color3.fromRGB(230, 230, 240)
		say(text)
	end
	STATE:SetAttribute("Winner", winner or "Draw")
	flashTo(nearbyPlayers(), "🏆 " .. text, color, 5)
	publish()
	-- rewards
	for p, team in match.team do
		if not isBot(p) and p.Parent then
			local amount = (team == winner) and WIN_REWARD or PLAY_REWARD
			ParkMoney.give(p, amount)
			if not ParkMoney.FREE then
				tell(p, (team == winner and "🏆 Victory! " or "Thanks for playing! ") .. "+" .. amount .. " coins")
			elseif team == winner then
				tell(p, "🏆 Victory! Nice throwing!")
			end
		end
	end
	for p in match.team do
		setHeld(p, 0)
		setCrouch(p, false)
		setExposed(p, false)
		if isBot(p) and humOf(p) then
			humOf(p).WalkSpeed = 0
		end
	end
	table.clear(flying)
	task.wait(6)
	clearBalls()
	local lobbySpot = LOBBY:FindFirstChild("JoinBlue").Position:Lerp(LOBBY:FindFirstChild("JoinRed").Position, 0.5) - Vector3.new(0, 0, 6)
	for p in match.team do
		if not isBot(p) and p.Parent then
			local r = rootOf(p)
			if r and insideArena(r.Position, 1) then
				teleport(p, lobbySpot + Vector3.new(math.random(-6, 6), 0, 0), lobbySpot - Vector3.new(0, 0, 10))
			end
		end
		resetPlayer(p)
	end
	for _, f in stashRoot:GetChildren() do
		f:Destroy()
	end
	match = nil
	queue = { Blue = {}, Red = {} }
	fillBots = false
	STATE:SetAttribute("Winner", nil)
	STATE:SetAttribute("EndsAt", nil)
	soloTest = false
	say("Arena reset — pick a mode and join for the next match!")
	setPhase("Waiting")
end

---------------------------------------------------------------- bots
local botThink -- forward

local function makeBot(name, team)
	local model, hum = ParkNPC.make({
		name = name,
		shirt = TEAM_COLOR[team],
		pants = Color3.fromRGB(40, 40, 60),
		rng = Random.new(),
	})
	if not model then
		return nil
	end
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(160, 30)
	tag.StudsOffset = Vector3.new(0, 3.4, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 120
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = TEAM_COLOR[team]:Lerp(Color3.new(1, 1, 1), 0.3)
	tl.TextStrokeTransparency = 0.4
	tl.Text = "🤖 " .. name:upper()
	tl.Parent = tag
	tag.Parent = model:FindFirstChild("Head")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	model.Parent = ARENA
	local root = model:FindFirstChild("HumanoidRootPart")
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	ParkNPC.animate(model)
	local bot = {
		IsBot = true,
		DisplayName = name,
		UserId = -1,
		Character = model,
		Parent = workspace,
		skill = DIFFICULTY[difficulty],
		nextThrow = 0,
		nextMove = 0,
		dodged = {},
	}
	function bot:SetAttribute(k, v)
		model:SetAttribute(k, v)
	end
	function bot:GetAttribute(k)
		return model:GetAttribute(k)
	end
	botsByModel[model] = bot
	hum.Died:Connect(function()
		if match and match.alive[bot] then
			eliminate(bot, name .. " is out")
		end
	end)
	return bot
end

local function nearestCover(pos)
	local best, bestD = nil, math.huge
	for _, c in COVER:GetChildren() do
		local d = (Vector3.new(c.Position.X, 0, c.Position.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
		if d < bestD then
			best, bestD = c, d
		end
	end
	return best, bestD
end

-- walk toward a goal, going around cover instead of into it
local steerParams = RaycastParams.new()
steerParams.FilterType = Enum.RaycastFilterType.Include
steerParams.FilterDescendantsInstances = { COVER }
local function steer(bot, goal)
	local hum, root = humOf(bot), rootOf(bot)
	if not hum or not root then
		return
	end
	local from = Vector3.new(root.Position.X, CENTER.Y + 1.2, root.Position.Z)
	local to = Vector3.new(goal.X, CENTER.Y + 1.2, goal.Z)
	local hit = workspace:Spherecast(from, 1.2, to - from, steerParams)
	if hit then
		local part = hit.Instance
		if part.Name == "Trim" and part.Parent:IsA("BasePart") then
			part = part.Parent
		end
		local c = part.CFrame
		local half = part.Size / 2 + Vector3.new(2.8, 0, 2.8)
		local function clear(p0, p1)
			return not workspace:Spherecast(p0, 1, p1 - p0, steerParams)
		end
		-- prefer a corner we can reach that also sees the goal; else the reachable one nearest the goal
		local best, bestD = nil, math.huge
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local corner = (c * CFrame.new(sx * half.X, 0, sz * half.Z)).Position
				corner = Vector3.new(corner.X, from.Y, corner.Z)
				if math.abs(corner.X - CENTER.X) < HALF_W - 1.5 and (corner - from).Magnitude > 1.5 and clear(from, corner) then
					local d = (corner - from).Magnitude + (to - corner).Magnitude
					if not clear(corner, to) then
						d += 1000
					end
					if d < bestD then
						best, bestD = corner, d
					end
				end
			end
		end
		if best then
			hum:MoveTo(Vector3.new(best.X, CENTER.Y, best.Z))
			return
		end
	end
	hum:MoveTo(goal)
end

function botThink(bot, now)
	local hum, root = humOf(bot), rootOf(bot)
	if not hum or not root or hum.Health <= 0 or not match.alive[bot] then
		return
	end
	local team = match.team[bot]
	local skill = bot.skill
	local pos = root.Position
	local sNow = workspace:GetServerTimeNow()
	local held = bot:GetAttribute("IceBalls") or 0
	hum.WalkSpeed = speedOf(bot)
	do
		local wp = hum.WalkToPoint
		local far = (Vector3.new(wp.X, 0, wp.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude > 2
		if far and root.AssemblyLinearVelocity.Magnitude < 1.5 then
			bot.stuck = (bot.stuck or 0) + 0.1
		else
			bot.stuck = 0
		end
		if bot.stuck > 0.7 then
			bot.stuck = 0
			hum.Jump = true
			local ang = math.random() * math.pi * 2
			hum:MoveTo(clampToHalf(pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * 7, team))
			bot.nextMove = now + 0.8
			return
		end
	end
	-- 1) react to incoming balls: dodge sideways, crouch under, or block
	for id, info in flying do
		if info.team ~= team and not bot.dodged[id] then
			local t = sNow - info.t0
			local bp = info.origin + info.vel * t + Vector3.new(0, -0.5 * BALL_G * t * t, 0)
			local v = info.vel + Vector3.new(0, -BALL_G * t, 0)
			local rel = pos - bp
			local vv = v:Dot(v)
			local tHit = rel:Dot(v) / vv
			if tHit > 0 and tHit < 0.8 then
				local miss = (rel - v * tHit).Magnitude
				if miss < 4.5 then
					bot.dodged[id] = true
					if tHit > skill.react * 0.5 then
						local roll = math.random()
						if held > 0 and roll < skill.block then
							root.CFrame = CFrame.lookAt(pos, Vector3.new(bp.X, pos.Y, bp.Z))
							setBlock(bot, true)
							task.delay(0.7, function()
								if match then
									setBlock(bot, false)
								end
							end)
							return
						elseif roll < skill.dodge then
							local hitY = (bp + v * tHit).Y
							if hitY > root.Position.Y + 0.2 and math.random() < 0.5 then
								setCrouch(bot, true)
								task.delay(0.8, function()
									if match then
										setCrouch(bot, false)
									end
								end)
							else
								local side = Vector3.new(v.Z, 0, -v.X).Unit
								if side:Dot(rel) < 0 then
									side = -side
								end
								local goal = clampToHalf(pos + side * 9, team)
								if (goal - Vector3.new(pos.X, CENTER.Y, pos.Z)).Magnitude < 3 then
									goal = clampToHalf(pos - side * 9, team)
								end
								steer(bot, goal)
								bot.nextMove = now + 0.9
							end
							return
						end
					end
				end
			end
		end
	end
	if bot.charging then
		return -- winding up a throw
	end
	-- 2) no ball: go and grab the nearest one on our side
	if held == 0 then
		local best, bestD = nil, math.huge
		for _, b in ballsF:GetChildren() do
			if b.Name == "IceBall" and b:GetAttribute("Side") == team then
				local d = (b.Position - pos).Magnitude
				if d < bestD then
					best, bestD = b, d
				end
			end
		end
		if best then
			if bestD < PICKUP_RANGE - 1 then
				best:Destroy()
				setHeld(bot, 1)
				bot.nextThrow = math.max(bot.nextThrow, now + 0.5)
			elseif now > bot.nextMove then
				steer(bot, clampToHalf(best.Position, team, 1.5))
				bot.nextMove = now + 0.35
			end
		elseif now > bot.nextMove then
			-- nothing to grab: hide near cover
			local c = nearestCover(pos)
			if c then
				local away = (c.Position.Z < CENTER.Z) and -3 or 3
				steer(bot, clampToHalf(c.Position + Vector3.new(math.random(-3, 3), 0, away), team))
			end
			bot.nextMove = now + 1.2
		end
		return
	end
	-- 3) find a target
	local target, best = nil, math.huge
	for p, t in match.team do
		if t ~= team and match.alive[p] then
			local r = rootOf(p)
			if r and (r.Position - pos).Magnitude < best then
				target, best = r, (r.Position - pos).Magnitude
			end
		end
	end
	-- 4) move around so we're hard to hit
	if now > bot.nextMove then
		local goal = clampToHalf(Vector3.new(CENTER.X + math.random(-20, 20), 0, CENTER.Z + (team == "Red" and 1 or -1) * math.random(5, 24)), team)
		steer(bot, goal)
		bot.nextMove = now + math.random(10, 24) / 10
	end
	-- 5) charge and throw (leading the target, skill-based error)
	if target and now > bot.nextThrow then
		bot.nextThrow = now + skill.throwEvery * (0.8 + math.random() * 0.4)
		bot.charging = true
		setPose(bot, "charge")
		local power = math.clamp(skill.charge + (math.random() - 0.5) * 0.3, MIN_POWER, 1)
		task.delay(power * CHARGE_TIME, function()
			bot.charging = false
			if not match or not match.alive[bot] or phase ~= "Playing" or (bot:GetAttribute("IceBalls") or 0) <= 0 or not target.Parent then
				setPose(bot, "")
				return
			end
			local r2 = rootOf(bot)
			if not r2 then
				return
			end
			local speed = SPEED_MIN + (SPEED_MAX - SPEED_MIN) * power
			local d = (target.Position - r2.Position).Magnitude
			local lead = target.AssemblyLinearVelocity * (d / speed)
			local err = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.4, math.random() - 0.5) * 2 * skill.aimError
			local aim = target.Position + Vector3.new(lead.X, 0, lead.Z) + err
			r2.CFrame = CFrame.lookAt(r2.Position, Vector3.new(aim.X, r2.Position.Y, aim.Z))
			launch(bot, aim, power)
		end)
	end
end

---------------------------------------------------------------- start
local function startMatch()
	match = {
		team = {}, alive = {}, stash = {}, walk = {}, jump = {}, jumpH = {}, hip = {},
		order = { Blue = {}, Red = {} }, lastThrow = {}, lastActive = {}, chargeAt = {},
		crouch = {}, blockUntil = {}, blockReady = {}, coverSince = {}, exposed = {}, bots = {},
	}
	local entries = { Blue = table.clone(queue.Blue), Red = table.clone(queue.Red) }
	local used = 0
	local function addBot(team)
		used += 1
		local bot = makeBot(BOT_NAMES[used] or ("Bot" .. used), team)
		if bot then
			table.insert(entries[team], bot)
			table.insert(match.bots, bot)
		end
	end
	if MODES[mode].bot then
		entries.Red = {}
		addBot("Red")
	elseif fillBots then
		for _, team in { "Blue", "Red" } do
			while #entries[team] < teamSize() do
				addBot(team)
			end
		end
	end
	for team, list in entries do
		for i, p in list do
			match.team[p] = team
			match.alive[p] = true
			table.insert(match.order[team], p)
			local hum = humOf(p)
			match.walk[p] = (not isBot(p) and hum) and hum.WalkSpeed or 16
			match.jump[p] = hum and hum.JumpPower or 50
			match.jumpH[p] = hum and hum.JumpHeight or 7.2
			match.hip[p] = hum and hum.HipHeight or 2
			match.stash[p] = stashTools(p)
			match.lastActive[p] = os.clock()
			p:SetAttribute("DodgeAlive", true)
			p:SetAttribute("DodgeTeam", team)
			if p.Character then
				p.Character:SetAttribute("DodgeTeam", team)
			end
			setHeld(p, 0)
			local spot = SPAWNS:FindFirstChild(team .. (#list == 1 and 1 or i))
			local spotPos = spot.Position
			teleport(p, spotPos, Vector3.new(spotPos.X, 0, CENTER.Z))
			if hum then
				hum.WalkSpeed = 0
				hum.JumpPower = 0
				hum.JumpHeight = 0
			end
		end
	end
	queue = { Blue = {}, Red = {} }
	clearBalls()
	layoutBalls()
	setPhase("Countdown")
	say(MODES[mode].label .. " — rush for the balls on the centre line!")
	for n = 3, 1, -1 do
		flashTo(nearbyPlayers(), tostring(n), Color3.new(1, 1, 1), 0.9)
		task.wait(1)
		if not match then
			return
		end
	end
	flashTo(nearbyPlayers(), "GO!", Color3.fromRGB(120, 255, 170), 1.2)
	for p in match.team do
		local hum = humOf(p)
		if hum and match.alive[p] then
			hum.WalkSpeed = speedOf(p)
			hum.JumpPower = 40
			hum.JumpHeight = 4.5 -- a hop to dodge, not enough to climb cover
		end
	end
	match.endsAt = workspace:GetServerTimeNow() + ROUND_TIME
	STATE:SetAttribute("EndsAt", match.endsAt)
	setPhase("Playing")
	checkWin()
end

local function isFull()
	local n = teamSize()
	if MODES[mode].bot then
		return #queue.Blue == n
	end
	return #queue.Blue == n and #queue.Red == n
end

local startToken = 0
local function updateQueue()
	if phase ~= "Waiting" and phase ~= "Starting" then
		publish()
		return
	end
	local full = isFull() or (fillBots and #queue.Blue + #queue.Red > 0)
	if full and phase == "Waiting" then
		setPhase("Starting")
		startToken += 1
		local my = startToken
		local delay = (MODES[mode].bot or fillBots) and 3 or START_DELAY
		STATE:SetAttribute("StartsAt", workspace:GetServerTimeNow() + delay)
		say("Ready! " .. MODES[mode].label .. " starts in " .. delay .. " seconds")
		task.delay(delay, function()
			if my == startToken and phase == "Starting" and (isFull() or (fillBots and #queue.Blue + #queue.Red > 0)) then
				startMatch()
			end
		end)
	elseif not full and phase == "Starting" then
		startToken += 1
		fillBots = false
		say("A player left — waiting for players")
		setPhase("Waiting")
	else
		publish()
	end
end

local function leaveQueue(p, quiet)
	local team, i = inQueue(p)
	if team then
		table.remove(queue[team], i)
		p:SetAttribute("DodgeTeam", nil)
		if not quiet then
			tell(p, "You left the dodgeball queue.")
		end
		if #queue.Blue + #queue.Red == 0 then
			fillBots = false
		end
		updateQueue()
	end
end

local function nearLobby(p)
	local r, hum = rootOf(p), humOf(p)
	return r and hum and hum.Health > 0 and (r.Position - CENTER).Magnitude <= LOBBY_RANGE
end

local function join(p, team)
	if team ~= "Blue" and team ~= "Red" then
		return
	end
	if phase ~= "Waiting" and phase ~= "Starting" then
		tell(p, "⏳ A match is in progress — you can join the next one!")
		return
	end
	if not nearLobby(p) then
		return
	end
	if MODES[mode].bot and team == "Red" then
		tell(p, "🤖 Red is the bot's side — join Blue to play vs the bot!")
		team = "Blue"
	end
	local cur = inQueue(p)
	if cur == team then
		return
	end
	if #queue[team] >= teamSize() then
		tell(p, team .. " is full — try the other side, or pick another mode!")
		return
	end
	if cur then
		leaveQueue(p, true)
	end
	table.insert(queue[team], p)
	p:SetAttribute("DodgeTeam", team)
	tell(p, (team == "Blue" and "🔵" or "🔴") .. " You joined " .. team .. " (" .. MODES[mode].label .. ")")
	updateQueue()
end

local function setMode(p, newMode)
	if not MODES[newMode] or newMode == mode then
		return
	end
	if phase ~= "Waiting" or not nearLobby(p) then
		tell(p, "⏳ You can change the mode between matches.")
		return
	end
	for _, list in queue do
		for _, q in list do
			if q ~= p then
				tell(p, "Other players are queued for " .. MODES[mode].label .. " — join them or wait!")
				return
			end
		end
	end
	local wasQueued = inQueue(p) ~= nil
	leaveQueue(p, true)
	mode = newMode
	fillBots = false
	say("Mode: " .. MODES[mode].label)
	publish()
	if wasQueued then
		join(p, "Blue")
	end
end

local function setDifficulty(p, d)
	if not DIFFICULTY[d] or phase ~= "Waiting" or not nearLobby(p) then
		return
	end
	difficulty = d
	publish()
end

Request.OnServerEvent:Connect(function(p, action, arg)
	if action == "join" then
		join(p, arg)
	elseif action == "mode" then
		setMode(p, arg)
	elseif action == "difficulty" then
		setDifficulty(p, arg)
	elseif action == "fillbots" then
		-- 2v2 with fewer than 4 players: fill the empty slots with bots
		if mode == "2v2" and phase == "Waiting" and inQueue(p) then
			fillBots = true
			say("🤖 Bots will fill the empty slots!")
			updateQueue()
		end
	elseif action == "leave" then
		if match and match.team[p] then
			if match.alive[p] then
				eliminate(p, p.DisplayName .. " forfeited")
			end
		else
			leaveQueue(p)
		end
	end
end)

-- stepping on a pad joins that team
for team, padName in { Blue = "JoinBlue", Red = "JoinRed" } do
	local pad = LOBBY:WaitForChild(padName)
	local debounce = {}
	pad.Touched:Connect(function(hit)
		local p = Players:GetPlayerFromCharacter(hit.Parent)
		if not p or debounce[p] then
			return
		end
		debounce[p] = true
		task.delay(1.5, function()
			debounce[p] = nil
		end)
		if inQueue(p) ~= team then
			join(p, team)
		end
	end)
end

---------------------------------------------------------------- player actions
local function canAct(p)
	return phase == "Playing" and match and match.alive[p] and rootOf(p) ~= nil
end

Action.OnServerEvent:Connect(function(p, what, arg)
	if not canAct(p) then
		return
	end
	local now = os.clock()
	if what == "charge" then
		if (p:GetAttribute("IceBalls") or 0) > 0 and not match.blockUntil[p] then
			match.chargeAt[p] = now
			setPose(p, "charge")
		end
	elseif what == "cancel" then
		match.chargeAt[p] = nil
		setPose(p, "")
	elseif what == "pickup" then
		if (p:GetAttribute("IceBalls") or 0) > 0 then
			return
		end
		local pos = rootOf(p).Position
		local best, bestD = nil, PICKUP_RANGE
		for _, b in ballsF:GetChildren() do
			if b.Name == "IceBall" and b:GetAttribute("Side") == match.team[p] then
				local d = (b.Position - pos).Magnitude
				if d < bestD then
					best, bestD = b, d
				end
			end
		end
		if best then
			best:Destroy()
			setHeld(p, 1)
			match.lastActive[p] = now
			BallEvent:FireClient(p, "picked")
		end
	elseif what == "crouch" then
		setCrouch(p, arg == true)
		local hum = humOf(p)
		if hum then
			hum.WalkSpeed = speedOf(p)
			hum.JumpHeight = match.crouch[p] and 0 or 4.5
		end
	elseif what == "block" then
		setBlock(p, arg == true)
		local hum = humOf(p)
		if hum then
			hum.WalkSpeed = speedOf(p)
		end
	end
end)

Throw.OnServerEvent:Connect(function(p, aim, power, seq)
	if not canAct(p) then
		return
	end
	if typeof(aim) ~= "Vector3" or aim ~= aim or aim.Magnitude > 1e5 then
		return
	end
	local now = os.clock()
	if match.lastThrow[p] and now - match.lastThrow[p] < THROW_COOLDOWN then
		return
	end
	if (p:GetAttribute("IceBalls") or 0) <= 0 or match.blockUntil[p] then
		return
	end
	-- power can't be more than the time the throw was actually charged (+ ping slack)
	power = tonumber(power) or MIN_POWER
	local charged = match.chargeAt[p] and (now - match.chargeAt[p] + 0.12) / CHARGE_TIME or 0
	power = math.clamp(math.min(power, MIN_POWER + charged), MIN_POWER, 1)
	match.chargeAt[p] = nil
	launch(p, aim, power, tonumber(seq))
end)

---------------------------------------------------------------- ball flight + hit checks
local function victimOf(model)
	if not model then
		return nil
	end
	return Players:GetPlayerFromCharacter(model) or botsByModel[model]
end

RunService.Heartbeat:Connect(function()
	if next(flying) == nil then
		return
	end
	local sNow = workspace:GetServerTimeNow()
	for id, info in flying do
		local t = sNow - info.t0
		local cur = info.origin + info.vel * t + Vector3.new(0, -0.5 * BALL_G * t * t, 0)
		local step = cur - info.last
		local hit = step.Magnitude > 0.01 and workspace:Spherecast(info.last, BALL_RADIUS, step, info.params)
		if hit then
			local model = hit.Instance:FindFirstAncestorOfClass("Model")
			local victim = victimOf(model)
			if victim and match and match.alive[victim] and match.team[victim] ~= info.team and phase == "Playing" then
				local vr = rootOf(victim)
				local v = info.vel + Vector3.new(0, -BALL_G * t, 0)
				local flatIn = Vector3.new(-v.X, 0, -v.Z)
				local facing = vr and flatIn.Magnitude > 0.1 and vr.CFrame.LookVector:Dot(flatIn.Unit) > 0.3
				if match.blockUntil[victim] and facing then
					-- blocked! the ball drops at the blocker's feet
					endBall(id, hit.Position, "block", isBot(victim) and 0 or victim.UserId)
					groundBall(vr.Position + vr.CFrame.LookVector * 2.5)
					tell(info.thrower, "🛡️ " .. victim.DisplayName .. " blocked your throw!")
					match.lastActive[victim] = os.clock()
				else
					endBall(id, hit.Position, "hit", isBot(victim) and 0 or victim.UserId)
					groundBall(hit.Position)
					tell(info.thrower, "🎯 You knocked out " .. victim.DisplayName .. "!")
					eliminate(victim, "🎯 " .. info.thrower.DisplayName .. " knocked out " .. victim.DisplayName .. "!")
				end
			elseif model and model:FindFirstChildOfClass("Humanoid") then
				-- out players / spectators: let it fly on
				local list = info.params.FilterDescendantsInstances
				table.insert(list, model)
				info.params.FilterDescendantsInstances = list
				info.last = cur
			else
				-- cover / walls / floor: it drops there
				endBall(id, hit.Position, "land")
				local drop = hit.Position + hit.Normal * 1
				if insideArena(drop, -0.5) then
					groundBall(drop)
				else
					task.delay(1.5, function()
						if match then
							groundBall(Vector3.new(CENTER.X + math.random(-15, 15), 0, CENTER.Z + (info.team == "Blue" and 2.5 or -2.5)))
						end
					end)
				end
			end
		elseif cur.Y < CENTER.Y - 3 or t > 3 or not insideArena(cur, 6) then
			-- flew out: a fresh ball appears on the centre line on the receiving side
			endBall(id, cur, "lost")
			task.delay(1.5, function()
				if match then
					groundBall(Vector3.new(CENTER.X + math.random(-15, 15), 0, CENTER.Z + (info.team == "Blue" and 2.5 or -2.5)))
				end
			end)
		else
			info.last = cur
		end
	end
end)

---------------------------------------------------------------- 10x a second: blocks, cover camping, arena checks, bots
task.spawn(function()
	while true do
		task.wait(0.1)
		local now = os.clock()
		if match and phase == "Playing" then
			for p, team in match.team do
				if not match.alive[p] then
					continue
				end
				local r = rootOf(p)
				if not r then
					continue
				end
				local pos = r.Position
				if not insideArena(pos, 3) or pos.Y < CENTER.Y - 6 then
					eliminate(p, p.DisplayName .. " left the arena")
					continue
				end
				-- blocks run out
				if match.blockUntil[p] and now > match.blockUntil[p] then
					setBlock(p, false)
					local hum = humOf(p)
					if hum then
						hum.WalkSpeed = speedOf(p)
					end
				end
				-- hugging cover without throwing for too long = exposed
				local _, d = nearestCover(pos)
				if d < 6 then
					match.coverSince[p] = match.coverSince[p] or now
				else
					match.coverSince[p] = nil
				end
				local camping = match.coverSince[p] and now - match.coverSince[p] > CAMP_TIME and now - (match.lastActive[p] or 0) > CAMP_TIME
				if camping and not match.exposed[p] then
					setExposed(p, true)
				elseif not camping and match.exposed[p] then
					setExposed(p, false)
				end
				if isBot(p) then
					botThink(p, now)
				end
			end
			-- pace: a ball left lying for 10 s moves to the centre line of the side that has fewer
			local count = { Blue = 0, Red = 0 }
			for _, b in ballsF:GetChildren() do
				if b.Name == "IceBall" then
					count[b:GetAttribute("Side")] += 1
				end
			end
			for p2, t2 in match.team do
				count[t2] += (p2:GetAttribute("IceBalls") or 0)
			end
			for _, b in ballsF:GetChildren() do
				local side = b:GetAttribute("Side")
				if b.Name == "IceBall" and now - (b:GetAttribute("At") or now) > 10 then
					local other = side == "Blue" and "Red" or "Blue"
					if count[other] < count[side] and aliveCount(other) > 0 then
						count[side] -= 1
						count[other] += 1
						puff(b.Position, Color3.fromRGB(200, 240, 255), 12)
						b:Destroy()
						groundBall(Vector3.new(CENTER.X + math.random(-18, 18), 0, CENTER.Z + (other == "Red" and 2.5 or -2.5)))
					else
						b:SetAttribute("At", now)
					end
				end
			end
			-- keep the ball count up (lost balls / dropped by players who left)
			if totalBalls() < BALLS_PER_SIDE * 2 and now - (match.lastRefill or 0) > 3 then
				match.lastRefill = now
				local side = math.random() < 0.5 and -2.5 or 2.5
				groundBall(Vector3.new(CENTER.X + math.random(-15, 15), 0, CENTER.Z + side))
			end
			if match.endsAt and workspace:GetServerTimeNow() > match.endsAt then
				local b, r = aliveCount("Blue"), aliveCount("Red")
				task.spawn(finishMatch, b > r and "Blue" or (r > b and "Red" or nil))
			end
		end
	end
end)

-- queued players who wander off or die are taken out of the queue
task.spawn(function()
	while true do
		task.wait(1)
		if phase == "Waiting" or phase == "Starting" then
			for _, list in queue do
				for i = #list, 1, -1 do
					local p = list[i]
					if not nearLobby(p) then
						tell(p, "You walked away from Ice Dodgeball, so you left the queue.")
						leaveQueue(p, true)
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------- leaving / dying
local function onCharacter(p, char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then
		hum.Died:Connect(function()
			if match and match.alive[p] then
				eliminate(p, p.DisplayName .. " is out")
			end
		end)
	end
end
local function hook(p)
	p.CharacterAdded:Connect(function(c)
		onCharacter(p, c)
	end)
	if p.Character then
		task.spawn(onCharacter, p, p.Character)
	end
end
Players.PlayerAdded:Connect(hook)
for _, p in Players:GetPlayers() do
	hook(p)
end
Players.PlayerRemoving:Connect(function(p)
	leaveQueue(p, true)
	if match and match.team[p] then
		if match.alive[p] then
			eliminate(p, p.DisplayName .. " left the game")
		end
		local f = match.stash[p]
		if f then
			f:Destroy()
		end
	end
end)

-- Studio-only test hook: lets one tester run a match without friends.
if RunService:IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "DodgeballTest"
	bf.OnInvoke = function(cmd, ...)
		if cmd == "forceStart" then
			soloTest = true
			task.spawn(startMatch)
			return "started"
		elseif cmd == "win" then
			soloTest = false
			task.spawn(finishMatch, ...)
			return "finishing"
		elseif cmd == "state" then
			return phase, match and aliveCount("Blue"), match and aliveCount("Red")
		end
	end
	bf.Parent = script
end

say("Pick a mode, then step on a pad to join!")
setPhase("Waiting")
