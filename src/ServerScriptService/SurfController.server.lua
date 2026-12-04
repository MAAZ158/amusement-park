-- Surf Simulator (Water Park): balance-board minigame.
-- Server: who rides which lane, the run timer (server clock = the score),
-- wipeouts, the leaderboard. SurfClient does the balancing + wave visuals.
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))

local SIM = workspace:WaitForChild("WaterPark"):WaitForChild("SurfSim")
local LANES = SIM:WaitForChild("Lanes")
local BOARD_LIST = SIM:WaitForChild("Leaderboard"):WaitForChild("Gui"):WaitForChild("List")
local MAX_RUN = 300

local remotes = ReplicatedStorage:FindFirstChild("SurfRemotes") or Instance.new("Folder")
remotes.Name = "SurfRemotes"
remotes.Parent = ReplicatedStorage
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local StartRun = remote("Start") -- server -> rider (lane)
local EndRun = remote("End") -- rider -> server ("fall" | "bail", tiltSign)
local Result = remote("Result") -- server -> rider (seconds, level, best, isRecord)

local riding = {} -- [player] = {lane, weld, start, conns}
local best = {} -- [userId] = {name, time}

local function levelAt(elapsed)
	return math.min(8, 1 + math.floor(elapsed / 10))
end

local function refreshBoard()
	local list = {}
	for _, b in best do
		table.insert(list, b)
	end
	table.sort(list, function(a, b)
		return a.time > b.time
	end)
	local lines = {}
	for i = 1, math.min(8, #list) do
		local medal = i == 1 and "🥇" or i == 2 and "🥈" or i == 3 and "🥉" or (i .. ".")
		table.insert(lines, string.format("%s  %s — %.1fs", medal, list[i].name, list[i].time))
	end
	BOARD_LIST.Text = #lines > 0 and table.concat(lines, "\n") or "No rides yet — be the first!"
end

local function splash(pos)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = pos
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(220, 245, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(12, 22)
	e.SpreadAngle = Vector2.new(40, 40)
	e.Acceleration = Vector3.new(0, -40, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = p
	p.Parent = SIM
	e:Emit(40)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/impact_water.mp3"
	s.Volume = 0.8
	s.Parent = p
	s:Play()
	Debris:AddItem(p, 2)
end

-- board setup: idle boards are anchored on their rest spot; a rider gets
-- network ownership so balancing is instant on their screen
local function prepBoard(lane)
	local board = lane.Board
	local rest = lane.Rest
	local att = board:FindFirstChild("Hold") or Instance.new("Attachment")
	att.Name = "Hold"
	att.Parent = board
	local ap = board:FindFirstChild("AlignPosition") or Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.MaxForce = 1e7
	ap.Responsiveness = 200
	ap.Position = rest.Position
	ap.Enabled = false
	ap.Parent = board
	local ao = board:FindFirstChild("AlignOrientation") or Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1e7
	ao.Responsiveness = 200
	ao.CFrame = rest.CFrame.Rotation
	ao.Enabled = false
	ao.Parent = board
	if not board:FindFirstChild("Spray") then
		local e = Instance.new("ParticleEmitter")
		e.Name = "Spray"
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(230, 248, 255))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.8) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.3, 0.6)
		e.Speed = NumberRange.new(4, 9)
		e.SpreadAngle = Vector2.new(70, 20)
		e.Acceleration = Vector3.new(0, -25, 0)
		e.Rate = 0
		e.Parent = board
	end
	board.Anchored = true
	board.CFrame = rest.CFrame
end

local function laneSign(lane)
	return lane.LaneSign.Gui.Text
end

local function finish(player, reason, tiltSign)
	local run = riding[player]
	if not run then
		return
	end
	riding[player] = nil
	for _, c in run.conns do
		c:Disconnect()
	end
	local lane = run.lane
	local board = lane.Board
	local elapsed = math.clamp(workspace:GetServerTimeNow() - run.start, 0, MAX_RUN)
	local level = levelAt(elapsed)
	if run.weld then
		run.weld:Destroy()
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum then
		hum.PlatformStand = false
		hum.AutoRotate = true
	end
	local boardPos = board.Position
	board.AlignPosition.Enabled = false
	board.AlignOrientation.Enabled = false
	pcall(function()
		board:SetNetworkOwner(nil)
	end)
	board.Anchored = true
	lane:SetAttribute("RunStart", nil)
	player:SetAttribute("SurfLane", nil)
	-- leave the board where it tipped for a moment so the rider tumbles off
	-- into the water (the rider's client applies the fling), then reset it
	task.delay(reason == "left" and 0 or 1.5, function()
		board.CFrame = lane.Rest.CFrame
		lane:SetAttribute("Rider", nil)
		lane:SetAttribute("RiderId", nil)
	end)
	if reason == "left" then
		return
	end
	splash(boardPos)
	local prev = best[player.UserId]
	local record = not prev or elapsed > prev.time
	if record then
		best[player.UserId] = { name = player.DisplayName, time = elapsed }
		player:SetAttribute("SurfBest", elapsed)
		refreshBoard()
	end
	local side = (tiltSign == 1 or tiltSign == -1) and tiltSign or (math.random(0, 1) * 2 - 1)
	Result:FireClient(player, elapsed, level, best[player.UserId].time, record, reason, side)
	if elapsed >= MAX_RUN then
		ParkMoney.tell(player, "🏄 LEGEND! You rode the max time!")
	end
end

local function mount(player, lane)
	if riding[player] then
		return
	end
	if lane:GetAttribute("RiderId") then
		ParkMoney.tell(player, "🏄 Lane " .. lane:GetAttribute("Index") .. " is busy — try another lane!")
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then
		return
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	if lane:GetAttribute("RiderId") or riding[player] then
		return
	end
	lane:SetAttribute("RiderId", player.UserId)
	lane:SetAttribute("Rider", player.DisplayName)
	local board = lane.Board
	local rest = lane.Rest.CFrame
	board.Anchored = true
	board.CFrame = rest
	hum:UnequipTools()
	hum.PlatformStand = true
	hum.AutoRotate = false
	local standY = board.Position.Y + board.Size.Y / 2 + hum.HipHeight + root.Size.Y / 2
	local at = Vector3.new(rest.X, standY, rest.Z)
	char:PivotTo(CFrame.lookAt(at, at + Vector3.new(0, 0, 1)))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	local weld = Instance.new("WeldConstraint")
	weld.Name = "SurfWeld"
	weld.Part0 = board
	weld.Part1 = root
	weld.Parent = board
	board.AlignPosition.Position = rest.Position
	board.AlignOrientation.CFrame = rest.Rotation
	board.AlignPosition.Enabled = true
	board.AlignOrientation.Enabled = true
	board.Anchored = false
	pcall(function()
		board:SetNetworkOwner(player)
	end)
	local start = workspace:GetServerTimeNow()
	lane:SetAttribute("RunStart", start)
	player:SetAttribute("SurfLane", lane.Name)
	local run = { lane = lane, weld = weld, start = start, conns = {} }
	riding[player] = run
	table.insert(run.conns, hum.Died:Connect(function()
		finish(player, "left")
	end))
	table.insert(run.conns, player.CharacterRemoving:Connect(function()
		finish(player, "left")
	end))
	StartRun:FireClient(player, lane)
end

EndRun.OnServerEvent:Connect(function(player, reason, tiltSign)
	if not riding[player] then
		return
	end
	if reason ~= "fall" and reason ~= "bail" then
		reason = "fall"
	end
	if typeof(tiltSign) ~= "number" then
		tiltSign = 0
	end
	finish(player, reason, math.sign(tiltSign))
end)

Players.PlayerRemoving:Connect(function(p)
	finish(p, "left")
end)

for _, lane in LANES:GetChildren() do
	prepBoard(lane)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "🏄 Start Surfing"
	pp.ObjectText = "Lane " .. lane:GetAttribute("Index") .. " • FREE"
	pp.MaxActivationDistance = 9
	pp.RequiresLineOfSight = false
	pp.HoldDuration = 0
	pp.Parent = lane.StartPad
	pp.Triggered:Connect(function(player)
		mount(player, lane)
	end)
	lane:GetAttributeChangedSignal("RiderId"):Connect(function()
		pp.Enabled = lane:GetAttribute("RiderId") == nil
	end)
end

-- lane signs + safety (max run, rider drifted off the board)
task.spawn(function()
	while true do
		task.wait(0.25)
		local now = workspace:GetServerTimeNow()
		for _, lane in LANES:GetChildren() do
			local start = lane:GetAttribute("RunStart")
			local label = laneSign(lane)
			if start then
				local e = now - start
				label.Text = string.format("🏄 %s • %.1fs • LV %d", lane:GetAttribute("Rider") or "?", e, levelAt(e))
			else
				label.Text = "LANE " .. lane:GetAttribute("Index") .. " • OPEN"
			end
		end
		for p, run in riding do
			local e = now - run.start
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local board = run.lane.Board
			if e > MAX_RUN then
				finish(p, "fall", 0)
			elseif not root or (root.Position - board.Position).Magnitude > 12 or (board.Position - run.lane.Rest.Position).Magnitude > 10 then
				finish(p, "fall", 0)
			end
		end
	end
end)

refreshBoard()
