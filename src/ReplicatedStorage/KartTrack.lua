-- Go-kart circuit v2 (east of the park): a closed Catmull-Rom loop through
-- the control points, resampled every ~4 studs. The circuit is FLAT (heights
-- and banks are all 0) so karts drive on the ground like the golf carts. Shared by the track builder, the race server (laps, checkpoints,
-- AI) and the client HUD.
local Track = {}

Track.ROAD_Y = 0.25 -- road surface height at ground level
Track.WIDTH = 36
Track.SPACING = 4
Track.CHECKPOINTS = 12 -- gates that must be passed in order every lap

-- { x, z, height above ground, bank in degrees (always tilts INTO the turn) }
-- race direction: north up the main straight, banked T1, climb to the
-- elevated crest, downhill sweeper, hairpin, back straight + kink, esses,
-- rise & dip, banked bowl and back onto the straight.
local POINTS = {
	{ 300, -300, 0, 0 },
	{ 300, -120, 0, 0 },
	{ 300, 40, 0, 0 },
	{ 305, 165, 0, 0 },
	{ 350, 275, 0, 0 },
	{ 420, 352, 0, 0 },
	{ 500, 385, 0, 0 },
	{ 600, 375, 0, 0 },
	{ 700, 350, 0, 0 },
	{ 790, 335, 0, 0 },
	{ 870, 300, 0, 0 },
	{ 920, 220, 0, 0 },
	{ 935, 120, 0, 0 },
	{ 925, 20, 0, 0 },
	{ 895, -55, 0, 0 },
	{ 845, -95, 0, 0 },
	{ 790, -75, 0, 0 },
	{ 700, -40, 0, 0 },
	{ 640, -80, 0, 0 },
	{ 590, -125, 0, 0 },
	{ 540, -100, 0, 0 },
	{ 505, -45, 0, 0 },
	{ 455, -15, 0, 0 },
	{ 410, -55, 0, 0 },
	{ 398, -140, 0, 0 },
	{ 395, -215, 0, 0 },
	{ 392, -290, 0, 0 },
	{ 395, -380, 0, 0 },
	{ 375, -455, 0, 0 },
	{ 320, -480, 0, 0 },
	{ 285, -430, 0, 0 },
}

local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local n = #POINTS
local ctrl, bankC = {}, {}
for i, p in POINTS do
	ctrl[i] = Vector3.new(p[1], Track.ROAD_Y + p[3], p[2])
end
-- signed bank: positive tilts the road down towards its right-hand side
for i, p in POINTS do
	local a, b, c = ctrl[(i - 2) % n + 1], ctrl[i], ctrl[i % n + 1]
	local d1 = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local d2 = Vector3.new(c.X - b.X, 0, c.Z - b.Z)
	local right = Vector3.new(-d1.Z, 0, d1.X)
	local sign = d2:Dot(right) >= 0 and 1 or -1
	bankC[i] = math.rad(p[4]) * sign
end

-- dense polyline (position + bank)
local dense, denseBank = {}, {}
for i = 1, n do
	local i0, i2, i3 = (i - 2) % n + 1, i % n + 1, (i + 1) % n + 1
	local p0, p1, p2, p3 = ctrl[i0], ctrl[i], ctrl[i2], ctrl[i3]
	local steps = math.max(8, math.ceil((p2 - p1).Magnitude))
	for k = 0, steps - 1 do
		local t = k / steps
		table.insert(dense, catmull(p0, p1, p2, p3, t))
		table.insert(denseBank, catmull(bankC[i0], bankC[i], bankC[i2], bankC[i3], t))
	end
end
-- resample evenly by (horizontal) distance
local function flatDist(a, b)
	return Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
end
local total = 0
local cum = { 0 }
for i = 2, #dense + 1 do
	total += flatDist(dense[i - 1], dense[(i - 1) % #dense + 1])
	cum[i] = total
end
local count = math.floor(total / Track.SPACING)
local step = total / count
local samples, banks = {}, {}
local j = 1
for s = 0, count - 1 do
	local d = s * step
	while cum[j + 1] < d do
		j += 1
	end
	local jb = j % #dense + 1
	local seg = cum[j + 1] - cum[j]
	local t = seg > 0 and (d - cum[j]) / seg or 0
	samples[s + 1] = dense[j]:Lerp(dense[jb], t)
	banks[s + 1] = denseBank[j] + (denseBank[jb] - denseBank[j]) * t
end
-- banking tilts the road about its centre line, so near the ground the low
-- (inside) edge would sink into the grass: lift those samples until the
-- inside edge sits at ground level, then smooth the lift so slopes stay gentle
do
	local lift = {}
	for s = 1, count do
		local h = samples[s].Y - Track.ROAD_Y
		lift[s] = math.max(0, Track.WIDTH / 2 * math.sin(math.abs(banks[s])) + 0.05 - h)
	end
	for _ = 1, 3 do -- widen the max so smoothing never drops below it
		local m = {}
		for s = 1, count do
			local best = 0
			for k = -6, 6 do
				best = math.max(best, lift[(s - 1 + k) % count + 1])
			end
			m[s] = best
		end
		lift = m
	end
	local smooth = {}
	for s = 1, count do
		local sum = 0
		for k = -6, 6 do
			sum += lift[(s - 1 + k) % count + 1]
		end
		smooth[s] = sum / 13
	end
	for s = 1, count do
		samples[s] += Vector3.new(0, smooth[s], 0)
	end
end

Track.Samples = samples
Track.Count = count
Track.Length = total
Track.Step = step

function Track.wrap(i)
	return (i - 1) % count + 1
end

-- centre of the road SURFACE at sample i (Y includes the height)
function Track.point(i)
	return samples[Track.wrap(i)]
end

-- height of the road surface above the ground level road
function Track.height(i)
	return samples[Track.wrap(i)].Y - Track.ROAD_Y
end

-- signed bank angle (radians) at sample i
function Track.bank(i)
	return banks[Track.wrap(i)]
end

-- unit direction of travel at sample i (horizontal)
function Track.tangent(i)
	local d = Track.point(i + 1) - Track.point(i - 1)
	return Vector3.new(d.X, 0, d.Z).Unit
end

-- unit vector to the RIGHT of travel at sample i (horizontal)
function Track.right(i)
	local t = Track.tangent(i)
	return Vector3.new(-t.Z, 0, t.X)
end

-- full road frame at sample i: position on the surface, LookVector along the
-- (sloped) direction of travel, RightVector/UpVector tilted by the banking
function Track.frame(i, bankOverride)
	local a, b = Track.point(i - 1), Track.point(i + 1)
	local fwd = (b - a).Unit
	local rightN = fwd:Cross(Vector3.yAxis).Unit
	local up = rightN:Cross(fwd)
	local bk = bankOverride or Track.bank(i)
	local c, s = math.cos(bk), math.sin(bk)
	local rightB = rightN * c - up * s
	local upB = up * c + rightN * s
	return CFrame.fromMatrix(Track.point(i), rightB, upB, -fwd)
end

-- how sharply the track bends around sample i (radians per stud)
function Track.curvature(i)
	local a, b = Track.tangent(i - 2), Track.tangent(i + 2)
	local ang = math.acos(math.clamp(a:Dot(b), -1, 1))
	return ang / (4 * step)
end

-- the sample nearest to pos (horizontally), searching from `from`
-- (back..ahead samples) or the whole loop
function Track.nearest(pos, from, back, ahead)
	local best, bestD = 1, math.huge
	if from then
		for k = -(back or 8), ahead or 30 do
			local i = Track.wrap(from + k)
			local d = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(samples[i].X, 0, samples[i].Z)).Magnitude
			if d < bestD then
				best, bestD = i, d
			end
		end
	else
		for i = 1, count do
			local d = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(samples[i].X, 0, samples[i].Z)).Magnitude
			if d < bestD then
				best, bestD = i, d
			end
		end
	end
	return best, bestD
end

-- start/finish line sits at the sample nearest (300, 40) on the main straight
Track.START = Track.nearest(Vector3.new(300, 0, 40))

-- checkpoint sample indices, evenly spaced starting at the finish line
Track.Checkpoints = {}
for c = 0, Track.CHECKPOINTS - 1 do
	Track.Checkpoints[c + 1] = Track.wrap(Track.START + math.floor(c * count / Track.CHECKPOINTS))
end

-- samples ahead of `from` to reach `to` going forward
function Track.forwardGap(from, to)
	return (to - from) % count
end

-- 4 grid slots behind the start line (2 rows of 2, staggered)
Track.GRID_SIDE = 8
function Track.gridSlot(k)
	local row = math.floor((k - 1) / 2)
	local side = ((k - 1) % 2 == 0) and -1 or 1
	local i = Track.wrap(Track.START - 3 - row * 3 - ((k - 1) % 2))
	local p = Track.point(i) + Track.right(i) * side * Track.GRID_SIDE + Vector3.new(0, 2, 0)
	return CFrame.lookAt(p, p + Track.tangent(i))
end

return Track
