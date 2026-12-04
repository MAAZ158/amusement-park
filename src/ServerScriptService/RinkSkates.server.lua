-- Ice rink skate rental (free). Pick a pair at the stand; they're worn on
-- both feet and give you grip on the ice (SkiClient reads the character's
-- "RinkSkates" attribute). Take them off at the stand, with the on-screen
-- button, or just walk away from the rink and they're returned.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ParkMoney = require(game.ServerStorage:WaitForChild("ParkMoney"))
local ParkNPC = require(game.ServerStorage:WaitForChild("ParkNPC"))

local rink = workspace:WaitForChild("SnowZone"):WaitForChild("IceRink")
local ice = rink:WaitForChild("Ice")
local stand = rink:WaitForChild("SkateRental")
local RETURN_DISTANCE = 30 -- studs outside the rink before skates are handed back

local SKATES = {
	Grip = { name = "Grip Skates", color = Color3.fromRGB(60, 140, 255) },
	Figure = { name = "Figure Skates", color = Color3.fromRGB(245, 245, 250) },
	Speed = { name = "Speed Skates", color = Color3.fromRGB(240, 70, 80) },
}

local remotes = ReplicatedStorage:WaitForChild("ZoneRemotes")
local SkatesRemote = remotes:FindFirstChild("Skates") or Instance.new("RemoteEvent")
SkatesRemote.Name = "Skates"
SkatesRemote.Parent = remotes

local function feet(char)
	local l = char:FindFirstChild("LeftFoot") or char:FindFirstChild("Left Leg")
	local r = char:FindFirstChild("RightFoot") or char:FindFirstChild("Right Leg")
	return l, r
end

local function takeOff(player, quiet)
	local char = player.Character
	if not char then
		return
	end
	local worn = char:FindFirstChild("RinkSkates")
	if worn then
		worn:Destroy()
	end
	if char:GetAttribute("RinkSkates") then
		char:SetAttribute("RinkSkates", nil)
		if not quiet then
			ParkMoney.tell(player, "⛸️ Skates returned — normal walking again.")
		end
	end
end

local function putOn(player, id)
	local info = SKATES[id]
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not info or not hum or hum.Health <= 0 then
		return
	end
	if char:GetAttribute("RinkSkates") == id then
		takeOff(player)
		return
	end
	takeOff(player, true)
	local l, r = feet(char)
	if not l or not r then
		return
	end
	local model = Instance.new("Model")
	model.Name = "RinkSkates"
	for _, foot in { l, r } do
		local r15 = foot.Name:find("Foot") ~= nil
		local bottom = -foot.Size.Y / 2
		local function piece(name, size, offset, color, mat)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.Color = color
			p.Material = mat
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CFrame = foot.CFrame * CFrame.new(offset)
			local w = Instance.new("WeldConstraint")
			w.Part0 = foot
			w.Part1 = p
			w.Parent = p
			p.Parent = model
			return p
		end
		local bootH = r15 and 0.75 or 0.9
		piece("Boot", Vector3.new(foot.Size.X + 0.12, bootH, r15 and foot.Size.Z + 0.25 or 1.35), Vector3.new(0, bottom + bootH / 2 - 0.05, r15 and -0.05 or -0.15), info.color, Enum.Material.SmoothPlastic)
		piece("Blade", Vector3.new(0.14, 0.28, (r15 and foot.Size.Z or 1.2) + 0.6), Vector3.new(0, bottom - 0.18, -0.1), Color3.fromRGB(205, 210, 220), Enum.Material.Metal)
	end
	model.Parent = char
	char:SetAttribute("RinkSkates", id)
	ParkMoney.tell(player, "⛸️ " .. info.name .. " on! Much less slipping on the ice.")
end

-- prompts on each display
for _, pad in stand:WaitForChild("Displays"):GetChildren() do
	local id = pad:GetAttribute("Skate")
	local info = SKATES[id]
	if info then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Wear"
		prompt.ObjectText = info.name .. " • FREE"
		prompt.HoldDuration = 0.2
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		prompt.Triggered:Connect(function(player)
			putOn(player, id)
		end)
	end
end

SkatesRemote.OnServerEvent:Connect(function(player, action)
	if action == "off" then
		takeOff(player)
	end
end)

-- skater NPC behind the counter
task.spawn(function()
	local counter = stand:FindFirstChild("Counter")
	local model, hum = ParkNPC.make({ name = "Skater Sara", shirt = Color3.fromRGB(60, 140, 255), rng = Random.new(7) })
	if model and counter then
		local at = counter.Position + Vector3.new(0, 0.5, 2.2)
		model:PivotTo(CFrame.lookAt(at + Vector3.new(0, 1, 0), at + Vector3.new(0, 1, -5)))
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = p.Name == "HumanoidRootPart"
			end
		end
		model.Parent = stand
		local tracks = ParkNPC.animate(model)
		task.spawn(function()
			while model.Parent do
				task.wait(math.random(6, 12))
				if tracks and tracks.wave then
					tracks.wave:Play()
				end
			end
		end)
	end
end)

-- walk away from the rink and the skates go back to the stand
local function distanceFromRink(pos)
	local rel = ice.CFrame:PointToObjectSpace(pos)
	local dx = math.max(math.abs(rel.X) - ice.Size.X / 2, 0)
	local dz = math.max(math.abs(rel.Z) - ice.Size.Z / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end
task.spawn(function()
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and char:GetAttribute("RinkSkates") and distanceFromRink(root.Position) > RETURN_DISTANCE then
				takeOff(player)
			end
		end
	end
end)
