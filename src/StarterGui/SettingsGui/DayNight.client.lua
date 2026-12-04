-- Day / Night toggle (per player). Night mode dims the sky, turns on every
-- park light, makes bulbs and track glow neon, and launches fireworks.
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")

local gui = script.Parent
local settingsButton = gui:WaitForChild("SettingsButton")
local menu = settingsButton:WaitForChild("Menu")
local button = menu:WaitForChild("Toggle")

-- the 🎵🌙 button opens / closes the little menu (Night Mode + music)
settingsButton.Activated:Connect(function()
	menu.Visible = not menu.Visible
	settingsButton.Text = menu.Visible and "X" or "🎵🌙"
end)
local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")

local FADE = TweenInfo.new(2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local DAY = {
	ClockTime = 14,
	Brightness = 2.5,
	Ambient = Color3.fromRGB(70, 70, 80),
	OutdoorAmbient = Color3.fromRGB(128, 128, 140),
	ExposureCompensation = 0,
}
local NIGHT = {
	ClockTime = 22.5,
	Brightness = 0.3,
	Ambient = Color3.fromRGB(20, 18, 40),
	OutdoorAmbient = Color3.fromRGB(35, 32, 70),
	ExposureCompensation = 0,
}

local isNight = false
local fireworksRunning = false

local function setNeon(part, on)
	if not part:IsA("BasePart") then
		return
	end
	if part:GetAttribute("DayMaterial") == nil then
		part:SetAttribute("DayMaterial", part.Material.Name)
		part:SetAttribute("DayColor", part.Color)
	end
	-- Neon glow strength follows colour brightness, so darken big parts at
	-- night to keep them from blowing out the screen.
	local dayColor = part:GetAttribute("DayColor")
	local dim = part:GetAttribute("NeonDim") or 0.6
	part.Material = on and Enum.Material.Neon or Enum.Material[part:GetAttribute("DayMaterial")]
	part.Color = on and dayColor:Lerp(Color3.new(0, 0, 0), 1 - dim) or dayColor
end

local function setLight(light, on)
	if light:IsA("Light") then
		light.Enabled = on
	end
end

-- new instances streaming in should match the current mode
CollectionService:GetInstanceAddedSignal("NightNeon"):Connect(function(p)
	if isNight then
		setNeon(p, true)
	end
end)
CollectionService:GetInstanceAddedSignal("NightLight"):Connect(function(l)
	setLight(l, isNight)
end)

local function firework()
	local colors = {
		Color3.fromRGB(255, 70, 90), Color3.fromRGB(80, 200, 255), Color3.fromRGB(255, 220, 70),
		Color3.fromRGB(120, 255, 120), Color3.fromRGB(255, 110, 230), Color3.fromRGB(180, 120, 255),
	}
	local color = colors[math.random(#colors)]
	local start = Vector3.new(math.random(-140, 140), 0, math.random(150, 260))
	local burst = start + Vector3.new(math.random(-20, 20), math.random(110, 160), math.random(-20, 20))

	local rocket = Instance.new("Part")
	rocket.Anchored = true
	rocket.CanCollide = false
	rocket.CanQuery = false
	rocket.CanTouch = false
	rocket.Material = Enum.Material.Neon
	rocket.Color = color
	rocket.Shape = Enum.PartType.Ball
	rocket.Size = Vector3.new(0.8, 0.8, 0.8)
	rocket.Position = start
	local trail0 = Instance.new("Attachment")
	trail0.Position = Vector3.new(0, 0.3, 0)
	trail0.Parent = rocket
	local trail1 = Instance.new("Attachment")
	trail1.Position = Vector3.new(0, -0.3, 0)
	trail1.Parent = rocket
	local trail = Instance.new("Trail")
	trail.Attachment0 = trail0
	trail.Attachment1 = trail1
	trail.Color = ColorSequence.new(color)
	trail.LightEmission = 1
	trail.Lifetime = 0.5
	trail.Transparency = NumberSequence.new(0, 1)
	trail.Parent = rocket
	rocket.Parent = workspace

	local up = TweenService:Create(rocket, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = burst })
	up:Play()
	up.Completed:Wait()
	rocket.Transparency = 1

	local att = Instance.new("Attachment")
	att.Parent = rocket
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Brightness = 3
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0.2) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Speed = NumberRange.new(35, 50)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 2.5
	pe.Acceleration = Vector3.new(0, -12, 0)
	pe.Lifetime = NumberRange.new(1.6, 2.4)
	pe.Rate = 0
	pe.Parent = att
	pe:Emit(160)

	local flash = Instance.new("PointLight")
	flash.Color = color
	flash.Range = 60
	flash.Brightness = 6
	flash.Parent = rocket
	TweenService:Create(flash, TweenInfo.new(1.5), { Brightness = 0 }):Play()
	Debris:AddItem(rocket, 4)
end

local function runFireworks()
	if fireworksRunning then
		return
	end
	fireworksRunning = true
	task.spawn(function()
		while isNight do
			for _ = 1, math.random(1, 3) do
				task.spawn(firework)
				task.wait(math.random() * 0.6)
			end
			task.wait(math.random(15, 40) / 10)
		end
		fireworksRunning = false
	end)
end

local function apply(night, instant)
	isNight = night
	local goal = night and NIGHT or DAY
	if instant then
		for k, v in goal do
			Lighting[k] = v
		end
	else
		TweenService:Create(Lighting, FADE, goal):Play()
	end
	if bloom then
		TweenService:Create(bloom, FADE, { Threshold = night and 1.5 or 2, Intensity = night and 0.35 or 0.25, Size = night and 18 or 24 }):Play()
	end
	if atmosphere then
		TweenService:Create(atmosphere, FADE, { Density = night and 0.35 or 0.25 }):Play()
	end

	-- switch lights partway through the fade so it feels like dusk
	task.delay(instant and 0 or 0.8, function()
		if isNight ~= night then
			return
		end
		local neon = CollectionService:GetTagged("NightNeon")
		for i, p in neon do
			setNeon(p, night)
			if i % 300 == 0 then
				task.wait()
			end
		end
		for _, l in CollectionService:GetTagged("NightLight") do
			setLight(l, night)
		end
	end)

	button.Text = night and "☀️ Day Mode" or "🌙 Night Mode"
	button.BackgroundColor3 = night and Color3.fromRGB(255, 170, 60) or Color3.fromRGB(40, 30, 90)
	if night then
		runFireworks()
	end
end

button.Activated:Connect(function()
	apply(not isNight, false)
end)

apply(false, true)
