-- Park visitors: NPCs that stroll around the paths, stop to watch rides,
-- buy snacks at the stalls, eat them, and put their trash in the bins.
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Foods = require(ServerStorage:WaitForChild("Foods"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))

local VISITORS = 16
local WALK_SPEED = { 6, 9 }

-- Points of interest along the paths (y is filled in at ground level).
local SPOTS = {
	-- entrance avenue
	Vector3.new(0, 0, -125), Vector3.new(4, 0, -105), Vector3.new(-4, 0, -85), Vector3.new(3, 0, -72),
	-- plaza around the fountain
	Vector3.new(16, 0, -40), Vector3.new(-16, 0, -40), Vector3.new(11, 0, -52), Vector3.new(-11, 0, -52),
	Vector3.new(11, 0, -28), Vector3.new(-11, 0, -28), Vector3.new(0, 0, -22), Vector3.new(0, 0, -58),
	-- cross path and ride fronts
	Vector3.new(-70, 0, -10), Vector3.new(-45, 0, -10), Vector3.new(-25, 0, -10), Vector3.new(25, 0, -10),
	Vector3.new(45, 0, -10), Vector3.new(70, 0, -10), Vector3.new(-66, 0, 10), Vector3.new(70, 0, 18),
	-- around the bumper car arena
	Vector3.new(-50, 0, 20), Vector3.new(-50, 0, 55), Vector3.new(-50, 0, 82), Vector3.new(50, 0, 20),
	Vector3.new(50, 0, 55), Vector3.new(50, 0, 82), Vector3.new(0, 0, 88), Vector3.new(-25, 0, 90), Vector3.new(25, 0, 90),
	-- carousel
	Vector3.new(-40, 0, -90), Vector3.new(-58, 0, -86),
}

-- Spots where it's nice to stand and watch a ride for a bit.
local WATCH = {
	{ at = Vector3.new(-66, 0, 12), look = Vector3.new(-90, 40, 0) },
	{ at = Vector3.new(70, 0, 18), look = Vector3.new(90, 50, 0) },
	{ at = Vector3.new(0, 0, 12), look = Vector3.new(0, 2, 45) },
	{ at = Vector3.new(-58, 0, -84), look = Vector3.new(-82, 5, -90) },
	{ at = Vector3.new(0, 0, 90), look = Vector3.new(0, 25, 140) },
	{ at = Vector3.new(14, 0, -38), look = Vector3.new(0, 5, -40) },
}

local folder = Instance.new("Folder")
folder.Name = "Visitors"
folder.Parent = workspace.Park

local rng = Random.new()

local function ground(p)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(Vector3.new(p.X, 60, p.Z), Vector3.new(0, -120, 0), params)
	return Vector3.new(p.X, hit and hit.Position.Y or 0, p.Z)
end

local function jitter(p, r)
	return p + Vector3.new(rng:NextNumber(-r, r), 0, rng:NextNumber(-r, r))
end

local function walkTo(hum, root, target)
	local path = PathfindingService:CreatePath({
		AgentRadius = 1.6,
		AgentHeight = 5,
		AgentCanJump = false,
		WaypointSpacing = 6,
		Costs = { Water = math.huge },
	})
	local ok = pcall(path.ComputeAsync, path, root.Position, target)
	local points
	if ok and path.Status == Enum.PathStatus.Success then
		points = {}
		for _, w in path:GetWaypoints() do
			table.insert(points, w.Position)
		end
	else
		points = { target }
	end
	for _, p in points do
		if not hum.Parent or hum.Health <= 0 then
			return false
		end
		hum:MoveTo(p)
		local start = os.clock()
		while (root.Position * Vector3.new(1, 0, 1) - p * Vector3.new(1, 0, 1)).Magnitude > 2.2 do
			if os.clock() - start > 6 then
				return false -- stuck; pick something else
			end
			task.wait(0.15)
		end
	end
	return true
end

local function face(root, point)
	local flat = Vector3.new(point.X, root.Position.Y, point.Z)
	if (flat - root.Position).Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
end

local function nearestTagged(tag, from)
	local best, bestD
	for _, obj in CollectionService:GetTagged(tag) do
		local pos = obj:IsA("Model") and obj:GetPivot().Position or obj.Position
		local d = (pos - from).Magnitude
		if not bestD or d < bestD then
			best, bestD = obj, d
		end
	end
	return best
end

local function holding(model)
	return model:FindFirstChildOfClass("Tool")
end

---------------------------------------------------------------- activities
local function stroll(npc)
	walkTo(npc.hum, npc.root, ground(jitter(SPOTS[rng:NextInteger(1, #SPOTS)], 3)))
	task.wait(rng:NextNumber(1, 4))
end

local function watchRide(npc)
	local w = WATCH[rng:NextInteger(1, #WATCH)]
	if walkTo(npc.hum, npc.root, ground(jitter(w.at, 5))) then
		face(npc.root, w.look)
		task.wait(rng:NextNumber(6, 14))
	end
end

local function buySnack(npc)
	local stalls = CollectionService:GetTagged("StallFront")
	if #stalls == 0 or holding(npc.model) then
		return
	end
	local front = stalls[rng:NextInteger(1, #stalls)]
	if not walkTo(npc.hum, npc.root, ground(jitter(front.Position, 1.5))) then
		return
	end
	local vendorRef = front:FindFirstChild("Vendor")
	face(npc.root, vendorRef and vendorRef.Value and vendorRef.Value:GetPivot().Position or front.Position + front.CFrame.LookVector * 5)
	task.wait(1.5)
	if vendorRef and vendorRef.Value and vendorRef.Value:FindFirstChild("Wave") then
		vendorRef.Value.Wave:Fire()
	end
	local items = string.split(front:GetAttribute("Items"), ",")
	local tool = Foods.makeFood(items[rng:NextInteger(1, #items)])
	tool.Parent = npc.model -- NPCs equip by parenting to the character
	task.wait(1)
end

local function eatAndBin(npc)
	local tool = holding(npc.model)
	if not tool then
		return
	end
	-- eat while wandering a little
	while tool and tool.Parent and tool:GetAttribute("Food") do
		task.wait(rng:NextNumber(2, 4))
		Foods.bite(npc.model, tool)
		tool = holding(npc.model)
	end
	-- then find a trash can
	local bin = nearestTagged("TrashBin", npc.root.Position)
	if bin then
		local pos = bin:GetPivot().Position
		local dir = (npc.root.Position - pos) * Vector3.new(1, 0, 1)
		dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, 1)
		walkTo(npc.hum, npc.root, ground(pos + dir * 3))
		face(npc.root, pos)
		task.wait(0.6)
	end
	local leftover = holding(npc.model)
	if leftover then
		leftover:Destroy()
	end
	task.wait(1)
end

---------------------------------------------------------------- riding
-- Visitors queue at a ride, hop on while it's boarding, ride a full cycle,
-- then walk off. Each ride caps how many seats NPCs may take so there is
-- always room for players.
local Players = game:GetService("Players")
local RIDES = {
	{ name = "RollerCoaster", queue = Vector3.new(-2, 3.5, 104), exit = Vector3.new(-2, 0, 89), max = 4 },
	{ name = "FerrisWheel", queue = Vector3.new(-76, 1, 3), exit = Vector3.new(-68, 0, 6), max = 6, lowest = true },
	{ name = "DropTower", queue = Vector3.new(76, 0, 6), exit = Vector3.new(74, 0, 10), max = 3 },
	{ name = "Carousel", queue = Vector3.new(-62, 0, -88), exit = Vector3.new(-58, 0, -84), max = 6 },
}
for _, r in RIDES do
	r.model = workspace.Rides:FindFirstChild(r.name)
	r.seats = {}
	r.riders = 0
	if r.model then
		for _, s in CollectionService:GetTagged("RideSeat") do
			if s:IsA("Seat") and s:IsDescendantOf(r.model) then
				table.insert(r.seats, s)
			end
		end
	end
end

local function freeSeat(r, from)
	local free, best, bestScore = 0, nil, nil
	for _, s in r.seats do
		if not s.Occupant and not s:GetAttribute("Locked") then
			free += 1
			local score = r.lowest and s.Position.Y or (s.Position - from).Magnitude
			if not bestScore or score < bestScore then
				best, bestScore = s, score
			end
		end
	end
	-- leave at least two seats for real players
	if free <= 2 then
		return nil
	end
	return best
end

local function waitUntil(fn, timeout)
	local t = 0
	while not fn() do
		t += task.wait(0.5)
		if t > timeout then
			return false
		end
	end
	return true
end

local function goRide(npc)
	local options = {}
	for _, r in RIDES do
		if r.model and #r.seats > 0 and r.riders < r.max then
			table.insert(options, r)
		end
	end
	if #options == 0 or holding(npc.model) then
		return
	end
	local r = options[rng:NextInteger(1, #options)]
	r.riders += 1
	local ok = pcall(function()
		if not walkTo(npc.hum, npc.root, jitter(r.queue, 1.5)) then
			return
		end
		-- wait in line for the next boarding window
		local seat
		waitUntil(function()
			seat = freeSeat(r, npc.root.Position)
			return seat ~= nil
		end, 60)
		if not seat or not npc.model.Parent then
			return
		end
		seat:Sit(npc.hum)
		task.wait(0.5)
		if npc.hum.SeatPart ~= seat then
			return
		end
		-- ride: wait for it to start (locked) and then finish (unlocked)
		waitUntil(function()
			return seat:GetAttribute("Locked") == true
		end, 40)
		waitUntil(function()
			return not seat:GetAttribute("Locked")
		end, 120)
		task.wait(rng:NextNumber(0.5, 2))
		npc.hum.Sit = false
		task.wait(0.4)
		if not walkTo(npc.hum, npc.root, jitter(r.exit, 2)) then
			npc.model:PivotTo(CFrame.new(r.exit + Vector3.new(0, npc.hum.HipHeight + 1.2, 0)))
		end
	end)
	r.riders -= 1
	if npc.hum.SeatPart then
		npc.hum.Sit = false
	end
	if not ok then
		task.wait(1)
	end
end

local function life(npc)
	while npc.model.Parent do
		if npc.hum.SeatPart then
			-- sat down on a bench (or bumped into a ride seat) on the way:
			-- rest a bit, then get up once it's safe
			local seat = npc.hum.SeatPart
			task.wait(rng:NextNumber(6, 15))
			waitUntil(function()
				return not seat:GetAttribute("Locked")
			end, 120)
			npc.hum.Sit = false
			npc.hum.Jump = true
			task.wait(0.6)
		elseif holding(npc.model) then
			eatAndBin(npc)
		else
			local r = rng:NextNumber()
			if r < 0.18 then
				buySnack(npc)
			elseif r < 0.45 then
				goRide(npc)
			elseif r < 0.62 then
				watchRide(npc)
			else
				stroll(npc)
			end
		end
	end
end

---------------------------------------------------------------- spawn
-- wait for the stalls so visitors have somewhere to buy from
task.wait(2)
for i = 1, VISITORS do
	local model, hum = ParkNPC.make({ rng = Random.new(i * 7919 + os.time() % 1000) })
	if model then
		local start = ground(jitter(SPOTS[rng:NextInteger(1, #SPOTS)], 3))
		model:PivotTo(CFrame.new(start + Vector3.new(0, hum.HipHeight + 1.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
		hum.WalkSpeed = rng:NextNumber(WALK_SPEED[1], WALK_SPEED[2])
		model.Parent = folder
		local root = model.HumanoidRootPart
		pcall(root.SetNetworkOwner, root, nil)
		ParkNPC.animate(model)
		local npc = { model = model, hum = hum, root = root }
		-- give some of them a snack right away so the park looks lively
		if i % 4 == 0 then
			local kinds = { "HotDog", "CottonCandy", "Popcorn", "IceCream", "Lollipop" }
			Foods.makeFood(kinds[rng:NextInteger(1, #kinds)]).Parent = model
		end
		task.spawn(life, npc)
		task.wait(0.2)
	end
end
