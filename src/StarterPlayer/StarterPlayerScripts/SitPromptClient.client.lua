-- Shows "Sit" on free seats, "Stand up" on the seat you're in, and hides the
-- prompt on seats someone else is using (local only).
local CS = game:GetService("CollectionService")
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local function refresh(pp, seat)
	local occ = seat.Occupant
	local mine = occ and player.Character and occ.Parent == player.Character
	pp.Enabled = occ == nil or mine
	pp.ActionText = mine and "Stand up" or "Sit"
end

local function hook(pp)
	local seat = pp.Parent and pp.Parent.Parent
	if not (seat and seat:IsA("Seat")) then
		return
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		refresh(pp, seat)
	end)
	refresh(pp, seat)
end

CS:GetInstanceAddedSignal("SitPrompt"):Connect(hook)
for _, pp in CS:GetTagged("SitPrompt") do
	hook(pp)
end
