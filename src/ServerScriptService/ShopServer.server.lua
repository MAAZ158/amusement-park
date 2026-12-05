-- Kart skin shop (server). The client sends only a skin id; price, ownership and coins are
-- all decided here. Publishes player attributes for the UI:
--   OwnedKarts      ",Blaze,Frost,"   (display only)
--   KartChoice      the equipped skin
--   DiscountTokens  number of day-7 discount tokens
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ParkMoney = require(ServerStorage:WaitForChild("ParkMoney"))
local PlayerData = require(ServerStorage:WaitForChild("PlayerData"))
local Catalog = require(ReplicatedStorage:WaitForChild("KartCatalog"))

local COOLDOWN = 0.5

local shopRemote = ReplicatedStorage:FindFirstChild("ShopRequest") or Instance.new("RemoteEvent")
shopRemote.Name = "ShopRequest"
shopRemote.Parent = ReplicatedStorage

local function publish(player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local list = ","
	for _, skin in Catalog.Skins do
		if data.ownedKarts[skin.id] then
			list ..= skin.id .. ","
		end
	end
	player:SetAttribute("OwnedKarts", list)
	player:SetAttribute("DiscountTokens", data.discountTokens)
end

local lastRequest = {} -- [player] = os.clock()
local busy = {} -- [player] = true while a purchase is being processed

shopRemote.OnServerEvent:Connect(function(player, skinId)
	if type(skinId) ~= "string" then
		return
	end
	local t = os.clock()
	if busy[player] or (lastRequest[player] and t - lastRequest[player] < COOLDOWN) then
		return
	end
	lastRequest[player] = t
	local data = PlayerData.get(player)
	local skin = Catalog.get(skinId)
	if not data or not skin then
		return
	end
	if data.ownedKarts[skin.id] then
		ParkMoney.tell(player, "You already own " .. skin.name .. ".")
		return
	end
	busy[player] = true
	local useToken = data.discountTokens > 0
	local price = Catalog.priceFor(skin, useToken)
	if ParkMoney.spend(player, price, skin.name .. " kart") then
		data.ownedKarts[skin.id] = true
		if useToken and skin.price > 0 then
			data.discountTokens -= 1
		end
		publish(player)
		ParkMoney.tell(player, ("🏎️ You bought the %s kart for %d coins!"):format(skin.name, price))
		task.spawn(PlayerData.save, player) -- paid-for items are saved right away
	end
	busy[player] = nil
end)

local function onPlayer(player)
	if PlayerData.waitFor(player) then
		local data = PlayerData.get(player)
		-- the equipped skin is applied through KartChoice (only ever an owned one)
		if data.ownedKarts[data.equippedKart] then
			player:SetAttribute("KartChoice", data.equippedKart)
		end
		publish(player)
	end
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(onPlayer, player)
end)
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
	busy[player] = nil
end)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
