-- Procedural poses for every character that has a "Pose" / "Crouch"
-- attribute (Ice Dodgeball: charge, throw, block, crouch). Runs on each
-- client and only bends joints (joint Transform), so it never affects physics.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local rad = math.rad
local function X(d)
	return CFrame.Angles(rad(d), 0, 0)
end

-- pose -> joint offsets (R15)
local function hockeyOffsets(pose, since)
	local o = {}
	if pose == "windup" then
		local k = math.clamp(since / 0.35, 0, 1)
		o.RightShoulder = CFrame.Angles(rad(35 + 85 * k), 0, rad(10))
		o.LeftShoulder = CFrame.Angles(rad(55 + 55 * k), 0, rad(-40))
		o.Waist = CFrame.Angles(0, rad(-30 * k), 0)
	elseif pose == "shoot" and since < 0.4 then
		o.RightShoulder = CFrame.Angles(rad(65), 0, rad(10))
		o.LeftShoulder = CFrame.Angles(rad(80), 0, rad(-45))
		o.Waist = CFrame.Angles(rad(-10), rad(25), 0)
	elseif pose == "poke" and since < 0.3 then
		o.RightShoulder = CFrame.Angles(rad(75), 0, rad(10))
		o.LeftShoulder = CFrame.Angles(rad(85), 0, rad(-40))
		o.Waist = X(-15)
	else -- holding the stick
		o.RightShoulder = CFrame.Angles(rad(35), 0, rad(10))
		o.LeftShoulder = CFrame.Angles(rad(55), 0, rad(-40))
		o.Waist = CFrame.Angles(rad(-12), rad(10), 0)
		o.RightHip = X(20)
		o.LeftHip = X(20)
		o.RightKnee = X(-25)
		o.LeftKnee = X(-25)
	end
	return o
end

local function poseOffsets(pose, since, crouch, hockey)
	if hockey then
		return hockeyOffsets(pose, since)
	end
	local o = {}
	if pose == "charge" then
		local k = math.clamp(since / 0.25, 0, 1)
		o.RightShoulder = CFrame.Angles(rad(200 * k), 0, rad(-15 * k))
		o.LeftShoulder = X(55 * k)
		o.Waist = CFrame.Angles(0, rad(30 * k), 0)
	elseif pose == "throw" then
		if since < 0.09 then
			local k = since / 0.09
			o.RightShoulder = X(200 - 140 * k)
			o.LeftShoulder = X(55 - 40 * k)
			o.Waist = CFrame.Angles(rad(-12 * k), rad(30 - 55 * k), 0)
		elseif since < 0.4 then
			o.RightShoulder = X(60)
			o.LeftShoulder = X(15)
			o.Waist = CFrame.Angles(rad(-12), rad(-25), 0)
		end
	elseif pose == "block" then
		o.RightShoulder = CFrame.Angles(rad(95), 0, rad(30))
		o.LeftShoulder = CFrame.Angles(rad(95), 0, rad(-30))
		o.RightElbow = X(40)
		o.LeftElbow = X(40)
		o.Waist = X(-8)
	elseif pose == "shoot" then -- (hockey uses its own script; kept for reuse)
		o.Waist = CFrame.Angles(0, rad(-35), 0)
	end
	if crouch then
		o.RightHip = X(65)
		o.LeftHip = X(65)
		o.RightKnee = X(-95)
		o.LeftKnee = X(-95)
		o.Waist = (o.Waist or CFrame.identity) * X(-18)
	end
	return o
end

local JOINTS = { "RightShoulder", "LeftShoulder", "Waist", "RightElbow", "LeftElbow", "RightHip", "LeftHip", "RightKnee", "LeftKnee" }
-- [model] = { joints = {name = joint}, cur = {name = CFrame}, base = {name = CFrame}, set = {name = CFrame} }
-- Works with Motor6D and the newer AnimationConstraint joints: both have a
-- Transform that the Animator writes each frame; we layer our offset on top
-- right before physics (PreSimulation).
local tracked = {}

local function track(model)
	if tracked[model] or not model:FindFirstChild("UpperTorso") then
		return
	end
	local rec = { joints = {}, cur = {}, base = {}, set = {} }
	for _, name in JOINTS do
		for _, j in model:GetDescendants() do
			if j.Name == name and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then
				rec.joints[name] = j
				rec.cur[name] = CFrame.identity
				break
			end
		end
	end
	tracked[model] = rec
end

local function candidates()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	local arena = workspace:FindFirstChild("SnowZone")
	arena = arena and arena:FindFirstChild("SnowballArena")
	arena = arena and arena:FindFirstChild("DodgeArena")
	if arena then
		for _, m in arena:GetChildren() do
			if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then
				table.insert(list, m)
			end
		end
	end
	local rink = workspace:FindFirstChild("SnowZone") and workspace.SnowZone:FindFirstChild("HockeyRink")
	local bots = rink and rink:FindFirstChild("Bots")
	if bots then
		for _, m in bots:GetChildren() do
			table.insert(list, m)
		 end
	end
	return list
end

-- find characters that need posing a few times a second
task.spawn(function()
	while true do
		for _, m in candidates() do
			local p, c = m:GetAttribute("Pose"), m:GetAttribute("Crouch")
			if (p and p ~= "") or c then
				track(m)
			end
		end
		task.wait(0.2)
	end
end)

local function angleOf(cf)
	local _, ang = cf:ToAxisAngle()
	return math.abs(ang)
end

RunService.PreSimulation:Connect(function(dt)
	local sNow = workspace:GetServerTimeNow()
	local a = math.min(1, dt * 16)
	for model, rec in tracked do
		if not model.Parent then
			tracked[model] = nil
			continue
		end
		local pose = model:GetAttribute("Pose")
		local since = sNow - (model:GetAttribute("PoseAt") or 0)
		local crouch = model:GetAttribute("Crouch") == true
		local hockey = model:GetAttribute("HockeyTeam") ~= nil and model:FindFirstChild("HockeyStick") ~= nil
		local want = poseOffsets(pose, since, crouch, hockey)
		local fast = pose == "throw" and since < 0.12
		local idle = true
		for name, j in rec.joints do
			if not j.Parent then
				continue
			end
			local target = want[name] or CFrame.identity
			local cur = rec.cur[name]:Lerp(target, fast and math.min(1, dt * 40) or a)
			rec.cur[name] = cur
			-- if nothing animated this joint since last frame, reuse the last base
			local t = j.Transform
			local base = (rec.set[name] and t == rec.set[name]) and rec.base[name] or t
			rec.base[name] = base
			local out = cur * base
			j.Transform = out
			rec.set[name] = out
			if want[name] or angleOf(cur) > 0.01 then
				idle = false
			end
		end
		if idle and (not pose or pose == "") and not crouch and not hockey then
			for name, j in rec.joints do
				if j.Parent and rec.base[name] then
					j.Transform = rec.base[name]
				end
			end
			tracked[model] = nil
		end
	end
end)
