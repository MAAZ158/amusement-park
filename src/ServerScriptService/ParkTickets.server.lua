-- Park entry: everyone spawns outside the gate. Buy a ticket (50 coins) from
-- one of the two ticket sellers, then the barrier opens for you.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local ParkNPC = require(ServerStorage:WaitForChild("ParkNPC"))

local entrance = workspace.Park.Decor.Entrance
local spawn = workspace:WaitForChild("SpawnLocation")

-- inside-the-fence area (anyone in here without a ticket is sent back out)
local PARK_MIN = Vector3.new(-170, -20, -149.5)
local PARK_MAX = Vector3.new(170, 400, 270)
-- Snow Zone + Water Park behind the back fence (reached through the 2 doors)
local ZONES_MIN = Vector3.new(-300, -20, 270)
local ZONES_MAX = Vector3.new(300, 400, 700)

local SELLERS = {
	{ name = "Ticket Tariq", shirt = Color3.fromRGB(230, 40, 60) },
	{ name = "Ticket Tina", shirt = Color3.fromRGB(60, 120, 255) },
}

local folder = Instance.new("Folder")
folder.Name = "TicketSellers"
folder.Parent = workspace.Park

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

local function sell(player, tracks)
	if ParkMoney.hasTicket(player) then
		ParkMoney.tell(player, "🎟️ You already have a ticket. Head on in!")
		return
	end
	if not ParkMoney.spend(player, ParkMoney.TICKET_PRICE, "a park ticket") then
		return
	end
	player:SetAttribute("HasTicket", true)
	if tracks then
		tracks.wave:Play(0.1)
	end
	ParkMoney.tell(player, ("🎟️ Ticket bought! -%d coins. Welcome to the park!"):format(ParkMoney.TICKET_PRICE))
end

local i = 0
for _, booth in entrance:GetChildren() do
	if booth.Name ~= "Booth" then
		continue
	end
	i += 1
	local info = SELLERS[i] or SELLERS[1]
	local front = booth.Position + Vector3.new(0, 0, -booth.Size.Z / 2) -- outside face

	-- little ticket window counter in front of the booth
	local desk = part({
		Name = "TicketDesk",
		Size = Vector3.new(6, 3.2, 1.6),
		Position = Vector3.new(front.X, 1.6, front.Z - 3.6),
		Color = Color3.fromRGB(255, 255, 255),
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	part({
		Name = "DeskTop",
		Size = Vector3.new(6.4, 0.3, 2),
		Position = desk.Position + Vector3.new(0, 1.75, 0),
		Color = Color3.fromRGB(230, 40, 60),
		Parent = folder,
	})

	local model, hum = ParkNPC.make({
		name = info.name,
		shirt = info.shirt,
		pants = Color3.fromRGB(40, 40, 50),
		rng = Random.new(i * 101),
	})
	local tracks
	if model then
		local root = model.HumanoidRootPart
		local standAt = Vector3.new(front.X, hum.HipHeight + root.Size.Y / 2, front.Z - 1.6)
		model:PivotTo(CFrame.lookAt(standAt, standAt + Vector3.new(0, 0, -1)))
		root.Anchored = true
		model.Parent = folder
		tracks = ParkNPC.animate(model)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Buy Park Ticket"
	prompt.ObjectText = ("%s • 💰 %d"):format(info.name, ParkMoney.TICKET_PRICE)
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Enabled = not ParkMoney.FREE -- tickets are free right now
	prompt.Parent = desk
	prompt.Triggered:Connect(function(player)
		sell(player, tracks)
	end)
end

---------------------------------------------------------------- spawning
-- Everyone (re)spawns outside the gate; ticket holders keep their ticket.
local function outsideCFrame()
	local p = spawn.Position + Vector3.new(math.random(-5, 5), 4, math.random(-4, 4))
	return CFrame.lookAt(p, p + Vector3.new(0, 0, 1))
end

local function inBox(pos, lo, hi)
	return pos.X > lo.X and pos.X < hi.X and pos.Y > lo.Y and pos.Y < hi.Y and pos.Z > lo.Z and pos.Z < hi.Z
end

local function inside(pos)
	return inBox(pos, PARK_MIN, PARK_MAX) or inBox(pos, ZONES_MIN, ZONES_MAX)
end

-- Safety net: someone without a ticket ends up inside (e.g. glitching over
-- the fence) -> back to the entrance.
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 1 then
		return
	end
	acc = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and not ParkMoney.hasTicket(player) and inside(root.Position) then
			local hum = character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Sit = false
			end
			character:PivotTo(outsideCFrame())
			ParkMoney.tell(player, "🎟️ You need a park ticket first! Buy one at the ticket booths.")
		end
	end
end)

Players.PlayerAdded:Connect(function(player)
	player:SetAttribute("HasTicket", ParkMoney.FREE)
	task.delay(4, function()
		if player.Parent and ParkMoney.FREE then
			ParkMoney.tell(player, "👋 Welcome to Thrilltopia! Everything in the park is FREE — have fun!")
		elseif player.Parent then
			ParkMoney.tell(player, ("👋 Welcome! You have %d coins. Buy a park ticket (%d) at the booths to get in."):format(ParkMoney.balance(player) or ParkMoney.START_COINS, ParkMoney.TICKET_PRICE))
		end
	end)
end)
for _, p in Players:GetPlayers() do
	if p:GetAttribute("HasTicket") == nil then
		p:SetAttribute("HasTicket", ParkMoney.FREE)
	end
end

-- Free mode: swap the gate's price sign (original text is kept in the place file)
if ParkMoney.FREE then
	local info = workspace:FindFirstChild("Park") and workspace.Park:FindFirstChild("Gate")
		and workspace.Park.Gate:FindFirstChild("TicketInfo")
	if info then
		for _, d in info:GetDescendants() do
			if d:IsA("TextLabel") then
				d.Text = "🎟️ EVERYTHING IS FREE!\nRides • Snacks • Games\nWalk right in & have fun!"
			end
		end
	end
	-- booth signs stay as decoration; the buy prompts are disabled above
end
