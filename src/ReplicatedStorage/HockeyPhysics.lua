-- Shared 2D puck physics for the hockey rink (server simulates, clients
-- predict with the same maths). Coordinates are (x, z) relative to the
-- centre of the ice; x runs along the rink (goals at x = ±GoalLine).
local P = {}

P.PUCK_R = 0.6
P.FRICTION = 0.3 -- exponential slow-down per second (ice glide)
P.DRAG = 2.5 -- small constant slow-down (studs/s²) so it settles
P.BOARD_E = 0.72 -- bounciness off the boards
P.POST_E = 0.55
P.MAX_SPEED = 160

function P.geometry(rink)
	return {
		C = rink:GetAttribute("Center"),
		HL = rink:GetAttribute("HalfLength"),
		HW = rink:GetAttribute("HalfWidth"),
		R = rink:GetAttribute("CornerRadius"),
		GL = rink:GetAttribute("GoalLine"),
		GW = rink:GetAttribute("GoalHalfWidth"),
		GD = rink:GetAttribute("GoalDepth"),
	}
end

-- world <-> rink space
function P.toLocal(g, pos)
	return Vector2.new(pos.X - g.C.X, pos.Z - g.C.Z)
end
function P.toWorld(g, v2, yOffset)
	return Vector3.new(g.C.X + v2.X, g.C.Y + (yOffset or 0), g.C.Z + v2.Y)
end

-- keep a point inside the rounded boards (margin = distance from the boards)
function P.clampInside(g, p, margin)
	local ax, az = g.HL - g.R, g.HW - g.R
	local q = Vector2.new(math.clamp(p.X, -ax, ax), math.clamp(p.Y, -az, az))
	local d = p - q
	local lim = g.R - margin
	if d.Magnitude > lim then
		return q + d.Unit * lim, d.Unit
	end
	return p, nil
end

-- the goal nets are solid boxes behind each goal line, open at the front
local function goalBox(g, p, v, p0, out)
	for _, s in { -1, 1 } do
		local r = P.PUCK_R
		local sx, sx0 = s * p.X, s * p0.X
		local front, back = g.GL, g.GL + g.GD
		if sx > front - r and sx < back + r and math.abs(p.Y) < g.GW + r then
			-- crossed the goal line through the mouth = goal
			if sx0 <= front and sx >= front and math.abs(p.Y) < g.GW - r * 0.3 then
				out.goal = s
				return Vector2.new(s * (front + 1.2), p.Y), Vector2.zero
			end
			if math.abs(p0.Y) >= g.GW + r - 0.05 then -- from the side
				local sz = p0.Y > 0 and 1 or -1
				out.post = math.max(out.post or 0, math.abs(v.Y))
				return Vector2.new(p.X, sz * (g.GW + r)), Vector2.new(v.X * 0.9, -v.Y * P.POST_E)
			elseif sx0 >= back + r - 0.05 then -- from behind
				out.post = math.max(out.post or 0, math.abs(v.X))
				return Vector2.new(s * (back + r), p.Y), Vector2.new(-v.X * P.POST_E, v.Y * 0.9)
			elseif sx0 < front and math.abs(p.Y) >= g.GW - r * 0.3 then -- hit a post from the front
				out.post = math.max(out.post or 0, math.abs(v.X))
				return Vector2.new(s * (front - r), p.Y), Vector2.new(-v.X * P.POST_E, v.Y)
			end
		end
	end
	return p, v
end

-- advance the puck; returns pos, vel, events { bounce = speed, post = speed, goal = ±1 }
function P.step(g, p, v, dt)
	local out = {}
	if v.Magnitude > P.MAX_SPEED then
		v = v.Unit * P.MAX_SPEED
	end
	local n = math.max(1, math.ceil(v.Magnitude * dt / 0.5))
	local h = dt / n
	for _ = 1, n do
		local p0 = p
		p = p + v * h
		-- boards
		local clamped, normal = P.clampInside(g, p, P.PUCK_R)
		if normal then
			p = clamped
			local vn = v:Dot(normal)
			if vn > 0 then
				out.bounce = math.max(out.bounce or 0, vn)
				v = (v - normal * vn * (1 + P.BOARD_E)) * 0.97
			end
		end
		-- nets
		p, v = goalBox(g, p, v, p0, out)
		if out.goal then
			return p, Vector2.zero, out
		end
		-- glide friction
		local sp = v.Magnitude
		if sp > 0 then
			sp = math.max(0, sp * math.exp(-P.FRICTION * h) - P.DRAG * h)
			v = sp > 0.05 and v.Unit * sp or Vector2.zero
		end
	end
	return p, v, out
end

-- did a carried puck move from p0 to p1 into a net? (returns ±1 or nil)
function P.carriedGoal(g, p0, p1)
	for _, s in { -1, 1 } do
		if s * p0.X <= g.GL and s * p1.X > g.GL and math.abs(p1.Y) < g.GW - P.PUCK_R * 0.3 then
			return s
		end
	end
	return nil
end

return P
