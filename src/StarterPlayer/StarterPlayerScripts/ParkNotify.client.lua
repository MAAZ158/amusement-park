-- Small pop-up messages from the park (buying food, coins, trash cans).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local notify = ReplicatedStorage:WaitForChild("ParkNotify")
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "ParkToasts"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = playerGui

local list = Instance.new("Frame")
list.AnchorPoint = Vector2.new(0.5, 1)
list.Position = UDim2.new(0.5, 0, 1, -110)
list.Size = UDim2.fromOffset(460, 200)
list.BackgroundTransparency = 1
list.Parent = gui
local layout = Instance.new("UIListLayout")
layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local font = Font.new("rbxasset://fonts/families/FredokaOne.json")
local order = 0

notify.OnClientEvent:Connect(function(text)
	order += 1
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 36)
	label.BackgroundColor3 = Color3.fromRGB(40, 30, 90)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.FontFace = font
	label.TextSize = 20
	label.Text = text
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = label
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 10)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(255, 200, 60)
	stroke.Thickness = 2
	stroke.Parent = label
	label.Parent = list
	-- keep at most 4 on screen
	local shown = {}
	for _, c in list:GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(shown, c)
		end
	end
	table.sort(shown, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = 1, #shown - 4 do
		shown[i]:Destroy()
	end
	task.delay(3.5, function()
		if label.Parent then
			local info = TweenInfo.new(0.5)
			TweenService:Create(label, info, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			TweenService:Create(stroke, info, { Transparency = 1 }):Play()
			task.wait(0.5)
			label:Destroy()
		end
	end)
end)
