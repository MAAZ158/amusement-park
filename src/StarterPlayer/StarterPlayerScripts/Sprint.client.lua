-- Hold Shift to run (every player gets this). On phones/tablets there's a
-- RUN button instead. The camera widens a little while running.
local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")

local WALK_SPEED = 16
local RUN_SPEED = 26
local NORMAL_FOV = 70
local RUN_FOV = 78

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local running = false

local function humanoid()
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function apply()
	local hum = humanoid()
	if hum then
		hum.WalkSpeed = running and RUN_SPEED or WALK_SPEED
	end
	TweenService:Create(camera, TweenInfo.new(0.25), { FieldOfView = running and RUN_FOV or NORMAL_FOV }):Play()
end

local function onRun(_, state)
	if state == Enum.UserInputState.Begin then
		running = true
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		running = false
	else
		return Enum.ContextActionResult.Pass
	end
	apply()
	return Enum.ContextActionResult.Pass
end

ContextActionService:BindAction("Run", onRun, true, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3)
ContextActionService:SetTitle("Run", "RUN")
ContextActionService:SetPosition("Run", UDim2.new(1, -170, 1, -150))

player.CharacterAdded:Connect(function(character)
	character:WaitForChild("Humanoid")
	running = false
	apply()
end)
