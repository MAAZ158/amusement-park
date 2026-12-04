-- Golf carts (4 seats, free): the driver gets physics ownership so steering
-- is instant; GolfCartClient drives it. Empty carts stop.
local CS = game:GetService("CollectionService")
local Players = game:GetService("Players")

local RunService = game:GetService("RunService")
local carts = {}

local function sitIn(seat, player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or seat.Occupant then return end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.1)
	end
	if not seat.Occupant then seat:Sit(hum) end
end

local function setup(cart)
	local base = cart.PrimaryPart
	local seat = cart:FindFirstChild("DriverSeat")
	if not base or not seat then return end
	if not cart:GetAttribute("HomeCFrame") then cart:SetAttribute("HomeCFrame", cart:GetPivot()) end
	table.insert(carts, cart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Drive"
	prompt.ObjectText = "Golf Cart • FREE"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = seat
	prompt.Triggered:Connect(function(player) sitIn(seat, player) end)
	for _, s in cart:GetChildren() do
		if s:IsA("Seat") then
			local p = Instance.new("ProximityPrompt")
			p.ActionText = "Ride"
			p.ObjectText = "Golf Cart seat"
			p.MaxActivationDistance = 8
			p.RequiresLineOfSight = false
			p.Parent = s
			p.Triggered:Connect(function(player) sitIn(s, player) end)
			s:GetPropertyChangedSignal("Occupant"):Connect(function() p.Enabled = s.Occupant == nil end)
		end
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		prompt.Enabled = seat.Occupant == nil
		local driver = seat.Occupant and Players:GetPlayerFromCharacter(seat.Occupant.Parent)
		pcall(function() base:SetNetworkOwner(driver) end)
		if not driver then
			base.LinearVelocity.PlaneVelocity = Vector2.zero
			base.AngularVelocity.AngularVelocity = Vector3.zero
		end
	end)
	pcall(function() base:SetNetworkOwner(nil) end)
end

for _, c in CS:GetTagged("GolfCart") do task.spawn(setup, c) end
CS:GetInstanceAddedSignal("GolfCart"):Connect(setup)

-- Unstick: an empty cart that flipped, fell or got wedged goes back to its spot.
local function reset(cart)
	local base = cart.PrimaryPart
	base.AssemblyLinearVelocity = Vector3.zero
	base.AssemblyAngularVelocity = Vector3.zero
	cart:PivotTo(cart:GetAttribute("HomeCFrame"))
end
task.spawn(function()
	while true do
		task.wait(2)
		for _, cart in carts do
			local base = cart.PrimaryPart
			local seat = cart:FindFirstChild("DriverSeat")
			if base and base.Parent and seat then
				local flipped = base.CFrame.UpVector.Y < 0.5
				local fell = base.Position.Y < -15
				if fell or (flipped and not seat.Occupant) then
					for _, s in cart:GetChildren() do
						if s:IsA("Seat") or s:IsA("VehicleSeat") then
							local o = s.Occupant
							if o then o.Sit = false end
						end
					end
					reset(cart)
				elseif flipped then
					-- driver inside: just set it back on its wheels
					local p = base.Position + Vector3.new(0, 3, 0)
					local look = base.CFrame.LookVector
					local flat = Vector3.new(look.X, 0, look.Z)
					if flat.Magnitude < 0.1 then flat = Vector3.zAxis end
					cart:PivotTo(CFrame.lookAt(p, p + flat.Unit))
				end
			end
		end
	end
end)
