-- Coin counter + ticket status in the corner, and the entrance barrier
-- that lifts (just for you) once you own a park ticket.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local font = Font.new("rbxasset://fonts/families/FredokaOne.json")

---------------------------------------------------------------- HUD
local gui = Instance.new("ScreenGui")
gui.Name = "CoinHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.Position = UDim2.new(0, 16, 0, 64)
panel.Size = UDim2.fromOffset(170, 78)
panel.BackgroundColor3 = Color3.fromRGB(40, 30, 90)
panel.Parent = gui
-- free mode: no coin / ticket panel (the gate still opens via HasTicket)
local RS = game:GetService("ReplicatedStorage")
local function applyFree()
	panel.Visible = RS:GetAttribute("FreeMode") ~= true
end
RS:GetAttributeChangedSignal("FreeMode"):Connect(applyFree)
applyFree()
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 200, 60)
stroke.Thickness = 2
stroke.Parent = panel

local coinLabel = Instance.new("TextLabel")
coinLabel.BackgroundTransparency = 1
coinLabel.Position = UDim2.fromOffset(10, 4)
coinLabel.Size = UDim2.new(1, -20, 0, 42)
coinLabel.FontFace = font
coinLabel.TextScaled = true
coinLabel.TextXAlignment = Enum.TextXAlignment.Left
coinLabel.TextColor3 = Color3.fromRGB(255, 215, 70)
coinLabel.Text = "💰 ..."
coinLabel.Parent = panel

local ticketLabel = Instance.new("TextLabel")
ticketLabel.BackgroundTransparency = 1
ticketLabel.Position = UDim2.fromOffset(10, 46)
ticketLabel.Size = UDim2.new(1, -20, 0, 24)
ticketLabel.FontFace = font
ticketLabel.TextScaled = true
ticketLabel.TextXAlignment = Enum.TextXAlignment.Left
ticketLabel.TextColor3 = Color3.new(1, 1, 1)
ticketLabel.Parent = panel

local function bump(color)
	coinLabel.TextColor3 = color
	local grow = TweenService:Create(coinLabel, TweenInfo.new(0.12), { Size = UDim2.new(1, -10, 0, 48) })
	grow:Play()
	grow.Completed:Wait()
	TweenService:Create(coinLabel, TweenInfo.new(0.3), {
		Size = UDim2.new(1, -20, 0, 42),
		TextColor3 = Color3.fromRGB(255, 215, 70),
	}):Play()
end

task.spawn(function()
	local coins = player:WaitForChild("leaderstats", math.huge):WaitForChild("Coins", math.huge)
	local last = coins.Value
	coinLabel.Text = ("💰 %d"):format(coins.Value)
	coins.Changed:Connect(function(v)
		coinLabel.Text = ("💰 %d"):format(v)
		task.spawn(bump, v < last and Color3.fromRGB(255, 110, 110) or Color3.fromRGB(120, 255, 140))
		last = v
	end)
end)

---------------------------------------------------------------- gate
local gate = workspace:WaitForChild("Park"):WaitForChild("Gate")
local blocker = gate:WaitForChild("GateBlocker")
local arm = gate:WaitForChild("BarrierArm")
local hingePos = arm:GetAttribute("HingePos")

-- remember each stripe's offset from the hinge so the arm can swing up
local pieces = {}
for _, p in arm:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(pieces, { part = p, offset = CFrame.new(hingePos):ToObjectSpace(p.CFrame) })
	end
end
local angle = Instance.new("NumberValue")
angle.Changed:Connect(function(a)
	local hinge = CFrame.new(hingePos) * CFrame.Angles(0, 0, math.rad(a))
	for _, piece in pieces do
		piece.part.CFrame = hinge * piece.offset
	end
end)

local function refreshTicket()
	local has = player:GetAttribute("HasTicket") == true
	ticketLabel.Text = has and "🎟️ Park ticket ✔" or "🎟️ No ticket yet"
	ticketLabel.TextColor3 = has and Color3.fromRGB(140, 255, 160) or Color3.fromRGB(255, 170, 170)
	blocker.CanCollide = not has -- only changes it for you
	TweenService:Create(angle, TweenInfo.new(0.8, Enum.EasingStyle.Back), { Value = has and 80 or 0 }):Play()
end
player:GetAttributeChangedSignal("HasTicket"):Connect(refreshTicket)
refreshTicket()
