-- Arcade go-kart handling (raycast kart), shared by the driver's client
-- (player karts) and the server (AI karts). Whoever owns a kart's physics
-- calls step() on it every Heartbeat.
--
-- How it works:
--  * 4 rays at the wheel spots measure the ground. A single spring/damper
--    force along the ground normal holds the kart at ride height, so it
--    glides over seams and follows hills instead of scraping on skids.
--  * One AlignOrientation holds the kart's up-axis to the (smoothed) ground
--    normal and its heading to a script-integrated yaw. Nothing else rotates
--    the kart, so no two motors fight each other (the old shake).
--  * LinearVelocity in Plane mode drives in the ground plane: forward speed
--    is the arcade speed model, sideways speed is bled off for grip.
--    Its force limit is scaled to the kart's mass, so bumps stay bumps.
--
-- Stats come from attributes (MaxSpeed / Accel / Turn). Power-up effects are
-- server-time stamps (BoostUntil / SlowUntil / SpinUntil).
local Players = game:GetService("Players")

local K = {}

K.BRAKE = 70 -- studs/s² when braking
K.COAST = 16 -- studs/s² rolling to a stop
K.REVERSE = 18 -- top reverse speed
K.BOOST = 1.45 -- speed multiplier while boosting
K.SLOW = 0.45 -- speed multiplier while hit by a rocket

K.REST = 0.85 -- chassis centre height above the road
K.RIDE_RESPONSE = 45 -- how firmly the ride height is held (AlignPosition responsiveness)
K.RIDE_FORCE = 7 -- max ride force, in multiples of the kart's weight
K.REACH = 1.4 -- extra height still counted as "on the ground" (sticky crests)
K.RIDE_LEAD = 0.3 -- seconds the ride target leads the road on slopes (measured solver lag)
K.GRAVITY_ALONG = 0.45 -- how much hills speed you up / slow you down
K.GRIP = 15 -- how fast sideways sliding is removed at low speed (1/s)
K.GRIP_FAST = 8 -- ... and flat out: a little slide in fast corners
K.ACCEL_LOW = 1.4 -- acceleration multiplier pulling away (punchy start)
K.ACCEL_TOP = 0.35 -- ... and close to top speed (eases into it smoothly)
K.STEER_FAST = 0.9 -- share of the turn rate left at top speed
K.LEAN = 0 -- body roll in corners (off: the kart rests on its rollers, a forced tilt would lift a side)
K.PITCH = 0 -- nose lift / dip (off, same reason)
K.DOWNFORCE = 0.6 -- extra push into the road while on the ground, in multiples of the kart's weight
K.BLOCK_GAP = 12 -- real speed this far below the commanded speed ...
K.BLOCK_TIME = 0.2 -- ... for this long (s) means the kart is really blocked (wall / kart)
K.CRASH_RATE = 160 -- how fast commanded speed falls to the real speed when blocked (studs/s²)
K.DRIVE_ACCEL = 150 -- max acceleration the drive force can apply (studs/s²)
K.STEER_IN = 7 -- steering smoothing towards input (1/s)
K.STEER_OUT = 11 -- steering smoothing back to centre (1/s)
K.BUMP_RADIUS = 2.3 -- kart footprint for kart-to-kart bumps (capsule radius)
K.BUMP_HALF = 1.3 -- half length of the capsule's core segment
K.BUMP_BOUNCE = 0.75 -- how much closing speed turns into push-back
K.BUMP_STIFF = 6 -- push-back per stud of overlap
K.BUMP_DECAY = 5 -- how fast a bump push fades (1/s)

local WHEELS = {
	Vector3.new(-2.0, 0, -2.5),
	Vector3.new(2.0, 0, -2.5),
	Vector3.new(-2.0, 0, 2.5),
	Vector3.new(2.0, 0, 2.5),
}
local RAY_UP = 2.5 -- rays start this far above the chassis centre (above the hitbox top)

-- NOT a weak table: Roblox may garbage-collect an Instance's Lua wrapper while
-- the kart still exists, which silently wiped the state (speed back to 0 =
-- the kart "paused" at speed). Entries are removed when the kart goes away.
local state = {}
local watched = {}
local function watch(kart)
	if watched[kart] then
		return
	end
	watched[kart] = true
	local function gone()
		state[kart] = nil
		watched[kart] = nil
	end
	kart.Destroying:Connect(gone)
	kart.AncestryChanged:Connect(function(_, parent)
		if not parent then
			gone()
		end
	end)
end

---------------------------------------------------------------- helpers
local function yawOf(look)
	return math.atan2(-look.X, -look.Z)
end

local function lookOfYaw(yaw)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function angleDiff(a, b)
	return (a - b + math.pi) % (2 * math.pi) - math.pi
end

local function approach(x, target, rate)
	return x + math.clamp(target - x, -rate, rate)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- closest points between segments a0-a1 and b0-b1 (horizontal plane)
local function closestSegSeg(a0, a1, b0, b1)
	local d1, d2, r = a1 - a0, b1 - b0, a0 - b0
	local a, e, f = d1:Dot(d1), d2:Dot(d2), d2:Dot(r)
	local c, b = d1:Dot(r), d1:Dot(d2)
	local den = a * e - b * b
	local s = den > 1e-6 and math.clamp((b * f - c * e) / den, 0, 1) or 0
	local t = (b * s + f) / e
	if t < 0 then
		t, s = 0, math.clamp(-c / a, 0, 1)
	elseif t > 1 then
		t, s = 1, math.clamp((b - c) / a, 0, 1)
	end
	return a0 + d1 * s, b0 + d2 * t
end

local function rayParams(kart)
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.RespectCanCollide = true
	p.IgnoreWater = true
	local list = { kart }
	if kart.Parent and kart.Parent ~= workspace then
		table.insert(list, kart.Parent) -- other karts in the race folder
	end
	for _, pl in Players:GetPlayers() do
		if pl.Character then
			table.insert(list, pl.Character)
		end
	end
	-- never treat the top of a wall/barrier as road (karts climbed and tipped)
	local gk = workspace:FindFirstChild("GoKarts")
	local track = gk and gk:FindFirstChild("Track")
	local barriers = track and track:FindFirstChild("Barriers")
	if barriers then
		table.insert(list, barriers)
	end
	p.FilterDescendantsInstances = list
	return p
end

-- make sure the kart has the parts this module drives (templates already
-- have them; this is only a fallback)
local function rig(kart, c)
	local center = c:FindFirstChild("Center")
	if not center then
		center = Instance.new("Attachment")
		center.Name = "Center"
		center.Parent = c
	end
	-- ride height is held by the physics solver itself (vertical axis only),
	-- so it stays stable even when the script runs at a low frame rate
	local ap = c:FindFirstChild("Ride")
	if not ap then
		ap = Instance.new("AlignPosition")
		ap.Name = "Ride"
		ap.Mode = Enum.PositionAlignmentMode.OneAttachment
		ap.Attachment0 = center
		ap.ApplyAtCenterOfMass = true
		ap.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		ap.ForceRelativeTo = Enum.ActuatorRelativeTo.World
		ap.MaxAxesForce = Vector3.zero
		ap.Responsiveness = K.RIDE_RESPONSE
		ap.MaxVelocity = 150
		ap.Enabled = false
		ap.Parent = c
	end
	local oldSpring = c:FindFirstChild("Suspension")
	if oldSpring then
		oldSpring.Enabled = false
	end
	local ao = c:FindFirstChildOfClass("AlignOrientation")
	local av = c:FindFirstChildOfClass("AngularVelocity")
	if av then
		av.Enabled = false
	end
	return c:FindFirstChildOfClass("LinearVelocity"), ap, ao
end

-- (the seated rider is made massless and the chassis the assembly root by the
-- server in KartRace.setRiderGroup / spawnKart, so server and client agree)

local function getState(kart, c)
	local s = state[kart]
	if not s then
		watch(kart)
		local lv, ap, ao = rig(kart, c)
		s = {
			speed = 0,
			steer = 0,
			spinDir = 1,
			yaw = yawOf(c.CFrame.LookVector),
			up = Vector3.yAxis,
			lv = lv,
			ap = ap,
			ao = ao,
			params = rayParams(kart),
			paramsAt = os.clock(),
			grounded = false,
		}
		state[kart] = s
	end
	return s
end

---------------------------------------------------------------- api
function K.reset(kart)
	state[kart] = nil
	local c = kart.PrimaryPart
	if c then
		local lv = c:FindFirstChildOfClass("LinearVelocity")
		if lv then
			lv.PlaneVelocity = Vector2.zero
			lv.VectorVelocity = Vector3.zero
			local rf = c:FindFirstChild("RideForce")
			if rf then
				rf.Enabled = false
			end
		end
		local ap = c:FindFirstChild("Ride")
		if ap then
			ap.Enabled = false
		end
	end
end

function K.speed(kart)
	local s = state[kart]
	return s and s.speed or 0
end

-- extra info for visuals (wheel spin, steering, lean); nil until driven
function K.info(kart)
	return state[kart]
end

function K.effects(kart, now)
	return now < (kart:GetAttribute("BoostUntil") or 0), now < (kart:GetAttribute("SlowUntil") or 0), now < (kart:GetAttribute("SpinUntil") or 0)
end

-- throttle and steer in [-1, 1]; returns the kart's current speed
function K.step(kart, throttle, steer, dt, now)
	local c = kart.PrimaryPart
	if not c then
		return 0
	end
	local s = getState(kart, c)
	local lv, ap, ao = s.lv, s.ap, s.ao
	if not (lv and ap and ao) then
		return 0
	end
	dt = math.min(dt, 1 / 20)
	if os.clock() - s.paramsAt > 1 then
		s.params = rayParams(kart)
		s.paramsAt = os.clock()
	end

	local mass = c.AssemblyMass
	local g = workspace.Gravity
	-- push through the real centre of mass (the rider raises it): drive forces
	-- applied below it lift the nose into a wheelie when accelerating
	local center = c:FindFirstChild("Center")
	if center then
		local comL = c.CFrame:PointToObjectSpace(c.AssemblyCenterOfMass)
		if (center.Position - comL).Magnitude > 0.05 then
			center.Position = comL
		end
	end
	local cf = c.CFrame
	local up = cf.UpVector

	-- re-sync heading if something else turned the kart (teleport / reset)
	local actualYaw = yawOf(cf.LookVector)
	if math.abs(angleDiff(actualYaw, s.yaw)) > 0.7 then
		s.yaw = actualYaw
	end

	---------------------------------------------------------- ground
	local hits, hSum = {}, 0
	local maxRay = RAY_UP + K.REST + K.REACH + 1.5
	for i, off in WHEELS do
		local origin = cf:PointToWorldSpace(off) + up * RAY_UP
		local r = workspace:Raycast(origin, -up * maxRay, s.params)
		-- only drivable surfaces count: never the side of a barrier or wall
		if r and r.Normal.Y > 0.75 then
			hits[i] = r
			hSum += r.Distance - RAY_UP
		end
	end
	local nHits = 0
	for _ in hits do
		nHits += 1
	end
	local height = nHits > 0 and hSum / nHits or math.huge
	local grounded = height < K.REST + K.REACH

	-- ground normal from the hit points (plane fit), falling back to normals
	local normal = Vector3.yAxis
	if hits[1] and hits[2] and hits[3] and hits[4] then
		local front = (hits[1].Position + hits[2].Position) / 2
		local back = (hits[3].Position + hits[4].Position) / 2
		local left = (hits[1].Position + hits[3].Position) / 2
		local right = (hits[2].Position + hits[4].Position) / 2
		local n = (right - left):Cross(back - front)
		if n.Magnitude > 1e-3 then
			normal = n.Unit
		end
	elseif nHits > 0 then
		local sum = Vector3.zero
		for _, r in hits do
			sum += r.Normal
		end
		normal = sum.Unit
	end
	if normal.Y < 0 then
		normal = -normal
	end
	if normal.Y < 0.5 then
		normal = Vector3.yAxis -- never try to drive up a wall
	end
	local target = grounded and normal or Vector3.yAxis
	s.up = s.up:Lerp(target, math.min(1, dt * (grounded and 12 or 2))).Unit
	s.grounded = grounded
	s.height, s.normal = height, normal

	---------------------------------------------------------- speed model
	local maxS = kart:GetAttribute("MaxSpeed") or 60
	local accel = kart:GetAttribute("Accel") or 35
	local turn = kart:GetAttribute("Turn") or 2
	local boost, slow, spin = K.effects(kart, now)
	local cap = maxS * (boost and K.BOOST or 1) * (slow and K.SLOW or 1)

	local flatLook = lookOfYaw(s.yaw)
	local fwd = flatLook - s.up * flatLook:Dot(s.up)
	fwd = fwd.Magnitude > 1e-3 and fwd.Unit or flatLook
	local rightV = fwd:Cross(s.up).Unit
	local vel = c.AssemblyLinearVelocity

	-- blocked by a wall or a kart: the physics already slowed the real kart,
	-- so let the commanded speed follow it down (quickly, but smoothly and
	-- never more than the real loss). Small lags (seams, slopes) are ignored.
	-- Only a real, lasting block counts: a frame or two of lag never costs speed
	-- (that used to make the kart "pause" at speed).
	local actual = vel:Dot(fwd)
	if s.speed > 0 and actual < s.speed - K.BLOCK_GAP then
		s.blockedFor = (s.blockedFor or 0) + dt
	else
		s.blockedFor = 0
	end
	if s.blockedFor > K.BLOCK_TIME then
		s.speed = math.max(math.max(actual, 0) + 6, s.speed - K.CRASH_RATE * dt)
	elseif s.speed < 0 and actual > s.speed + 6 then
		s.speed = math.min(actual, 0)
	end

	-- kart-to-kart bumps. Karts don't physically collide with each other
	-- (collision group "Karts"): edge-on box contacts used to shove karts up
	-- into the air or down through the road. Instead every owner pushes its
	-- own kart sideways away from the others, using capsule shapes.
	local push = (s.push or Vector3.zero) * math.exp(-K.BUMP_DECAY * dt)
	if not s.others or os.clock() - (s.othersAt or 0) > 1 then
		s.others, s.othersAt = {}, os.clock()
		if kart.Parent and kart.Parent ~= workspace then
			for _, o in kart.Parent:GetChildren() do
				if o ~= kart and o:IsA("Model") then
					table.insert(s.others, o)
				end
			end
		end
	end
	local myF = flat(fwd).Unit
	local a0, a1 = flat(c.Position) + myF * K.BUMP_HALF, flat(c.Position) - myF * K.BUMP_HALF
	for _, o in s.others do
		local oc = o.PrimaryPart
		if oc and oc.Parent and (oc.Position - c.Position).Magnitude < 10 and math.abs(oc.Position.Y - c.Position.Y) < 3 then
			local of = flat(oc.CFrame.LookVector)
			of = of.Magnitude > 1e-3 and of.Unit or myF
			local p, q = closestSegSeg(a0, a1, flat(oc.Position) + of * K.BUMP_HALF, flat(oc.Position) - of * K.BUMP_HALF)
			local sep = p - q
			local dist = sep.Magnitude
			if dist < 2 * K.BUMP_RADIUS then
				local n = dist > 1e-3 and sep / dist or -myF
				local approachV = math.max(0, -flat(vel - oc.AssemblyLinearVelocity):Dot(n))
				local want = approachV * K.BUMP_BOUNCE + (2 * K.BUMP_RADIUS - dist) * K.BUMP_STIFF
				local have = push:Dot(n)
				if have < want then
					push += n * (want - have)
				end
				-- running into someone ahead costs speed (once per bump, not every frame)
				local frontal = -myF:Dot(n)
				local fresh = os.clock() - (s.lastHit or 0) > 0.35
				if fresh and approachV > 2 then
					s.lastHit = os.clock()
					if frontal > 0.5 and s.speed > 0 then
						s.speed = math.max(0, s.speed - approachV * frontal * 0.5)
					end
				end
				if approachV > 8 and os.clock() - (s.lastBump or 0) > 0.4 then
					s.lastBump = os.clock()
					s.bumpStrength = approachV -- visuals / camera shake can read this
				end
			end
		end
	end
	if push.Magnitude > 40 then
		push = push.Unit * 40
	end
	s.push = push

	if kart:GetAttribute("Frozen") then
		throttle, steer = 0, 0
	end

	local tgt, rate
	if spin then
		tgt, rate = s.speed * 0.5, 40
	elseif throttle > 0.05 then
		-- punchy off the line, easing in near top speed (no hard wall at the cap)
		local frac = math.clamp(s.speed / math.max(cap, 1), 0, 1)
		local curve = K.ACCEL_LOW + (K.ACCEL_TOP - K.ACCEL_LOW) * frac * frac
		tgt, rate = cap * throttle, accel * curve * (boost and 2.2 or 1)
		if s.speed < 0 then
			rate = K.BRAKE
		end
	elseif throttle < -0.05 then
		if s.speed > 1 then
			tgt, rate = 0, K.BRAKE
		else
			tgt, rate = -K.REVERSE * -throttle, accel * 0.7
		end
	else
		tgt, rate = 0, K.COAST
	end
	-- the speed always follows the pedal (like the golf carts), even if a
	-- ground ray misses for a frame
	if s.speed > cap * 1.15 + 0.5 and tgt >= 0 then
		tgt, rate = cap, 45 -- boost wore off
	end
	s.speed = approach(s.speed, tgt, rate * dt)

	---------------------------------------------------------- steering
	local steerRate = (math.abs(steer) > math.abs(s.steer) and K.STEER_IN or K.STEER_OUT) * dt
	s.steer = approach(s.steer, steer, steerRate)
	local yawRate
	if spin then
		if not s.spinning then
			s.spinning = true
			s.spinDir = math.random() < 0.5 and -1 or 1
		end
		yawRate = 11 * s.spinDir
	else
		s.spinning = false
		local sp = math.abs(s.speed)
		-- needs some speed to turn; slightly lazier steering flat out
		local gripT = math.clamp(sp / 8, 0, 1) * (1 - (1 - K.STEER_FAST) * math.clamp(sp / maxS, 0, 1))
		yawRate = -s.steer * turn * gripT * (s.speed < -0.5 and -1 or 1)
		if not grounded then
			yawRate *= 0.4
		end
	end
	s.yaw += yawRate * dt
	s.yawRate = yawRate

	-- body lean: roll outward in corners, nose lifts when accelerating and
	-- dips when braking. Smoothed so it feels like weight, not a snap.
	local lastSpeed = s.lastSpeed or s.speed
	local longAcc = (s.speed - lastSpeed) / math.max(dt, 1e-3)
	s.lastSpeed = s.speed
	local rollT, pitchT = 0, 0
	if grounded and not spin then
		rollT = -math.clamp(yawRate * s.speed / 220, -1, 1) * K.LEAN
		pitchT = math.clamp(longAcc / 70, -1, 1) * K.PITCH
	end
	s.roll = (s.roll or 0) + (rollT - (s.roll or 0)) * math.min(1, dt * 6)
	s.pitch = (s.pitch or 0) + (pitchT - (s.pitch or 0)) * math.min(1, dt * 5)

	-- orientation target: heading s.yaw, up = smoothed ground normal
	local look = lookOfYaw(s.yaw)
	local f2 = look - s.up * look:Dot(s.up)
	f2 = f2.Magnitude > 1e-3 and f2.Unit or look
	ao.CFrame = CFrame.lookAt(Vector3.zero, f2, s.up) * CFrame.Angles(s.pitch, 0, s.roll)
	ao.Responsiveness = grounded and 30 or 8
	ao.MaxTorque = mass * 2500 -- strong enough that a rider's weight can't tip it

	---------------------------------------------------------- forces
	if c.Anchored then
		ap.Enabled = false
		lv.Enabled = false
		if s.rideForce then
			s.rideForce.Enabled = false
		end
		return s.speed
	end
	ap.Enabled = false
	-- The kart RESTS on the road on two frictionless rollers (like the golf
	-- carts' skids): gravity + the road hold it down, nothing hovers it. A
	-- light downforce through the centre of mass keeps it planted at speed.
	local rf = s.rideForce
	if not rf or not rf.Parent then
		rf = c:FindFirstChild("RideForce") or Instance.new("VectorForce")
		rf.Name = "RideForce"
		rf.Attachment0 = c:FindFirstChild("Center")
		rf.ApplyAtCenterOfMass = true
		rf.RelativeTo = Enum.ActuatorRelativeTo.World
		rf.Parent = c
		s.rideForce = rf
	end
	rf.Force = Vector3.new(0, grounded and -mass * g * K.DOWNFORCE or 0, 0)
	rf.Enabled = true
	do
		-- drive in the horizontal plane like the golf carts (up/down is left to
		-- gravity and the road); sideways speed bleeds away for grip
		local fwdH = flat(fwd).Unit
		local rightH = Vector3.new(-fwdH.Z, 0, fwdH.X)
		local pushLat = push:Dot(rightH)
		local grip = K.GRIP + (K.GRIP_FAST - K.GRIP) * math.clamp(math.abs(s.speed) / maxS, 0, 1)
		local lateral = (vel:Dot(rightH) - (s.pushLat or 0)) * math.exp(-grip * dt) + pushLat
		s.pushLat = pushLat
		lv.Enabled = true
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.PrimaryTangentAxis = fwdH
		lv.SecondaryTangentAxis = rightH
		lv.PlaneVelocity = Vector2.new(s.speed + push:Dot(fwdH), lateral)
		lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
		lv.MaxForce = mass * K.DRIVE_ACCEL
	end
	return s.speed
end

return K
