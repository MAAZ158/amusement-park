-- 7-day login streak (server). The client only asks to claim; everything is decided here.
--   one claim per UTC day; the streak continues if the claim is within 48h of the last one,
--   otherwise it restarts at day 1; after day 7 it loops back to day 1.
-- Player attributes (read by DailyRewardClient, never trusted for decisions):
--   StreakDay (last claimed day, 0 = none), CanClaimDaily (bool), DailyNextDay, DailyReward (coins)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local PlayerData = require(ServerStorage:WaitForChild("PlayerData"))

local DAY = 86400
local WINDOW = 2 * DAY -- 48 hours
local REWARDS = { 10, 15, 20, 25, 30, 40, 75 } -- day 1..7
local COOLDOWN = 2 -- seconds between ClaimDaily requests per player

local claimRemote = ReplicatedStorage:FindFirstChild("ClaimDaily") or Instance.new("RemoteEvent")
claimRemote.Name = "ClaimDaily"
claimRemote.Parent = ReplicatedStorage

-- what a claim made right now would do: (available, day it would be, coins)
local function evaluate(data)
	local streak = data.streak
	local now = os.time()
	local last = streak.lastClaim
	if last ~= 0 and math.floor(now / DAY) <= math.floor(last / DAY) then
		return false, streak.day, REWARDS[math.clamp(streak.day, 1, #REWARDS)]
	end
	local nextDay = 1
	if last ~= 0 and now - last <= WINDOW then
		nextDay = streak.day % #REWARDS + 1
	end
	return true, nextDay, REWARDS[nextDay]
end

local function publish(player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local can, day, coins = evaluate(data)
	player:SetAttribute("StreakDay", data.streak.day)
	player:SetAttribute("CanClaimDaily", can)
	player:SetAttribute("DailyNextDay", day)
	player:SetAttribute("DailyReward", coins)
end

local lastRequest = {} -- [player] = os.clock()

claimRemote.OnServerEvent:Connect(function(player)
	local t = os.clock()
	if lastRequest[player] and t - lastRequest[player] < COOLDOWN then
		return
	end
	lastRequest[player] = t
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local can, day, coins = evaluate(data)
	if not can then
		return
	end
	-- record first, then pay, so a repeat request can never pay twice
	data.streak.day = day
	data.streak.lastClaim = os.time()
	ParkMoney.give(player, coins)
	ParkMoney.tell(player, ("🎁 Day %d reward: +%d coins!"):format(day, coins))
	if day == #REWARDS then
		-- day-7 bonus: a discount token, used automatically on the next kart skin purchase
		data.discountTokens += 1
		player:SetAttribute("DiscountTokens", data.discountTokens)
		ParkMoney.tell(player, "🎟️ Bonus: a 50% kart skin discount token!")
	end
	publish(player)
end)

local function onPlayer(player)
	if PlayerData.waitFor(player) then
		publish(player)
		-- the UTC day can roll over while they are in the park
		while player.Parent do
			task.wait(30)
			publish(player)
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(onPlayer, player)
end)
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
