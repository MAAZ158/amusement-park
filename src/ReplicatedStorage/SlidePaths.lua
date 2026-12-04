-- Water slide paths: open Catmull-Rom splines resampled by arc length,
-- shared by the slide geometry and WaterParkController (riding).
local SlidePaths = {}

local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local function build(points)
	local samples = {}
	local n = #points
	for i = 1, n - 1 do
		local p0 = points[math.max(i - 1, 1)]
		local p1, p2 = points[i], points[i + 1]
		local p3 = points[math.min(i + 2, n)]
		local steps = math.max(4, math.ceil((p2 - p1).Magnitude / 1.5))
		for k = 0, steps - 1 do
			table.insert(samples, catmull(p0, p1, p2, p3, k / steps))
		end
	end
	table.insert(samples, points[n])
	local cum = { 0 }
	for i = 2, #samples do
		cum[i] = cum[i - 1] + (samples[i] - samples[i - 1]).Magnitude
	end
	local path = { Samples = samples, Length = cum[#samples], StartY = samples[1].Y }
	function path.PointAt(s)
		s = math.clamp(s, 0, path.Length)
		local lo, hi = 1, #samples
		while hi - lo > 1 do
			local mid = (lo + hi) // 2
			if cum[mid] <= s then lo = mid else hi = mid end
		end
		local seg = cum[hi] - cum[lo]
		local t = seg > 0 and (s - cum[lo]) / seg or 0
		return samples[lo]:Lerp(samples[hi], t)
	end
	function path.CFrameAt(s)
		local a = path.PointAt(s - 0.75)
		local b = path.PointAt(s + 0.75)
		local p = path.PointAt(s)
		if (b - a).Magnitude < 0.01 then
			b = a + Vector3.new(0, 0, -1)
		end
		return CFrame.lookAt(p, p + (b - a))
	end
	return path
end

-- Tornado Twister: stair tower at (40, 650), spiral around (85, 600), splash pool at (61, 512)
do
	local pts = { Vector3.new(40, 93, 640), Vector3.new(46, 91, 632), Vector3.new(58, 88, 624) }
	local H, R = Vector3.new(85, 0, 600), 24
	local a0 = math.atan2(24, -27)
	local a1 = math.pi * 5 -- exits heading south (-Z)
	local y0, y1 = 86, 12
	local N = 44
	for i = 0, N do
		local t = i / N
		local a = a0 + (a1 - a0) * t
		table.insert(pts, Vector3.new(H.X + R * math.cos(a), y0 + (y1 - y0) * t, H.Z + R * math.sin(a)))
	end
	local ex = H.X - R
	table.insert(pts, Vector3.new(ex, 7, 568))
	table.insert(pts, Vector3.new(ex, 3.5, 540))
	table.insert(pts, Vector3.new(ex, 2.2, 524))
	SlidePaths.Tornado = build(pts)
	SlidePaths.Tornado.Name = "Tornado Twister"
	SlidePaths.Tornado.Pool = Vector3.new(ex, 0, 512)
end

-- Mega Drop: stair tower at (255, 668), steep straight drops with a bump
do
	local pts = {
		Vector3.new(255, 103, 656), Vector3.new(255, 102, 648), Vector3.new(255, 96, 640),
		Vector3.new(255, 66, 616), Vector3.new(255, 38, 592), Vector3.new(255, 33, 582),
		Vector3.new(255, 35, 574), Vector3.new(255, 22, 558), Vector3.new(255, 15, 546),
		Vector3.new(255, 16, 538), Vector3.new(255, 7, 520), Vector3.new(255, 3.5, 504),
		Vector3.new(255, 2.2, 492),
	}
	SlidePaths.MegaDrop = build(pts)
	SlidePaths.MegaDrop.Name = "Mega Drop"
	SlidePaths.MegaDrop.Pool = Vector3.new(255, 0, 480)
end

return SlidePaths
