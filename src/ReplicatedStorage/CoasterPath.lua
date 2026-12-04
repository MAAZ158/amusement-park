-- Roller coaster track: closed Catmull-Rom spline through control points,
-- resampled by arc length so rides move at a controllable speed.
local Path = {}

local P = {
	Vector3.new(-40, 3, 110), Vector3.new(0, 3, 110), Vector3.new(30, 3, 110),
	Vector3.new(60, 18, 110), Vector3.new(88, 58, 111), Vector3.new(108, 75, 116),
	Vector3.new(126, 72, 128), Vector3.new(138, 30, 148), Vector3.new(136, 8, 176),
	Vector3.new(122, 28, 212), Vector3.new(92, 44, 234), Vector3.new(52, 38, 242),
	Vector3.new(20, 14, 236), Vector3.new(-12, 34, 230), Vector3.new(-42, 12, 224),
	Vector3.new(-88, 10, 214), Vector3.new(-124, 26, 190), Vector3.new(-132, 20, 158),
	Vector3.new(-116, 12, 134), Vector3.new(-90, 5, 116), Vector3.new(-65, 3, 110),
}
Path.ControlPoints = P
Path.StationPoint = Vector3.new(0, 3, 110)

local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local samples = {}
local n = #P
for i = 1, n do
	local p0, p1, p2, p3 = P[(i - 2) % n + 1], P[i], P[i % n + 1], P[(i + 1) % n + 1]
	for k = 0, 29 do
		local v = catmull(p0, p1, p2, p3, k / 30)
		table.insert(samples, Vector3.new(v.X, math.max(v.Y, 2), v.Z))
	end
end
table.insert(samples, samples[1])

local cum = { 0 }
for i = 2, #samples do
	cum[i] = cum[i - 1] + (samples[i] - samples[i - 1]).Magnitude
end
local total = cum[#samples]
Path.Length = total

function Path.PointAt(s)
	s = s % total
	local lo, hi = 1, #samples
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if cum[mid] <= s then lo = mid else hi = mid end
	end
	local seg = cum[hi] - cum[lo]
	local t = seg > 0 and (s - cum[lo]) / seg or 0
	return samples[lo]:Lerp(samples[hi], t)
end

function Path.CFrameAt(s)
	local a = Path.PointAt(s - 0.75)
	local b = Path.PointAt(s + 0.75)
	local p = Path.PointAt(s)
	return CFrame.lookAt(p, p + (b - a))
end

-- arc-length of the station point and the highest point (top of lift hill)
local bestD, bestS, topY, topS = math.huge, 0, -math.huge, 0
for i = 1, #samples - 1 do
	local d = (samples[i] - Path.StationPoint).Magnitude
	if d < bestD then bestD, bestS = d, cum[i] end
	if samples[i].Y > topY then topY, topS = samples[i].Y, cum[i] end
end
Path.StationS = bestS
Path.TopS = topS
Path.TopY = topY

return Path
