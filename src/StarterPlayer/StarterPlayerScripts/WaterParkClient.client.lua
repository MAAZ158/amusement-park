-- Water Park (client): the wave pool's wave pushes you toward the beach.
-- Your own character's physics belong to you, so the push is applied here.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer

local WP = workspace:WaitForChild("WaterPark")
local wavePool = WP:WaitForChild("WavePool")
local wave = wavePool:WaitForChild("Wave")
local WMIN, WMAX = wavePool:GetAttribute("Min"), wavePool:GetAttribute("Max")

local PUSH = 42 -- studs/s toward the beach
local LIFT = 14 -- lifts you up on top of the wave
local BAND = 7 -- how close to the wave front you get caught

local caughtWave = 0

RunService.Heartbeat:Connect(function()
	if not wave:GetAttribute("Active") then
		return
	end
	local id = wave:GetAttribute("WaveId")
	if caughtWave == id then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.SeatPart then
		return
	end
	local p = root.Position
	if p.X < WMIN.X or p.X > WMAX.X or p.Z < WMIN.Z or p.Z > WMAX.Z or p.Y > WMAX.Y then
		return
	end
	if math.abs(p.Z - wave.Position.Z) < BAND then
		caughtWave = id
		-- ride the wave for a moment
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 1.4 and root.Parent do
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(v.X * 0.9, math.max(v.Y, os.clock() - t0 < 0.4 and LIFT or v.Y), -PUSH)
				RunService.Heartbeat:Wait()
			end
		end)
	end
end)
