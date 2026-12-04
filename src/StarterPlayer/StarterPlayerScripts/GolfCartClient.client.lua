-- Drives the golf cart you're sitting in. Works the moment you sit down:
-- W/S or Up/Down = gas / brake+reverse, A/D or Left/Right = steer,
-- thumbstick on gamepad, the on-screen stick on mobile. Space = hop out.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer

local MAX_SPEED = 40
local REVERSE_SPEED = 14
local ACCEL = 26
local BRAKE = 70
local COAST = 1.6
local TURN = 1.9

local function padStick()
	if not UIS.GamepadEnabled then
		return Vector3.zero
	end
	for _, st in UIS:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if st.KeyCode == Enum.KeyCode.Thumbstick1 then
			return st.Position
		end
	end
	return Vector3.zero
end

-- on-screen pedals + steering for touch screens
local touch = { up = false, down = false, left = false, right = false }

local function key(...)
	for _, k in { ... } do
		if UIS:IsKeyDown(k) then
			return true
		end
	end
	return false
end

local function readInput(seat)
	local throttle, steer = 0, 0
	if not UIS:GetFocusedTextBox() then
		if key(Enum.KeyCode.W, Enum.KeyCode.Up) then throttle += 1 end
		if key(Enum.KeyCode.S, Enum.KeyCode.Down) then throttle -= 1 end
		if key(Enum.KeyCode.D, Enum.KeyCode.Right) then steer += 1 end
		if key(Enum.KeyCode.A, Enum.KeyCode.Left) then steer -= 1 end
	end
	if touch.up then throttle += 1 end
	if touch.down then throttle -= 1 end
	if touch.right then steer += 1 end
	if touch.left then steer -= 1 end
	if throttle == 0 and steer == 0 then
		local mv = padStick()
		if mv.Magnitude > 0.15 then
			throttle, steer = mv.Y, mv.X
			if UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2) then throttle = 1 end
			if UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL2) then throttle = -1 end
		else
			throttle, steer = seat.ThrottleFloat, seat.SteerFloat
		end
	end
	return math.clamp(throttle, -1, 1), math.clamp(steer, -1, 1)
end

-- small hint while driving
local gui = Instance.new("ScreenGui")
gui.Name = "GolfCartHint"
gui.ResetOnSpawn = false
gui.Enabled = false
local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 1)
hint.Position = UDim2.new(0.5, 0, 1, -110)
hint.Size = UDim2.fromOffset(420, 34)
hint.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
hint.BackgroundTransparency = 0.25
hint.TextColor3 = Color3.new(1, 1, 1)
hint.Font = Enum.Font.GothamBold
hint.TextSize = 15
hint.Text = "🚗  W / ↑ gas   •   S / ↓ brake & reverse   •   A D steer   •   Space exit"
hint.TextScaled = false
hint.Parent = gui
local c = Instance.new("UICorner")
c.CornerRadius = UDim.new(0, 17)
c.Parent = hint
local sz = Instance.new("UISizeConstraint")
sz.MaxSize = Vector2.new(560, 34)
sz.Parent = hint
gui.Parent = player:WaitForChild("PlayerGui")
local isTouch = UIS.TouchEnabled and not UIS.KeyboardEnabled
if isTouch then
	hint.Text = "🚗  ▲ gas  ▼ brake  ◀ ▶ steer  •  Jump to exit"
	local function pad(text, key, pos)
		local b = Instance.new("TextButton")
		b.Text = text
		b.Font = Enum.Font.GothamBlack
		b.TextSize = 30
		b.TextColor3 = Color3.new(1, 1, 1)
		b.BackgroundColor3 = Color3.fromRGB(40, 50, 70)
		b.BackgroundTransparency = 0.25
		b.Size = UDim2.fromOffset(78, 78)
		b.Position = pos
		b.AnchorPoint = Vector2.new(0.5, 1)
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(0, 39)
		cc.Parent = b
		b.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch then touch[key] = true end
		end)
		b.InputEnded:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch then touch[key] = false end
		end)
		b.Parent = gui
	end
	pad("◀", "left", UDim2.new(0, 70, 1, -30))
	pad("▶", "right", UDim2.new(0, 160, 1, -30))
	pad("▲", "up", UDim2.new(1, -150, 1, -110))
	pad("▼", "down", UDim2.new(1, -150, 1, -24))
end

local speed = 0
RunService.Heartbeat:Connect(function(dt)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not (seat and seat:IsA("VehicleSeat") and seat.Parent and CS:HasTag(seat.Parent, "GolfCart")) then
		speed = 0
		gui.Enabled = false
		return
	end
	gui.Enabled = true
	local base = seat.Parent.PrimaryPart
	local throttle, steer = readInput(seat)
	if throttle > 0 then
		speed += (speed < 0 and BRAKE or ACCEL) * throttle * dt
	elseif throttle < 0 then
		speed += (speed > 0 and BRAKE or ACCEL * 0.7) * throttle * dt
	else
		speed *= math.max(0, 1 - COAST * dt)
		if math.abs(speed) < 0.3 then speed = 0 end
	end
	speed = math.clamp(speed, -REVERSE_SPEED, MAX_SPEED)
	local look = base.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.zAxis
	base.LinearVelocity.PlaneVelocity = Vector2.new(flat.X * speed, flat.Z * speed)
	local turnScale = math.clamp(math.abs(speed) / 8, 0, 1) * (speed >= 0 and 1 or -1)
	base.AngularVelocity.AngularVelocity = Vector3.new(0, -steer * TURN * turnScale, 0)
end)
