-- Drop tower: slow climb, suspenseful random hold at the top, free fall, brake.
local RunService = game:GetService("RunService")

local ride = workspace.Rides:WaitForChild("DropTower")
local root = ride.Carriage.CarriageRoot
local ap = root.AlignPosition
local statusLabel = ride.Structure.RideSign.SurfaceGui.Status

local BOARD_TIME = 12
local RISE_TIME = 10
local TOP = 92
local GRAVITY = 120
local BRAKE_HEIGHT = 30

local base = root.Position
local seats = {}
for _, d in ride.Carriage:GetChildren() do
	if d:IsA("Seat") then
		table.insert(seats, d)
	end
end

local function setLocked(locked)
	for _, s in seats do
		s:SetAttribute("Locked", locked)
	end
end

local function place(h)
	ap.Position = base + Vector3.new(0, h, 0)
end

place(0)
while true do
	setLocked(false)
	for t = BOARD_TIME, 1, -1 do
		statusLabel.Text = "🗼 SKY DROP\nBoarding - launch in " .. t
		task.wait(1)
	end
	setLocked(true)
	statusLabel.Text = "🗼 SKY DROP\nGoing up..."

	-- rise
	local t = 0
	while t < RISE_TIME do
		t += RunService.Heartbeat:Wait()
		local a = math.min(t / RISE_TIME, 1)
		place(TOP * (0.5 - 0.5 * math.cos(a * math.pi)))
	end
	statusLabel.Text = "🗼 SKY DROP\n😱 Hold on..."
	task.wait(math.random(15, 45) / 10)

	-- free fall
	local h, v = TOP, 0
	while h > BRAKE_HEIGHT do
		local dt = RunService.Heartbeat:Wait()
		v += GRAVITY * dt
		h -= v * dt
		place(h)
	end
	-- magnetic brakes: constant deceleration to stop exactly at the bottom
	local decel = v * v / (2 * math.max(h, 1))
	while h > 0 and v > 0 do
		local dt = RunService.Heartbeat:Wait()
		v = math.max(v - decel * dt, 1)
		h = math.max(h - v * dt, 0)
		place(h)
	end
	place(0)
	statusLabel.Text = "🗼 SKY DROP\nUnloading..."
	task.wait(2)
end
