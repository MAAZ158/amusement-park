-- Park food: builds edible food tools (3 bites each) and the trash left over.
-- Shared by the food stalls (players) and the park visitors (NPCs).
local TweenService = game:GetService("TweenService")

local Foods = {}

local ROT_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinder axis along Z
local ROT_UP = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis vertical

local BUN = Color3.fromRGB(222, 160, 90)
local SAUSAGE = Color3.fromRGB(176, 70, 50)
local STICK = Color3.fromRGB(245, 235, 210)

-- Each piece: { size, offset CFrame, colour, shape?, bite?, material? }
-- bite = which bite removes the piece (1 goes first). No bite = stays to the end.
local function hotDog()
	local p = {}
	for i = 1, 3 do
		local z = (2 - i) * 0.55 -- bite 1 is the far end
		table.insert(p, { Vector3.new(0.55, 0.38, 0.56), CFrame.new(0, 0, -z), BUN, nil, i })
		table.insert(p, { Vector3.new(0.56, 0.3, 0.3), CFrame.new(0, 0.17, -z) * ROT_Z, SAUSAGE, Enum.PartType.Cylinder, i })
		table.insert(p, { Vector3.new(0.09, 0.05, 0.5), CFrame.new(0, 0.33, -z) * CFrame.Angles(0, (i % 2 == 0) and 0.4 or -0.4, 0), Color3.fromRGB(255, 205, 30), nil, i })
	end
	table.insert(p, { Vector3.new(0.3, 0.26, 0.26), CFrame.new(0, 0.17, -0.95) * CFrame.Angles(0, math.rad(90), 0), SAUSAGE, Enum.PartType.Cylinder, 1 })
	table.insert(p, { Vector3.new(0.3, 0.26, 0.26), CFrame.new(0, 0.17, 0.95) * CFrame.Angles(0, math.rad(90), 0), SAUSAGE, Enum.PartType.Cylinder, 3 })
	return p
end

local function cottonCandy()
	local pink = Color3.fromRGB(255, 150, 205)
	return {
		{ Vector3.new(1.8, 0.12, 0.12), CFrame.new(0, 0.4, 0) * ROT_UP, STICK, Enum.PartType.Cylinder },
		{ Vector3.new(1.25, 1.25, 1.25), CFrame.new(0, 1.55, 0), pink, Enum.PartType.Ball, 3, Enum.Material.Sand },
		{ Vector3.new(0.95, 0.95, 0.95), CFrame.new(0.35, 1.95, -0.2), Color3.fromRGB(255, 175, 220), Enum.PartType.Ball, 2, Enum.Material.Sand },
		{ Vector3.new(0.85, 0.85, 0.85), CFrame.new(-0.35, 1.9, 0.25), Color3.fromRGB(190, 160, 255), Enum.PartType.Ball, 1, Enum.Material.Sand },
	}
end

local function lollipop()
	local face = ROT_Z * CFrame.Angles(0, 0, 0)
	return {
		{ Vector3.new(1.6, 0.1, 0.1), CFrame.new(0, 0.3, 0) * ROT_UP, STICK, Enum.PartType.Cylinder },
		{ Vector3.new(0.16, 1.15, 1.15), CFrame.new(0, 1.55, 0) * face, Color3.fromRGB(255, 60, 120), Enum.PartType.Cylinder, 1 },
		{ Vector3.new(0.2, 0.85, 0.85), CFrame.new(0, 1.55, 0) * face, Color3.fromRGB(255, 255, 255), Enum.PartType.Cylinder, 2 },
		{ Vector3.new(0.24, 0.5, 0.5), CFrame.new(0, 1.55, 0) * face, Color3.fromRGB(80, 200, 255), Enum.PartType.Cylinder, 3 },
	}
end

local function popcornBox(withCorn)
	local red = Color3.fromRGB(225, 40, 50)
	local white = Color3.fromRGB(250, 250, 245)
	local p = {
		{ Vector3.new(0.8, 1.0, 0.8), CFrame.new(0, 0.45, 0), red },
		{ Vector3.new(0.84, 1.0, 0.18), CFrame.new(0, 0.45, -0.2), white },
		{ Vector3.new(0.84, 1.0, 0.18), CFrame.new(0, 0.45, 0.2), white },
		{ Vector3.new(0.18, 1.0, 0.84), CFrame.new(-0.2, 0.45, 0), white },
		{ Vector3.new(0.18, 1.0, 0.84), CFrame.new(0.2, 0.45, 0), white },
	}
	if withCorn then
		local rng = Random.new(7)
		for i = 1, 12 do
			local layer = (i - 1) % 3 + 1 -- top kernels go first
			local y = 0.95 + (4 - layer) * 0.12
			local off = CFrame.new(rng:NextNumber(-0.27, 0.27), y + rng:NextNumber(0, 0.1), rng:NextNumber(-0.27, 0.27))
			local size = rng:NextNumber(0.26, 0.34)
			table.insert(p, { Vector3.one * size, off, Color3.fromRGB(255, 240, 190), Enum.PartType.Ball, 4 - layer })
		end
	end
	return p
end

local function iceCream()
	local cone = Color3.fromRGB(214, 160, 90)
	local p = {}
	local widths = { 0.18, 0.3, 0.42, 0.54, 0.64 }
	for i, w in widths do
		table.insert(p, { Vector3.new(0.22, w, w), CFrame.new(0, (i - 1) * 0.2, 0) * ROT_UP, cone, Enum.PartType.Cylinder, 3, Enum.Material.Cardboard })
	end
	table.insert(p, { Vector3.new(0.75, 0.75, 0.75), CFrame.new(0, 1.05, 0), Color3.fromRGB(255, 170, 200), Enum.PartType.Ball, 3 })
	table.insert(p, { Vector3.new(0.68, 0.68, 0.68), CFrame.new(0, 1.55, 0), Color3.fromRGB(120, 72, 45), Enum.PartType.Ball, 2 })
	table.insert(p, { Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, 1.95, 0), Color3.fromRGB(220, 20, 40), Enum.PartType.Ball, 1 })
	return p
end

local function crumpled(color)
	return {
		{ Vector3.new(0.55, 0.5, 0.5), CFrame.new(0, 0.2, 0), color, Enum.PartType.Ball, nil, Enum.Material.Fabric },
		{ Vector3.new(0.35, 0.35, 0.4), CFrame.new(0.15, 0.35, 0.1) * CFrame.Angles(0.5, 0.3, 0.2), color, nil, nil, Enum.Material.Fabric },
	}
end

local function stickOnly()
	return { { Vector3.new(1.6, 0.1, 0.1), CFrame.new(0, 0.4, 0) * ROT_UP, STICK, Enum.PartType.Cylinder } }
end

Foods.Menu = {
	HotDog = { name = "Hot Dog", price = 5, build = hotDog, mouth = 0.3, trash = "Wrapper", eat = "Mmm, tasty hot dog!" },
	CottonCandy = { name = "Cotton Candy", price = 5, build = cottonCandy, mouth = 1.6, trash = "CandyStick", eat = "So fluffy!" },
	Lollipop = { name = "Lollipop", price = 5, build = lollipop, mouth = 1.55, trash = "CandyStick", eat = "Sweet!" },
	Popcorn = { name = "Popcorn", price = 5, build = function()
		return popcornBox(true)
	end, mouth = 1.0, trash = "PopcornBox", eat = "Crunchy!" },
	IceCream = { name = "Ice Cream", price = 5, build = iceCream, mouth = 1.5, trash = "Napkin", eat = "Brain freeze!" },
}

Foods.Trash = {
	Wrapper = { name = "Hot Dog Wrapper", build = function()
		return crumpled(Color3.fromRGB(235, 225, 200))
	end },
	CandyStick = { name = "Candy Stick", build = stickOnly },
	PopcornBox = { name = "Empty Popcorn Box", build = function()
		return popcornBox(false)
	end },
	Napkin = { name = "Used Napkin", build = function()
		return crumpled(Color3.fromRGB(250, 250, 250))
	end },
}

---------------------------------------------------------------- cafe menu
local function cup(drink, foam, topping, straw, sleeve)
	local p = {
		{ Vector3.new(1.1, 1.0, 0.86), CFrame.new(0, 0.55, 0) * ROT_UP, Color3.fromRGB(250, 248, 240), Enum.PartType.Cylinder },
		{ Vector3.new(0.42, 1.02, 0.9), CFrame.new(0, 0.55, 0) * ROT_UP, sleeve or Color3.fromRGB(240, 100, 90), Enum.PartType.Cylinder },
		{ Vector3.new(0.1, 1.06, 1.06), CFrame.new(0, 1.12, 0) * ROT_UP, Color3.fromRGB(235, 235, 235), Enum.PartType.Cylinder },
		{ Vector3.new(0.16, 0.84, 0.84), CFrame.new(0, 1.22, 0) * ROT_UP, drink, Enum.PartType.Cylinder, 3 },
		{ Vector3.new(0.16, 0.84, 0.84), CFrame.new(0, 1.36, 0) * ROT_UP, drink:Lerp(foam, 0.5), Enum.PartType.Cylinder, 2 },
		{ Vector3.new(0.2, 0.84, 0.84), CFrame.new(0, 1.52, 0) * ROT_UP, foam, Enum.PartType.Cylinder, 1 },
	}
	if topping then
		table.insert(p, { Vector3.new(0.3, 0.3, 0.3), CFrame.new(0.1, 1.74, 0.05), topping, Enum.PartType.Ball, 1 })
	end
	if straw then
		table.insert(p, { Vector3.new(0.09, 0.09, 2.0), CFrame.new(0.22, 1.45, 0) * CFrame.Angles(math.rad(-14), 0, 0) * CFrame.Angles(math.rad(90), 0, 0), straw })
	end
	return p
end

local function burger()
	local bun = Color3.fromRGB(226, 160, 80)
	local p = {
		{ Vector3.new(0.34, 1.25, 1.25), CFrame.new(0, 0.17, 0) * ROT_UP, bun, Enum.PartType.Cylinder, 3 },
		{ Vector3.new(0.3, 1.3, 1.3), CFrame.new(0, 0.46, 0) * ROT_UP, Color3.fromRGB(110, 60, 38), Enum.PartType.Cylinder, 3 },
		{ Vector3.new(0.12, 1.5, 1.5), CFrame.new(0, 0.68, 0) * ROT_UP, Color3.fromRGB(100, 190, 70), Enum.PartType.Cylinder, 2, Enum.Material.Fabric },
		{ Vector3.new(1.3, 0.08, 1.3), CFrame.new(0, 0.78, 0) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(255, 205, 40), nil, 2 },
		{ Vector3.new(0.14, 1.1, 1.1), CFrame.new(0, 0.9, 0) * ROT_UP, Color3.fromRGB(225, 50, 40), Enum.PartType.Cylinder, 1 },
		{ Vector3.new(1.35, 0.8, 1.35), CFrame.new(0, 1.18, 0), bun, Enum.PartType.Ball, 1 },
	}
	local rng = Random.new(3)
	for i = 1, 6 do
		table.insert(p, { Vector3.new(0.1, 0.06, 0.1), CFrame.new(rng:NextNumber(-0.4, 0.4), 1.5 - (i % 3) * 0.04, rng:NextNumber(-0.4, 0.4)), Color3.fromRGB(255, 245, 210), nil, 1 })
	end
	return p
end

local function pizza()
	local cheese = Color3.fromRGB(255, 196, 70)
	local pep = Color3.fromRGB(190, 40, 40)
	return {
		{ Vector3.new(2.4, 0.06, 2.4), CFrame.new(0, 0.05, 0) * ROT_UP, Color3.fromRGB(255, 255, 255), Enum.PartType.Cylinder },
		{ Vector3.new(0.5, 0.14, 0.7), CFrame.new(0, 0.15, -0.8), cheese, nil, 1 },
		{ Vector3.new(1.0, 0.14, 0.7), CFrame.new(0, 0.15, -0.15), cheese, nil, 2 },
		{ Vector3.new(1.5, 0.14, 0.7), CFrame.new(0, 0.15, 0.55), cheese, nil, 3 },
		{ Vector3.new(1.55, 0.2, 0.22), CFrame.new(0, 0.17, 0.98), Color3.fromRGB(215, 150, 80), Enum.PartType.Cylinder, 3, Enum.Material.Sand },
		{ Vector3.new(0.05, 0.3, 0.3), CFrame.new(0, 0.24, -0.8) * ROT_UP, pep, Enum.PartType.Cylinder, 1 },
		{ Vector3.new(0.05, 0.3, 0.3), CFrame.new(-0.22, 0.24, -0.1) * ROT_UP, pep, Enum.PartType.Cylinder, 2 },
		{ Vector3.new(0.05, 0.3, 0.3), CFrame.new(0.28, 0.24, -0.15) * ROT_UP, pep, Enum.PartType.Cylinder, 2 },
		{ Vector3.new(0.05, 0.3, 0.3), CFrame.new(-0.4, 0.24, 0.6) * ROT_UP, pep, Enum.PartType.Cylinder, 3 },
		{ Vector3.new(0.05, 0.3, 0.3), CFrame.new(0.4, 0.24, 0.55) * ROT_UP, pep, Enum.PartType.Cylinder, 3 },
		{ Vector3.new(0.05, 0.3, 0.3), CFrame.new(0, 0.24, 0.35) * ROT_UP, pep, Enum.PartType.Cylinder, 3 },
	}
end

local function fries()
	local gold = Color3.fromRGB(250, 200, 70)
	local red = Color3.fromRGB(225, 40, 50)
	local p = {
		{ Vector3.new(1.0, 0.8, 0.5), CFrame.new(0, 0.4, 0), red },
		{ Vector3.new(0.7, 0.35, 0.52), CFrame.new(0, 0.45, 0), Color3.fromRGB(255, 220, 60) },
	}
	local i = 0
	for row = 1, 3 do
		for k = 1, 3 do
			i += 1
			local x = (k - 2) * 0.28
			local tilt = (k - 2) * 0.18
			table.insert(p, { Vector3.new(0.14, 1.1, 0.14), CFrame.new(x, 1.05 + row * 0.08, (row - 2) * 0.14) * CFrame.Angles(0, 0, -tilt), gold, nil, row })
		end
	end
	return p
end

local function donut()
	local dough = Color3.fromRGB(222, 168, 108)
	local pink = Color3.fromRGB(255, 130, 190)
	local sprinkles = { Color3.fromRGB(255, 255, 80), Color3.fromRGB(90, 220, 255), Color3.fromRGB(120, 255, 130), Color3.new(1, 1, 1) }
	local p = {}
	local N = 10
	for i = 1, N do
		local a = (i - 1) / N * math.pi * 2
		local bite = i <= 3 and 1 or (i <= 7 and 2 or 3)
		local c = CFrame.new(math.cos(a) * 0.62, 0.95 + math.sin(a) * 0.62, 0)
		table.insert(p, { Vector3.new(0.62, 0.62, 0.62), c, dough, Enum.PartType.Ball, bite })
		table.insert(p, { Vector3.new(0.5, 0.5, 0.2), c * CFrame.new(0, 0, -0.26), pink, Enum.PartType.Ball, bite })
		table.insert(p, { Vector3.new(0.07, 0.07, 0.07), c * CFrame.new(0.05, 0.05, -0.36), sprinkles[i % 4 + 1], nil, bite })
	end
	return p
end

local function cake()
	local choc = Color3.fromRGB(92, 52, 34)
	return {
		{ Vector3.new(2.2, 0.06, 2.2), CFrame.new(0, 0.05, 0) * ROT_UP, Color3.new(1, 1, 1), Enum.PartType.Cylinder },
		{ Vector3.new(1.5, 0.42, 1.25), CFrame.new(0, 0.3, 0), choc, nil, 3 },
		{ Vector3.new(1.52, 0.14, 1.27), CFrame.new(0, 0.58, 0), Color3.fromRGB(255, 240, 230), nil, 2 },
		{ Vector3.new(1.5, 0.36, 1.25), CFrame.new(0, 0.82, 0), choc, nil, 2 },
		{ Vector3.new(1.55, 0.18, 1.3), CFrame.new(0, 1.09, 0), Color3.fromRGB(255, 150, 200), nil, 1 },
		{ Vector3.new(0.3, 0.3, 0.3), CFrame.new(0.2, 1.33, 0), Color3.fromRGB(220, 20, 50), Enum.PartType.Ball, 1 },
	}
end

local function cookie()
	local tan = Color3.fromRGB(205, 150, 85)
	local chip = Color3.fromRGB(75, 42, 28)
	local p = {}
	local spots = { { -0.45, 0.3 }, { 0.45, 0.3 }, { 0, -0.5 } }
	for i, s in spots do
		table.insert(p, { Vector3.new(0.22, 1.15, 1.15), CFrame.new(s[1], 0.6 + s[2], 0) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(math.rad(90), 0, 0), tan, Enum.PartType.Cylinder, i })
		for k = 1, 3 do
			table.insert(p, { Vector3.new(0.18, 0.18, 0.1), CFrame.new(s[1] + (k - 2) * 0.28, 0.6 + s[2] + ((k * 7 + i) % 3 - 1) * 0.25, -0.13), chip, Enum.PartType.Ball, i })
		end
	end
	return p
end

local CREAM = Color3.fromRGB(255, 245, 225)
local MENU_NEW = {
	Latte = { name = "Caramel Latte", price = 8, build = function() return cup(Color3.fromRGB(190, 130, 80), CREAM, nil, nil, Color3.fromRGB(240, 100, 90)) end, mouth = 1.5, trash = "Cup", eat = "Smooth and creamy!" },
	Cappuccino = { name = "Cappuccino", price = 8, build = function() return cup(Color3.fromRGB(120, 76, 50), Color3.fromRGB(245, 235, 220), nil, nil, Color3.fromRGB(70, 150, 255)) end, mouth = 1.5, trash = "Cup", eat = "Perfect foam!" },
	HotChoc = { name = "Hot Chocolate", price = 8, build = function() return cup(Color3.fromRGB(78, 44, 30), Color3.new(1, 1, 1), Color3.fromRGB(255, 190, 215), nil, Color3.fromRGB(180, 110, 255)) end, mouth = 1.7, trash = "Cup", eat = "So cosy!" },
	IceTea = { name = "Peach Iced Tea", price = 7, build = function() return cup(Color3.fromRGB(255, 160, 80), Color3.fromRGB(255, 205, 140), nil, Color3.fromRGB(255, 80, 120), Color3.fromRGB(255, 190, 60)) end, mouth = 1.5, trash = "Cup", eat = "Refreshing!" },
	Smoothie = { name = "Strawberry Smoothie", price = 9, build = function() return cup(Color3.fromRGB(255, 100, 150), Color3.fromRGB(255, 190, 210), Color3.fromRGB(220, 20, 50), Color3.fromRGB(90, 220, 255), Color3.fromRGB(90, 210, 130)) end, mouth = 1.6, trash = "Cup", eat = "Berry delicious!" },
	Lemonade = { name = "Fizzy Lemonade", price = 7, build = function() return cup(Color3.fromRGB(255, 235, 90), Color3.fromRGB(255, 250, 190), nil, Color3.fromRGB(120, 255, 130), Color3.fromRGB(255, 220, 60)) end, mouth = 1.5, trash = "Cup", eat = "Zingy!" },
	Burger = { name = "Mega Cheeseburger", price = 14, build = burger, mouth = 0.8, trash = "Wrapper", eat = "Juicy burger!" },
	Pizza = { name = "Pepperoni Pizza", price = 12, build = pizza, mouth = 0.5, trash = "Wrapper", eat = "Cheesy goodness!" },
	Fries = { name = "Crispy Fries", price = 8, build = fries, mouth = 1.1, trash = "Wrapper", eat = "Crispy and salty!" },
	Donut = { name = "Rainbow Donut", price = 6, build = donut, mouth = 1.0, trash = "Napkin", eat = "Sprinkly sweetness!" },
	Cake = { name = "Choco Cake Slice", price = 10, build = cake, mouth = 0.9, trash = "Napkin", eat = "Chocolatey heaven!" },
	Cookie = { name = "Choc Chip Cookie", price = 5, build = cookie, mouth = 1.0, trash = "Napkin", eat = "Warm and gooey!" },
}
for k, v in MENU_NEW do
	Foods.Menu[k] = v
end
Foods.Trash.Cup = { name = "Empty Paper Cup", build = function()
	return {
		{ Vector3.new(1.1, 1.0, 0.86), CFrame.new(0, 0.55, 0) * ROT_UP, Color3.fromRGB(250, 248, 240), Enum.PartType.Cylinder },
		{ Vector3.new(0.42, 1.02, 0.9), CFrame.new(0, 0.55, 0) * ROT_UP, Color3.fromRGB(240, 100, 90), Enum.PartType.Cylinder },
	}
end }

-- Holds the food upright in the right hand (with the standard tool-hold pose).
local GRIP = CFrame.new()

local function buildTool(name, pieces)
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = GRIP

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.3, 0.3, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	for i, piece in pieces do
		local size, offset, color, shape, bite, material = table.unpack(piece, 1, 6)
		local part = Instance.new("Part")
		part.Name = "Piece" .. i
		part.Size = size
		if shape then
			part.Shape = shape
		end
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.CastShadow = false
		part.CFrame = handle.CFrame * offset
		if bite then
			part:SetAttribute("Bite", bite)
		end
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
		part.Parent = tool
	end
	return tool
end

function Foods.makeFood(kind)
	local info = Foods.Menu[kind]
	local tool = buildTool(info.name, info.build())
	tool.ToolTip = "Click to take a bite"
	tool:SetAttribute("Food", kind)
	tool:SetAttribute("BitesTaken", 0)
	return tool
end

function Foods.makeTrash(kind)
	local info = Foods.Trash[kind]
	local tool = buildTool(info.name, info.build())
	tool.ToolTip = "Throw this in a trash can"
	tool:SetAttribute("Trash", kind)
	return tool
end

---------------------------------------------------------------- eating
local function crumbs(at, color)
	local a = Instance.new("Attachment")
	a.WorldPosition = at.Position
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(0.12, 0.05)
	e.Lifetime = NumberRange.new(0.4, 0.7)
	e.Speed = NumberRange.new(3, 6)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Acceleration = Vector3.new(0, -30, 0)
	e.LightEmission = 0
	e.Rate = 0
	e.Parent = a
	e:Emit(10)
	task.delay(1, function()
		a:Destroy()
	end)
end

-- Moves the food from the hand up to the mouth (and back) by animating the
-- tool's Grip, which works on every avatar type. `mouth` is how high above
-- the hand the bitten part of the food sits.
local function toMouth(tool, mouth, raise)
	local goal = raise and CFrame.new(1.1, 0.97 - mouth, -0.9) or GRIP
	TweenService:Create(tool, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Grip = goal }):Play()
end

-- Takes one bite. Returns "finished" when the food is all gone (the tool is
-- swapped for its trash), true for a normal bite, nil if busy.
function Foods.bite(character, tool)
	local kind = tool:GetAttribute("Food")
	if not kind or tool:GetAttribute("Busy") then
		return nil
	end
	tool:SetAttribute("Busy", true)
	local bites = tool:GetAttribute("BitesTaken") + 1
	tool:SetAttribute("BitesTaken", bites)

	local mouth = Foods.Menu[kind].mouth or 1
	toMouth(tool, mouth, true)
	task.wait(0.35)
	local color
	for _, p in tool:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("Bite") == bites then
			color = color or p.Color
			p:Destroy()
		end
	end
	local head = character:FindFirstChild("Head")
	if head then
		crumbs(head.CFrame * CFrame.new(0, -0.3, -0.7), color or Color3.new(1, 1, 1))
	end
	task.wait(0.35)
	toMouth(tool, mouth, false)
	task.wait(0.3)
	tool:SetAttribute("Busy", nil)

	if bites >= 3 then
		local hum = character:FindFirstChildOfClass("Humanoid")
		local trash = Foods.makeTrash(Foods.Menu[kind].trash)
		local holder = tool.Parent
		tool:Destroy()
		trash.Parent = holder
		if hum and holder == character then
			hum:EquipTool(trash)
		end
		return "finished"
	end
	return true
end

return Foods
