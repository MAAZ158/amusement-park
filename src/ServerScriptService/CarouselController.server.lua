-- Carousel: boards while stopped, then spins up, turns for a while with the
-- horses galloping up and down their poles, and slows back to a stop.
local RunService = game:GetService("RunService")

local ride = workspace.Rides:WaitForChild("Carousel")
local rotorRoot = ride.Rotor.RotorRoot
local statusLabel = ride.Structure.RideSign.SurfaceGui.Status

local BOARD_TIME = 12
local SPIN_UP = 4
local SPIN_TIME = 24
local SPIN_DOWN = 5
local MAX_SPEED = 0.5 -- radians per second
local BOB_HEIGHT = 0.9
local BOB_RATE = 2.4

local center = rotorRoot.Position
local horses = {}
local seats = {}
for _, h in ride.Horses:GetChildren() do
	local root = h.PrimaryPart
	table.insert(horses, {
		radius = h:GetAttribute("Radius"),
		angle = h:GetAttribute("Angle"),
		phase = h:GetAttribute("Phase"),
		height = root.Position.Y,
		ap = root.AlignPosition,
		ao = root.AlignOrientation,
	})
	for _, d in h:GetChildren() do
		if d:IsA("Seat") then
			table.insert(seats, d)
		end
	end
end

local theta = 0
local bobTime = 0

local function place(speedFraction)
	rotorRoot.AlignPosition.Position = center
	rotorRoot.AlignOrientation.CFrame = CFrame.Angles(0, theta, 0)
	for _, h in horses do
		local a = h.angle + theta
		local bob = math.sin(bobTime * BOB_RATE + h.phase) * BOB_HEIGHT * speedFraction
		local pos = Vector3.new(center.X + h.radius * math.cos(a), h.height + bob, center.Z - h.radius * math.sin(a))
		local forward = Vector3.new(-math.sin(a), 0, -math.cos(a))
		-- a little nose-up / nose-down rock as it gallops
		local rock = math.cos(bobTime * BOB_RATE + h.phase) * 0.08 * speedFraction
		h.ap.Position = pos
		h.ao.CFrame = CFrame.lookAt(pos, pos + forward).Rotation * CFrame.Angles(rock, 0, 0)
	end
end

local function setLocked(locked)
	for _, s in seats do
		s:SetAttribute("Locked", locked)
	end
end

local function run(duration, speedAt)
	local t = 0
	while t < duration do
		local dt = RunService.Heartbeat:Wait()
		t += dt
		local speed = speedAt(math.min(t / duration, 1))
		theta += speed * MAX_SPEED * dt
		bobTime += dt * speed
		place(speed)
	end
end

place(0)
while true do
	setLocked(false)
	for t = BOARD_TIME, 1, -1 do
		statusLabel.Text = "🎠 CAROUSEL\nHop on a horse! Starts in " .. t
		task.wait(1)
	end
	setLocked(true)
	statusLabel.Text = "🎠 CAROUSEL\nRound and round!"
	run(SPIN_UP, function(a)
		return 0.5 - 0.5 * math.cos(a * math.pi)
	end)
	run(SPIN_TIME, function()
		return 1
	end)
	run(SPIN_DOWN, function(a)
		return 0.5 + 0.5 * math.cos(a * math.pi)
	end)
	statusLabel.Text = "🎠 CAROUSEL\nUnloading..."
	task.wait(2)
end
