-- Water park lifts: ground floor <-> slide platforms. The car rides a
-- PrismaticConstraint servo (real physics, so riders are carried smoothly).
-- Buttons: "Call Lift" on each landing, "Up" / "Down" inside the car
-- (press E / tap the prompt, or click the glowing button).
local LIFTS = workspace:WaitForChild("WaterPark"):WaitForChild("Lifts")

local DOOR_TIME = 1.2

local function prompt(parent, action, object)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object
	pp.MaxActivationDistance = 9
	pp.RequiresLineOfSight = false
	pp.HoldDuration = 0
	pp.Parent = parent
	return pp
end

local function click(part, fn)
	local cd = Instance.new("ClickDetector")
	cd.MaxActivationDistance = 14
	cd.Parent = part
	cd.MouseClick:Connect(fn)
end

local function setup(lift)
	local car = lift:WaitForChild("Car")
	local floor = car.PrimaryPart
	local slider = lift:WaitForChild("Slider")
	local travel = lift:GetAttribute("Travel")
	local door = car:WaitForChild("CarDoor")
	local gates = { Ground = lift:WaitForChild("GateBottom"), Top = lift:WaitForChild("GateTop") }
	local signs = { Ground = lift.SignBottom.Gui.Text, Top = lift.SignTop.Gui.Text }
	local screen = car.Screen.Gui.Text
	pcall(function()
		floor:SetNetworkOwner(nil)
	end)

	local at = "Ground" -- where the car is (or is heading)
	local moving = false
	local pending = nil

	local function setOpen(part, open)
		part.CanCollide = not open
		part.Transparency = open and 1 or 0.45
	end

	local upP = prompt(car.Panel, "⬆ Up to Slides", "Lift")
	local downP = prompt(car.Panel, "⬇ Down to Ground", "Lift")
	downP.UIOffset = Vector2.new(0, 60)
	local callG = prompt(lift.CallBottom, "Call Lift", "Ground floor")
	local callT = prompt(lift.CallTop, "Call Lift", "Slides floor")

	local function refresh(arrow)
		local here = at == "Ground" and "G" or "SLIDES"
		screen.Text = arrow and (arrow .. " " .. here) or here
		for floorName, label in signs do
			if arrow then
				label.Text = arrow .. "  LIFT MOVING"
				label.TextColor3 = Color3.fromRGB(255, 210, 90)
			elseif floorName == at then
				label.Text = "● LIFT HERE — HOP IN"
				label.TextColor3 = Color3.fromRGB(120, 255, 160)
			else
				label.Text = (at == "Ground" and "▼" or "▲") .. "  LIFT AT " .. (at == "Ground" and "GROUND" or "SLIDES")
				label.TextColor3 = Color3.fromRGB(120, 240, 255)
			end
		end
		upP.Enabled = not moving and at == "Ground"
		downP.Enabled = not moving and at == "Top"
		callG.Enabled = not moving and at ~= "Ground"
		callT.Enabled = not moving and at ~= "Top"
	end

	local function goTo(target)
		if moving then
			if target ~= at then
				pending = target
			end
			return
		end
		if target == at then
			return
		end
		moving = true
		-- close up
		setOpen(door, false)
		setOpen(gates[at], false)
		local arrow = target == "Top" and "▲" or "▼"
		refresh(arrow)
		task.wait(DOOR_TIME)
		slider.TargetPosition = target == "Top" and travel or 0
		at = target
		refresh(arrow)
		local t0 = os.clock()
		while math.abs(slider.CurrentPosition - slider.TargetPosition) > 0.08 and os.clock() - t0 < 20 do
			task.wait(0.05)
		end
		task.wait(0.3)
		setOpen(gates[at], true)
		setOpen(door, true)
		moving = false
		refresh()
		if pending and pending ~= at then
			local nextFloor = pending
			pending = nil
			task.wait(2.5) -- give riders time to step out
			goTo(nextFloor)
		else
			pending = nil
		end
	end

	local function req(target)
		task.spawn(goTo, target)
	end
	upP.Triggered:Connect(function()
		req("Top")
	end)
	downP.Triggered:Connect(function()
		req("Ground")
	end)
	callG.Triggered:Connect(function()
		req("Ground")
	end)
	callT.Triggered:Connect(function()
		req("Top")
	end)
	click(car.UpButton, function()
		req("Top")
	end)
	click(car.DownButton, function()
		req("Ground")
	end)
	click(lift.CallBottom, function()
		req("Ground")
	end)
	click(lift.CallTop, function()
		req("Top")
	end)

	-- start at the ground floor, doors open
	slider.TargetPosition = 0
	setOpen(gates.Ground, true)
	setOpen(gates.Top, false)
	setOpen(door, true)
	refresh()

	-- safety net: anyone who ends up inside the shaft below the car (e.g. glitched)
	-- gets put back on the nearest landing
	task.spawn(function()
		local Players = game:GetService("Players")
		local anchor = lift.Anchor
		while lift.Parent do
			task.wait(1)
			for _, p in Players:GetPlayers() do
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if r then
					local rel = anchor.CFrame:PointToObjectSpace(r.Position)
					local carY = floor.Position.Y
					if math.abs(rel.X) < 4.6 and math.abs(rel.Z) < 4.6 and r.Position.Y < carY - 1 and r.Position.Y > anchor.Position.Y - 3 then
						local out = anchor.CFrame * CFrame.new(0, 3, -9)
						p.Character:PivotTo(out)
					end
				end
			end
		end
	end)
end

for _, lift in LIFTS:GetChildren() do
	task.spawn(setup, lift)
end
