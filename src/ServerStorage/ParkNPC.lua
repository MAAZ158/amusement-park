-- Builds friendly R15 NPCs (park visitors and stall vendors) and plays
-- the standard walk / idle / wave animations on them from the server.
local Players = game:GetService("Players")

local ParkNPC = {}

local ANIMS = {
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
	wave = "rbxassetid://507770239",
	hold = "rbxassetid://507768375", -- arm out holding a tool
}

local SKIN = {
	Color3.fromRGB(255, 224, 189), Color3.fromRGB(241, 194, 155), Color3.fromRGB(214, 160, 120),
	Color3.fromRGB(170, 112, 78), Color3.fromRGB(120, 76, 52), Color3.fromRGB(88, 56, 40),
}
local SHIRTS = {
	Color3.fromRGB(255, 90, 100), Color3.fromRGB(70, 150, 255), Color3.fromRGB(90, 210, 130),
	Color3.fromRGB(255, 200, 60), Color3.fromRGB(180, 110, 255), Color3.fromRGB(255, 140, 200),
	Color3.fromRGB(255, 150, 60), Color3.fromRGB(60, 200, 210), Color3.fromRGB(245, 245, 245),
}
local PANTS = {
	Color3.fromRGB(40, 60, 120), Color3.fromRGB(50, 50, 60), Color3.fromRGB(110, 80, 60),
	Color3.fromRGB(200, 190, 160), Color3.fromRGB(70, 100, 70), Color3.fromRGB(30, 90, 160),
}
local HAIR = {
	Color3.fromRGB(40, 28, 20), Color3.fromRGB(90, 55, 30), Color3.fromRGB(200, 160, 90),
	Color3.fromRGB(150, 60, 30), Color3.fromRGB(20, 20, 20), Color3.fromRGB(230, 220, 200),
}

local function pick(t, rng)
	return t[rng:NextInteger(1, #t)]
end

local function weldTo(part, to, cf)
	part.CFrame = to.CFrame * cf
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = part
	w.Parent = part
	part.Parent = to.Parent
	return part
end

-- Simple part-built hair so it works without catalog assets.
local function addHair(model, color, rng)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local s = head.Size
	local cap = Instance.new("Part")
	cap.Name = "Hair"
	cap.Shape = Enum.PartType.Ball
	cap.Size = Vector3.new(s.X * 1.08, s.Y * 0.85, s.Z * 1.08)
	cap.Color = color
	cap.Material = Enum.Material.SmoothPlastic
	weldTo(cap, head, CFrame.new(0, s.Y * 0.22, s.Z * 0.06))
	local style = rng:NextInteger(1, 3)
	if style == 2 then -- ponytail
		local tail = Instance.new("Part")
		tail.Name = "Hair"
		tail.Shape = Enum.PartType.Ball
		tail.Size = Vector3.new(0.45, 0.9, 0.45)
		tail.Color = color
		tail.Material = Enum.Material.SmoothPlastic
		weldTo(tail, head, CFrame.new(0, 0, s.Z * 0.6) * CFrame.Angles(math.rad(-25), 0, 0))
	elseif style == 3 then -- cap
		local hat = Instance.new("Part")
		hat.Name = "Cap"
		hat.Shape = Enum.PartType.Ball
		hat.Size = Vector3.new(s.X * 1.12, s.Y * 0.7, s.Z * 1.12)
		hat.Color = pick(SHIRTS, rng)
		hat.Material = Enum.Material.SmoothPlastic
		weldTo(hat, head, CFrame.new(0, s.Y * 0.32, 0))
		local brim = Instance.new("Part")
		brim.Name = "Cap"
		brim.Size = Vector3.new(s.X * 0.9, 0.08, s.Z * 0.6)
		brim.Color = hat.Color
		weldTo(brim, head, CFrame.new(0, s.Y * 0.28, -s.Z * 0.65))
	end
end

-- opts: name, shirt, pants, skin, hair, rng
function ParkNPC.make(opts)
	opts = opts or {}
	local rng = opts.rng or Random.new()
	local desc = Instance.new("HumanoidDescription")
	local skin = opts.skin or pick(SKIN, rng)
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = opts.shirt or pick(SHIRTS, rng)
	local pants = opts.pants or pick(PANTS, rng)
	desc.LeftLegColor = pants
	desc.RightLegColor = pants
	desc.HeightScale = opts.height or rng:NextNumber(0.9, 1.05)
	desc.WidthScale = rng:NextNumber(0.9, 1)
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		warn("NPC could not be created:", model)
		return nil
	end
	model.Name = opts.name or "Visitor"
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = opts.name or ""
	hum.DisplayDistanceType = opts.name and Enum.HumanoidDisplayDistanceType.Viewer or Enum.HumanoidDisplayDistanceType.None
	hum.NameDisplayDistance = 30
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.UseJumpPower = true
	hum.JumpPower = 0
	if opts.hair ~= false then
		addHair(model, opts.hairColor or pick(HAIR, rng), rng)
	end
	model:SetAttribute("ParkNPC", true)
	return model, hum
end

-- Loads the animation tracks once the model is in the workspace.
function ParkNPC.animate(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local tracks = {}
	for name, id in ANIMS do
		local a = Instance.new("Animation")
		a.AnimationId = id
		tracks[name] = animator:LoadAnimation(a)
	end
	tracks.idle.Looped = true
	tracks.idle.Priority = Enum.AnimationPriority.Idle
	tracks.walk.Looped = true
	tracks.walk.Priority = Enum.AnimationPriority.Movement
	tracks.wave.Priority = Enum.AnimationPriority.Action
	tracks.hold.Looped = true
	tracks.hold.Priority = Enum.AnimationPriority.Action
	tracks.idle:Play()

	-- hold the arm out whenever carrying something (food, trash)
	local function updateHold()
		if model:FindFirstChildOfClass("Tool") then
			if not tracks.hold.IsPlaying then
				tracks.hold:Play(0.2)
			end
		elseif tracks.hold.IsPlaying then
			tracks.hold:Stop(0.2)
		end
	end
	model.ChildAdded:Connect(updateHold)
	model.ChildRemoved:Connect(function()
		task.defer(updateHold)
	end)
	updateHold()

	-- switch between walk and idle based on actual movement speed
	local walking = false
	hum.Running:Connect(function(speed)
		if speed > 0.5 and not walking then
			walking = true
			tracks.walk:Play(0.2)
		elseif speed <= 0.5 and walking then
			walking = false
			tracks.walk:Stop(0.25)
		end
		if walking then
			tracks.walk:AdjustSpeed(math.max(speed / 12, 0.5))
		end
	end)
	return tracks
end

return ParkNPC
