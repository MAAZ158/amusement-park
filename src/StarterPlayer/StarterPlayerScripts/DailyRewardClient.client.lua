-- Daily reward button under the coin panel. Shown only while the server says a claim is available.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local claimRemote = ReplicatedStorage:WaitForChild("ClaimDaily")
local font = Font.new("rbxasset://fonts/families/FredokaOne.json")

local gui = Instance.new("ScreenGui")
gui.Name = "DailyRewardGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- big touch target, scale-friendly: sits just under the coin panel (top-left)
local button = Instance.new("TextButton")
button.Name = "ClaimButton"
button.Position = UDim2.new(0, 16, 0, 150)
button.Size = UDim2.fromOffset(170, 52)
button.BackgroundColor3 = Color3.fromRGB(255, 170, 40)
button.AutoButtonColor = true
button.FontFace = font
button.TextScaled = true
button.TextColor3 = Color3.new(1, 1, 1)
button.Visible = false
button.Parent = gui
Instance.new("UICorner", button).CornerRadius = UDim.new(0, 12)
local pad = Instance.new("UIPadding", button)
pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(120, 60, 0)
stroke.Thickness = 2
stroke.Parent = button

local function refresh()
	local can = player:GetAttribute("CanClaimDaily") == true
	button.Visible = can and ReplicatedStorage:GetAttribute("FreeMode") ~= true
	button.Text = ("🎁 Day %d: +%d"):format(player:GetAttribute("DailyNextDay") or 1, player:GetAttribute("DailyReward") or 0)
end
for _, name in { "CanClaimDaily", "DailyNextDay", "DailyReward" } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
ReplicatedStorage:GetAttributeChangedSignal("FreeMode"):Connect(refresh)
refresh()

button.Activated:Connect(function()
	-- the server answers by flipping CanClaimDaily, which hides the button
	claimRemote:FireServer()
end)
