local tool = script.Parent
local player = game:GetService("Players").LocalPlayer
local mouse = player:GetMouse()
local remote = game:GetService("ReplicatedStorage"):WaitForChild("ZoneRemotes"):WaitForChild("ThrowSnowball")
tool.Activated:Connect(function()
	remote:FireServer(mouse.Hit.Position)
end)
