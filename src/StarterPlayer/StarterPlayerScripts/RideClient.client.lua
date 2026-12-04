-- Keeps riders strapped in while a ride is moving (no jumping out mid-air)
-- and shows a short hint about controls.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local player = Players.LocalPlayer

local Drive = require(game.ReplicatedStorage:WaitForChild("BumperCarDrive"))

-- Bumper car driving runs here: the driver owns the car's physics, so
-- setting the drive constraints locally gives instant, lag-free steering.
local driveConn, unwatch
local shake = 0

RunService:BindToRenderStep("BumpShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if shake > 0.01 then
		local cam = workspace.CurrentCamera
		cam.CFrame *= CFrame.Angles((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
		shake = math.max(shake - dt * 0.25, 0)
	end
end)

local function stopDriving(car)
	if driveConn then
		driveConn:Disconnect()
		driveConn = nil
	end
	if unwatch then
		unwatch()
		unwatch = nil
	end
	if car and car.PrimaryPart then
		Drive.reset(car)
	end
end

local function startDriving(seat, car)
	stopDriving(nil)
	Drive.prepare(car)
	Drive.reset(car)
	unwatch = Drive.watch(car, function()
		return seat.Occupant ~= nil and seat.Occupant.Parent == player.Character
	end, function(strength)
		shake = math.min(0.02 + strength * 0.0015, 0.07)
	end)
	local floor = workspace.Rides.BumperCars.Arena.Floor
	local flippedTime = 0
	driveConn = RunService.Heartbeat:Connect(function(dt)
		Drive.step(car, seat.ThrottleFloat, seat.SteerFloat, dt)
		-- self-righting: if the car tips over or escapes, drop it back upright
		local base = car.PrimaryPart
		local rel = floor.CFrame:PointToObjectSpace(base.Position)
		local outside = math.abs(rel.X) > floor.Size.X / 2 + 1 or math.abs(rel.Z) > floor.Size.Z / 2 + 1 or rel.Y < -3
		if base.CFrame.UpVector.Y < 0.5 or outside then
			flippedTime += dt
		else
			flippedTime = 0
		end
		if flippedTime > (outside and 0.3 or 1.2) then
			flippedTime = 0
			local look = base.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			flat = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, -1)
			local pos = outside and floor.Position or Vector3.new(base.Position.X, floor.Position.Y, base.Position.Z)
			pos += Vector3.new(0, floor.Size.Y / 2 + 1.2, 0)
			car:PivotTo(CFrame.lookAt(pos, pos + flat))
			base.AssemblyLinearVelocity = Vector3.zero
			base.AssemblyAngularVelocity = Vector3.zero
			Drive.reset(car)
		end
	end)
end

local function getHint()
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("DayNightGui", 10)
	return gui and gui:FindFirstChild("RideHint")
end

local function onCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	local hint = getHint()
	local lockConn
	local currentCar
	humanoid.Died:Connect(function()
		stopDriving(currentCar)
	end)

	local function update()
		local seat = humanoid.SeatPart
		local locked = seat ~= nil and seat:GetAttribute("Locked") == true
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not locked)
		if not hint then
			return
		end
		if seat and seat:GetAttribute("RideName") then
			hint.Visible = true
			if locked then
				hint.Text = "🔒 Ride in progress - hold on tight!"
			elseif seat:IsA("VehicleSeat") then
				hint.Text = "🚗 WASD to drive • SPACE to get out"
			else
				hint.Text = "Waiting to start • SPACE to get off"
			end
		else
			hint.Visible = false
		end
	end

	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		if lockConn then
			lockConn:Disconnect()
			lockConn = nil
		end
		local seat = humanoid.SeatPart
		if seat then
			lockConn = seat:GetAttributeChangedSignal("Locked"):Connect(update)
		end
		local car = seat and seat:IsA("VehicleSeat") and seat.Parent
		if car and CollectionService:HasTag(car, "BumperCar") then
			currentCar = car
			startDriving(seat, car)
		else
			stopDriving(currentCar)
			currentCar = nil
		end
		update()
	end)
	update()
end

if player.Character then
	task.spawn(onCharacter, player.Character)
end
player.CharacterAdded:Connect(onCharacter)
