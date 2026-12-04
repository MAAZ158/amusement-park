-- Gives every ride seat a "Ride"/"Drive" prompt, respects ride locks,
-- and keeps the server in charge of ride physics (so rides stay smooth).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ParkMoney = require(game:GetService("ServerStorage"):WaitForChild("ParkMoney"))

-- Friendly ride names for the fare message, from the ride's folder name.
local RIDE_NAMES = {
	RollerCoaster = "Roller Coaster",
	FerrisWheel = "Ferris Wheel",
	DropTower = "Drop Tower",
	BumperCars = "Bumper Cars",
	Carousel = "Carousel",
}
local function rideNameOf(seat)
	for _, ride in workspace.Rides:GetChildren() do
		if seat:IsDescendantOf(ride) then
			return RIDE_NAMES[ride.Name] or ride.Name
		end
	end
	return "ride"
end

local function serverOwn(root)
	if root and root:IsDescendantOf(workspace) and not root.Anchored then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
end

for _, root in CollectionService:GetTagged("DrivenRoot") do
	serverOwn(root)
end
CollectionService:GetInstanceAddedSignal("DrivenRoot"):Connect(serverOwn)

local function setupSeat(seat)
	local isCar = seat:IsA("VehicleSeat")
	local model = seat:FindFirstAncestorOfClass("Model")
	local root = model and model.PrimaryPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = isCar and "Drive" or "Ride"
	local rideName = rideNameOf(seat)
	prompt.ObjectText = ParkMoney.FREE and (rideName .. " • FREE") or ("%s • 💰 %d"):format(rideName, ParkMoney.RIDE_PRICE)
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt.Parent = seat

	local function refresh()
		prompt.Enabled = seat.Occupant == nil and not seat:GetAttribute("Locked")
	end

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		refresh()
		-- players must pay (via the prompt) before riding; walking into a
		-- seat doesn't count
		local occupant = seat.Occupant
		local rider = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
		if rider and not ParkMoney.usePaidSeat(rider, seat) then
			task.defer(function()
				if seat.Occupant == occupant then
					occupant.Sit = false
					ParkMoney.tell(rider, ParkMoney.FREE and "🎟️ Press E to ride!" or ("🎟️ Press E to ride (%d coins)."):format(ParkMoney.RIDE_PRICE))
				end
			end)
			return
		end
		if not isCar and root and CollectionService:HasTag(root, "DrivenRoot") then
			task.defer(serverOwn, root)
		end
	end)
	seat:GetAttributeChangedSignal("Locked"):Connect(refresh)
	refresh()

	prompt.Triggered:Connect(function(player)
		if seat.Occupant or seat:GetAttribute("Locked") then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		if humanoid.SeatPart then
			if humanoid.SeatPart:GetAttribute("Locked") then
				return
			end
			humanoid.Sit = false
			task.wait(0.1)
		end
		if not ParkMoney.payForRide(player, seat, rideName) then
			return
		end
		seat:Sit(humanoid)
		task.delay(1, ParkMoney.refundSeat, player, seat) -- no-op if they sat
	end)
end

for _, seat in CollectionService:GetTagged("RideSeat") do
	setupSeat(seat)
end
CollectionService:GetInstanceAddedSignal("RideSeat"):Connect(setupSeat)
