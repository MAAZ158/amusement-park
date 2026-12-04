-- Kart animation (client only, purely visual): wheels roll with the kart's
-- real speed, front wheels and the steering wheel follow the actual turning
-- rate, brake lights glow when slowing down or reversing. Works for every
-- kart in the race (player and AI) because it reads the physics, not inputs.
local RunService = game:GetService("RunService")

local GK = workspace:WaitForChild("GoKarts")
local RACE = GK:WaitForChild("RaceKarts")

local WHEELBASE = 5 -- studs between front and rear axles
local MAX_STEER = math.rad(28)
local BRAKE_ON = Color3.fromRGB(255, 45, 45)
local BRAKE_OFF = Color3.fromRGB(110, 22, 22)

-- plain tables (weak Instance keys can be wiped by the GC while the kart
-- still exists); entries for karts that left the race are pruned below
local state = {}
local retryAt = {}
RACE.ChildRemoved:Connect(function(kart)
	state[kart] = nil
	retryAt[kart] = nil
end)

local function setup(kart)
	local chassis = kart:FindFirstChild("Chassis")
	local body = kart:FindFirstChild("Body")
	if not chassis or not body or #body:GetChildren() < 15 then
		return false -- not streamed in yet; try again shortly
	end
	local s = { chassis = chassis, wheels = {}, steer = 0, lastFwd = 0, brakeT = 0 }
	for _, p in body:GetChildren() do
		if p:IsA("BasePart") then
			local motor = p:FindFirstChildOfClass("Motor6D")
			if motor and p.Name:match("^Tyre_") then
				table.insert(s.wheels, {
					motor = motor,
					front = p.Name:match("^Tyre_F") ~= nil,
					radius = math.max(p.Size.Y, p.Size.Z) / 2,
					angle = 0,
				})
			elseif motor and p.Name == "SteeringWheel" then
				s.wheelMotor = motor
			elseif p.Name == "BrakeLights" then
				s.brake = p
			end
		end
	end
	return s
end

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.1)
	for _, kart in RACE:GetChildren() do
		local s = state[kart]
		if not s and os.clock() >= (retryAt[kart] or 0) then
			s = setup(kart)
			state[kart] = s
			if not s then
				retryAt[kart] = os.clock() + 0.5
			end
		end
		if s and s.chassis.Parent then
			local cf = s.chassis.CFrame
			local fwd = s.chassis.AssemblyLinearVelocity:Dot(cf.LookVector)
			local yaw = s.chassis.AssemblyAngularVelocity:Dot(cf.UpVector)

			-- steering angle that produces the turn rate we actually see
			local target = 0
			if math.abs(fwd) > 1.5 then
				target = math.clamp(math.atan(WHEELBASE * yaw / fwd), -MAX_STEER, MAX_STEER)
			end
			s.steer += (target - s.steer) * math.min(1, dt * 12)

			-- tyres are mounted turned 180°, so +angle about their X rolls forward
			for _, w in s.wheels do
				w.angle = (w.angle + fwd / w.radius * dt) % (2 * math.pi)
				local t = CFrame.Angles(w.angle, 0, 0)
				if w.front then
					t = CFrame.Angles(0, s.steer, 0) * t
				end
				w.motor.Transform = t
			end
			if s.wheelMotor then
				s.wheelMotor.Transform = CFrame.Angles(0, 0, -s.steer * 3)
			end

			-- brake lights: on while clearly slowing down or reversing
			if s.brake then
				local accel = (fwd - s.lastFwd) / math.max(dt, 1e-3)
				if (accel < -12 and fwd > 2) or fwd < -1 then
					s.brakeT = 0.25
				else
					s.brakeT -= dt
				end
				local on = s.brakeT > 0
				if s.brakeOn ~= on then
					s.brakeOn = on
					s.brake.Color = on and BRAKE_ON or BRAKE_OFF
					s.brake.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
				end
			end
			s.lastFwd = fwd
		end
	end
end)
