-- Coins, park tickets and ride fares, shared by the park's server scripts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

local PlayerData = require(ServerStorage:WaitForChild("PlayerData"))

local ParkMoney = {}

-- FREE MODE switch: true makes everything (tickets, rides, food) free and hides coins.
-- Coins are ON (false). Set FREE = true to make the whole park free again.
ParkMoney.FREE = false
ReplicatedStorage:SetAttribute("FreeMode", ParkMoney.FREE)

ParkMoney.START_COINS = 100
ParkMoney.TICKET_PRICE = 10
ParkMoney.RIDE_PRICE = 2
ParkMoney.FOOD_PRICE = 2

-- The saved balance lives in PlayerData (ProfileStore). The leaderstats "Coins" value is a
-- server-written mirror: changing it also changes the saved balance (see mirror() below).
PlayerData.start({ coins = ParkMoney.START_COINS })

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

-- Keeps the saved balance in step with the leaderstats value.
local function mirror(player, data)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = data.coins
	coins.Parent = stats
	coins.Changed:Connect(function(value)
		data.coins = value
	end)
	stats.Parent = player
end

local setupDone = {}

-- Waits for the player's saved data, then shows their coins (skipped while everything is free).
function ParkMoney.setup(player)
	if setupDone[player] then
		return
	end
	setupDone[player] = true
	task.spawn(function()
		local data = PlayerData.waitFor(player)
		if not data or player:FindFirstChild("leaderstats") then
			return
		end
		if player:GetAttribute("DataTemporary") then
			ParkMoney.tell(player, "⚠️ Your progress could not be loaded, so nothing will be saved this visit.")
		end
		if ParkMoney.FREE then
			return -- no coin counter on the leaderboard while everything is free
		end
		mirror(player, data)
	end)
end

Players.PlayerAdded:Connect(ParkMoney.setup)
for _, p in Players:GetPlayers() do
	ParkMoney.setup(p)
end
Players.PlayerRemoving:Connect(function(player)
	setupDone[player] = nil
end)

-- Saved coin balance (a number), or nil while the player's data is still loading.
function ParkMoney.balance(player)
	local data = PlayerData.get(player)
	return data and data.coins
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
	local data = PlayerData.get(player)
	if data then
		data.coins = coins.Value -- saved balance follows immediately (the mirror's Changed event is deferred)
	end
	return true
end

function ParkMoney.give(player, amount)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return
	end
	amount = math.floor(amount)
	local coins = ParkMoney.coins(player)
	if coins then
		coins.Value += amount
		local data = PlayerData.get(player)
		if data then
			data.coins = coins.Value
		end
		return
	end
	-- no leaderstats (free mode or still loading): still keep the reward in the saved balance
	local data = PlayerData.get(player)
	if data then
		data.coins += amount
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
