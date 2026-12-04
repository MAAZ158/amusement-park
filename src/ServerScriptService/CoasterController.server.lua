-- Roller coaster: boards at the station, chain-lifts to the top, then runs
-- on "gravity" (energy based speed) and brakes back into the station.
local RunService = game:GetService("RunService")
local Path = require(game.ReplicatedStorage:WaitForChild("CoasterPath"))

local ride = workspace.Rides:WaitForChild("RollerCoaster")
local statusLabel = ride.Station.RideSign.SurfaceGui.Status

local BOARD_TIME = 15
local LIFT_SPEED = 14
local GRAVITY = 35
local FRICTION = 1.5
local BRAKE = 25
local SEAT_OFFSET = CFrame.new(0, 1.6, 0)

local cars = {}
local seats = {}
for _, car in ride.Train:GetChildren() do
	local root = car.PrimaryPart
	table.insert(cars, {
		offset = car:GetAttribute("Offset"),
		ap = root.AlignPosition,
		ao = root.AlignOrientation,
	})
	for _, d in car:GetChildren() do
		if d:IsA("Seat") then
			table.insert(seats, d)
		end
	end
end

local function place(s)
	for _, c in cars do
		local cf = Path.CFrameAt(s - c.offset) * SEAT_OFFSET
		c.ap.Position = cf.Position
		c.ao.CFrame = cf.Rotation
	end
end

local function setLocked(locked)
	for _, s in seats do
		s:SetAttribute("Locked", locked)
	end
end

local home = Path.StationS + 8
local liftEnd = Path.TopS
place(home)

while true do
	setLocked(false)
	for t = BOARD_TIME, 1, -1 do
		statusLabel.Text = "🎢 THUNDER COASTER\nBoarding - departs in " .. t
		task.wait(1)
	end
	setLocked(true)
	statusLabel.Text = "🎢 THUNDER COASTER\nRide in progress!"

	local s = home
	local target = home + Path.Length
	local v = 0
	while s < target do
		local dt = RunService.Heartbeat:Wait()
		local y = Path.PointAt(s).Y
		if s < liftEnd then
			v = math.min(LIFT_SPEED, v + 10 * dt)
		else
			local energy = 0.5 * LIFT_SPEED ^ 2 + GRAVITY * (Path.TopY - y) - FRICTION * (s - liftEnd)
			v = math.sqrt(math.max(2 * energy, 64))
		end
		local remaining = target - s
		v = math.min(v, math.max(2, math.sqrt(2 * BRAKE * remaining)))
		s = math.min(target, s + v * dt)
		place(s)
	end
	place(home)
	statusLabel.Text = "🎢 THUNDER COASTER\nUnloading..."
	task.wait(2)
end
