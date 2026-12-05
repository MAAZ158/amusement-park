-- Food stalls, coins and trash cans.
--  * Coins live in ParkMoney (everyone starts with 200). Binning trash earns a little.
--  * Each stall has an NPC vendor; walk up and buy food with the prompt.
--  * Click while holding food to take a bite (3 bites). What's left is trash.
--  * Trash cans around the park take your trash (and any food you don't want).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Foods = require(ServerStorage:WaitForChild("Foods"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))

local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))

local TRASH_REWARD = 2
local MAX_HELD_FOOD = 3

local tell = ParkMoney.tell
local coinsOf = ParkMoney.coins

---------------------------------------------------------------- coins
Players.PlayerAdded:Connect(ParkMoney.setup)
for _, p in Players:GetPlayers() do
	ParkMoney.setup(p)
end

---------------------------------------------------------------- eating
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

local function heldItems(player)
	local list = {}
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		if container then
			for _, t in container:GetChildren() do
				if t:IsA("Tool") and (t:GetAttribute("Food") or t:GetAttribute("Trash")) then
					table.insert(list, t)
				end
			end
		end
	end
	return list
end

---------------------------------------------------------------- stalls + vendors
local STALLS = {
	["POPCORN"] = { vendor = "Popcorn Pete", items = { "Popcorn" }, shirt = Color3.fromRGB(225, 40, 50) },
	["ICE CREAM"] = { vendor = "Scoops Sally", items = { "IceCream" }, shirt = Color3.fromRGB(120, 200, 255) },
	["COTTON CANDY"] = { vendor = "Candy Cassie", items = { "CottonCandy", "Lollipop" }, shirt = Color3.fromRGB(255, 140, 200) },
	["HOT DOGS"] = { vendor = "Hot Dog Harry", items = { "HotDog" }, shirt = Color3.fromRGB(255, 190, 40) },
}
local KEYS = { Enum.KeyCode.E, Enum.KeyCode.F }

local vendorFolder = Instance.new("Folder")
vendorFolder.Name = "Vendors"
vendorFolder.Parent = workspace.Park

local function stallText(stall)
	for _, d in stall.Sign:GetDescendants() do
		if d:IsA("TextLabel") then
			return d.Text
		end
	end
	return ""
end

local function addVendor(stall, info)
	local counter = stall.Counter
	local look = counter.CFrame.LookVector -- points out toward customers
	local model, hum = ParkNPC.make({
		name = info.vendor,
		shirt = info.shirt,
		pants = Color3.fromRGB(45, 45, 55),
		hair = false,
		rng = Random.new(#info.vendor * 31),
	})
	if not model then
		return nil
	end
	local root = model.HumanoidRootPart
	-- white chef hat + apron
	local head = model.Head
	local hat = Instance.new("Part")
	hat.Name = "ChefHat"
	hat.Shape = Enum.PartType.Cylinder
	hat.Size = Vector3.new(0.9, 1.15, 1.15)
	hat.Color = Color3.new(1, 1, 1)
	hat.Material = Enum.Material.SmoothPlastic
	hat.CFrame = head.CFrame * CFrame.new(0, head.Size.Y * 0.65, 0) * CFrame.Angles(0, 0, math.rad(90))
	local band = hat:Clone()
	band.Name = "HatBand"
	band.Size = Vector3.new(0.25, 1.2, 1.2)
	band.Color = info.shirt
	band.CFrame = head.CFrame * CFrame.new(0, head.Size.Y * 0.3, 0) * CFrame.Angles(0, 0, math.rad(90))
	local torso = model.UpperTorso
	local apron = Instance.new("Part")
	apron.Name = "Apron"
	apron.Size = Vector3.new(torso.Size.X * 0.8, torso.Size.Y * 0.9, 0.1)
	apron.Color = Color3.new(1, 1, 1)
	apron.Material = Enum.Material.Fabric
	apron.CFrame = torso.CFrame * CFrame.new(0, -0.1, -torso.Size.Z / 2 - 0.03)
	for _, p in { { hat, head }, { band, head }, { apron, torso } } do
		local part, to = p[1], p[2]
		part.CanCollide = false
		part.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = to
		w.Part1 = part
		w.Parent = part
		part.Parent = model
	end

	local standAt = counter.Position - look * 2.4
	standAt = Vector3.new(standAt.X, hum.HipHeight + root.Size.Y / 2, standAt.Z)
	model:PivotTo(CFrame.lookAt(standAt, standAt + look))
	root.Anchored = true
	model.Parent = vendorFolder
	local tracks = ParkNPC.animate(model)

	local waveEvent = Instance.new("BindableEvent")
	waveEvent.Name = "Wave"
	waveEvent.Parent = model
	waveEvent.Event:Connect(function()
		tracks.wave:Play(0.1)
	end)
	return model, tracks
end

local function setupStall(stall)
	local info = STALLS[(stallText(stall):gsub("^[^%a]+", ""))]
	if not info then
		return
	end
	local vendor, tracks = addVendor(stall, info)
	local counter = stall.Counter

	-- a spot in front of the counter where NPC visitors queue up
	local front = Instance.new("Part")
	front.Name = "StallFront"
	front.Anchored = true
	front.CanCollide = false
	front.CanQuery = false
	front.CanTouch = false
	front.Transparency = 1
	front.Size = Vector3.new(1, 1, 1)
	front.CFrame = CFrame.lookAt(counter.Position + counter.CFrame.LookVector * 4, counter.Position)
	front:SetAttribute("Items", table.concat(info.items, ","))
	front.Parent = stall
	if vendor then
		local ref = Instance.new("ObjectValue")
		ref.Name = "Vendor"
		ref.Value = vendor
		ref.Parent = front
	end
	CollectionService:AddTag(front, "StallFront")

	for i, kind in info.items do
		local food = Foods.Menu[kind]
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "Buy" .. kind
		prompt.ActionText = (ParkMoney.FREE and "Get %s" or "Buy %s"):format(food.name)
		prompt.ObjectText = ParkMoney.FREE and "FREE" or ("💰 %d coins"):format(food.price)
		prompt.KeyboardKeyCode = KEYS[i] or Enum.KeyCode.E
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, (i - 1) * -72)
		prompt.Parent = counter
		prompt.Triggered:Connect(function(player)
			local character = player.Character
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			local coins = coinsOf(player)
			if not hum or hum.Health <= 0 or (not coins and not ParkMoney.FREE) then
				return
			end
			if #heldItems(player) >= MAX_HELD_FOOD then
				tell(player, "🛑 Your hands are full! Eat something or use a trash can first.")
				return
			end
			if not ParkMoney.FREE and coins.Value < food.price then
				tell(player, ("💰 Not enough coins (need %d). Go on a ride to earn more!"):format(food.price))
				return
			end
			if not ParkMoney.FREE then
				coins.Value -= food.price
			end
			local tool = Foods.makeFood(kind)
			hookFood(tool, player)
			tool.Parent = player.Backpack
			hum:EquipTool(tool)
			if tracks then
				tracks.wave:Play(0.1)
			end
			tell(player, ("%s Enjoy your %s! Click to take a bite."):format("🍴", food.name))
		end)
	end
end

for _, child in workspace.Park.Decor:GetChildren() do
	if child.Name == "Stall" then
		task.spawn(setupStall, child)
	end
end

---------------------------------------------------------------- trash cans
local BIN_SPOTS = {
	Vector3.new(7, 0, -100), Vector3.new(-7, 0, -118),
	Vector3.new(-24, 0, -67), Vector3.new(24, 0, -67),
	Vector3.new(-26, 0, -20), Vector3.new(26, 0, -20),
	Vector3.new(-45, 0, -16), Vector3.new(70, 0, -16),
	Vector3.new(-57, 0, 40), Vector3.new(57, 0, 40),
	Vector3.new(-25, 0, 96), Vector3.new(25, 0, 96),
	Vector3.new(-68, 0, 9), Vector3.new(72, 0, 12),
	Vector3.new(-52, 0, -96),
	Vector3.new(64, 0, -96), Vector3.new(64, 0, -50), Vector3.new(84, 0, -82), Vector3.new(84, 0, -64),
}

local binFolder = Instance.new("Folder")
binFolder.Name = "TrashCans"
binFolder.Parent = workspace.Park.Decor

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.FilterDescendantsInstances = { workspace.Terrain }

local function freeSpot(pos)
	for r = 0, 8, 2 do
		for a = 0, 7 do
			local p = pos + Vector3.new(math.cos(a * math.pi / 4) * r, 0, math.sin(a * math.pi / 4) * r)
			local hits = workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 2, 0)), Vector3.new(3.5, 3.5, 3.5), overlapParams)
			if #hits == 0 then
				return p
			end
			if r == 0 then
				break
			end
		end
	end
	return pos
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	return p
end

local BIN_GREEN = Color3.fromRGB(40, 140, 80)
local function makeBin(pos, index)
	local model = Instance.new("Model")
	model.Name = "TrashCan" .. index
	local up = CFrame.Angles(0, 0, math.rad(90))
	local base = CFrame.new(pos)
	local body = part({ Name = "Body", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 2.4, 2.4),
		CFrame = base * CFrame.new(0, 1.7, 0) * up, Color = BIN_GREEN, Material = Enum.Material.Metal, Parent = model })
	part({ Name = "Band", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2.5, 2.5),
		CFrame = base * CFrame.new(0, 0.6, 0) * up, Color = Color3.fromRGB(30, 100, 60), Material = Enum.Material.Metal, Parent = model })
	part({ Name = "Rim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2.6, 2.6),
		CFrame = base * CFrame.new(0, 3.45, 0) * up, Color = Color3.fromRGB(30, 100, 60), Material = Enum.Material.Metal, Parent = model })
	part({ Name = "Lid", Shape = Enum.PartType.Ball, Size = Vector3.new(2.5, 1.2, 2.5),
		CFrame = base * CFrame.new(0, 3.6, 0), Color = BIN_GREEN, Material = Enum.Material.Metal, Parent = model })
	part({ Name = "Knob", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5),
		CFrame = base * CFrame.new(0, 4.25, 0), Color = Color3.fromRGB(240, 200, 60), Material = Enum.Material.Metal, Parent = model })
	local label = part({ Name = "Label", Size = Vector3.new(1.4, 1.1, 0.1), CanCollide = false,
		CFrame = base * CFrame.new(0, 2.1, -1.2), Color = Color3.new(1, 1, 1), Transparency = 1, Parent = model })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.PixelsPerStud = 60
		gui.LightInfluence = 1
		gui.Parent = label
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "♻️"
		t.TextScaled = true
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Parent = gui
	end
	model.PrimaryPart = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Throw away"
	prompt.ObjectText = "Trash Can"
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(function(player)
		local items = heldItems(player)
		-- trash first (held one first), then food you're holding
		local choice
		for _, t in items do
			if t:GetAttribute("Trash") and (not choice or t.Parent == player.Character) then
				choice = t
			end
		end
		if not choice then
			for _, t in items do
				if t.Parent == player.Character then
					choice = t
				end
			end
		end
		if not choice then
			tell(player, "🗑️ Nothing to throw away.")
			return
		end
		local wasTrash = choice:GetAttribute("Trash") ~= nil
		local name = choice.Name
		choice:Destroy()
		if wasTrash then
			local coins = coinsOf(player)
			if coins then
				coins.Value += TRASH_REWARD
			end
			tell(player, ("♻️ Threw away the %s. Thanks for keeping the park clean!" .. (ParkMoney.FREE and "" or (" +%d coins"):format(TRASH_REWARD))):format(name))
		else
			tell(player, ("🗑️ Threw away the %s."):format(name))
		end
	end)
	CollectionService:AddTag(model, "TrashBin")
	model.Parent = binFolder
end

for i, spot in BIN_SPOTS do
	makeBin(freeSpot(spot), i)
end
