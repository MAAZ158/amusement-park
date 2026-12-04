-- Snow Zone client: ski/snowboard sliding, slippery ice rink, snowball hits.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer

local SNOWY = { [Enum.Material.Snow] = true, [Enum.Material.Glacier] = true, [Enum.Material.Ice] = true }
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local vel = Vector3.zero
local boarding = false

-- rink skates: grip = how fast you change direction on ice (higher = less
-- slipping), speed = top speed vs walking, brake = how fast you stop
local BARE_ICE = { grip = 1.1, speed = 1.2, brake = 1.1 } -- same feel as before skates existed
local SKATES = {
	Grip = { grip = 7.5, speed = 1.0, brake = 5 },
	Figure = { grip = 5, speed = 1.25, brake = 3 },
	Speed = { grip = 3, speed = 1.55, brake = 1.2 },
}

RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	-- hockey / dodgeball matches handle their own movement on the ice
	if not hum or not root or hum.Health <= 0 or hum.SeatPart or char:GetAttribute("HockeyTeam") or char:GetAttribute("DodgeTeam") then
		vel = Vector3.zero
		if boarding and hum then hum.AutoRotate = true end
		boarding = false
		return
	end
	local tool = char:FindFirstChildOfClass("Tool")
	local board = tool and tool:GetAttribute("Board")
	local mat = hum.FloorMaterial
	local onIce = mat == Enum.Material.Ice
	local active = (board and SNOWY[mat]) or onIce
	if not active then
		local v = root.AssemblyLinearVelocity
		if mat == Enum.Material.Air and board then
			vel = Vector3.new(v.X, 0, v.Z) -- keep momentum through jumps
			return
		end
		vel = Vector3.new(v.X, 0, v.Z)
		if boarding then hum.AutoRotate = true end
		boarding = false
		return
	end
	params.FilterDescendantsInstances = { char }
	local ray = workspace:Raycast(root.Position, Vector3.new(0, -10, 0), params)
	local n = ray and ray.Normal or Vector3.yAxis
	local g = Vector3.new(0, -workspace.Gravity, 0)
	local along = g - n * g:Dot(n)
	local downhill = Vector3.new(along.X, 0, along.Z)
	local move = hum.MoveDirection
	if board then
		boarding = true
		hum.AutoRotate = false
		vel += downhill * 0.4 * dt
		local sp = vel.Magnitude
		if move.Magnitude > 0.1 then
			if sp > 6 then
				vel = vel:Lerp(move * sp, math.min(1, 2.2 * dt))
			else
				vel += move * 25 * dt
			end
		else
			vel *= (1 - 0.6 * dt) -- snowplough brake when not steering on flat
		end
		vel *= (1 - 0.08 * dt)
		local maxS = (board == "Snowboard") and 90 or 100
		if vel.Magnitude > maxS then vel = vel.Unit * maxS end
		if vel.Magnitude > 2 then
			local look = Vector3.new(vel.X, 0, vel.Z).Unit
			if board == "Snowboard" then
				look = (CFrame.lookAt(Vector3.zero, look) * CFrame.Angles(0, math.rad(-70), 0)).LookVector
			end
			root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
		end
	else
		if boarding then hum.AutoRotate = true end
		boarding = false
		local s = SKATES[char:GetAttribute("RinkSkates") or ""] or BARE_ICE
		if move.Magnitude > 0.1 then
			vel = vel:Lerp(move * hum.WalkSpeed * s.speed, math.min(1, s.grip * dt))
		else
			vel = vel:Lerp(Vector3.zero, math.min(1, s.brake * dt))
		end
	end
	local y = root.AssemblyLinearVelocity.Y
	root.AssemblyLinearVelocity = Vector3.new(vel.X, y, vel.Z)
end)

-- "take off skates" button while wearing rink skates
do
	local skGui = Instance.new("ScreenGui")
	skGui.Name = "SkatesGui"
	skGui.ResetOnSpawn = false
	skGui.Parent = player:WaitForChild("PlayerGui")
	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(0, 1)
	btn.Position = UDim2.new(0, 16, 1, -150)
	btn.Size = UDim2.fromOffset(190, 40)
	btn.BackgroundColor3 = Color3.fromRGB(30, 60, 110)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 15
	btn.Text = "⛸️ Take off skates"
	btn.Visible = false
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 12)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(150, 200, 255)
	st.Transparency = 0.4
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = btn
	btn.Parent = skGui
	-- (the old skate rental is retired; the button only works if its remote exists)
	local skRemote = ReplicatedStorage:WaitForChild("ZoneRemotes"):FindFirstChild("Skates")
	btn.Activated:Connect(function()
		if skRemote then
			skRemote:FireServer("off")
		end
	end)
	local conn
	local function watch(char)
		if conn then
			conn:Disconnect()
		end
		local function upd()
			local id = char:GetAttribute("RinkSkates")
			btn.Visible = id ~= nil
			btn.Text = "⛸️ Take off " .. (id and (id .. " skates") or "skates")
		end
		conn = char:GetAttributeChangedSignal("RinkSkates"):Connect(upd)
		upd()
	end
	if player.Character then
		watch(player.Character)
	end
	player.CharacterAdded:Connect(watch)
end

-- hit by a snowball: knockback + frosty screen flash
local remotes = ReplicatedStorage:WaitForChild("ZoneRemotes")
local gui = Instance.new("ScreenGui")
gui.Name = "SnowFrost"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local frost = Instance.new("Frame")
frost.Size = UDim2.fromScale(1, 1)
frost.BackgroundColor3 = Color3.fromRGB(220, 240, 255)
frost.BackgroundTransparency = 1
frost.Parent = gui
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 0.15)
label.Position = UDim2.fromScale(0, 0.35)
label.BackgroundTransparency = 1
label.TextScaled = true
label.Font = Enum.Font.FredokaOne
label.TextColor3 = Color3.new(1, 1, 1)
label.TextTransparency = 1
label.Parent = gui
local TweenService = game:GetService("TweenService")
remotes:WaitForChild("SnowHit").OnClientEvent:Connect(function(dir, from)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		root.AssemblyLinearVelocity += Vector3.new(dir.X, 0, dir.Z).Unit * 35 + Vector3.new(0, 18, 0)
	end
	frost.BackgroundTransparency = 0.4
	label.Text = "❄️ SPLAT! (" .. tostring(from) .. ")"
	label.TextTransparency = 0
	TweenService:Create(frost, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(label, TweenInfo.new(1.2), { TextTransparency = 1 }):Play()
end)
