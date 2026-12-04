-- Bumper Battle HUD: round status, your car's health, hit flashes,
-- floating damage numbers and the winner banner. The server decides all
-- damage; this script only shows it.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local player = Players.LocalPlayer

local battle = game.ReplicatedStorage:WaitForChild("BumperBattle")
local ride = workspace:WaitForChild("Rides"):WaitForChild("BumperCars")
local floor = ride:WaitForChild("Arena"):WaitForChild("Floor")
local MAX_HP = 100
local NEAR = 80

local PANEL = Color3.fromRGB(18, 24, 38)
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local gui = new("ScreenGui", { Name = "BumperBattleGui", ResetOnSpawn = false, IgnoreGuiInset = true }, player:WaitForChild("PlayerGui"))

-- red edge flash when your car gets hit
local vignette = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0 }, gui)
local vStroke = new("UIStroke", { Color = Color3.fromRGB(255, 30, 30), Thickness = 40, Transparency = 1 }, vignette)

-- status banner
local banner = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(420, 44), BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, Visible = false }, gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, banner)
new("UIStroke", { Color = Color3.fromRGB(255, 120, 120), Transparency = 0.5, Thickness = 1.5 }, banner)
local bannerText = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Font = Enum.Font.GothamBold, TextSize = 17, TextColor3 = Color3.new(1, 1, 1), Text = "" }, banner)
local feed = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 120), Size = UDim2.fromOffset(420, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.fromRGB(255, 210, 150), TextStrokeTransparency = 0.4, Text = "", Visible = false }, gui)

-- your health
local hpFrame = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.fromOffset(360, 46), BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, Visible = false }, gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, hpFrame)
new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0, 90, 1, 0), Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Text = "🚗 CAR HP" }, hpFrame)
local hpBack = new("Frame", { Position = UDim2.fromOffset(104, 13), Size = UDim2.new(1, -170, 0, 20), BackgroundColor3 = Color3.fromRGB(40, 40, 52), BorderSizePixel = 0 }, hpFrame)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, hpBack)
local hpFill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(90, 220, 110), BorderSizePixel = 0 }, hpBack)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, hpFill)
local hpText = new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.new(0, 56, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Color3.new(1, 1, 1), Text = "100" }, hpFrame)

-- winner banner
local big = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromOffset(760, 100), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 60, TextColor3 = Color3.fromRGB(255, 215, 80), TextStrokeTransparency = 0.2, Text = "", Visible = false }, gui)
local bigScale = new("UIScale", {}, big)

local function myCar()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local car = seat and seat.Parent
	if car and CollectionService:HasTag(car, "BumperCar") then
		return car
	end
end

local function isNear()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root and (root.Position - floor.Position).Magnitude < NEAR
end

local function popNumber(car, amount)
	local base = car.PrimaryPart
	if not base then
		return
	end
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(80, 36), StudsOffset = Vector3.new(math.random(-10, 10) / 10, 4, 0), AlwaysOnTop = true, MaxDistance = 100 }, base)
	local t = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = amount >= 18 and Color3.fromRGB(255, 70, 50) or Color3.fromRGB(255, 200, 60), TextStrokeTransparency = 0.2, Text = "-" .. amount }, bb)
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = bb.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.9), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(bb, 1)
end

local function watchCar(car)
	car:GetAttributeChangedSignal("HitId"):Connect(function()
		if not isNear() and myCar() ~= car then
			return
		end
		popNumber(car, car:GetAttribute("LastHit") or 0)
		if myCar() == car then
			vStroke.Transparency = 0.25
			TweenService:Create(vStroke, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		end
	end)
end
for _, car in CollectionService:GetTagged("BumperCar") do
	watchCar(car)
end
CollectionService:GetInstanceAddedSignal("BumperCar"):Connect(watchCar)

local feedToken = 0
battle:GetAttributeChangedSignal("FeedId"):Connect(function()
	if not isNear() and not myCar() then
		return
	end
	feedToken += 1
	local my = feedToken
	feed.Text = battle:GetAttribute("Feed") or ""
	feed.Visible = true
	task.delay(3, function()
		if my == feedToken then
			feed.Visible = false
		end
	end)
end)

battle:GetAttributeChangedSignal("WinnerId"):Connect(function()
	if not isNear() and not myCar() then
		return
	end
	big.Text = "🏆 " .. (battle:GetAttribute("Winner") or "")
	big.Visible = true
	big.TextTransparency = 0
	bigScale.Scale = 1.5
	TweenService:Create(bigScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(5, function()
		big.Visible = false
	end)
end)

local lastCountdown = nil
RunService.RenderStepped:Connect(function()
	local car = myCar()
	local near = car ~= nil or isNear()
	local phase = battle:GetAttribute("Phase") or "Open"
	banner.Visible = near
	if near then
		local now = workspace:GetServerTimeNow()
		if phase == "Open" then
			bannerText.Text = "🚗 BUMPER BATTLE • needs 2+ drivers (bots count!)"
		elseif phase == "Countdown" then
			local left = math.max(1, math.ceil((battle:GetAttribute("StartsAt") or now) - now))
			bannerText.Text = "⚠️ Battle starts in " .. left .. "… every car gets 100 HP!"
			if left ~= lastCountdown and car then
				lastCountdown = left
			end
		elseif phase == "Battle" then
			local left = math.max(0, math.floor((battle:GetAttribute("EndsAt") or now) - now))
			bannerText.Text = string.format("💥 BATTLE • %d cars left • %d:%02d", battle:GetAttribute("Alive") or 0, left // 60, left % 60)
		else
			bannerText.Text = battle:GetAttribute("Message") or ""
		end
	end
	local hp = car and car:GetAttribute("HP")
	hpFrame.Visible = hp ~= nil
	if hp then
		local f = math.clamp(hp / MAX_HP, 0, 1)
		hpFill.Size = UDim2.fromScale(f, 1)
		hpFill.BackgroundColor3 = f > 0.5 and Color3.fromRGB(90, 220, 110) or (f > 0.25 and Color3.fromRGB(255, 200, 60) or Color3.fromRGB(255, 70, 70))
		hpText.Text = tostring(math.ceil(hp))
	end
end)
