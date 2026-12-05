-- Bumper cars (server side)
--  * Player cars: the driver's client steers and owns physics (RideClient).
--  * NPC cars: bots fill empty cars so the arena always feels busy. The
--    server simulates and steers them with the same BumperCarDrive module.
--  * Bots leave to free up cars when real players need them.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Drive = require(game.ReplicatedStorage:WaitForChild("BumperCarDrive"))

-- Players + AI always add up to 6 drivers: 1 player -> 5 AI, 4 players -> 2 AI,
-- 6+ players -> no AI. The extra cars stay parked so anyone can hop in.
local TOTAL_DRIVERS = 6
local SIT_ANIMATION = "rbxassetid://2506281703"

local BOT_NAMES = {
	"Bumper Bob", "Crash Carla", "Zoomy Zed", "Turbo Tina", "Dizzy Dan", "Speedy Sue",
	"Wobbly Walt", "Nitro Nina", "Bonk Benny", "Skid Sam", "Rally Rosa", "Spinny Spencer",
}
local SKIN = {
	Color3.fromRGB(255, 220, 180), Color3.fromRGB(234, 184, 146), Color3.fromRGB(198, 140, 100),
	Color3.fromRGB(141, 85, 56), Color3.fromRGB(255, 204, 0),
}
local CLOTHES = {
	Color3.fromRGB(255, 70, 90), Color3.fromRGB(60, 140, 255), Color3.fromRGB(80, 210, 110),
	Color3.fromRGB(255, 190, 40), Color3.fromRGB(170, 100, 255), Color3.fromRGB(255, 130, 200),
	Color3.fromRGB(40, 40, 50), Color3.fromRGB(240, 240, 240),
}

local ride = workspace.Rides:WaitForChild("BumperCars")
local floor = ride.Arena.Floor
local botFolder = Instance.new("Folder")
botFolder.Name = "Bots"
botFolder.Parent = ride

local cars = {}

local function isBot(hum)
	return hum ~= nil and hum.Parent ~= nil and hum.Parent:GetAttribute("BumperBot") == true
end

local function setup(car)
	local base = car.PrimaryPart
	local seat = car:FindFirstChild("DriverSeat")
	Drive.prepare(car)
	local info = {
		model = car,
		base = base,
		seat = seat,
		lv = base:FindFirstChildOfClass("LinearVelocity"),
		home = car:GetAttribute("HomeCFrame"),
		bot = nil,
	}
	cars[car] = info
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local hum = seat.Occupant
		local player = hum and Players:GetPlayerFromCharacter(hum.Parent)
		Drive.reset(car)
		info.lv.Enabled = hum ~= nil
		if player then
			pcall(base.SetNetworkOwner, base, player)
		elseif hum then
			pcall(base.SetNetworkOwner, base, nil)
		else
			pcall(base.SetNetworkOwnershipAuto, base)
		end
	end)
	-- the server handles bumps only for cars it simulates (bot cars)
	Drive.watch(car, function()
		return info.bot ~= nil and seat.Occupant ~= nil and isBot(seat.Occupant)
	end)
end

for _, car in CollectionService:GetTagged("BumperCar") do
	setup(car)
end

---------------------------------------------------------------- bots
local function makeBot()
	local desc = Instance.new("HumanoidDescription")
	local skin = SKIN[math.random(#SKIN)]
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = CLOTHES[math.random(#CLOTHES)]
	local legs = CLOTHES[math.random(#CLOTHES)]
	desc.LeftLegColor = legs
	desc.RightLegColor = legs
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		warn("Bumper bot could not be created:", model)
		return nil
	end
	model.Name = "BumperBot"
	model:SetAttribute("BumperBot", true)
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = BOT_NAMES[math.random(#BOT_NAMES)]
	hum.NameDisplayDistance = 45
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.UseJumpPower = true
	hum.JumpPower = 0
	hum.BreakJointsOnDeath = false
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Massless = true
		end
	end
	return model, hum
end

local function seatBot(info)
	local model, hum = makeBot()
	if not model then
		return
	end
	model:PivotTo(info.seat.CFrame * CFrame.new(0, 3, 0))
	model.Parent = botFolder
	info.seat:Sit(hum)
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local anim = Instance.new("Animation")
	anim.AnimationId = SIT_ANIMATION
	pcall(function()
		local track = animator:LoadAnimation(anim)
		track.Looped = true
		track:Play()
	end)
	info.bot = {
		model = model,
		hum = hum,
		target = nil,
		retarget = 0,
		stuckTime = 0,
		reverse = 0,
		reverseSteer = 1,
		wander = nil,
		spawned = os.clock(),
	}
end

local function removeBot(info)
	local bot = info.bot
	info.bot = nil
	if bot then
		local weld = info.seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		bot.model:Destroy()
	end
	Drive.reset(info.model)
end

local function arenaPoint()
	local h = floor.Size / 2 - Vector3.new(8, 0, 8)
	return floor.CFrame:PointToWorldSpace(Vector3.new(math.random(-h.X, h.X), 0, math.random(-h.Z, h.Z)))
end

local function pickTarget(info)
	local bot = info.bot
	-- how many bots already chase each car (max 2 each, so nobody gets mobbed)
	local chasers = {}
	for _, other in cars do
		if other.bot and other.bot.target then
			chasers[other.bot.target] = (chasers[other.bot.target] or 0) + 1
		end
	end
	local options, playerCars = {}, {}
	for _, other in cars do
		if other ~= info and other.seat.Occupant and (chasers[other] or 0) < 2 then
			table.insert(options, other)
			if not isBot(other.seat.Occupant) then
				table.insert(playerCars, other)
			end
		end
	end
	local roll = math.random()
	if #playerCars > 0 and roll < 0.3 then
		bot.target, bot.wander = playerCars[math.random(#playerCars)], nil
	elseif #options > 0 and roll < 0.7 then
		bot.target, bot.wander = options[math.random(#options)], nil
	else
		bot.target, bot.wander = nil, arenaPoint()
	end
	bot.retarget = math.random(30, 70) / 10
end

local function driveBot(info, dt)
	local bot = info.bot
	local base = info.base
	bot.retarget -= dt
	if bot.retarget <= 0 or (bot.target and not bot.target.seat.Occupant) then
		pickTarget(info)
	end

	local pos = base.Position
	local look = base.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z).Unit
	local goal = bot.target and bot.target.base.Position or bot.wander or arenaPoint()
	-- steer away from the walls when heading into them
	local ahead = floor.CFrame:PointToObjectSpace(pos + look * 9)
	local h = floor.Size / 2
	if math.abs(ahead.X) > h.X - 2 or math.abs(ahead.Z) > h.Z - 2 then
		goal = floor.Position
	end
	local to = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
	local throttle, steer = 1, 0
	if to.Magnitude > 1 then
		to = to.Unit
		local angle = math.atan2(look:Cross(to).Y, look:Dot(to))
		steer = math.clamp(-angle * 2, -1, 1)
		throttle = math.abs(angle) > 2 and 0.45 or 1
	end
	if bot.wander and (Vector3.new(goal.X, 0, goal.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude < 6 then
		pickTarget(info)
	end

	-- got stuck against something? back out with a turn
	local speed = base.AssemblyLinearVelocity.Magnitude
	if bot.reverse > 0 then
		bot.reverse -= dt
		throttle, steer = -1, bot.reverseSteer
	elseif speed < 3 then
		bot.stuckTime += dt
		if bot.stuckTime > 1.2 then
			bot.stuckTime = 0
			bot.reverse = 0.9
			bot.reverseSteer = math.random() < 0.5 and -1 or 1
		end
	else
		bot.stuckTime = 0
	end
	Drive.step(info.model, throttle, steer, dt)
end

RunService.Heartbeat:Connect(function(dt)
	for _, info in cars do
		if info.bot then
			if info.seat.Occupant == info.bot.hum then
				driveBot(info, dt)
			elseif os.clock() - info.bot.spawned > 2 then
				removeBot(info)
			end
		end
	end
end)

---------------------------------------------------------------- bumper battle
-- Every car in a round has health. Bumps hurt based on how fast each car
-- was driving INTO the other one, so the attacker deals more than it takes.
-- 0 health = knocked out (driver ejected). Last car standing wins.
-- All damage is worked out here on the server from replicated velocities.
local ParkMoney = require(game.ServerStorage:WaitForChild("ParkMoney"))
local Debris = game:GetService("Debris")
local MAX_HP = 100
local COUNTDOWN = 6
local ROUND_TIME = 150
local PAIR_COOLDOWN = 0.9
local MIN_IMPACT = 10
local HIT_SHIELD = 0.45 -- seconds a car can't be damaged again after a hit
local EXIT_SPOT = Vector3.new(0, 3, 9) -- just outside the gate

local battle = Instance.new("Folder")
battle.Name = "BumperBattle"
battle.Parent = game.ReplicatedStorage
local phase = "Open" -- Open | Countdown | Battle | Ended
local roundEnds = 0
local pairHit = {} -- [key] = time
local velHistory = {} -- [info] = { {t, v}, ... }
local WIN_REWARD, PLAY_REWARD = 20, 5 -- coins: battle winner / everyone else who was driving at the start
local participants = {} -- [player] = true, filled when a battle starts

local function setPhase(p, msg)
	phase = p
	battle:SetAttribute("Phase", p)
	if msg then
		battle:SetAttribute("Message", msg)
	end
end
setPhase("Open", "Get 2+ drivers in to start a Bumper Battle!")

local function driverName(info)
	local hum = info.seat.Occupant
	if not hum then
		return "?"
	end
	local p = Players:GetPlayerFromCharacter(hum.Parent)
	return p and p.DisplayName or (hum.DisplayName ~= "" and hum.DisplayName or "Bot")
end
local function driverPlayer(info)
	local hum = info.seat.Occupant
	return hum and Players:GetPlayerFromCharacter(hum.Parent)
end

local function makeBar(info)
	local gui = Instance.new("BillboardGui")
	gui.Name = "HPBar"
	gui.Size = UDim2.fromOffset(110, 26)
	gui.StudsOffset = Vector3.new(0, 6.5, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 140
	gui.Enabled = false
	local name = Instance.new("TextLabel")
	name.Name = "Who"
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 12)
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.4
	name.Parent = gui
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Position = UDim2.fromOffset(0, 14)
	back.Size = UDim2.new(1, 0, 0, 10)
	back.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
	back.BorderSizePixel = 0
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 5)
	local st = Instance.new("UIStroke")
	st.Color = Color3.new(1, 1, 1)
	st.Transparency = 0.5
	st.Parent = back
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 220, 110)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 5)
	fill.Parent = back
	gui.Parent = info.base
	info.bar = gui
	-- damage smoke / fire
	local smoke = Instance.new("Smoke")
	smoke.Name = "DamageSmoke"
	smoke.Color = Color3.fromRGB(60, 60, 60)
	smoke.Opacity = 0.35
	smoke.RiseVelocity = 6
	smoke.Size = 1.5
	smoke.Enabled = false
	smoke.Parent = info.base
	local fire = Instance.new("Fire")
	fire.Name = "DamageFire"
	fire.Size = 3
	fire.Heat = 6
	fire.Enabled = false
	fire.Parent = info.base
	info.smoke, info.fire = smoke, fire
end

local function refresh(info)
	local hp = info.model:GetAttribute("HP")
	local bar = info.bar
	if not bar then
		return
	end
	bar.Enabled = hp ~= nil and not info.model:GetAttribute("Out")
	if hp then
		local f = math.clamp(hp / MAX_HP, 0, 1)
		bar.Back.Fill.Size = UDim2.fromScale(f, 1)
		bar.Back.Fill.BackgroundColor3 = f > 0.5 and Color3.fromRGB(90, 220, 110) or (f > 0.25 and Color3.fromRGB(255, 200, 60) or Color3.fromRGB(255, 70, 70))
		bar.Who.Text = driverName(info) .. "  " .. math.ceil(hp)
	end
	info.smoke.Enabled = hp ~= nil and hp < 50 and hp > 0
	info.fire.Enabled = hp ~= nil and hp < 22 and hp > 0
end

local function flashCar(info)
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.fromRGB(255, 40, 40)
	hl.FillTransparency = 0.35
	hl.OutlineColor = Color3.fromRGB(255, 220, 220)
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = info.model
	Debris:AddItem(hl, 0.25)
end

local finishRound -- forward

local function aliveCars()
	local t = {}
	for _, info in cars do
		if info.model:GetAttribute("HP") and not info.model:GetAttribute("Out") then
			table.insert(t, info)
		end
	end
	return t
end

local function checkEnd()
	if phase ~= "Battle" then
		return
	end
	local alive = aliveCars()
	local humans = 0
	for _, info in alive do
		if driverPlayer(info) then
			humans += 1
		end
	end
	battle:SetAttribute("Alive", #alive)
	if #alive <= 1 or humans == 0 then
		task.spawn(finishRound)
	end
end

local function knockOut(info, why)
	if info.model:GetAttribute("Out") or not info.model:GetAttribute("HP") then
		return
	end
	local name = driverName(info)
	info.model:SetAttribute("Out", true)
	info.model:SetAttribute("HP", 0)
	info.out = true
	refresh(info)
	local boom = Instance.new("Explosion")
	boom.Position = info.base.Position
	boom.BlastPressure = 0
	boom.BlastRadius = 0
	boom.DestroyJointRadiusPercent = 0
	boom.Parent = workspace
	local player = driverPlayer(info)
	local hum = info.seat.Occupant
	if info.bot then
		removeBot(info)
	elseif hum then
		local weld = info.seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		hum.Sit = false
		task.delay(0.1, function()
			if hum.Parent and hum.RootPart then
				hum.Parent:PivotTo(CFrame.new(EXIT_SPOT + Vector3.new(math.random(-6, 6), 0, 0)))
			end
		end)
	end
	if player then
		ParkMoney.tell(player, "💥 Your car was wrecked! Watch the rest of the battle.")
	end
	info.seat.Disabled = true
	battle:SetAttribute("Feed", "💥 " .. name .. (why or " was knocked out!"))
	battle:SetAttribute("FeedId", (battle:GetAttribute("FeedId") or 0) + 1)
	task.delay(1.5, function()
		if info.out then
			info.model:PivotTo(info.home)
			info.base.AssemblyLinearVelocity = Vector3.zero
			info.base.AssemblyAngularVelocity = Vector3.zero
		end
	end)
	checkEnd()
end

local function damage(info, amount)
	local hp = info.model:GetAttribute("HP")
	if phase ~= "Battle" or not hp or info.out or amount <= 0 then
		return
	end
	local now = os.clock()
	if info.shieldUntil and now < info.shieldUntil then
		return
	end
	info.shieldUntil = now + HIT_SHIELD
	hp = math.max(0, hp - amount)
	info.model:SetAttribute("HP", hp)
	info.model:SetAttribute("LastHit", math.floor(amount + 0.5))
	info.model:SetAttribute("HitId", (info.model:GetAttribute("HitId") or 0) + 1)
	flashCar(info)
	refresh(info)
	if hp <= 0 then
		knockOut(info)
	end
end

-- strongest recent speed toward a direction (bounces change velocity fast,
-- so look back a few frames instead of trusting the current one)
local function recentApproach(info, dir)
	local best = info.base.AssemblyLinearVelocity:Dot(dir)
	local now = os.clock()
	for _, s in velHistory[info] or {} do
		if now - s[1] < 0.3 then
			best = math.max(best, s[2]:Dot(dir))
		end
	end
	return math.max(best, 0)
end

local function onContact(info, other)
	if phase ~= "Battle" or info.out or not info.model:GetAttribute("HP") then
		return
	end
	local otherModel = other:FindFirstAncestorWhichIsA("Model")
	local otherInfo = otherModel and cars[otherModel]
	local now = os.clock()
	if otherInfo and otherInfo ~= info then
		if otherInfo.out or not otherModel:GetAttribute("HP") then
			return
		end
		local a, b = info, otherInfo
		local key = a.key < b.key and (a.key .. "|" .. b.key) or (b.key .. "|" .. a.key)
		if pairHit[key] and now - pairHit[key] < PAIR_COOLDOWN then
			return
		end
		local n = b.base.Position - a.base.Position
		n = Vector3.new(n.X, 0, n.Z)
		if n.Magnitude < 0.1 then
			return
		end
		n = n.Unit
		local va = recentApproach(a, n) -- a driving into b
		local vb = recentApproach(b, -n) -- b driving into a
		if va + vb < MIN_IMPACT then
			return
		end
		pairHit[key] = now
		-- hitter's speed does most of the damage; a small share hits both
		local shared = (va + vb) * 0.05
		if va > 4 or shared > 1 then
			damage(b, math.clamp(va * 0.42 + shared, 1, 18))
		end
		if vb > 4 or shared > 1 then
			damage(a, math.clamp(vb * 0.42 + shared, 1, 18))
		end
	elseif other.Name == "Wall" or other.Name == "WallCap" or other.Name == "GateBar" or other.Name == "CarBarrier" then
		local key = info.key .. "|wall"
		if pairHit[key] and now - pairHit[key] < 0.8 then
			return
		end
		local v = info.base.AssemblyLinearVelocity
		local speed = math.max(Vector3.new(v.X, 0, v.Z).Magnitude, recentApproach(info, info.base.CFrame.LookVector))
		if speed > 16 then
			pairHit[key] = now
			damage(info, (speed - 16) * 0.25)
		end
	end
end

local carCount = 0
for _, info in cars do
	carCount += 1
	info.key = info.model.Name .. "#" .. carCount
	makeBar(info)
	for _, p in info.model:GetChildren() do
		if p.Name == "Bumper" and p:IsA("BasePart") then
			p.Touched:Connect(function(other)
				onContact(info, other)
			end)
		end
	end
	info.seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		-- leaving your car mid-battle counts as a knock-out
		if phase == "Battle" and info.model:GetAttribute("HP") and not info.out and not info.seat.Occupant then
			knockOut(info, " left their car")
		end
	end)
end

RunService.Heartbeat:Connect(function()
	if phase ~= "Battle" then
		return
	end
	local now = os.clock()
	for _, info in cars do
		local h = velHistory[info]
		if not h then
			h = {}
			velHistory[info] = h
		end
		table.insert(h, { now, info.base.AssemblyLinearVelocity })
		if #h > 20 then
			table.remove(h, 1)
		end
	end
end)

local function resetRound()
	for _, info in cars do
		info.out = nil
		info.model:SetAttribute("HP", nil)
		info.model:SetAttribute("Out", nil)
		info.seat.Disabled = false
		refresh(info)
	end
	table.clear(pairHit)
	table.clear(velHistory)
	battle:SetAttribute("Alive", nil)
	battle:SetAttribute("EndsAt", nil)
	battle:SetAttribute("Winner", nil)
end

function finishRound()
	if phase ~= "Battle" then
		return
	end
	local alive = aliveCars()
	table.sort(alive, function(a, b)
		return (a.model:GetAttribute("HP") or 0) > (b.model:GetAttribute("HP") or 0)
	 end)
	local winner = alive[1]
	local text = winner and (driverName(winner) .. " WINS!") or "NO WINNER!"
	setPhase("Ended", "🏆 " .. text)
	battle:SetAttribute("Winner", text)
	battle:SetAttribute("WinnerId", (battle:GetAttribute("WinnerId") or 0) + 1)
	local wp = winner and driverPlayer(winner)
	if wp then
		ParkMoney.tell(wp, "🏆 You won the Bumper Battle! +" .. WIN_REWARD .. " coins")
		ParkMoney.give(wp, WIN_REWARD)
	end
	for p in participants do
		if p ~= wp and p.Parent then
			ParkMoney.give(p, PLAY_REWARD)
			ParkMoney.tell(p, "+" .. PLAY_REWARD .. " coins for playing")
		end
	end
	table.clear(participants)
	task.wait(6)
	resetRound()
	setPhase("Open", "Get 2+ drivers in to start a Bumper Battle!")
end

local function startRound()
	local n = 0
	table.clear(participants)
	for _, info in cars do
		if info.seat.Occupant then
			local dp = driverPlayer(info)
			if dp then
				participants[dp] = true
			end
			info.model:SetAttribute("HP", MAX_HP)
			info.out = nil
			n += 1
		else
			info.seat.Disabled = true -- no joining mid-battle
		end
		refresh(info)
	end
	roundEnds = workspace:GetServerTimeNow() + ROUND_TIME
	battle:SetAttribute("EndsAt", roundEnds)
	battle:SetAttribute("Alive", n)
	setPhase("Battle", "💥 BUMPER BATTLE! Last car driving wins!")
end

-- round manager
task.spawn(function()
	local countdownEnds = 0
	while true do
		task.wait(0.25)
		local drivers, humans = 0, 0
		for _, info in cars do
			if info.seat.Occupant then
				drivers += 1
				if driverPlayer(info) then
					humans += 1
				end
			end
		end
		if phase == "Open" then
			if humans >= 1 and drivers >= 2 then
				countdownEnds = workspace:GetServerTimeNow() + COUNTDOWN
				battle:SetAttribute("StartsAt", countdownEnds)
				setPhase("Countdown", "Battle starting — get ready!")
			end
		elseif phase == "Countdown" then
			if humans < 1 or drivers < 2 then
				setPhase("Open", "Get 2+ drivers in to start a Bumper Battle!")
			elseif workspace:GetServerTimeNow() >= countdownEnds then
				startRound()
			end
		elseif phase == "Battle" then
			for _, info in cars do
				if info.model:GetAttribute("HP") and not info.out then
					refresh(info) -- keeps names right
				end
			end
			if workspace:GetServerTimeNow() > roundEnds then
				task.spawn(finishRound)
			else
				checkEnd()
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function()
	task.defer(checkEnd)
end)

---------------------------------------------------------------- upkeep
local function outOfArena(pos)
	local rel = floor.CFrame:PointToObjectSpace(pos)
	return math.abs(rel.X) > floor.Size.X / 2 + 2 or math.abs(rel.Z) > floor.Size.Z / 2 + 2 or rel.Y < -4 or rel.Y > 10
end

while true do
	local free, bots, total, humans = {}, {}, 0, 0
	for _, info in cars do
		total += 1
		if not info.bot and info.seat.Occupant and not isBot(info.seat.Occupant) then
			humans += 1
		end
		local cf = info.base.CFrame
		if (outOfArena(cf.Position) or cf.UpVector.Y < 0.6) and not info.out then
			if info.bot then
				removeBot(info)
			end
			if not info.seat.Occupant then
				info.model:PivotTo(info.home)
				info.base.AssemblyLinearVelocity = Vector3.zero
				info.base.AssemblyAngularVelocity = Vector3.zero
			end
		end
		if info.bot then
			table.insert(bots, info)
		elseif not info.seat.Occupant then
			table.insert(free, info)
		end
	end
	-- bots only come and go between battles
	if phase == "Open" or phase == "Countdown" then
		local want = math.max(0, TOTAL_DRIVERS - humans)
		-- keep one car free so a new player can always jump in
		while #bots > want do
			removeBot(table.remove(bots, math.random(#bots)))
		end
		if #free == 0 and #bots > 0 then
			removeBot(table.remove(bots, math.random(#bots)))
		end
		while #bots < want and #free > 1 do
			local info = table.remove(free, math.random(#free))
			seatBot(info)
			table.insert(bots, info)
		end
	end
	task.wait(1.5)
end
