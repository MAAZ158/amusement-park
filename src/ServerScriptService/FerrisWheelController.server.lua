-- Ferris wheel: turns one gondola-step at a time, pausing so the gondola
-- at the bottom can load. Only that gondola is unlocked while paused.
local RunService = game:GetService("RunService")

local ride = workspace.Rides:WaitForChild("FerrisWheel")
local wheelRoot = ride.Wheel.WheelRoot
local statusLabel = ride.Structure.RideSign.SurfaceGui.Status

local R = 38
local N = 12
local STEP = 2 * math.pi / N
local PIVOT_OFFSET = Vector3.new(6, 0, 0)
local HANG = Vector3.new(0, 4, 0)
local BOARD_TIME = 12 -- wheel stopped, bottom gondolas open
local RIDE_TIME = 36 -- seconds of turning per ride
local TURNS = 2 -- full revolutions per ride
local RAMP = 4 -- seconds to speed up / slow down

local hub = wheelRoot.Position

local gondolas = {}
for _, g in ride.Gondolas:GetChildren() do
	local seats = {}
	for _, d in g:GetChildren() do
		if d:IsA("Seat") then
			table.insert(seats, d)
		end
	end
	table.insert(gondolas, {
		index = g:GetAttribute("Index"),
		ap = g.PrimaryPart.AlignPosition,
		seats = seats,
	})
end

local angle = 0
local function place()
	wheelRoot.AlignPosition.Position = hub
	wheelRoot.AlignOrientation.CFrame = CFrame.Angles(angle, 0, 0)
	for _, g in gondolas do
		local a = angle + g.index * STEP
		local pivot = hub + PIVOT_OFFSET + Vector3.new(0, R * math.cos(a), R * math.sin(a))
		g.ap.Position = pivot - HANG
	end
end

local function setLocked(locked)
	for _, g in gondolas do
		for _, s in g.seats do
			s:SetAttribute("Locked", locked)
		end
	end
end

-- Distance travelled (in revolutions) after t seconds, with a smooth
-- speed-up and slow-down so the total is exactly TURNS revolutions.
local cruise = TURNS / (RIDE_TIME - RAMP) -- revolutions per second at full speed
local function travelled(t)
	if t < RAMP then
		return cruise * t * t / (2 * RAMP)
	elseif t < RIDE_TIME - RAMP then
		return cruise * (t - RAMP / 2)
	else
		local r = RIDE_TIME - t
		return TURNS - cruise * r * r / (2 * RAMP)
	end
end

-- A "Board" kiosk on the deck: puts you in any free gondola (lowest first),
-- so a whole group of friends can ride in one go.
local EXIT = Vector3.new(-70, 4, 0)
local allSeats = {}
for _, g in gondolas do
	for _, s in g.seats do
		table.insert(allSeats, s)
		-- If someone hops off high up, drop them safely at the exit.
		local last
		s:GetPropertyChangedSignal("Occupant"):Connect(function()
			if s.Occupant then
				last = s.Occupant
			elseif last then
				local hum = last
				last = nil
				if s.Position.Y > 12 then
					task.wait(0.1)
					local root = hum.Parent and hum.Parent:FindFirstChild("HumanoidRootPart")
					if root then
						hum.Parent:PivotTo(CFrame.new(EXIT + Vector3.new(math.random(-3, 3), 0, math.random(-4, 4))))
					end
				end
			end
		end)
	end
end

local kiosk = Instance.new("Part")
kiosk.Name = "BoardKiosk"
kiosk.Anchored = true
kiosk.Size = Vector3.new(1.6, 4, 1.6)
kiosk.Position = Vector3.new(-74.5, 3, -4)
kiosk.Color = Color3.fromRGB(255, 200, 40)
kiosk.Material = Enum.Material.SmoothPlastic
kiosk.Parent = ride.Structure
local boardPrompt = Instance.new("ProximityPrompt")
boardPrompt.ActionText = "Board"
boardPrompt.ObjectText = game:GetService("ReplicatedStorage"):GetAttribute("FreeMode") and "Ferris Wheel • FREE" or "Ferris Wheel • 💰 10"
boardPrompt.MaxActivationDistance = 12
boardPrompt.RequiresLineOfSight = false
boardPrompt.Parent = kiosk

boardPrompt.Triggered:Connect(function(player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.SeatPart then
		return
	end
	local best
	for _, s in allSeats do
		if not s.Occupant and not s:GetAttribute("Locked") and (not best or s.Position.Y < best.Position.Y) then
			best = s
		end
	end
	if best then
		local ParkMoney = require(game:GetService("ServerStorage"):WaitForChild("ParkMoney"))
		if ParkMoney.payForRide(player, best, "Ferris Wheel") then
			best:Sit(hum)
			task.delay(1, ParkMoney.refundSeat, player, best)
		end
	end
end)

place()
while true do
	boardPrompt.Enabled = true
	setLocked(false)
	for left = BOARD_TIME, 1, -1 do
		statusLabel.Text = ("🎡 FERRIS WHEEL\nBoarding! Starts in %d"):format(left)
		task.wait(1)
	end
	setLocked(true)
	boardPrompt.Enabled = false
	statusLabel.Text = "🎡 FERRIS WHEEL\nEnjoy the view!"
	local from = angle
	local t = 0
	while t < RIDE_TIME do
		t += RunService.Heartbeat:Wait()
		angle = from - 2 * math.pi * travelled(math.min(t, RIDE_TIME))
		place()
	end
	angle = from % (2 * math.pi)
	place()
end
