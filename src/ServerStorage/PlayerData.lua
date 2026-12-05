-- PlayerData: thin wrapper around ProfileStore (Wally package, ServerScriptService.ServerPackages).
-- The only module that touches ProfileStore. Everything else asks for a player's saved data here.
--
--   PlayerData.start(template?)      start loading/saving players (safe to call more than once)
--   PlayerData.get(player)           the player's data table, or nil while it is still loading
--   PlayerData.waitFor(player)       yields until the data is ready (nil if the player left first)
--   PlayerData.isPersistent(player)  false when the player is on temporary data that will NOT be saved
--   PlayerData.Loaded                BindableEvent, fired with (player) once data is ready
--
-- ProfileStore does the session locking, retries, autosave and BindToClose saving.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local STORE_NAME = RunService:IsStudio() and "PlayerData_Test" or "PlayerData_v1"
local LOAD_TIMEOUT = 30 -- seconds to keep trying before falling back to temporary data

-- Saved fields. New fields added here are filled in for existing players by Reconcile().
local TEMPLATE = {
	coins = 0,
	ownedKarts = { Blaze = true },
	equippedKart = "Blaze",
	streak = { day = 0, lastClaim = 0 }, -- lastClaim = os.time() of the last daily claim
	stats = { races = 0, wins = 0 },
	discountTokens = 0, -- day-7 streak reward: each one halves the price of one kart skin
}

local PlayerData = {}
PlayerData.Loaded = Instance.new("BindableEvent")

local store = nil
local started = false
local profiles = {} -- [player] = ProfileStore profile (persistent players only)
local dataOf = {} -- [player] = data table (persistent or temporary)
local persistent = {} -- [player] = true when the data is saved

local function deepCopy(t)
	local c = {}
	for k, v in t do
		c[k] = type(v) == "table" and deepCopy(v) or v
	end
	return c
end

local function giveTemporary(player, why)
	if dataOf[player] or not player:IsDescendantOf(Players) then
		return
	end
	warn(("[PlayerData] %s: %s. Using temporary data that will NOT be saved."):format(player.Name, why))
	dataOf[player] = deepCopy(TEMPLATE)
	player:SetAttribute("DataTemporary", true)
	PlayerData.Loaded:Fire(player)
end

local function load(player)
	local startedAt = os.clock()
	local timedOut = false
	local profile = store:StartSessionAsync("Player_" .. player.UserId, {
		Cancel = function()
			if os.clock() - startedAt > LOAD_TIMEOUT then
				timedOut = true
			end
			return timedOut or not player:IsDescendantOf(Players)
		end,
	})

	if not player:IsDescendantOf(Players) then
		if profile then
			profile:EndSession()
		end
		return
	end

	if not profile then
		if timedOut then
			-- the DataStore did not answer: let them play, but never save over their real data
			giveTemporary(player, "DataStore did not respond in time")
		else
			-- another server is still holding this player's session
			player:Kick("Your data is still being saved on another server. Please rejoin in a moment.")
		end
		return
	end

	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		dataOf[player] = nil
		persistent[player] = nil
		if player:IsDescendantOf(Players) then
			player:Kick("Your data was loaded on another server. Please rejoin.")
		end
	end)
	profiles[player] = profile
	dataOf[player] = profile.Data
	persistent[player] = true
	PlayerData.Loaded:Fire(player)
end

local function release(player)
	local profile = profiles[player]
	if profile then
		profile:EndSession() -- final save and release of the session lock
	end
	profiles[player] = nil
	dataOf[player] = nil
	persistent[player] = nil
end

-- `overrides` replaces top-level template fields (ParkMoney passes the starting coins).
function PlayerData.start(overrides)
	if started then
		return
	end
	started = true
	if overrides then
		for k, v in overrides do
			TEMPLATE[k] = v
		end
	end

	task.spawn(function()
		local packages = ServerScriptService:WaitForChild("ServerPackages", 10)
		local module = packages and packages:WaitForChild("ProfileStore", 5)
		local ok, ProfileStore = false, nil
		if module then
			ok, ProfileStore = pcall(require, module)
		end
		if ok and ProfileStore then
			store = ProfileStore.New(STORE_NAME, TEMPLATE)
		else
			warn("[PlayerData] ProfileStore is not installed (run `wally install` and sync ServerPackages). Nothing will be saved.")
		end

		local function onAdded(player)
			if store then
				load(player)
			else
				giveTemporary(player, "ProfileStore is not available")
			end
		end
		Players.PlayerAdded:Connect(function(player)
			task.spawn(onAdded, player)
		end)
		Players.PlayerRemoving:Connect(release)
		for _, player in Players:GetPlayers() do
			task.spawn(onAdded, player)
		end
	end)
end

function PlayerData.get(player)
	return dataOf[player]
end

-- Saves now (after something the player paid for). Yields, so call it from task.spawn.
-- Temporary data has no profile and is never saved.
function PlayerData.save(player)
	local profile = profiles[player]
	if profile then
		local ok, err = pcall(function()
			profile:Save()
		end)
		if not ok then
			warn("[PlayerData] save failed, autosave will retry: " .. tostring(err))
		end
	end
end

function PlayerData.isPersistent(player)
	return persistent[player] == true
end

function PlayerData.waitFor(player)
	while not dataOf[player] do
		if not player:IsDescendantOf(Players) then
			return nil
		end
		task.wait(0.1)
	end
	return dataOf[player]
end

return PlayerData
