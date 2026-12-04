-- Benches & loungers: sit only by pressing the "Sit" prompt (walking into a
-- seat does nothing: their CanTouch is off). Press it again, or jump/move,
-- to stand up. One seat at a time.
local CS = game:GetService("CollectionService")

local function unseat(hum)
	local seat = hum.SeatPart
	if seat then
		local w = seat:FindFirstChild("SeatWeld")
		if w then
			w:Destroy()
		end
	end
	hum.Sit = false
end

local function hook(pp)
	local seat = pp.Parent and pp.Parent.Parent
	if not (seat and seat:IsA("Seat")) then
		return
	end
	seat.CanTouch = false
	pp.Triggered:Connect(function(player)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			return
		end
		if seat.Occupant == hum then
			unseat(hum) -- "Stand up"
			return
		end
		if seat.Occupant then
			return -- someone else is sitting here
		end
		local root = char:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - seat.Position).Magnitude > pp.MaxActivationDistance + 6 then
			return
		end
		if hum.SeatPart then
			unseat(hum) -- leave the other bench first
			task.wait()
		end
		seat:Sit(hum)
	end)
end

CS:GetInstanceAddedSignal("SitPrompt"):Connect(hook)
for _, pp in CS:GetTagged("SitPrompt") do
	hook(pp)
end
