-- Shared bumper car handling, used by the driver's client (player cars) and
-- by the server (NPC cars). Whoever simulates a car's physics drives it.
--
-- Grip: a horizontal-plane LinearVelocity holds the car to the direction it
-- faces, so it no longer glides sideways. When two cars hit, both get a
-- bounce impulse and a short spin-out where grip is released.
local CollectionService = game:GetService("CollectionService")

local M = {}

M.FORWARD_SPEED = 30
M.REVERSE_SPEED = 15
M.ACCEL = 45
M.BRAKE = 60
M.TURN_SPEED = 3.2
M.STUN_TIME = 0.4
M.BUMP_COOLDOWN = 0.6

-- plain table (weak Instance keys can be wiped by the GC while the car still
-- exists, resetting its speed); entries are removed when the car goes away
local states = {}

local function getState(car)
	local s = states[car]
	if not s then
		s = { speed = 0, stun = 0, spin = 0, lastBump = 0 }
		states[car] = s
		local function gone()
			states[car] = nil
		end
		car.Destroying:Connect(gone)
		car.AncestryChanged:Connect(function(_, parent)
			if not parent then
				gone()
			end
		end)
	end
	return s
end

local function parts(car)
	local base = car.PrimaryPart
	return base, base:FindFirstChildOfClass("LinearVelocity"), base:FindFirstChildOfClass("AngularVelocity")
end

local function flatLook(base)
	local look = base.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
end

function M.prepare(car)
	local _, lv = parts(car)
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = 16000
end

function M.reset(car)
	local s = getState(car)
	s.speed, s.stun, s.spin = 0, 0, 0
	local _, lv, av = parts(car)
	lv.PlaneVelocity = Vector2.zero
	av.AngularVelocity = Vector3.zero
end

-- throttle/steer in [-1, 1]
function M.step(car, throttle, steer, dt)
	local base, lv, av = parts(car)
	local s = getState(car)
	local look = flatLook(base)

	if s.stun > 0 then
		s.stun -= dt
		lv.Enabled = false
		av.AngularVelocity = Vector3.new(0, s.spin * math.max(s.stun / M.STUN_TIME, 0), 0)
		s.speed = base.AssemblyLinearVelocity:Dot(look)
		return
	end
	lv.Enabled = true

	local target = throttle >= 0 and throttle * M.FORWARD_SPEED or throttle * M.REVERSE_SPEED
	local rate = (math.abs(target) < math.abs(s.speed) or target * s.speed < 0) and M.BRAKE or M.ACCEL
	local diff = target - s.speed
	s.speed += math.clamp(diff, -rate * dt, rate * dt)

	local v = look * s.speed
	lv.PlaneVelocity = Vector2.new(v.X, v.Z)

	local speedFactor = 0.55 + 0.45 * math.min(math.abs(s.speed) / M.FORWARD_SPEED, 1)
	local dir = s.speed < -1 and -1 or 1
	av.AngularVelocity = Vector3.new(0, -steer * M.TURN_SPEED * speedFactor * dir, 0)
end

local function sparks(position)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Position = position
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 150), Color3.fromRGB(255, 120, 40))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.35, 0)
	pe.Speed = NumberRange.new(12, 22)
	pe.SpreadAngle = Vector2.new(70, 70)
	pe.Acceleration = Vector3.new(0, -40, 0)
	pe.Lifetime = NumberRange.new(0.25, 0.5)
	pe.Rate = 0
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Parent = holder
	holder.Parent = workspace
	pe:Emit(25)
	game:GetService("Debris"):AddItem(holder, 1)
end

local function closestPoint(part, pos)
	local rel = part.CFrame:PointToObjectSpace(pos)
	local h = part.Size / 2
	return part.CFrame:PointToWorldSpace(Vector3.new(
		math.clamp(rel.X, -h.X, h.X),
		math.clamp(rel.Y, -h.Y, h.Y),
		math.clamp(rel.Z, -h.Z, h.Z)
	))
end

function M.bump(car, normal, strength, contact)
	local base = car.PrimaryPart
	local s = getState(car)
	s.stun = M.STUN_TIME
	s.spin = (math.random() < 0.5 and -1 or 1) * (2.5 + strength * 0.12)
	local vel = base.AssemblyLinearVelocity
	local flatVel = Vector3.new(vel.X, 0, vel.Z)
	-- remove the speed going into the obstacle, then push back out
	local into = math.min(flatVel:Dot(normal), 0)
	base.AssemblyLinearVelocity = vel - normal * into + normal * strength
	if contact then
		sparks(contact)
	end
end

-- Watch a car's bumpers. isMine() says whether this machine simulates the
-- car right now; onBump(strength) is an optional callback (camera shake).
function M.watch(car, isMine, onBump)
	local base = car.PrimaryPart
	local function touched(other)
		if not isMine() then
			return
		end
		local s = getState(car)
		local now = os.clock()
		if now - s.lastBump < M.BUMP_COOLDOWN then
			return
		end
		local otherCar = other:FindFirstAncestorWhichIsA("Model")
		local isCar = otherCar and otherCar ~= car and CollectionService:HasTag(otherCar, "BumperCar")
		local isWall = other.Name == "Wall" or other.Name == "WallCap" or other.Name == "GateBar"
		if not isCar and not isWall then
			return
		end
		local myPos = base.Position
		local point = closestPoint(isCar and otherCar.PrimaryPart or other, myPos)
		local n = myPos - point
		n = Vector3.new(n.X, 0, n.Z)
		if n.Magnitude < 0.05 then
			n = -flatLook(base)
		end
		n = n.Unit
		local otherVel = isCar and otherCar.PrimaryPart.AssemblyLinearVelocity or Vector3.zero
		local approach = -(base.AssemblyLinearVelocity - otherVel):Dot(n)
		if approach < 6 then
			return
		end
		s.lastBump = now
		local strength = math.clamp(approach * 0.8, 10, 34)
		if isWall then
			strength *= 0.6
		end
		M.bump(car, n, strength, (myPos + point) / 2)
		if onBump then
			onBump(strength)
		end
	end
	local conns = {}
	for _, p in car:GetChildren() do
		if p.Name == "Bumper" then
			table.insert(conns, p.Touched:Connect(touched))
		end
	end
	return function()
		for _, c in conns do
			c:Disconnect()
		end
	end
end

return M
