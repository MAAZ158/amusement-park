-- 2v2 Ice Hockey (Snow Zone). 1-4 players; AI skaters fill the empty spots.
-- First to 3 goals wins. The server owns the puck (shared HockeyPhysics),
-- possession, shots, passes, steals, goals, score and the AI.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))
local P = require(ReplicatedStorage:WaitForChild("HockeyPhysics"))

local RINK = workspace:WaitForChild("SnowZone"):WaitForChild("HockeyRink")
local g = P.geometry(RINK)
local C = g.C
local LOBBY = RINK:WaitForChild("Lobby")
local SIGN = LOBBY:WaitForChild("HockeySign"):WaitForChild("BoardGui")
local JUMBO = RINK:WaitForChild("Jumbotron"):WaitForChild("Screen")
local GOALS = RINK:WaitForChild("Goals")

local TEAM_SIZE = 2
local WIN_GOALS = 3
local LOBBY_WAIT = 12
local CHARGE_TIME = 0.9
local MIN_POWER = 0.2
local SHOT_MIN, SHOT_MAX = 45, 140
local PASS_SPEED = 78
local PICKUP_DIST = 2.2
local STEAL_DIST = 1.9
local DASH_CD = 1.3
local BOT_SPEED = 19
local LOBBY_RANGE = 85
local BLADE = Vector3.new(1.25, 0, -3) -- puck spot in front of the stick, relative to the root
local WIN_REWARD, PLAY_REWARD = 30, 10
local TEAM_COLOR = { Blue = Color3.fromRGB(50, 120, 240), Red = Color3.fromRGB(230, 60, 70) }
local BOT_NAMES = { Blue = { "Puckster", "Slapshot" }, Red = { "Blades", "Glacier" } }

---------------------------------------------------------------- remotes & state
local remotes = ReplicatedStorage:FindFirstChild("HockeyRemotes") or Instance.new("Folder")
remotes.Name = "HockeyRemotes"
remotes.Parent = ReplicatedStorage
local function remote(name, class)
	local r = remotes:FindFirstChild(name) or Instance.new(class or "RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local Request = remote("Request") -- ("join", team) | ("leave") | ("startnow") | ("playagain")
local Input = remote("Input") -- ("charge") | ("shoot", dir, power) | ("pass", dir) | ("dash")
local Event = remote("Event") -- server -> clients: goal / win / flash / sound
local PuckState = remote("PuckState", "UnreliableRemoteEvent") -- (pos2, vel2, carrierModel, serverTime)
local STATE = remotes:FindFirstChild("State") or Instance.new("Folder")
STATE.Name = "State"
STATE.Parent = remotes
STATE:SetAttribute("ChargeTime", CHARGE_TIME)
STATE:SetAttribute("MinPower", MIN_POWER)
STATE:SetAttribute("WinGoals", WIN_GOALS)

local phase = "Waiting" -- Waiting | Starting | Faceoff | Playing | Goal | Ended
local queue = { Blue = {}, Red = {} }
local members = {} -- list of member tables in the current match
local byModel = {} -- character model -> member
local score = { Blue = 0, Red = 0 }
local puck = { p = Vector2.zero, v = Vector2.zero, carrier = nil, lastTouch = nil, assist = nil }
local startsAt = nil
local playAgain = {}
local lastTeam = {} -- player -> team they played on last (for a late PLAY AGAIN)
local messageId = 0

local function say(text)
	messageId += 1
	STATE:SetAttribute("Message", text)
	STATE:SetAttribute("MessageId", messageId)
end

local function humanCount()
	return #queue.Blue + #queue.Red
end

local function names(team)
	local t = {}
	if #members > 0 then
		for _, m in members do
			if m.team == team then
				table.insert(t, (m.isBot and "🤖 " or "") .. m.name)
			end
		end
	else
		for _, p in queue[team] do
			table.insert(t, p.DisplayName)
		end
	end
	return table.concat(t, ",")
end

local function setBoards(status)
	for _, gui in JUMBO:GetChildren() do
		if gui:IsA("SurfaceGui") then
			gui.BlueScore.Text = tostring(score.Blue)
			gui.RedScore.Text = tostring(score.Red)
			gui.Status.Text = status
		end
	end
	SIGN.Status.Text = status
end

local function publish()
	STATE:SetAttribute("Phase", phase)
	STATE:SetAttribute("BlueScore", score.Blue)
	STATE:SetAttribute("RedScore", score.Red)
	STATE:SetAttribute("Blue", names("Blue"))
	STATE:SetAttribute("Red", names("Red"))
	STATE:SetAttribute("Queued", humanCount())
	STATE:SetAttribute("StartsAt", startsAt)
	local status
	if phase == "Waiting" then
		status = "Step on a pad to play — AI fills empty spots!"
	elseif phase == "Starting" then
		status = string.format("Match starting soon • %d player%s", humanCount(), humanCount() == 1 and "" or "s")
	elseif phase == "Ended" then
		status = STATE:GetAttribute("Message") or "Game over"
	else
		status = "FIRST TO " .. WIN_GOALS
	end
	setBoards(status)
end

local function setPhase(ph)
	phase = ph
	publish()
end

local function nearbyPlayers()
	local t = {}
	for _, p in Players:GetPlayers() do
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r and (r.Position - C).Magnitude < 110 then
			table.insert(t, p)
		end
	end
	return t
end

local function flash(text, color, seconds, list)
	for _, p in list or nearbyPlayers() do
		Event:FireClient(p, "flash", text, color, seconds)
	end
end

---------------------------------------------------------------- helpers
local function rootOf(m)
	return m.model and m.model:FindFirstChild("HumanoidRootPart")
end
local function humOf(m)
	return m.model and m.model:FindFirstChildOfClass("Humanoid")
end
local function valid(m)
	local r, h = rootOf(m), humOf(m)
	return r and h and h.Health > 0
end
local function pos2(m)
	local r = rootOf(m)
	return r and P.toLocal(g, r.Position) or Vector2.zero
end
local function blade2(m)
	local r = rootOf(m)
	if not r then
		return Vector2.new(1e6, 1e6)
	end
	return P.toLocal(g, (r.CFrame * CFrame.new(BLADE)).Position)
end
-- how far the puck is from this player's stick (anywhere from the feet to the blade)
local function reach(m, p)
	local a, b = pos2(m), blade2(m)
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-3), 0.25, 1)
	return (a + ab * t - p).Magnitude
end
local function attackDir(team)
	return team == "Blue" and 1 or -1
end
local function worldAt(v2, h)
	return P.toWorld(g, v2, h or 0)
end

local function placeModel(m, v2, faceTo)
	local r, h = rootOf(m), humOf(m)
	if not r or not h then
		return
	end
	if h.SeatPart then
		h.Sit = false
	end
	local y = C.Y + h.HipHeight + r.Size.Y / 2 + 0.15
	local at = Vector3.new(C.X + v2.X, y, C.Z + v2.Y)
	local look = Vector3.new(C.X + faceTo.X, y, C.Z + faceTo.Y)
	m.model:PivotTo(CFrame.lookAt(at, look))
	r.AssemblyLinearVelocity = Vector3.zero
end

---------------------------------------------------------------- sticks
local function makeStick(m)
	local model, r, h = m.model, rootOf(m), humOf(m)
	if not r or not h or model:FindFirstChild("HockeyStick") then
		return
	end
	local iceY = -(h.HipHeight + r.Size.Y / 2) + 0.2
	local grip = Vector3.new(0.55, 0.15, -0.75)
	local heel = Vector3.new(0.75, iceY, -2.9)
	local f = Instance.new("Model")
	f.Name = "HockeyStick"
	local function piece(name, size, cf, color, mat)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = r.CFrame * cf
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.Parent = f
		return p
	end
	local shaftCF = CFrame.lookAt((grip + heel) / 2, heel)
	local shaft = piece("Shaft", Vector3.new(0.22, 0.22, (heel - grip).Magnitude), shaftCF, Color3.fromRGB(35, 35, 40), Enum.Material.Wood)
	local tape = piece("Grip", Vector3.new(0.26, 0.26, 0.8), shaftCF * CFrame.new(0, 0, -(heel - grip).Magnitude / 2 + 0.4), Color3.fromRGB(20, 20, 20))
	local bladeCF = CFrame.new(heel + Vector3.new(0.65, 0.12, 0))
	local blade = piece("Blade", Vector3.new(1.4, 0.4, 0.18), bladeCF, Color3.fromRGB(245, 245, 245))
	local stripe = piece("Tape", Vector3.new(0.9, 0.3, 0.2), bladeCF * CFrame.new(0.15, 0, 0), TEAM_COLOR[m.team])
	local weld = Instance.new("Weld")
	weld.Name = "StickWeld"
	weld.Part0 = r
	weld.Part1 = shaft
	weld.C0 = shaftCF
	weld.Parent = shaft
	for _, p in { tape, blade, stripe } do
		local w = Instance.new("WeldConstraint")
		w.Part0 = shaft
		w.Part1 = p
		w.Parent = p
	end
	shaft:SetAttribute("Grip", grip)
	shaft:SetAttribute("BaseC0", shaftCF)
	f.PrimaryPart = shaft
	f.Parent = model
end

local function removeStick(model)
	local s = model and model:FindFirstChild("HockeyStick")
	if s then
		s:Destroy()
	end
end

local function setPose(m, pose)
	if m.model then
		m.model:SetAttribute("Pose", pose)
		m.model:SetAttribute("PoseAt", workspace:GetServerTimeNow())
	end
end

---------------------------------------------------------------- tools stash
local stashRoot = ServerStorage:FindFirstChild("HockeyStash") or Instance.new("Folder")
stashRoot.Name = "HockeyStash"
stashRoot.Parent = ServerStorage
local function stashTools(p)
	local f = Instance.new("Folder")
	f.Name = tostring(p.UserId)
	f.Parent = stashRoot
	local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	if h then
		h:UnequipTools()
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
			if p.Parent then
				t.Parent = p.Backpack
			end
		end
		f:Destroy()
	end
end

---------------------------------------------------------------- spectators (always in the stands)
local specF = RINK:FindFirstChild("Crowd") or Instance.new("Folder")
specF.Name = "Crowd"
specF.Parent = RINK
local crowd = {}
task.spawn(function()
	local spots = RINK:WaitForChild("Bleachers"):WaitForChild("SpectatorSpots"):GetChildren()
	local shirts = { TEAM_COLOR.Blue, TEAM_COLOR.Red, Color3.fromRGB(250, 200, 60), Color3.fromRGB(120, 200, 120) }
	for i, spot in spots do
		local model, hum = ParkNPC.make({ name = "Fan" .. i, shirt = shirts[(i - 1) % #shirts + 1], rng = Random.new(i * 77) })
		if model then
			local r = model:FindFirstChild("HumanoidRootPart")
			local y = spot.Position.Y + hum.HipHeight + r.Size.Y / 2
			model:PivotTo(CFrame.lookAt(Vector3.new(spot.Position.X, y, spot.Position.Z), Vector3.new(spot.Position.X, y, C.Z)))
			r.Anchored = true
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			model.Parent = specF
			ParkNPC.animate(model)
			table.insert(crowd, { model = model, root = r, base = r.CFrame })
		end
	end
end)
local function cheer()
	for i, c in crowd do
		task.delay(i * 0.05, function()
			if c.root.Parent then
				for k = 1, 3 do
					c.root.CFrame = c.base + Vector3.new(0, 1.2, 0)
					task.wait(0.18)
					c.root.CFrame = c.base
					task.wait(0.14)
				end
			end
		end)
	end
end

---------------------------------------------------------------- members
local botsF = RINK:FindFirstChild("Bots") or Instance.new("Folder")
botsF.Name = "Bots"
botsF.Parent = RINK

local function makeBot(team, idx)
	local name = BOT_NAMES[team][idx] or ("Bot" .. idx)
	local model, hum = ParkNPC.make({ name = name, shirt = TEAM_COLOR[team], pants = Color3.fromRGB(30, 30, 40), rng = Random.new() })
	if not model then
		return nil
	end
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(140, 26)
	tag.StudsOffset = Vector3.new(0, 3.2, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 120
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = TEAM_COLOR[team]:Lerp(Color3.new(1, 1, 1), 0.35)
	tl.TextStrokeTransparency = 0.4
	tl.Text = "🤖 " .. name:upper()
	tl.Parent = tag
	tag.Parent = model:FindFirstChild("Head")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.JumpHeight = 0
	model:SetAttribute("HockeyTeam", team)
	model.Parent = botsF
	pcall(function()
		model.HumanoidRootPart:SetNetworkOwner(nil)
	end)
	ParkNPC.animate(model)
	return model
end

local function newMember(team, player)
	local m = {
		team = team,
		isBot = player == nil,
		player = player,
		name = player and player.DisplayName or "",
		pickupBlock = 0,
		dashAt = -10,
		chargeAt = nil,
		contact = 0,
		nextThink = 0,
		goals = 0,
	}
	if player then
		m.model = player.Character
		m.stash = stashTools(player)
		local h = humOf(m)
		m.saved = { walk = h and h.WalkSpeed or 16, jump = h and h.JumpPower or 50, jumpH = h and h.JumpHeight or 7.2 }
		player:SetAttribute("HockeyTeam", team)
	else
		local idx = 1
		for _, o in members do
			if o.isBot and o.team == team then
				idx += 1
			end
		end
		m.model = makeBot(team, idx)
		m.name = BOT_NAMES[team][idx] or "Bot"
	end
	if not m.model then
		return nil
	end
	byModel[m.model] = m
	m.model:SetAttribute("HockeyTeam", team)
	local h = humOf(m)
	if h then
		h.JumpPower = 0
		h.JumpHeight = 0
	end
	makeStick(m)
	setPose(m, "stick")
	table.insert(members, m)
	return m
end

local function cleanMember(m, toLobby)
	byModel[m.model or false] = nil
	if puck.carrier == m then
		puck.carrier = nil
	end
	if m.isBot then
		if m.model then
			m.model:Destroy()
		end
		return
	end
	local p = m.player
	p:SetAttribute("HockeyTeam", nil)
	local char = p.Character
	if char then
		removeStick(char)
		char:SetAttribute("HockeyTeam", nil)
		char:SetAttribute("Pose", nil)
		char:SetAttribute("HockeyFreeze", nil)
		char:SetAttribute("HasPuck", nil)
		local h = char:FindFirstChildOfClass("Humanoid")
		if h and m.saved then
			h.WalkSpeed = m.saved.walk
			h.JumpPower = m.saved.jump
			h.JumpHeight = m.saved.jumpH
		end
		if toLobby and h and h.Health > 0 then
			local spot = Vector3.new(-230 + math.random(-6, 6), 0, 275)
			local r = char:FindFirstChild("HumanoidRootPart")
			if r then
				local y = 2.4 + h.HipHeight + r.Size.Y / 2 + 0.2
				char:PivotTo(CFrame.lookAt(Vector3.new(spot.X, y, spot.Z), Vector3.new(spot.X, y, spot.Z - 10)))
			end
		end
	end
	restoreTools(p, m.stash)
end

local function memberOf(p)
	for _, m in members do
		if m.player == p then
			return m
		end
	end
end

---------------------------------------------------------------- faceoff / goals / end
local function faceoffSpots(team, i)
	local d = attackDir(team)
	if i == 1 then
		return Vector2.new(-d * 3.2, 0)
	end
	return Vector2.new(-d * 15, (team == "Blue" and 1 or -1) * 9)
end

local function freezeAll(on)
	for _, m in members do
		if m.model then
			m.model:SetAttribute("HockeyFreeze", on or nil)
		end
		local h = humOf(m)
		if h then
			h.WalkSpeed = on and 0 or (m.isBot and BOT_SPEED or 22)
		end
	end
end

local matchToken = 0
local function faceoff()
	setPhase("Faceoff")
	puck.p, puck.v, puck.carrier, puck.lastTouch, puck.assist = Vector2.zero, Vector2.zero, nil, nil, nil
	local count = { Blue = 0, Red = 0 }
	for _, m in members do
		count[m.team] += 1
		local spot = faceoffSpots(m.team, count[m.team])
		placeModel(m, spot, Vector2.new(0, spot.Y * 0.3))
		m.pickupBlock = 0
		m.chargeAt = nil
		setPose(m, "stick")
	end
	freezeAll(true)
	local my = matchToken
	for n = 3, 1, -1 do
		flash(tostring(n), Color3.new(1, 1, 1), 0.85)
		task.wait(1)
		if my ~= matchToken then
			return
		end
	end
	flash("GO!", Color3.fromRGB(120, 255, 170), 1)
	Event:FireAllClients("sound", "whistle")
	freezeAll(false)
	setPhase("Playing")
end

local finish -- forward

local function onGoal(side)
	if phase ~= "Playing" then
		return
	end
	setPhase("Goal")
	local team = side == 1 and "Blue" or "Red" -- east net is Red's, so Blue scored
	score[team] += 1
	local scorer = puck.lastTouch
	local text
	if scorer and scorer.team == team then
		scorer.goals += 1
		text = scorer.name
		if puck.assist and puck.assist.team == team and puck.assist ~= scorer then
			text ..= " (assist: " .. puck.assist.name .. ")"
		end
	elseif scorer then
		text = "own goal by " .. scorer.name
	else
		text = team
	end
	puck.carrier = nil
	puck.v = Vector2.zero
	for _, m in members do
		if m.model then
			m.model:SetAttribute("HasPuck", nil)
		end
	end
	publish()
	say("🚨 GOAL! " .. (team == "Blue" and "🔵 Blue" or "🔴 Red") .. " — " .. text)
	Event:FireAllClients("goal", team, text, score.Blue, score.Red)
	flash("🚨 GOAL! 🚨", TEAM_COLOR[team]:Lerp(Color3.new(1, 1, 1), 0.2), 2.2)
	cheer()
	-- goal light in the net that was scored on
	local net = GOALS:FindFirstChild(side == 1 and "GoalRed" or "GoalBlue")
	local light = net and net:FindFirstChild("GoalLight") and net.GoalLight:FindFirstChild("Horn")
	if light then
		task.spawn(function()
			for _ = 1, 6 do
				light.Brightness = 6
				task.wait(0.2)
				light.Brightness = 0
				task.wait(0.15)
			end
		end)
	end
	local my = matchToken
	task.wait(3)
	if my ~= matchToken then
		return
	end
	if score[team] >= WIN_GOALS then
		finish(team)
	else
		faceoff()
	end
end

local startQueueTimer -- forward

function finish(winner, quiet)
	matchToken += 1
	setPhase("Ended")
	local list = {}
	for _, m in members do
		if not m.isBot and m.player.Parent then
			table.insert(list, m.player)
			lastTeam[m.player] = m.team
		end
	end
	if winner then
		say("🏆 " .. (winner == "Blue" and "BLUE" or "RED") .. " WINS " .. score[winner] .. "-" .. score[winner == "Blue" and "Red" or "Blue"] .. "!")
		local best, bestGoals = nil, 0
		for _, m in members do
			if m.goals > bestGoals then
				best, bestGoals = m, m.goals
			end
		end
		for _, p in list do
			Event:FireClient(p, "win", winner, score.Blue, score.Red, best and best.name or "", bestGoals)
		end
		flash("🏆 " .. (winner == "Blue" and "BLUE" or "RED") .. " WINS!", TEAM_COLOR[winner], 3)
		Event:FireAllClients("sound", "victory")
		for _, m in members do
			if not m.isBot and m.player.Parent then
				local amount = m.team == winner and WIN_REWARD or PLAY_REWARD
				ParkMoney.give(m.player, amount)
				if not ParkMoney.FREE then
					ParkMoney.tell(m.player, "+" .. amount .. " coins")
				end
			end
		end
		publish()
		task.wait(quiet and 0 or 6)
	else
		say("Match ended")
		publish()
	end
	puck.carrier = nil
	for _, m in members do
		cleanMember(m, true)
	end
	table.clear(members)
	table.clear(byModel)
	for _, f in stashRoot:GetChildren() do
		f:Destroy()
	end
	score = { Blue = 0, Red = 0 }
	puck.p, puck.v = Vector2.zero, Vector2.zero
	setPhase("Waiting")
	-- "play again" players go straight back into the queue
	local again = playAgain
	playAgain = {}
	for p, team in again do
		if p.Parent and #queue[team] < TEAM_SIZE then
			table.insert(queue[team], p)
			p:SetAttribute("HockeyQueue", team)
		end
	end
	startQueueTimer()
end

---------------------------------------------------------------- match start
local function startMatch()
	if phase ~= "Starting" then
		return
	end
	matchToken += 1
	startsAt = nil
	score = { Blue = 0, Red = 0 }
	for _, team in { "Blue", "Red" } do
		for _, p in queue[team] do
			p:SetAttribute("HockeyQueue", nil)
			if p.Parent and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
				newMember(team, p)
			end
		end
	end
	queue = { Blue = {}, Red = {} }
	for _, team in { "Blue", "Red" } do
		local n = 0
		for _, m in members do
			if m.team == team then
				n += 1
			end
		end
		while n < TEAM_SIZE do
			if newMember(team, nil) then
				n += 1
			else
				break
			end
		end
	end
	say("Face-off! First to " .. WIN_GOALS .. " goals wins.")
	task.spawn(faceoff)
end

function startQueueTimer()
	if phase ~= "Waiting" and phase ~= "Starting" then
		return
	end
	if humanCount() == 0 then
		startsAt = nil
		setPhase("Waiting")
		return
	end
	local now = workspace:GetServerTimeNow()
	local want = now + (humanCount() >= TEAM_SIZE * 2 and 3 or LOBBY_WAIT)
	if not startsAt or want < startsAt then
		startsAt = want
	end
	setPhase("Starting")
end

local function inQueue(p)
	for team, list in queue do
		local i = table.find(list, p)
		if i then
			return team, i
		end
	end
end

local function leaveQueue(p)
	local team, i = inQueue(p)
	if team then
		table.remove(queue[team], i)
		p:SetAttribute("HockeyQueue", nil)
		startQueueTimer()
		publish()
	end
end

local function nearLobby(p)
	local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	return r and (r.Position - C).Magnitude < LOBBY_RANGE
end

local function join(p, team)
	if team ~= "Blue" and team ~= "Red" then
		return
	end
	if phase ~= "Waiting" and phase ~= "Starting" then
		ParkMoney.tell(p, "🏒 A hockey match is on — you can join the next one!")
		return
	end
	if not nearLobby(p) then
		return
	end
	local cur = inQueue(p)
	if cur == team then
		return
	end
	if #queue[team] >= TEAM_SIZE then
		local other = team == "Blue" and "Red" or "Blue"
		if #queue[other] >= TEAM_SIZE or cur == other then
			ParkMoney.tell(p, "🏒 Both teams are full!")
			return
		end
		ParkMoney.tell(p, team .. " is full — you're on " .. other .. "!")
		team = other
	end
	if cur then
		leaveQueue(p)
	end
	table.insert(queue[team], p)
	p:SetAttribute("HockeyQueue", team)
	ParkMoney.tell(p, (team == "Blue" and "🔵" or "🔴") .. " You joined " .. team .. "! Empty spots get AI players.")
	startQueueTimer()
	publish()
end

-- a player leaving mid-match is swapped for an AI so it stays 2v2
local function dropOut(p)
	local m = memberOf(p)
	if not m then
		return
	end
	local idx = table.find(members, m)
	cleanMember(m, p.Parent ~= nil)
	table.remove(members, idx)
	local humans = 0
	for _, o in members do
		if not o.isBot then
			humans += 1
		end
	end
	if humans == 0 then
		task.spawn(finish, nil)
		return
	end
	local bot = newMember(m.team, nil)
	if bot then
		placeModel(bot, faceoffSpots(m.team, 2), Vector2.zero)
		if phase == "Faceoff" then
			bot.model:SetAttribute("HockeyFreeze", true)
			humOf(bot).WalkSpeed = 0
		else
			humOf(bot).WalkSpeed = BOT_SPEED
		end
	end
	publish()
end

Request.OnServerEvent:Connect(function(p, action, arg)
	if action == "join" then
		join(p, arg)
	elseif action == "leave" then
		if memberOf(p) then
			dropOut(p)
		else
			leaveQueue(p)
			playAgain[p] = nil
		end
	elseif action == "startnow" then
		if inQueue(p) and phase == "Starting" then
			local soon = workspace:GetServerTimeNow() + 3
			if startsAt and startsAt > soon then
				startsAt = soon
				say("⏩ " .. p.DisplayName .. " started the match — AI fills the rest!")
				publish()
			end
		end
	elseif action == "playagain" then
		local m = memberOf(p)
		if m and phase == "Ended" then
			playAgain[p] = m.team
		elseif not m and not inQueue(p) and (phase == "Waiting" or phase == "Starting") then
			-- pressed after the results pause: just re-join the same team
			join(p, lastTeam[p] or "Blue")
		end
	end
end)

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

---------------------------------------------------------------- puck actions
local function release(m, vel)
	puck.carrier = nil
	puck.v = vel
	puck.lastTouch = m
	m.pickupBlock = os.clock() + 0.35
	if m.model then
		m.model:SetAttribute("HasPuck", nil)
	end
end

local function shoot(m, dir2, power)
	power = math.clamp(power, MIN_POWER, 1)
	release(m, dir2 * (SHOT_MIN + (SHOT_MAX - SHOT_MIN) * power))
	setPose(m, "shoot")
	Event:FireAllClients("sound", "shot", worldAt(puck.p), power)
end

local function teammate(m)
	for _, o in members do
		if o ~= m and o.team == m.team then
			return o
		end
	end
end

local function pass(m, dir2)
	local mate = teammate(m)
	local target
	if mate and valid(mate) then
		local mp = blade2(mate)
		local r = rootOf(mate)
		local vel = r and Vector2.new(r.AssemblyLinearVelocity.X, r.AssemblyLinearVelocity.Z) or Vector2.zero
		local t = (mp - puck.p).Magnitude / PASS_SPEED
		target = mp + vel * math.min(t, 0.8)
		-- if the pass direction points far away from the teammate, pass where they aimed instead
		if dir2 and dir2.Magnitude > 0.5 and (target - puck.p).Magnitude > 0.1 and dir2.Unit:Dot((target - puck.p).Unit) < 0.3 then
			target = nil
		end
	end
	local v
	if target and (target - puck.p).Magnitude > 0.5 then
		v = (target - puck.p).Unit * PASS_SPEED
	else
		v = (dir2 and dir2.Magnitude > 0.5 and dir2.Unit or Vector2.new(attackDir(m.team), 0)) * PASS_SPEED
	end
	release(m, v)
	puck.assist = m
	setPose(m, "shoot")
	Event:FireAllClients("sound", "pass", worldAt(puck.p), 0.4)
end

local function flatDir(v)
	if typeof(v) ~= "Vector3" or v ~= v then
		return nil
	end
	local d = Vector2.new(v.X, v.Z)
	if d.Magnitude < 0.1 then
		return nil
	end
	return d.Unit
end

Input.OnServerEvent:Connect(function(p, action, a, b)
	local m = memberOf(p)
	if not m or phase ~= "Playing" or not valid(m) then
		return
	end
	local now = os.clock()
	if action == "charge" then
		if puck.carrier == m then
			m.chargeAt = now
			setPose(m, "windup")
		end
	elseif action == "shoot" then
		if puck.carrier ~= m then
			m.chargeAt = nil
			return
		end
		local dir = flatDir(a)
		if not dir then
			return
		end
		local charged = m.chargeAt and (now - m.chargeAt + 0.15) / CHARGE_TIME or 0
		local power = math.min(tonumber(b) or MIN_POWER, MIN_POWER + charged)
		m.chargeAt = nil
		shoot(m, dir, power)
	elseif action == "pass" then
		if puck.carrier == m then
			pass(m, flatDir(a))
		end
	elseif action == "dash" then
		if now - m.dashAt >= DASH_CD - 0.1 then
			m.dashAt = now
			setPose(m, "poke")
		end
	end
end)

---------------------------------------------------------------- AI
local function clearLane(a, b, team, width)
	local ab = b - a
	local len = ab.Magnitude
	if len < 0.1 then
		return true
	end
	local dir = ab / len
	for _, o in members do
		if o.team ~= team and valid(o) then
			local op = pos2(o)
			local t = math.clamp((op - a):Dot(dir), 0, len)
			if (a + dir * t - op).Magnitude < (width or 2.6) then
				return false
			end
		end
	end
	return true
end

local function moveBot(m, v2)
	-- stay inside the boards and out of the nets
	v2 = P.clampInside(g, v2, 2.5)
	if math.abs(v2.Y) < g.GW + 2.5 and math.abs(v2.X) > g.GL - 2 then
		v2 = Vector2.new(math.sign(v2.X) * (g.GL - 2), v2.Y)
	end
	humOf(m):MoveTo(worldAt(v2))
end

local function faceBot(m, v2)
	local r = rootOf(m)
	local at = worldAt(v2, r.Position.Y - C.Y)
	r.CFrame = CFrame.lookAt(r.Position, Vector3.new(at.X, r.Position.Y, at.Z))
end

local function botThink(m, now)
	if not valid(m) then
		return
	end
	local h = humOf(m)
	local d = attackDir(m.team)
	local me = pos2(m)
	local oppGoal = Vector2.new(d * g.GL, 0)
	local ownGoal = Vector2.new(-d * g.GL, 0)
	local mate = teammate(m)
	if now - m.dashAt > 0.35 then
		h.WalkSpeed = (puck.carrier == m) and BOT_SPEED - 2 or BOT_SPEED
	end
	if puck.carrier == m then
		if m.chargeUntil then
			if now >= m.chargeUntil then
				m.chargeUntil = nil
				faceBot(m, m.aimAt)
				local dir = (m.aimAt - puck.p)
				shoot(m, dir.Unit, m.shotPower or 0.8)
			else
				moveBot(m, oppGoal - Vector2.new(d * 6, 0))
			end
			return
		end
		local dist = (oppGoal - puck.p).Magnitude
		local inFront = d * (oppGoal.X - puck.p.X) > 2 -- not behind the goal line
		if inFront and dist < 30 and clearLane(puck.p, oppGoal, m.team, 2.2) and math.random() < 0.55 then
			m.aimAt = Vector2.new(oppGoal.X, (math.random() - 0.5) * 2 * (g.GW - 1.3))
			m.shotPower = 0.6 + math.random() * 0.4
			m.chargeUntil = now + 0.2 + math.random() * 0.35
			setPose(m, "windup")
			return
		end
		-- under pressure? pass to a free teammate
		local pressured = false
		for _, o in members do
			if o.team ~= m.team and valid(o) and (pos2(o) - me).Magnitude < 7 then
				pressured = true
			end
		end
		if pressured and mate and valid(mate) and math.random() < 0.45 and clearLane(puck.p, blade2(mate), m.team, 2) then
			pass(m, blade2(mate) - puck.p)
			return
		end
		if inFront and dist < 12 then
			m.aimAt = Vector2.new(oppGoal.X, (math.random() - 0.5) * 2 * (g.GW - 1.5))
			m.shotPower = 0.5
			m.chargeUntil = now + 0.15
			return
		end
		-- skate at the goal, swerving away from the nearest defender
		local tgt = Vector2.new(d * (g.GL - 9), 0)
		local nearest, nd = nil, math.huge
		for _, o in members do
			if o.team ~= m.team and valid(o) then
				local dd = (pos2(o) - me).Magnitude
				if dd < nd then
					nearest, nd = pos2(o), dd
				end
			end
		end
		if nearest and nd < 11 then
			tgt += Vector2.new(0, me.Y > nearest.Y and 8 or -8)
		end
		moveBot(m, tgt)
		return
	end
	if puck.carrier and puck.carrier.team == m.team then
		-- support: open lane ahead of the carrier, on the other side of the ice
		local c = puck.p
		moveBot(m, Vector2.new(math.clamp(c.X + d * 11, -(g.GL - 7), g.GL - 7), c.Y > 0 and -9 or 9))
		return
	end
	-- loose puck or the other team has it: closest of my team chases, the other covers
	local myDist = reach(m, puck.p)
	local chaser = true
	if mate and valid(mate) and reach(mate, puck.p) < myDist - 1 then
		chaser = false
	end
	if chaser then
		local target = puck.carrier and puck.p or (puck.p + puck.v * 0.25)
		-- come at it from the goal side so the blade meets it
		moveBot(m, target - Vector2.new(0, 0))
		if puck.carrier and myDist < 4.5 and now - m.dashAt > DASH_CD then
			m.dashAt = now
			setPose(m, "poke")
			h.WalkSpeed = BOT_SPEED + 9
		end
	else
		local tgt
		if d * puck.p.X < 4 then
			-- puck in our half: stand in the shooting lane just in front of the net
			local toPuck = puck.p - ownGoal
			tgt = ownGoal + (toPuck.Magnitude > 0.1 and toPuck.Unit or Vector2.new(d, 0)) * 4.5
			tgt = Vector2.new(-d * math.min(math.abs(tgt.X), g.GL - 2), math.clamp(tgt.Y, -(g.GW + 1), g.GW + 1))
		else
			tgt = ownGoal + (puck.p - ownGoal) * 0.35
			tgt = Vector2.new(tgt.X, math.clamp(tgt.Y, -8, 8))
		end
		if mate and (pos2(mate) - tgt).Magnitude < 5 then
			tgt += Vector2.new(0, tgt.Y > 0 and -5 or 5)
		end
		moveBot(m, tgt)
	end
end

---------------------------------------------------------------- simulation loop
local sendAcc = 0
local lastBounceSound = 0
RunService.Heartbeat:Connect(function(dt)
	if #members == 0 then
		return
	end
	local now = os.clock()
	dt = math.min(dt, 0.05)
	if phase == "Playing" then
		-- keep everyone on the ice (glitching over the boards = back to the bench side)
		for _, m in members do
			local r = rootOf(m)
			if r then
				local lp = P.toLocal(g, r.Position)
				local inside = P.clampInside(g, lp, 0.2)
				if (inside - lp).Magnitude > 3 or r.Position.Y < C.Y - 6 or r.Position.Y > C.Y + 14 then
					placeModel(m, faceoffSpots(m.team, 2), Vector2.zero)
				end
			end
		end
		local c = puck.carrier
		if c then
			if not valid(c) then
				puck.carrier = nil
			else
				local bp = blade2(c)
				local want = (bp - puck.p) / dt
				local p2, v2, ev = P.step(g, puck.p, want, dt)
				puck.p = p2
				local r = rootOf(c)
				puck.v = Vector2.new(r.AssemblyLinearVelocity.X, r.AssemblyLinearVelocity.Z)
				if ev.goal then
					task.spawn(onGoal, ev.goal)
				elseif (bp - puck.p).Magnitude > 3.2 then
					-- the stick went somewhere the puck can't (boards / net): lose it
					puck.carrier = nil
					c.pickupBlock = now + 0.3
					c.model:SetAttribute("HasPuck", nil)
				end
			end
		else
			local p2, v2, ev = P.step(g, puck.p, puck.v, dt)
			puck.p, puck.v = p2, v2
			if ev.goal then
				task.spawn(onGoal, ev.goal)
			elseif ((ev.bounce or 0) > 12 or (ev.post or 0) > 8) and now - lastBounceSound > 0.12 then
				lastBounceSound = now
				Event:FireAllClients("sound", ev.post and "post" or "board", worldAt(puck.p), math.max(ev.bounce or 0, ev.post or 0) / 100)
			end
			-- skaters' bodies block a loose puck (shot blocking)
			for _, m in members do
				if now > m.pickupBlock and valid(m) then
					local d = puck.p - pos2(m)
					local dist = d.Magnitude
					if dist < 1.5 and dist > 0.01 and puck.v:Dot(d) < 0 then
						local n = d / dist
						puck.v = (puck.v - n * puck.v:Dot(n) * 1.4) * 0.55
						puck.p = pos2(m) + n * 1.5
						if puck.v.Magnitude > 15 and now - lastBounceSound > 0.12 then
							lastBounceSound = now
							Event:FireAllClients("sound", "board", worldAt(puck.p), 0.4)
						end
					end
				end
			end
			-- possession: the closest stick to a loose puck takes it
			if phase == "Playing" then
				local best, bestD = nil, PICKUP_DIST
				local fast = puck.v.Magnitude > 115
				for _, m in members do
					if now > m.pickupBlock and valid(m) and not m.model:GetAttribute("HockeyFreeze") then
						local dd = reach(m, puck.p)
						if dd < bestD and (not fast or dd < 1.4) then
							best, bestD = m, dd
						end
					end
				end
				if best then
					if puck.lastTouch and puck.lastTouch ~= best and puck.lastTouch.team == best.team then
						puck.assist = puck.lastTouch
					elseif puck.lastTouch and puck.lastTouch.team ~= best.team then
						puck.assist = nil
					end
					puck.carrier = best
					puck.lastTouch = best
					best.model:SetAttribute("HasPuck", true)
					Event:FireAllClients("sound", "pickup", worldAt(puck.p), 0.3)
				end
			end
		end
		-- steals: poke check (dash) takes it at once, staying on the puck takes it after a moment
		c = puck.carrier
		if c then
			for _, o in members do
				if o.team ~= c.team and valid(o) and now > o.pickupBlock then
					local dd = reach(o, puck.p)
					if dd < STEAL_DIST then
						o.contact += dt
						if now - o.dashAt < 0.4 or o.contact > 0.7 then
							c.model:SetAttribute("HasPuck", nil)
							c.pickupBlock = now + 0.6
							c.chargeAt = nil
							c.chargeUntil = nil
							puck.carrier = o
							puck.lastTouch = o
							puck.assist = nil
							o.contact = 0
							o.model:SetAttribute("HasPuck", true)
							Event:FireAllClients("sound", "steal", worldAt(puck.p), 0.5)
							break
						end
					else
						o.contact = 0
					end
				end
			end
		end
		-- AI (10x a second each)
		for _, m in members do
			if m.isBot and now >= m.nextThink then
				m.nextThink = now + 0.1
				botThink(m, now)
			end
		end
	end
	-- broadcast the puck ~20x a second
	sendAcc += dt
	if sendAcc >= 0.05 then
		sendAcc = 0
		PuckState:FireAllClients(puck.p, puck.v, puck.carrier and puck.carrier.model or nil, workspace:GetServerTimeNow(), phase)
	end
end)

---------------------------------------------------------------- lobby upkeep
task.spawn(function()
	while true do
		task.wait(0.5)
		if phase == "Waiting" or phase == "Starting" then
			for _, list in queue do
				for i = #list, 1, -1 do
					local p = list[i]
					if not p.Parent or not nearLobby(p) then
						if p.Parent then
							ParkMoney.tell(p, "You walked away from the rink, so you left the hockey queue.")
						end
						leaveQueue(p)
					end
				end
			end
			if phase == "Starting" and startsAt and workspace:GetServerTimeNow() >= startsAt then
				startMatch()
			end
		end
	end
end)

---------------------------------------------------------------- players
local function hookCharacter(p, char)
	local h = char:WaitForChild("Humanoid", 10)
	if h then
		h.Died:Connect(function()
			local m = memberOf(p)
			if m and m.model == char then
				if puck.carrier == m then
					puck.carrier = nil
				end
				-- back on the ice after respawning
				p.CharacterAdded:Wait()
				task.wait(0.5)
				if memberOf(p) == m and p.Character then
					byModel[m.model] = nil
					m.model = p.Character
					byModel[m.model] = m
					m.model:SetAttribute("HockeyTeam", m.team)
					local h2 = humOf(m)
					if h2 then
						h2.JumpPower = 0
						h2.JumpHeight = 0
					end
					makeStick(m)
					setPose(m, "stick")
					placeModel(m, faceoffSpots(m.team, 2), Vector2.zero)
				end
			end
		end)
	end
end
local function hook(p)
	p.CharacterAdded:Connect(function(c)
		hookCharacter(p, c)
	end)
	if p.Character then
		task.spawn(hookCharacter, p, p.Character)
	end
end
Players.PlayerAdded:Connect(hook)
for _, p in Players:GetPlayers() do
	hook(p)
end
Players.PlayerRemoving:Connect(function(p)
	playAgain[p] = nil
	lastTeam[p] = nil
	leaveQueue(p)
	if memberOf(p) then
		dropOut(p)
	end
end)

-- Studio-only test hook
if RunService:IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "HockeyTest"
	bf.OnInvoke = function(cmd, a, b)
		if cmd == "state" then
			return phase, score.Blue, score.Red, puck.carrier and puck.carrier.name or "loose", puck.p, puck.v
		elseif cmd == "puck" then
			puck.carrier = nil
			puck.p, puck.v = a, b
			return true
		elseif cmd == "score" then
			score[a] = b
			publish()
			return true
		end
	end
	bf.Parent = script
end

say("Step on a pad to play hockey!")
setPhase("Waiting")
