-- Ride signs show their status on both sides: copy the front text to the back.
for _, d in workspace:WaitForChild("Rides"):GetDescendants() do
	if d.Name == "RideSign" and d:IsA("BasePart") then
		local front = d:FindFirstChild("SurfaceGui") and d.SurfaceGui:FindFirstChild("Status")
		local back = d:FindFirstChild("BackGui") and d.BackGui:FindFirstChild("Status")
		if front and back then
			back.Text = front.Text
			front:GetPropertyChangedSignal("Text"):Connect(function()
				back.Text = front.Text
			end)
		end
	end
end
