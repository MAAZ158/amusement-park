-- Saves each player's custom touch-button layout (made in ControlsLayout).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DSS = game:GetService("DataStoreService")

local folder = Instance.new("Folder")
folder.Name = "LayoutRemotes"
local Load = Instance.new("RemoteFunction")
Load.Name = "Load"
Load.Parent = folder
local Save = Instance.new("RemoteEvent")
Save.Name = "Save"
Save.Parent = folder
folder.Parent = RS

local store
pcall(function()
	store = DSS:GetDataStore("ControlLayoutV1")
end)

local cache, pending, lastSave = {}, {}, {}

local function clean(data)
	if type(data) ~= "table" then
		return {}
	end
	local out, n = {}, 0
	for k, v in data do
		if type(k) == "string" and #k <= 240 and type(v) == "table" then
			local x, y, s = tonumber(v.x), tonumber(v.y), tonumber(v.s)
			if x and y and x == x and y == y then
				out[k] = { x = math.clamp(x, -1, 1), y = math.clamp(y, -1, 1), s = math.clamp(s or 1, 0.5, 2) }
				n += 1
				if n >= 150 then
					break
				end
			end
		end
	end
	return out
end

Load.OnServerInvoke = function(p)
	if cache[p] then
		return cache[p]
	end
	local data = {}
	if store then
		local ok, res = pcall(function()
			return store:GetAsync("u" .. p.UserId)
		end)
		if ok and res then
			data = clean(res)
		end
	end
	cache[p] = data
	return data
end

local function write(p)
	local data = pending[p]
	if not data or not store then
		return
	end
	pending[p] = nil
	lastSave[p] = os.clock()
	pcall(function()
		store:SetAsync("u" .. p.UserId, data)
	end)
end

Save.OnServerEvent:Connect(function(p, data)
	data = clean(data)
	cache[p] = data
	local wasQueued = pending[p] ~= nil
	pending[p] = data
	if wasQueued then
		return
	end
	local wait = 7 - (os.clock() - (lastSave[p] or 0))
	if wait > 0 then
		task.delay(wait, write, p)
	else
		write(p)
	end
end)

Players.PlayerRemoving:Connect(function(p)
	write(p)
	cache[p], pending[p], lastSave[p] = nil, nil, nil
end)
