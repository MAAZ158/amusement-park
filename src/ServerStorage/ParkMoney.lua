-- Coins, park tickets and ride fares, shared by the park's server scripts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ParkMoney = {}

-- FREE MODE: everything (tickets, rides, food) is free and coins are hidden.
-- All the coin code below is kept; set FREE = false to bring coins back.
ParkMoney.FREE = true
ReplicatedStorage:SetAttribute("FreeMode", ParkMoney.FREE)

ParkMoney.START_COINS = 200
ParkMoney.TICKET_PRICE = 50
ParkMoney.RIDE_PRICE = 10
ParkMoney.FOOD_PRICE = 5

local notify = ReplicatedStorage:FindFirstChild("ParkNotify")
if not notify then
	notify = Instance.new("RemoteEvent")
	notify.Name = "ParkNotify"
	notify.Parent = ReplicatedStorage
end
ParkMoney.notify = notify

function ParkMoney.tell(player, text)
	notify:FireClient(player, text)
end

function ParkMoney.setup(player)
	if ParkMoney.FREE then
		return -- no coin counter on the leaderboard while everything is free
	end
	if player:FindFirstChild("leaderstats") then
		return
	end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = ParkMoney.START_COINS
	coins.Parent = stats
	stats.Parent = player
end

function ParkMoney.coins(player)
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild("Coins")
end

-- Takes `price` coins if the player has enough. Returns true on success.
function ParkMoney.spend(player, price, whatFor)
	if ParkMoney.FREE then
		return true
	end
	local coins = ParkMoney.coins(player)
	if not coins then
		return false
	end
	if coins.Value < price then
		ParkMoney.tell(player, ("💰 Not enough coins for %s (need %d, you have %d)."):format(whatFor, price, coins.Value))
		return false
	end
	coins.Value -= price
	return true
end

function ParkMoney.give(player, amount)
	local coins = ParkMoney.coins(player)
	if coins then
		coins.Value += amount
	end
end

function ParkMoney.hasTicket(player)
	if ParkMoney.FREE then
		return true
	end
	return player:GetAttribute("HasTicket") == true
end

---------------------------------------------------------------- ride fares
-- A player may only sit in a ride seat they paid for. The prompt pays and
-- marks the seat; the seat watcher checks the mark when someone sits.
local paidSeat = {}

function ParkMoney.payForRide(player, seat, rideName)
	if ParkMoney.FREE then
		paidSeat[player] = seat
		return true
	end
	if not ParkMoney.spend(player, ParkMoney.RIDE_PRICE, rideName or "this ride") then
		return false
	end
	paidSeat[player] = seat
	ParkMoney.tell(player, ("🎡 -%d coins. Enjoy the %s!"):format(ParkMoney.RIDE_PRICE, rideName or "ride"))
	return true
end

-- Called when a player becomes the occupant of `seat`. True if they paid.
function ParkMoney.usePaidSeat(player, seat)
	if paidSeat[player] == seat then
		paidSeat[player] = nil
		return true
	end
	return false
end

-- Seat:Sit failed or they never sat: give the fare back.
function ParkMoney.refundSeat(player, seat)
	if paidSeat[player] == seat then
		paidSeat[player] = nil
		ParkMoney.give(player, ParkMoney.RIDE_PRICE)
	end
end

game:GetService("Players").PlayerRemoving:Connect(function(player)
	paidSeat[player] = nil
end)

return ParkMoney
