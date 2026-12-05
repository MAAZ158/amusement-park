-- Thrilltopia Café server: staff (cashiers, cooks, waiters), counter + table ordering.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local CS = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")

local Foods = require(SS:WaitForChild("Foods"))
local ParkNPC = require(SS:WaitForChild("ParkNPC"))
local ParkMoney = require(SS:WaitForChild("ParkMoney"))
local Menu = require(RS:WaitForChild("CafeMenu"))

local cafe = workspace:WaitForChild("Park"):WaitForChild("Cafe")
local markers = cafe:WaitForChild("Markers")

RS:SetAttribute("CafeFree", ParkMoney.FREE and true or false)
local remote = Instance.new("RemoteEvent")
remote.Name = "CafeRemote"
remote.Parent = RS

local tell = ParkMoney.tell
local MAX_HELD = 3
local MAX_PENDING = 3

---------------------------------------------------------------- helpers
local function heldItems(player)
	local n = 0
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		if container then
			for _, t in container:GetChildren() do
				if t:IsA("Tool") and (t:GetAttribute("Food") or t:GetAttribute("Trash")) then
					n += 1
				end
			end
		end
	end
	return n
end

local function hookFood(tool, player)
	tool.Activated:Connect(function()
		local character = tool.Parent
		if not character or not character:FindFirstChildOfClass("Humanoid") then
			return
		end
		local kind = tool:GetAttribute("Food")
		if Foods.bite(character, tool) == "finished" then
			tell(player, ("😋 %s Now throw the trash in a trash can."):format(Foods.Menu[kind].eat))
		end
	end)
end

local function give(player, key)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	local tool = Foods.makeFood(key)
	hookFood(tool, player)
	tool.Parent = player.Backpack
	hum:EquipTool(tool)
	return true
end

local function status(player, text)
	if player and player.Parent then
		remote:FireClient(player, "Status", { text = text })
	end
end

---------------------------------------------------------------- staff
local staffFolder = Instance.new("Folder")
staffFolder.Name = "Staff"
staffFolder.Parent = cafe

local function attach(model, base, name, size, color, cf, shape, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.CFrame = base.CFrame * cf
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = p
	w.Parent = p
	p.Parent = model
	return p
end

local function dress(model, role)
	local head = model:FindFirstChild("Head")
	local torso = model:FindFirstChild("UpperTorso")
	local white = Color3.new(1, 1, 1)
	if role == "cook" then
		attach(model, head, "ChefHat", Vector3.new(0.9, 1.15, 1.15), white, CFrame.new(0, head.Size.Y * 0.65, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		attach(model, head, "ChefPuff", Vector3.new(1.4, 0.9, 1.4), white, CFrame.new(0, head.Size.Y * 1.05, 0), Enum.PartType.Ball)
		attach(model, torso, "Apron", Vector3.new(1.9, 1.7, 0.12), Color3.fromRGB(240, 100, 90), CFrame.new(0, -0.15, -0.62))
	elseif role == "cashier" then
		attach(model, head, "Visor", Vector3.new(1.3, 0.2, 1.3), Color3.fromRGB(46, 170, 170), CFrame.new(0, head.Size.Y * 0.38, -0.2), Enum.PartType.Cylinder)
		attach(model, head, "VisorBrim", Vector3.new(1.2, 0.08, 0.7), Color3.fromRGB(46, 170, 170), CFrame.new(0, head.Size.Y * 0.38, -0.85))
		attach(model, torso, "NameTag", Vector3.new(0.5, 0.3, 0.1), white, CFrame.new(0.5, 0.45, -0.62))
	else -- waiter
		attach(model, torso, "Vest", Vector3.new(1.95, 1.5, 0.12), Color3.fromRGB(30, 36, 56), CFrame.new(0, -0.2, -0.62))
		attach(model, torso, "BowTie", Vector3.new(0.7, 0.28, 0.12), Color3.fromRGB(230, 50, 70), CFrame.new(0, 0.78, -0.64))
		attach(model, head, "WaiterHat", Vector3.new(0.9, 0.35, 1.1), Color3.fromRGB(30, 36, 56), CFrame.new(0, head.Size.Y * 0.6, 0), Enum.PartType.Cylinder)
	end
end

local function spawnStaff(name, role, shirt, markerPart, seed)
	local model, hum = ParkNPC.make({
		name = name,
		shirt = shirt,
		pants = role == "cook" and Color3.fromRGB(60, 60, 72) or Color3.fromRGB(35, 38, 52),
		hair = role ~= "cook",
		rng = Random.new(seed),
	})
	if not model then
		return nil
	end
	dress(model, role)
	local pos = markerPart.Position
	local look = markerPart.CFrame.LookVector
	model.Parent = staffFolder
	model:PivotTo(CFrame.lookAt(Vector3.new(pos.X, 3.7, pos.Z), Vector3.new(pos.X + look.X, 3.7, pos.Z + look.Z)))
	local root = model.HumanoidRootPart
	hum.WalkSpeed = role == "waiter" and 15 or 11
	local tracks = ParkNPC.animate(model)
	if role == "cashier" then
		root.Anchored = true
	else
		root:SetNetworkOwner(nil)
	end
	return { model = model, hum = hum, root = root, tracks = tracks, home = markerPart, name = name }
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function walkTo(npc, target, timeout)
	local hum, root = npc.hum, npc.root
	target = Vector3.new(target.X, 0.6, target.Z)
	local ok, path = pcall(function()
		local p = PathfindingService:CreatePath({ AgentRadius = 1.3, AgentHeight = 5, AgentCanJump = false })
		p:ComputeAsync(root.Position, target)
		return p
	end)
	if ok and path.Status == Enum.PathStatus.Success then
		for _, wp in path:GetWaypoints() do
			hum:MoveTo(wp.Position)
			local t0 = os.clock()
			while (flat(root.Position) - flat(wp.Position)).Magnitude > 2.2 and os.clock() - t0 < (timeout or 3) do
				task.wait(0.1)
			end
		end
	else
		hum:MoveTo(target)
		local t0 = os.clock()
		while (flat(root.Position) - flat(target)).Magnitude > 2.5 and os.clock() - t0 < 6 do
			task.wait(0.1)
		end
	end
	if (flat(root.Position) - flat(target)).Magnitude > 7 then
		root.CFrame = CFrame.new(target.X, 3.7, target.Z) -- stuck: hop there
	end
end

local function face(npc, lookDir)
	local p = npc.root.Position
	npc.root.CFrame = CFrame.lookAt(p, p + Vector3.new(lookDir.X, 0, lookDir.Z))
end

local cashiers, cooks, waiters = {}, {}, {}
local CASHIER_NAMES = { "Cashier Amy", "Cashier Ben", "Cashier Cleo", "Cashier Dev" }
local COOK_NAMES = { "Chef Gino", "Chef Mei", "Chef Bruno" }
local WAITER_NAMES = { "Waiter Alex", "Waiter Bella", "Waiter Carlos", "Waiter Daisy" }
local SHIRT_CASH = { Color3.fromRGB(240, 100, 90), Color3.fromRGB(46, 170, 170), Color3.fromRGB(255, 190, 60), Color3.fromRGB(170, 120, 240) }

for i = 1, 4 do
	local c = spawnStaff(CASHIER_NAMES[i], "cashier", SHIRT_CASH[i], markers["Cashier" .. i], 100 + i)
	if c then
		cashiers[i] = c
	end
end
local cookSpots = { "Cook1", "Cook2", "Cook3" }
for i = 1, 3 do
	local c = spawnStaff(COOK_NAMES[i], "cook", Color3.fromRGB(248, 248, 248), markers[cookSpots[i]], 200 + i)
	if c then
		table.insert(cooks, c)
	end
end
local waiterHomes = { "WaiterIdle1", "WaiterIdle2", "WaiterIdle3", "WaiterIdle4" }
for i = 1, 4 do
	local w = spawnStaff(WAITER_NAMES[i], "waiter", Color3.fromRGB(250, 250, 250), markers[waiterHomes[i]], 300 + i)
	if w then
		w.side = (i <= 2) and "L" or "R"
		table.insert(waiters, w)
	end
end

-- NPC visitors queue at the counter like at the park stalls
local front = markers:FindFirstChild("StallFront")
if front then
	if cashiers[2] then
		local ref = Instance.new("ObjectValue")
		ref.Name = "Vendor"
		ref.Value = cashiers[2].model
		ref.Parent = front
	end
	CS:AddTag(front, "StallFront")
end

---------------------------------------------------------------- cooks keep busy
local COOK_POINTS = {}
for _, n in { "Cook1", "Cook2", "Cook3", "CookStove2", "CookStove3", "CookPrep1", "CookPrep2" } do
	table.insert(COOK_POINTS, markers[n])
end
for i, cook in cooks do
	task.spawn(function()
		task.wait(i * 1.3)
		while cook.model.Parent do
			local spot = COOK_POINTS[math.random(#COOK_POINTS)]
			walkTo(cook, spot.Position)
			face(cook, spot.CFrame.LookVector)
			cook.tracks.hold:Play(0.2)
			task.wait(math.random(50, 90) / 10)
			cook.tracks.hold:Stop(0.2)
			task.wait(math.random(10, 30) / 10)
		end
	end)
end

---------------------------------------------------------------- tables
local tableParts, servePoints = {}, {}
for _, p in CS:GetTagged("CafeTable") do
	tableParts[p:GetAttribute("TableId")] = p
end
for _, p in CS:GetTagged("CafeServe") do
	servePoints[p:GetAttribute("TableId")] = p
end

local function openMenu(player, info)
	remote:FireClient(player, "Open", info)
end

for _, op in CS:GetTagged("CafeOrderPoint") do
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Order"
	pp.ObjectText = "Cashier"
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.MaxActivationDistance = 9
	pp.RequiresLineOfSight = false
	pp.Parent = op
	local station = op:GetAttribute("Station")
	pp.Triggered:Connect(function(player)
		openMenu(player, { mode = "counter", station = station, pos = op.Position, label = "Counter • the cashier hands it over" })
	end)
end

local TABLE_NAMES = { H = "Table", B = "Booth", W = "Window bar", P = "Patio table", L = "Lounge" }
for id, top in tableParts do
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Order here"
	pp.ObjectText = (TABLE_NAMES[id:sub(1, 1)] or "Table") .. " " .. id:sub(2)
	pp.KeyboardKeyCode = Enum.KeyCode.F
	pp.MaxActivationDistance = 8
	pp.RequiresLineOfSight = false
	pp.Parent = top
	pp.Triggered:Connect(function(player)
		openMenu(player, { mode = "table", tableId = id, pos = top.Position, label = pp.ObjectText .. " • a waiter brings it to you" })
	end)
end

---------------------------------------------------------------- waiters
local jobs = {}
local pending = {} -- [player] = count

local function finishJob(job, refund)
	pending[job.player] = math.max(0, (pending[job.player] or 1) - 1)
	if refund and not ParkMoney.FREE then
		local coins = ParkMoney.coins(job.player)
		if coins then
			coins.Value += Menu.Items[job.key].price
		end
	end
end

local function serveJob(w, job)
	local player = job.player
	local item = Menu.Items[job.key]
	local side = w.side
	local passIn = markers[side == "L" and "PassIn" or "PassInR"]
	local pickup = markers[side == "L" and "PickupL" or "PickupR"]
	status(player, ("👩‍🍳 Cooking your %s…"):format(item.name))
	local cook = cooks[math.random(#cooks)]
	if cook then
		cook.tracks.wave:Play(0.1)
	end
	task.wait(math.random(25, 45) / 10)
	if not player.Parent then
		finishJob(job)
		return
	end
	walkTo(w, passIn.Position)
	walkTo(w, pickup.Position)
	face(w, pickup.CFrame.LookVector)
	local food = Foods.makeFood(job.key)
	food.Parent = w.model
	w.hum:EquipTool(food)
	task.wait(0.6)
	status(player, ("🚶 %s is bringing your %s!"):format(w.name, item.name))
	walkTo(w, passIn.Position)
	local sp = servePoints[job.tableId]
	local top = tableParts[job.tableId]
	if sp then
		walkTo(w, sp.Position)
	end
	if top then
		face(w, top.Position - w.root.Position)
	end
	-- is the guest still around? (follow them if they moved inside the café)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and sp and (flat(root.Position) - flat(sp.Position)).Magnitude > 14 and (flat(root.Position) - flat(cafe.Floor.PatioDeck.Position)).Magnitude < 60 then
		walkTo(w, root.Position + (w.root.Position - root.Position).Unit * 3)
		face(w, root.Position - w.root.Position)
	end
	root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	w.tracks.wave:Play(0.1)
	task.wait(0.7)
	local delivered = false
	if root and (root.Position - w.root.Position).Magnitude < 22 then
		if heldItems(player) < MAX_HELD then
			delivered = give(player, job.key)
		else
			tell(player, "🛑 Your hands are full! Eat something or use a trash can first.")
		end
	else
		tell(player, "🚫 We couldn't find you, so your order was cancelled.")
	end
	food:Destroy()
	if delivered then
		tell(player, ("🍴 %s: \"Order up! Enjoy your %s!\""):format(w.name, item.name))
		status(player, ("✅ %s delivered — enjoy!"):format(item.name))
	end
	finishJob(job, not delivered)
	-- back to the waiting spot
	walkTo(w, passIn.Position)
	walkTo(w, w.home.Position)
	face(w, w.home.CFrame.LookVector)
end

for _, w in waiters do
	task.spawn(function()
		while w.model.Parent do
			local job
			for i, j in jobs do
				if not j.taken then
					j.taken = true
					job = j
					table.remove(jobs, i)
					break
				end
			end
			if job then
				local ok, err = pcall(serveJob, w, job)
				if not ok then
					warn("Café waiter error:", err)
					finishJob(job, true)
					for _, c in w.model:GetChildren() do
						if c:IsA("Tool") then
							c:Destroy()
						end
					end
				end
			else
				task.wait(0.4)
			end
		end
	end)
end

---------------------------------------------------------------- ordering
local lastOrder = {}
local function charge(player, item)
	if ParkMoney.FREE then
		return true
	end
	local coins = ParkMoney.coins(player)
	if not coins or coins.Value < item.price then
		tell(player, ("💰 Not enough coins (need %d)."):format(item.price))
		return false
	end
	coins.Value -= item.price
	return true
end

remote.OnServerEvent:Connect(function(player, action, data)
	if action ~= "Order" or typeof(data) ~= "table" then
		return
	end
	local item = type(data.key) == "string" and Menu.Items[data.key]
	if not item or not Foods.Menu[data.key] then
		return
	end
	local now = os.clock()
	if lastOrder[player] and now - lastOrder[player] < 0.7 then
		return
	end
	lastOrder[player] = now
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return
	end

	if type(data.station) == "number" then
		local op = markers:FindFirstChild("OrderPoint" .. math.floor(data.station))
		if not op or (root.Position - op.Position).Magnitude > 22 then
			return
		end
		if heldItems(player) >= MAX_HELD then
			tell(player, "🛑 Your hands are full! Eat something or use a trash can first.")
			return
		end
		if not charge(player, item) then
			return
		end
		local cashier = cashiers[math.floor(data.station)]
		if cashier then
			cashier.tracks.wave:Play(0.1)
		end
		task.delay(0.8, function()
			if give(player, data.key) then
				tell(player, ("🍴 %s Enjoy your %s!"):format(cashier and (cashier.name .. ":") or "", item.name))
				status(player, ("✅ %s — enjoy!"):format(item.name))
			end
		end)
	elseif type(data.tableId) == "string" then
		local top = tableParts[data.tableId]
		if not top or (root.Position - top.Position).Magnitude > 20 then
			return
		end
		if (pending[player] or 0) >= MAX_PENDING then
			tell(player, "⏳ Hang on — the waiters are still busy with your other orders!")
			return
		end
		if not charge(player, item) then
			return
		end
		pending[player] = (pending[player] or 0) + 1
		table.insert(jobs, { player = player, key = data.key, tableId = data.tableId })
		status(player, ("🧾 Order received: %s"):format(item.name))
	end
end)

Players.PlayerRemoving:Connect(function(p)
	lastOrder[p] = nil
	pending[p] = nil
end)
